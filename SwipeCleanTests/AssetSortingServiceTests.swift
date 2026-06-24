//
//  AssetSortingServiceTests.swift
//  SwipeCleanTests
//
//  Unit tests for the pure sorting/filtering service. Uses a lightweight mock
//  conforming to `SortableMedia` so no `PHAsset` / Photos access is needed.
//

import XCTest
@testable import SwipeClean

final class AssetSortingServiceTests: XCTestCase {

    private let service = AssetSortingService()

    /// Minimal stand-in for a `MediaAsset` — just the fields sorting cares about.
    private struct MockMedia: SortableMedia, Equatable {
        let tag: String
        let type: MediaType
        let creationDate: Date?
        let fileSize: Int64?
    }

    private func date(_ daysAgo: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date())!
    }

    // Three days old, two days old, one day old.
    private func sample() -> [MockMedia] {
        [
            MockMedia(tag: "oldPhoto",   type: .photo, creationDate: date(3), fileSize: 100),
            MockMedia(tag: "midVideo",   type: .video, creationDate: date(2), fileSize: 900),
            MockMedia(tag: "newPhoto",   type: .photo, creationDate: date(1), fileSize: 300)
        ]
    }

    // MARK: - Ordering

    func testRecentSortsNewestFirst() {
        let result = service.apply(mode: .recent, to: sample())
        XCTAssertEqual(result.map(\.tag), ["newPhoto", "midVideo", "oldPhoto"])
    }

    func testOldestSortsOldestFirst() {
        let result = service.apply(mode: .oldest, to: sample())
        XCTAssertEqual(result.map(\.tag), ["oldPhoto", "midVideo", "newPhoto"])
    }

    func testSizeDescendingSortsHeaviestFirst() {
        let result = service.apply(mode: .sizeDescending, to: sample())
        XCTAssertEqual(result.map(\.tag), ["midVideo", "newPhoto", "oldPhoto"])
    }

    // MARK: - Filtering

    func testPhotosOnlyExcludesVideos() {
        let result = service.apply(mode: .photosOnly, to: sample())
        XCTAssertEqual(result.map(\.type), [.photo, .photo])
        // Still newest-first among photos.
        XCTAssertEqual(result.map(\.tag), ["newPhoto", "oldPhoto"])
    }

    func testVideosOnlyExcludesPhotos() {
        let result = service.apply(mode: .videosOnly, to: sample())
        XCTAssertEqual(result.map(\.tag), ["midVideo"])
    }

    // MARK: - Random

    func testRandomKeepsSameElements() {
        let input = sample()
        let result = service.apply(mode: .random, to: input)
        XCTAssertEqual(Set(result.map(\.tag)), Set(input.map(\.tag)))
        XCTAssertEqual(result.count, input.count)
    }

    // MARK: - Edge cases

    func testEmptyInputReturnsEmpty() {
        let result = service.apply(mode: .recent, to: [MockMedia]())
        XCTAssertTrue(result.isEmpty)
    }

    func testMissingDatesAndSizesAreHandled() {
        let items = [
            MockMedia(tag: "noDate", type: .photo, creationDate: nil, fileSize: nil),
            MockMedia(tag: "dated",  type: .photo, creationDate: date(1), fileSize: 10)
        ]
        // Newest-first: nil date treated as distantPast → sinks to the bottom.
        XCTAssertEqual(service.apply(mode: .recent, to: items).map(\.tag), ["dated", "noDate"])
        // Size-desc: nil size treated as 0 → sinks to the bottom.
        XCTAssertEqual(service.apply(mode: .sizeDescending, to: items).map(\.tag), ["dated", "noDate"])
    }
}
