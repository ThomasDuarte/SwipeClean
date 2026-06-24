//
//  SwipeSessionViewModel.swift
//  SwipeClean
//
//  Drives a single triage session: queue, keep/delete decisions and the final
//  batch deletion.
//

import Foundation
import Observation

/// View model for `SwipeSessionView`.
///
/// Holds the ordered queue for one `SortMode` and tracks the user's swipe
/// decisions. Deletions are *deferred*: swiping left only marks an asset, and
/// everything is committed at the end in a single Photos change request (one
/// system confirmation instead of one per photo).
@MainActor
@Observable
final class SwipeSessionViewModel {

    /// Lifecycle of a session.
    enum Phase: Equatable {
        case preparing
        case swiping
        case finished
    }

    private(set) var phase: Phase = .preparing
    private(set) var queue: [MediaAsset] = []
    private(set) var currentIndex = 0

    /// Assets marked for deletion, in swipe order.
    private(set) var pendingDeletion: [MediaAsset] = []
    /// Number of assets explicitly kept.
    private(set) var keptCount = 0

    /// Progress (`0...1`) of the optional file-size preparation step.
    private(set) var preparingProgress: Double = 0

    private(set) var isDeleting = false
    private(set) var didDelete = false
    private(set) var errorMessage: String?

    let mode: SortMode

    private let rawAssets: [MediaAsset]
    private let sorting = AssetSortingService()
    private let library: PhotoLibraryService

    /// Target size used both for caching and card rendering.
    private let cardImageSize = CGSize(width: 1080, height: 1440)

    /// How many upcoming cards to keep pre-warmed in the thumbnail cache.
    private let prefetchWindow = 8

    /// Assets currently pre-warmed via `PHCachingImageManager`. Tracked so we can
    /// *stop* caching the ones that scroll out of the look-ahead window — without
    /// this, the manager keeps every thumbnail it ever prepared and memory grows
    /// without bound on a large library.
    private var cachedWindow: [MediaAsset] = []

    init(assets: [MediaAsset], mode: SortMode, library: PhotoLibraryService = .shared) {
        self.rawAssets = assets
        self.mode = mode
        self.library = library
    }

    // MARK: - Derived state

    /// The card currently on top of the stack.
    var currentAsset: MediaAsset? {
        queue.indices.contains(currentIndex) ? queue[currentIndex] : nil
    }

    /// The next card, peeking behind the top one.
    var nextAsset: MediaAsset? {
        queue.indices.contains(currentIndex + 1) ? queue[currentIndex + 1] : nil
    }

    var totalCount: Int { queue.count }
    var reviewedCount: Int { currentIndex }
    var remainingCount: Int { max(0, queue.count - currentIndex) }

    /// Progress fraction through the queue, for the top progress bar.
    var progress: Double {
        guard !queue.isEmpty else { return 0 }
        return Double(currentIndex) / Double(queue.count)
    }

    /// Sum of resolved sizes of assets marked for deletion (bytes).
    var pendingFreedBytes: Int64 {
        pendingDeletion.reduce(0) { $0 + ($1.fileSize ?? 0) }
    }

    /// Human-readable space about to be freed.
    var formattedFreedSpace: String {
        ByteCountFormatter.string(fromByteCount: pendingFreedBytes, countStyle: .file)
    }

    // MARK: - Preparation

    /// Builds the queue. For size-based modes, resolves file sizes first while
    /// reporting progress. Safe to call once from the view's `.task`.
    func prepare() async {
        guard phase == .preparing, queue.isEmpty else { return }

        var working = rawAssets

        if mode.requiresFileSize {
            let library = self.library
            working = await Task.detached(priority: .userInitiated) {
                library.resolveFileSizes(for: working) { fraction in
                    Task { @MainActor in self.preparingProgress = fraction }
                }
            }.value
        }

        let ordered = sorting.apply(mode: mode, to: working)
        queue = ordered
        currentIndex = 0

        // Pre-warm the first cards (and the very next video, if any).
        updateThumbnailCache()
        if ordered.count > 1, ordered[1].isVideo {
            library.prefetchPlayerItem(for: ordered[1])
        }

        phase = ordered.isEmpty ? .finished : .swiping
    }

    // MARK: - Swipe decisions

    /// Keep the current asset and advance.
    func keep() {
        advance(markDelete: false)
    }

    /// Mark the current asset for deletion and advance.
    func delete() {
        advance(markDelete: true)
    }

    private func advance(markDelete: Bool) {
        guard currentIndex < queue.count else { return }

        var asset = queue[currentIndex]
        if markDelete {
            // Resolve this single size lazily so the summary can show freed space.
            if asset.fileSize == nil {
                asset.fileSize = library.fileSize(for: asset)
                queue[currentIndex] = asset
            }
            pendingDeletion.append(asset)
        } else {
            keptCount += 1
        }

        currentIndex += 1
        prefetchUpcoming()

        if currentIndex >= queue.count {
            phase = .finished
        }
    }

    private func prefetchUpcoming() {
        updateThumbnailCache()

        // Player items are heavier than thumbnails, so only the very next
        // video is prefetched — enough to remove buffering when it becomes
        // the top card, without buffering several videos at once.
        if let nextAsset, nextAsset.isVideo {
            library.prefetchPlayerItem(for: nextAsset)
        }
    }

    /// Slides the thumbnail pre-warm window forward: starts caching the cards now
    /// in range and stops caching those that just fell behind. Diffing against the
    /// previous window keeps memory flat regardless of how big the library is.
    private func updateThumbnailCache() {
        let upper = min(currentIndex + prefetchWindow, queue.count)
        let newWindow = currentIndex < upper ? Array(queue[currentIndex..<upper]) : []

        let newIDs = Set(newWindow.map(\.id))
        let oldIDs = Set(cachedWindow.map(\.id))

        let toStop = cachedWindow.filter { !newIDs.contains($0.id) }
        let toStart = newWindow.filter { !oldIDs.contains($0.id) }

        library.stopCaching(toStop, targetSize: cardImageSize)
        library.startCaching(toStart, targetSize: cardImageSize)
        cachedWindow = newWindow
    }

    // MARK: - Commit

    /// Commits all pending deletions via Photos (single system prompt).
    func commitDeletions() async {
        guard !pendingDeletion.isEmpty else { return }
        isDeleting = true
        errorMessage = nil
        defer { isDeleting = false }

        do {
            try await library.deleteAssets(pendingDeletion)
            didDelete = true
        } catch {
            // User cancelled the system sheet, or the change failed.
            errorMessage = "La suppression a été annulée ou a échoué."
        }
    }

    /// Releases cached thumbnails and player items when leaving the session.
    func endSession() {
        library.stopCachingAll()
        library.clearPlayerItemCache()
        cachedWindow = []
    }
}
