//
//  MediaAsset.swift
//  SwipeClean
//
//  Unified, value-type wrapper around a Photos `PHAsset`.
//

import Foundation
import Photos

/// A single item in the photo library, normalised so the rest of the app never
/// has to touch `PHAsset` directly (except the services layer).
///
/// Identity is based solely on `id` (the Photos local identifier) so the struct
/// stays cheap to compare and hash even though it holds a reference to the
/// underlying `PHAsset`.
struct MediaAsset: Identifiable, Hashable {

    /// Photos local identifier — stable across launches, used as `Identifiable.id`.
    let id: String

    /// Underlying Photos asset, used for thumbnail loading and deletion.
    let phAsset: PHAsset

    /// Whether this item is a photo or a video.
    let type: MediaType

    /// Capture/creation date, when known.
    let creationDate: Date?

    /// Video duration in seconds. `0` for photos.
    let duration: TimeInterval

    /// Native pixel width of the asset.
    let pixelWidth: Int

    /// Native pixel height of the asset.
    let pixelHeight: Int

    /// On-disk size in bytes.
    ///
    /// `nil` until computed. Resolving the size requires reading
    /// `PHAssetResource` metadata, which is expensive in bulk, so it is filled
    /// lazily — only for the modes/screens that actually need it.
    var fileSize: Int64?

    // MARK: Hashable / Equatable (identity-based)

    static func == (lhs: MediaAsset, rhs: MediaAsset) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

// MARK: - Convenience

extension MediaAsset {

    /// Builds a `MediaAsset` from a Photos asset. File size is left `nil`.
    init(phAsset: PHAsset) {
        self.id = phAsset.localIdentifier
        self.phAsset = phAsset
        self.type = phAsset.mediaType == .video ? .video : .photo
        self.creationDate = phAsset.creationDate
        self.duration = phAsset.duration
        self.pixelWidth = phAsset.pixelWidth
        self.pixelHeight = phAsset.pixelHeight
        self.fileSize = nil
    }

    var isVideo: Bool { type == .video }

    /// Aspect ratio (width / height), guarded against zero height.
    var aspectRatio: CGFloat {
        guard pixelHeight > 0 else { return 1 }
        return CGFloat(pixelWidth) / CGFloat(pixelHeight)
    }

    /// `duration` formatted as `m:ss`, or `nil` for photos.
    var formattedDuration: String? {
        guard isVideo, duration > 0 else { return nil }
        let totalSeconds = Int(duration.rounded())
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    /// `fileSize` rendered with `ByteCountFormatter`, or `nil` when unknown.
    var formattedFileSize: String? {
        guard let fileSize else { return nil }
        return ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }
}
