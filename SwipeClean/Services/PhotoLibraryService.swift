//
//  PhotoLibraryService.swift
//  SwipeClean
//
//  The single gateway to Photos.framework: authorization, fetching,
//  thumbnail loading and deletion. No other layer imports `Photos`.
//

import AVFoundation
import Foundation
import Photos
import UIKit

/// Read/write access to the device photo library.
///
/// Implemented as a thread-safe singleton holding a `PHCachingImageManager`.
/// `PHImageManager` and `PHPhotoLibrary` are themselves thread-safe, so the
/// methods here are deliberately *not* actor-isolated — fetching can run on a
/// background task while the UI stays responsive on the main actor.
final class PhotoLibraryService {

    static let shared = PhotoLibraryService()

    private let imageManager = PHCachingImageManager()

    /// Caches the resolved `AVAsset` per asset id so a card prefetched while
    /// "next" is ready to play the instant it becomes "current".
    ///
    /// Deliberately caches the *asset*, not an `AVPlayerItem`: an `AVPlayerItem`
    /// can be associated with only one `AVPlayer` in its whole lifetime, so
    /// reusing a cached item crashes ("An AVPlayerItem cannot be associated with
    /// more than one instance of AVPlayer") when a card is revisited — e.g. via
    /// undo — while the previous player is still being torn down. An `AVAsset` is
    /// freely shareable across many items, so we cache that and mint a fresh
    /// `AVPlayerItem` per player.
    private let videoAssetCache = NSCache<NSString, AVAsset>()

    private init() {
        // Only the current and next video are ever prefetched, so a small bound
        // is plenty; NSCache also evicts under memory pressure, but an explicit
        // cap keeps a long session of many videos deterministic.
        videoAssetCache.countLimit = 3
    }

    // MARK: - Authorization

    /// App-level photo access status, decoupled from Photos.framework so view
    /// models can branch on authorization without importing `Photos` (keeps the
    /// Photos dependency confined to this service, per the MVVM rules).
    enum PhotoAccess {
        /// Full *or* limited access — both let us read and delete, which is all
        /// the launch flow cares about.
        case granted
        case notDetermined
        /// `denied` or `restricted` — the user can't grant it from inside the app.
        case denied
    }

    /// Current read/write access, without prompting.
    var photoAccess: PhotoAccess {
        Self.access(from: PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    /// Requests read/write access, prompting the user if undetermined.
    func requestPhotoAccess() async -> PhotoAccess {
        Self.access(from: await PHPhotoLibrary.requestAuthorization(for: .readWrite))
    }

    private static func access(from status: PHAuthorizationStatus) -> PhotoAccess {
        switch status {
        case .authorized, .limited: return .granted
        case .notDetermined:        return .notDetermined
        case .denied, .restricted:  return .denied
        @unknown default:           return .denied
        }
    }

    // MARK: - Fetching

    /// Loads every (non-hidden) photo and video as `MediaAsset`s.
    ///
    /// Designed to be called off the main actor — enumerating tens of thousands
    /// of assets is fast but not free. File sizes are *not* resolved here.
    func fetchAllAssets() -> [MediaAsset] {
        let options = PHFetchOptions()
        options.includeHiddenAssets = false
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]

        let result = PHAsset.fetchAssets(with: options)
        var assets: [MediaAsset] = []
        assets.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            assets.append(MediaAsset(phAsset: asset))
        }
        return assets
    }

    // MARK: - File size

    /// Resolves the on-disk size (bytes) of a single asset by summing its
    /// `PHAssetResource`s. Cheap for one asset, expensive in bulk.
    func fileSize(for asset: MediaAsset) -> Int64 {
        let resources = PHAssetResource.assetResources(for: asset.phAsset)
        var total: Int64 = 0
        for resource in resources {
            // `fileSize` is an undocumented but stable key on PHAssetResource.
            if let bytes = resource.value(forKey: "fileSize") as? CLong {
                total += Int64(bytes)
            }
        }
        return total
    }

    /// Resolves file sizes for many assets, reporting progress as a `0...1`
    /// fraction. Intended to be awaited from a background task.
    ///
    /// - Parameters:
    ///   - assets: assets to measure (their `fileSize` may already be set).
    ///   - progress: called on each step with the completed fraction.
    /// - Returns: a new array with `fileSize` populated.
    func resolveFileSizes(
        for assets: [MediaAsset],
        progress: (@Sendable (Double) -> Void)? = nil
    ) -> [MediaAsset] {
        var result = assets
        let total = result.count
        guard total > 0 else { return result }

        // Report progress at most ~100 times (every ~1 %) rather than once per
        // asset: on a 10k+ library a callback per item floods the main actor
        // with thousands of UI-update tasks and makes the prep step stutter.
        let step = max(1, total / 100)
        for index in result.indices {
            if result[index].fileSize == nil {
                result[index].fileSize = fileSize(for: result[index])
            }
            if index % step == 0 || index == total - 1 {
                progress?(Double(index + 1) / Double(total))
            }
        }
        return result
    }

