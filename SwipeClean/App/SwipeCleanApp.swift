//
//  SwipeCleanApp.swift
//  SwipeClean
//
//  Application entry point.
//

import SwiftUI
import CoreText

@main
struct SwipeCleanApp: App {

    init() {
        Self.registerBrandFonts()
    }

    var body: some Scene {
        WindowGroup {
            // The mode selector is the mandatory launch screen (see spec).
            ModeSelectorView()
        }
    }

    /// Registers the bundled "Rafale" display font at runtime instead of via
    /// `UIAppFonts` in Info.plist: the project uses `GENERATE_INFOPLIST_FILE`
    /// (synthesized plist from `INFOPLIST_KEY_*` build settings), which has no
    /// clean way to express the `UIAppFonts` array. `CTFontManagerRegisterFontsForURL`
    /// achieves the same result without introducing a hand-maintained Info.plist.
    private static func registerBrandFonts() {
        let names = ["Rafale BG", "Rafale RU"]
        for name in names {
            guard let url = Bundle.main.url(forResource: name, withExtension: "otf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}
