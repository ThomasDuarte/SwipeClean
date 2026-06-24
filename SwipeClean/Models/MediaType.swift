//
//  MediaType.swift
//  SwipeClean
//
//  Unified media kind shared by photos and videos.
//

import Foundation

/// The kind of media represented by a `MediaAsset`.
///
/// The app treats photos and videos through the same pipeline; this enum is the
/// single switch point whenever behaviour must differ between the two.
enum MediaType: String, CaseIterable, Codable {
    case photo
    case video

    /// SF Symbol used to badge the media kind in the UI.
    var systemImage: String {
        switch self {
        case .photo: return "photo"
        case .video: return "video"
        }
    }
}
