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

    /// Registers the bundled brand display font at runtime instead of via
    /// `UIAppFonts` in Info.plist: the project uses `GENERATE_INFOPLIST_FILE`
    /// (synthesized plist from `INFOPLIST_KEY_*` build settings), which has no
    /// clean way to express the `UIAppFonts` array. `CTFontManagerRegisterFontsForURL`
    /// achieves the same result without introducing a hand-maintained Info.plist.
    ///
    /// Currently wired to Montserrat (trying it as an alternative to Rafale —
    /// see `Font.display` in `DesignSystem.swift`); the `Rafale BG`/`Rafale RU`
    /// files are still bundled under `Resources/Fonts/rafale/` to switch back to.
    private static func registerBrandFonts() {
        let names = ["Montserrat-Regular", "Montserrat-Medium", "Montserrat-SemiBold", "Montserrat-Bold"]
        for name in names {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}
