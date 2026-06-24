//
//  SortMode.swift
//  SwipeClean
//
//  The sorting / filtering strategies offered on the launch screen.
//

import Foundation

/// A triage strategy the user picks before starting a swipe session.
///
/// Each case fully describes how the raw library is turned into an ordered
/// queue of cards. The actual transformation lives in `AssetSortingService`;
/// this enum only carries the choice plus its presentation metadata.
enum SortMode: String, CaseIterable, Identifiable {
    case recent
    case oldest
    case random
    case photosOnly
    case videosOnly
    case sizeDescending

    var id: String { rawValue }

    /// Short title shown on the mode card.
    var title: String {
        switch self {
        case .recent:         return "Plus récent"
        case .oldest:         return "Plus ancien"
        case .random:         return "Aléatoire"
        case .photosOnly:     return "Photos uniquement"
        case .videosOnly:     return "Vidéos uniquement"
        case .sizeDescending: return "Taille décroissante"
        }
    }

    /// One-line explanation shown under the title.
    var subtitle: String {
        switch self {
        case .recent:         return "Des plus récentes aux plus anciennes"
        case .oldest:         return "Des plus anciennes aux plus récentes"
        case .random:         return "Ordre totalement aléatoire"
        case .photosOnly:     return "Ignore les vidéos"
        case .videosOnly:     return "Ignore les photos"
        case .sizeDescending: return "Des plus lourdes aux plus légères"
        }
    }

    /// SF Symbol used as the card icon.
    var systemImage: String {
        switch self {
        case .recent:         return "clock.arrow.circlepath"
        case .oldest:         return "clock.badge.checkmark"
        case .random:         return "shuffle"
        case .photosOnly:     return "photo"
        case .videosOnly:     return "video"
        case .sizeDescending: return "scalemass"
        }
    }

    /// `true` when the mode needs every asset's file size resolved up front
    /// (currently only size-based sorting). Used to show a preparation step.
    var requiresFileSize: Bool {
        self == .sizeDescending
    }
}
