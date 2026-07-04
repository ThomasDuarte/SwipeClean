//
//  DeviceStorageInfoTests.swift
//  SwipeCleanTests
//
//  Unit tests for the pure storage math behind the launch-screen disk gauge.
//  `DeviceStorageInfo` is a plain value type, so this needs no filesystem access.
//

import XCTest
@testable import SwipeClean

final class DeviceStorageInfoTests: XCTestCase {

    func testUsedIsTotalMinusFree() {
        let info = DeviceStorageInfo(total: 100, free: 30)
        XCTAssertEqual(info.used, 70)
    }

    func testUsedFractionIsBoundedToZeroAndOne() {
        let info = DeviceStorageInfo(total: 200, free: 50)
        XCTAssertEqual(info.usedFraction, 0.75, accuracy: 0.0001)
    }

    func testUsedFractionIsZeroWhenTotalIsZero() {
        // No volume capacity reported → must not divide by zero.
        let info = DeviceStorageInfo(total: 0, free: 0)
        XCTAssertEqual(info.usedFraction, 0)
    }

    func testFreeGreaterThanTotalClampsUsedToZero() {
        // `volumeAvailableCapacityForImportantUsage` can exceed total because it
        // counts purgeable space; `used` must clamp at 0 (never negative) so the
        // gauge width stays in range instead of going negative.
        let info = DeviceStorageInfo(total: 100, free: 150)
        XCTAssertEqual(info.used, 0)
        XCTAssertEqual(info.usedFraction, 0)
    }

    func testFullDiskReportsFractionOfOne() {
        let info = DeviceStorageInfo(total: 100, free: 0)
        XCTAssertEqual(info.usedFraction, 1, accuracy: 0.0001)
    }
}
