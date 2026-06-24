//
//  SwipeCleanApp.swift
//  SwipeClean
//
//  Application entry point.
//

import SwiftUI

@main
struct SwipeCleanApp: App {
    var body: some Scene {
        WindowGroup {
            // The mode selector is the mandatory launch screen (see spec).
            ModeSelectorView()
        }
    }
}
