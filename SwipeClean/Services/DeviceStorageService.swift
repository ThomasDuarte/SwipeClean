//
//  DeviceStorageService.swift
//  SwipeClean
//
//  Reads the device's real disk capacity (total/free), so the launch screen
//  can show the user how much space deleting photos actually reclaims.
//  Independent from Photos.framework — a plain filesystem volume query.
//

import Foundation

/// Snapshot of the device's disk capacity, in bytes.
struct DeviceStorageInfo: Equatable {
    let total: Int64
    let free: Int64

    var used: Int64 { max(total - free, 0) }

    /// Fraction of the disk currently used, for a progress bar. `0` when
    /// `total` is unavailable instead of dividing by zero.
    var usedFraction: Double {
        guard total > 0 else { return 0 }
        return Double(used) / Double(total)
    }
}

/// Stateless reader for the volume the app's container lives on — the same
/// `URLResourceValues` keys Settings.app uses for "iPhone Storage".
struct DeviceStorageService {
    static let shared = DeviceStorageService()

    /// `nil` if the volume's resource values can't be read (sandboxed
    /// environments where this would be unexpected, but `try?` keeps the
    /// caller from crashing on it).
    func currentStorage() -> DeviceStorageInfo? {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        guard let values = try? url.resourceValues(forKeys: [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey
        ]),
        let total = values.volumeTotalCapacity,
        let free = values.volumeAvailableCapacityForImportantUsage else {
            return nil
        }
        return DeviceStorageInfo(total: Int64(total), free: free)
    }
}