    // MARK: - Thumbnails / images

    /// Loads a display image for an asset, sized for the card UI.
    ///
    /// Uses `.highQualityFormat` so the completion fires exactly once — required
    /// for safe bridging into `async/await` via a checked continuation.
    func image(for asset: MediaAsset, targetSize: CGSize) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.resizeMode = .fast
            options.isNetworkAccessAllowed = true

            imageManager.requestImage(
                for: asset.phAsset,
                targetSize: targetSize,
                contentMode: .aspectFill,
                options: options
            ) { image, _ in
                continuation.resume(returning: image)
            }
        }
    }

    /// Pre-warms the cache for upcoming cards to keep swiping smooth.
    func startCaching(_ assets: [MediaAsset], targetSize: CGSize) {
        imageManager.startCachingImages(
            for: assets.map(\.phAsset),
            targetSize: targetSize,
            contentMode: .aspectFill,
            options: nil
        )
    }

    /// Stops pre-warming the given assets once they fall behind the look-ahead
    /// window. Must pass the *same* `targetSize` as the matching `startCaching`,
    /// otherwise the manager keeps the cached copy. Without this, a long scroll
    /// makes `PHCachingImageManager` retain every thumbnail it ever prepared.
    func stopCaching(_ assets: [MediaAsset], targetSize: CGSize) {
        guard !assets.isEmpty else { return }
        imageManager.stopCachingImages(
            for: assets.map(\.phAsset),
            targetSize: targetSize,
            contentMode: .aspectFill,
            options: nil
        )
    }

    /// Drops everything from the thumbnail cache (e.g. when a session ends).
    func stopCachingAll() {
        imageManager.stopCachingImagesForAllAssets()
    }

    /// Releases all cached video assets. Called when a session ends so the
    /// decode resources don't outlive the screen that needed them.
    func clearVideoAssetCache() {
        videoAssetCache.removeAllObjects()
    }

    // MARK: - Video playback

    /// Builds a **fresh** `AVPlayerItem` for a video asset, ready to feed an
    /// `AVPlayer`.
    ///
    /// A new item on every call is intentional: an `AVPlayerItem` may be
    /// associated with only one `AVPlayer` ever, so handing the same item to a
    /// second player (a card revisited via undo, a fast swipe…) crashes. The
    /// expensive part — resolving the `AVAsset` from Photos — is what gets
    /// cached, so a revisit stays cheap while remaining crash-safe.
    func playerItem(for asset: MediaAsset) async -> AVPlayerItem? {
        guard let avAsset = await videoAsset(for: asset) else { return nil }
        return AVPlayerItem(asset: avAsset)
    }

    /// Resolves (and caches) the `AVAsset` backing a video.
    ///
    /// `isNetworkAccessAllowed` covers iCloud-only originals; `.automatic`
    /// delivery favours a fast asset over the highest-quality one, since this
    /// feeds an immediate-autoplay preview rather than a final export.
    private func videoAsset(for asset: MediaAsset) async -> AVAsset? {
        let key = asset.id as NSString
        if let cached = videoAssetCache.object(forKey: key) {
            return cached
        }

        let options = PHVideoRequestOptions()
        options.deliveryMode = .automatic
        options.isNetworkAccessAllowed = true

        let avAsset = await withCheckedContinuation { (continuation: CheckedContinuation<AVAsset?, Never>) in
            imageManager.requestAVAsset(forVideo: asset.phAsset, options: options) { avAsset, _, _ in
                continuation.resume(returning: avAsset)
            }
        }

        if let avAsset {
            videoAssetCache.setObject(avAsset, forKey: key)
        }
        return avAsset
    }

    /// Prefetches the `AVAsset` for an upcoming video card so its player item can
    /// be minted and autoplay instantly once it becomes the top card.
    /// Fire-and-forget.
    func prefetchVideoAsset(for asset: MediaAsset) {
        guard asset.isVideo, videoAssetCache.object(forKey: asset.id as NSString) == nil else { return }
        Task.detached(priority: .utility) { [weak self] in
            _ = await self?.videoAsset(for: asset)
        }
    }

    // MARK: - Deletion

    /// Moves the given assets to "Récemment supprimés" via Photos.
    ///
    /// Triggers the system confirmation sheet. Throws if the user cancels or the
    /// change fails.
    func deleteAssets(_ assets: [MediaAsset]) async throws {
        let phAssets = assets.map(\.phAsset)
        guard !phAssets.isEmpty else { return }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(phAssets as NSArray)
        }
    }
}
