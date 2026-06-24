//
//  SortableMedia.swift
//  SwipeClean
//
//  Minimal abstraction over the fields needed to sort/filter media.
//

import Foundation

/// The subset of metadata `AssetSortingService` needs to order a queue.
///
/// Extracting this protocol keeps the sorting logic fully decoupled from
/// Photos.framework: production code uses `MediaAsset`, while tests can feed a
/// trivial mock — no `PHAsset` required.
protocol SortableMedia {
    var type: MediaType { get }
    var creationDate: Date? { get }
    var fileSize: Int64? { get }
}

extension MediaAsset: SortableMedia {}
