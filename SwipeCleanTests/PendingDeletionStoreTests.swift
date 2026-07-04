//
//  PendingDeletionStoreTests.swift
//  SwipeCleanTests
//
//  Unit tests for the persistence that lets a force-quit session recover its
//  uncommitted deletions. Backed by an isolated `UserDefaults` suite, so it
//  touches no real defaults and needs no Photos access.
//

import XCTest
@testable import SwipeClean

final class PendingDeletionStoreTests: XCTestCase {

    private var suiteName: String!
    private var defaults: UserDefaults!
    private var store: PendingDeletionStore!

    override func setUp() {
        super.setUp()
        suiteName = "PendingDeletionStoreTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        store = PendingDeletionStore(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        store = nil
        suiteName = nil
        super.tearDown()
    }

    func testStartsEmpty() {
        XCTAssertEqual(store.identifiers, [])
    }

    func testPreservesOrder() {
        store.identifiers = ["c", "a", "b"]
        XCTAssertEqual(store.identifiers, ["c", "a", "b"])
    }

    func testPersistsAcrossInstancesOnSameDefaults() {
        store.identifiers = ["id-1", "id-2"]
        // A fresh store (as the launch screen's VM would build) must see the
        // identifiers a session VM wrote to the same defaults.
        let reopened = PendingDeletionStore(defaults: defaults)
        XCTAssertEqual(reopened.identifiers, ["id-1", "id-2"])
    }

    func testClearRemovesEverything() {
        store.identifiers = ["id-1", "id-2"]
        store.clear()
        XCTAssertEqual(store.identifiers, [])
    }

    func testAssigningEmptyClearsTheKey() {
        store.identifiers = ["id-1"]
        store.identifiers = []
        XCTAssertNil(defaults.object(forKey: "pendingDeletionIdentifiers"))
    }
}
