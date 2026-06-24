//
//  ModeSelectorViewModel.swift
//  SwipeClean
//
//  Drives the launch screen: permission handling + library loading.
//

import Foundation
import Observation
import Photos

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

    private let library: PhotoLibraryService
    private let storageService: DeviceStorageService

    init(library: PhotoLibraryService = .shared, storageService: DeviceStorageService = .shared) {
        self.library = library
        self.storageService = storageService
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
        switch library.authorizationStatus {
        case .authorized, .limited:
            await loadAssets()
        case .notDetermined:
            await requestPermission()
        case .denied, .restricted:
            state = .denied
        @unknown default:
            state = .denied
        }
    }

    /// Prompts for photo access, then loads on success.
    func requestPermission() async {
        state = .requestingPermission
        let status = await library.requestAuthorization()
        switch status {
        case .authorized, .limited:
            await loadAssets()
        default:
            state = .denied
        }
    }

    /// Fetches the whole library off the main actor and updates counters.
    func loadAssets() async {
        state = .loading

        let library = self.library
        let fetched = await Task.detached(priority: .userInitiated) {
            library.fetchAllAssets()
        }.value

        assets = fetched
        photoCount = fetched.reduce(into: 0) { $0 += ($1.type == .photo ? 1 : 0) }
        videoCount = fetched.reduce(into: 0) { $0 += ($1.type == .video ? 1 : 0) }
        state = fetched.isEmpty ? .empty : .ready
    }

    /// Builds the session view model for a chosen mode.
    func makeSession(for mode: SortMode) -> SwipeSessionViewModel {
        SwipeSessionViewModel(assets: assets, mode: mode, library: library)
    }
}
