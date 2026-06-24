//
//  AssetSortingService.swift
//  SwipeClean
//
//  Pure, side-effect-free transformation of a raw asset list into the ordered
//  queue used by a swipe session.
//

import Foundation

/// Turns the full library into the ordered/filtered queue for a given `SortMode`.
///
/// Stateless and pure: same input always yields the same output (except
/// `.random`, by design). Kept separate from the data source so the sorting
/// logic can be unit-tested without touching Photos.
struct AssetSortingService {

    /// Applies a sort mode to the given assets.
    ///
    /// Generic over `SortableMedia` so it can be exercised with mock data in
    /// tests, while production passes `[MediaAsset]`.
    ///
    /// - Note: `.sizeDescending` assumes `fileSize` has already been resolved
    ///   (see `PhotoLibraryService.resolveFileSizes`). Missing sizes are treated
    ///   as `0` and sink to the bottom.
    func apply<T: SortableMedia>(mode: SortMode, to assets: [T]) -> [T] {
        switch mode {
        case .recent:
            return assets.sorted { newerFirst($0, $1) }

        case .oldest:
            return assets.sorted { olderFirst($0, $1) }

        case .random:
            return assets.shuffled()

        case .photosOnly:
            return assets.filter { $0.type == .photo }.sorted { newerFirst($0, $1) }

        case .videosOnly:
            return assets.filter { $0.type == .video }.sorted { newerFirst($0, $1) }

        case .sizeDescending:
            return assets.sorted { ($0.fileSize ?? 0) > ($1.fileSize ?? 0) }
        }
    }

    // MARK: - Helpers

    private func newerFirst(_ lhs: some SortableMedia, _ rhs: some SortableMedia) -> Bool {
        (lhs.creationDate ?? .distantPast) > (rhs.creationDate ?? .distantPast)
    }

    private func olderFirst(_ lhs: some SortableMedia, _ rhs: some SortableMedia) -> Bool {
        (lhs.creationDate ?? .distantFuture) < (rhs.creationDate ?? .distantFuture)
    }
}
