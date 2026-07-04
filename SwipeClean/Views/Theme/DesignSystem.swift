//
//  DesignSystem.swift
//  SwipeClean
//
//  Minimal design system tokens (color, radius, spacing, elevation) shared by
//  every screen. Keeps the visual language consistent without introducing any
//  dependency — everything here is plain SwiftUI + Color assets.
//

import SwiftUI

// MARK: - Surfaces

extension Color {
    /// App background (near-black in dark mode, off-white in light mode).
    static let surface = Color("Surface")
    /// Default card/tile background — one step above `surface`.
    static let surfaceElevated = Color("SurfaceElevated")
}

// MARK: - Decision colors

extension Color {
    /// The single "garder" color — swipe-right badge, stat pill, action button.
    /// Replaces the raw system `.green` that was used with varying opacities/
    /// gradients depending on the screen.
    static let keepAction = Color("KeepAction")
    /// The single "supprimer" color — swipe-left badge, pending-deletion pill,
    /// action button, destructive CTA. Replaces the raw system `.red` that was
    /// scattered across the same set of screens.
    static let deleteAction = Color("DeleteAction")
}

// MARK: - Layout scale

/// Corner radius and spacing scale. Replaces the ad hoc 12/16/18/24pt values
/// that were scattered across components with no shared rule.
enum Layout {
    enum Radius {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 20
        static let xl: CGFloat = 28
    }

    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }
}

// MARK: - Elevation

/// The only two shadow levels used across the app. `card` is reserved for the
/// swipe card — the single element that should visually pop the most.
enum Elevation {
    case subtle
    case card

    fileprivate var shadow: (color: Color, radius: CGFloat, y: CGFloat) {
        switch self {
        case .subtle: return (.black.opacity(0.08), 6, 2)
        case .card:   return (.black.opacity(0.25), 18, 10)
        }
    }
}

extension View {
    func elevation(_ level: Elevation) -> some View {
        let s = level.shadow
        return shadow(color: s.color, radius: s.radius, y: s.y)
    }
}

// MARK: - Typography

extension Font {
    /// Brand display font for the wordmark, section headlines, card titles,
    /// and the numbers that carry the app's "moment" — session counter,
    /// library stats, freed-space hero figure. One font for every
    /// title-level element in the app instead of mixing the system font
    /// with a one-off custom face just for the wordmark.
    ///
    /// Currently Montserrat (bundled in `Resources/Fonts/montserrat/`,
    /// registered at runtime in `SwipeCleanApp` — being tried as an
    /// alternative to the previous "Rafale" brand font). Montserrat ships
    /// one static file per weight rather than a single face, so — unlike
    /// Rafale — `weight` actually selects a different file instead of being
    /// a no-op `.weight()` call.
    ///
    /// `Font.custom` falls back silently to the system font if the named
    /// face isn't registered yet — notably in Xcode previews, which don't
    /// run `SwipeCleanApp.init()`.
    static func display(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .custom(montserratName(for: weight), size: size)
    }

    private static func montserratName(for weight: Font.Weight) -> String {
        switch weight {
        case .bold, .heavy, .black: return "Montserrat-Bold"
        case .semibold:             return "Montserrat-SemiBold"
        case .medium:               return "Montserrat-Medium"
        default:                    return "Montserrat-Regular"
        }
    }
}

// MARK: - Mode palette

/// Gives each `SortMode` its own identity color instead of the single
/// `.tint` every mode card used to share. Lives here (not on `SortMode`
/// itself) to keep `Color`/SwiftUI out of the Models layer.
extension SortMode {
    var tintColor: Color {
        switch self {
        case .recent:         return Color("ModeRecent")
        case .oldest:         return Color("ModeOldest")
        case .random:         return Color("ModeRandom")
        case .photosOnly:     return Color("ModePhotos")
        case .videosOnly:     return Color("ModeVideos")
        case .sizeDescending: return Color("ModeSize")
        }
    }
}
