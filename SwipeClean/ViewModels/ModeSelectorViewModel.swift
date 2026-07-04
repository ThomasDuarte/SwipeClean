//
//  ModeSelectorViewModel.swift
//  SwipeClean
//
//  Drives the launch screen: permission handling + library loading.
//

import Foundation
import Observation

/// View model for `ModeSelectorView`.
///
/// Owns the permission flow and the one-time load of the full library. Once
/// `state == .ready`, `assets` is handed to a `SwipeSessionViewModel` when the
/// user picks a mode.
@MainActor
@Observable
final class ModeSelectorViewModel {

    /// High-level screen state, mapped directly to what the view renders.
    enum State: Equatable {
        case idle
        case requestingPermission
        case denied
        case loading
        case ready
        case empty
    }

    private(set) var state: State = .idle
    private(set) var assets: [MediaAsset] = []
    private(set) var photoCount = 0
    private(set) var videoCount = 0
    /// Real device disk capacity, refreshed on every appearance of the
    /// launch screen (see `ModeSelectorView`) — not just on first load — so
    /// it reflects space a session's `commitDeletions()` just freed.
    private(set) var deviceStorage: DeviceStorageInfo?

    /// Still-present assets a previous, force-quit session marked for deletion
    /// but never committed. Drives the recovery banner on the launch screen;
    /// empty when there's nothing to recover.
    private(set) var resumableDeletions: [MediaAsset] = []
    /// True while the recovery batch deletion is in flight (system prompt up).
    private(set) var isCommittingResume = false

    private let library: PhotoLibraryService
    private let storageService: DeviceStorageService
    private let pendingStore: PendingDeletionStore

    init(library: PhotoLibraryService = .shared,
         storageService: DeviceStorageService = .shared,
         pendingStore: PendingDeletionStore = PendingDeletionStore()) {
        self.library = library
        self.storageService = storageService
        self.pendingStore = pendingStore
    }

    /// Re-reads free/total disk space. Cheap filesystem call — safe to run
    /// straight on the main actor, no `Task.detached` needed.
    func refreshDeviceStorage() {
        deviceStorage = storageService.currentStorage()
    }

    /// Total number of assets available for triage.
    var totalCount: Int { assets.count }

    /// Entry point called from the view's `.task`. Resolves the current
    /// authorization status and either loads, prompts, or shows the denied UI.
    func onAppear() async {
        switch library.photoAccess {
        case .granted:
            await loadAssets()
        case .notDetermined:
            await requestPermission()
        case .denied:
            state = .denied
        }
    }

    /// Prompts for photo access, then loads on success.
    func requestPermission() async {
        state = .requestingPermission
        switch await library.requestPhotoAccess() {
        case .granted:
            await loadAssets()
        case .notDetermined, .denied:
            state = .denied
        }
    }

    /// Fetches the whole library off the main actor and updates counters.
    func loadAssets() async {
        state = .loading
        let fetched = await fetchAssets()
        applyFetched(fetched)
        state = fetched.isEmpty ? .empty : .ready
        refreshResumableDeletions()
    }

    /// Silently re-fetches the library after the launch screen reappears (e.g.
    /// returning from a session, or from the Photos app after deleting/restoring
    /// media there directly). A session only *marks* assets and commits a batch
    /// delete; the deleted `PHAsset`s would otherwise linger in `assets` and
    /// resurface in the next session, where re-deleting an already-removed asset
    /// makes the whole batch request throw. Re-reading keeps the in-memory list
    /// in sync with Photos. Runs from both `.ready` and `.empty` — restoring
    /// everything from "Récemment supprimés" while on the empty state must be
    /// able to bring the screen back to `.ready`, not just the reverse.
    func refreshLibraryIfLoaded() async {
        guard state == .ready || state == .empty else { return }
        let fetched = await fetchAssets()
        applyFetched(fetched)
        state = fetched.isEmpty ? .empty : .ready
        refreshResumableDeletions()
    }

    /// Fetches the whole library off the main actor.
    private func fetchAssets() async -> [MediaAsset] {
        let library = self.library
        return await Task.detached(priority: .userInitiated) {
            library.fetchAllAssets()
        }.value
    }

    /// Stores the fetched assets and recomputes the photo/video counters.
    private func applyFetched(_ fetched: [MediaAsset]) {
        assets = fetched
        photoCount = fetched.reduce(into: 0) { $0 += ($1.type == .photo ? 1 : 0) }
        videoCount = fetched.reduce(into: 0) { $0 += ($1.type == .video ? 1 : 0) }
    }

    /// Builds the session view model for a chosen mode.
    func makeSession(for mode: SortMode) -> SwipeSessionViewModel {
        SwipeSessionViewModel(assets: assets, mode: mode, library: library, pendingStore: pendingStore)
    }

    // MARK: - Interrupted-session recovery

    /// Recomputes `resumableDeletions` from the persisted identifiers, validated
    /// against the freshly loaded `assets`. Synchronous (no extra Photos fetch):
    /// the pending items were never deleted, so they are still ordinary library
    /// assets and must appear in `assets`. Anything the user has since removed or
    /// restored directly in Photos simply drops out, and a now-empty set purges
    /// the store so the banner never lingers on stale data. Called right after
    /// every library (re)load so it stays in lock-step with the in-memory list.
    private func refreshResumableDeletions() {
        let ids = Set(pendingStore.identifiers)
        guard !ids.isEmpty else {
            resumableDeletions = []
            return
        }
        let matches = assets.filter { ids.contains($0.id) }
        resumableDeletions = matches
        if matches.isEmpty {
            pendingStore.clear()
        }
    }

    /// Finishes an interrupted session's deletions: the same batch delete a
    /// session would have run (single system prompt), then refreshes counts and
    /// storage. A cancelled prompt keeps the banner so the user can retry.
    func commitResumableDeletions() async {
        guard !resumableDeletions.isEmpty, !isCommittingResume else { return }
        isCommittingResume = true
        defer { isCommittingResume = false }

        do {
            try await library.deleteAssets(resumableDeletions)
            pendingStore.clear()
            resumableDeletions = []
            await refreshLibraryIfLoaded()
            refreshDeviceStorage()
        } catch {
            // Cancelled or failed — leave the banner in place for another try.
        }
    }

    /// Dismisses the recovery banner without deleting: the user has decided not
    /// to finish that batch, so forget it for good.
    func discardResumableDeletions() {
        pendingStore.clear()
        resumableDeletions = []
    }
}
