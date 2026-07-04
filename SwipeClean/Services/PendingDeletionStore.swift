//
//  PendingDeletionStore.swift
//  SwipeClean
//
//  Persists the assets a swipe session marked for deletion but hasn't committed
//  yet, so an interrupted session can be recovered on the next launch.
//

import Foundation

/// Disk-backed list of the local identifiers marked for deletion during a swipe
/// session, kept so a session that ends *without* committing — typically a
/// force-quit — isn't silently lost.
///
/// Why this exists: iOS never deletes photos silently. `PHAssetChangeRequest`
/// `.deleteAssets` always needs a foreground confirmation, and a force-quit runs
/// no teardown code (`applicationWillTerminate` isn't called for swipe-to-kill),
/// so there is no moment at which the app could flush the batch on its own. The
/// only robust option is to record the pending deletions *as they happen* and
/// re-offer them later. Plain `UserDefaults` (Foundation only — no Photos) keeps
/// this usable from both the session and the launch view models.
struct PendingDeletionStore {

    private let key = "pendingDeletionIdentifiers"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Local identifiers currently marked for deletion, in swipe order.
    /// Writing an empty array removes the key entirely (nothing left to recover).
    var identifiers: [String] {
        get { defaults.stringArray(forKey: key) ?? [] }
        nonmutating set {
            if newValue.isEmpty {
                defaults.removeObject(forKey: key)
            } else {
                defaults.set(newValue, forKey: key)
            }
        }
    }

    /// Forgets every persisted pending deletion.
    func clear() {
        identifiers = []
    }
}
