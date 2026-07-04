//
//  SwipeCardView.swift
//  SwipeClean
//
//  A single media card: image + metadata, plus the KEEP/DELETE decision badges
//  that fade in as the user drags.
//

import SwiftUI

/// Visual representation of one asset in the swipe stack.
///
/// Stateless: the parent owns the drag offset and feeds back the horizontal
/// translation so the badges can react. Keeping gesture state out of the card
/// lets the parent animate cards off-screen cleanly.
struct SwipeCardView: View {

    let asset: MediaAsset

    /// Whether this card is the top of the stack. Only the active card
    /// autoplays its video — the peeking card behind stays on its poster.
    var isActive: Bool = false

    /// Horizontal drag distance of the top card (0 when at rest / behind).
    var dragTranslation: CGFloat = 0

    /// Distance past which a swipe counts as a decision.
    private let decisionThreshold: CGFloat = 90

    var body: some View {
        ZStack(alignment: .topLeading) {
            mediaView
                .background(Color.black)

            bottomGradient
            metadataOverlay
            decisionBadges
        }
        .clipShape(RoundedRectangle(cornerRadius: Layout.Radius.xl, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Layout.Radius.xl, style: .continuous)
                .strokeBorder(.white.opacity(0.08), lineWidth: 1)
        )
        .elevation(.card)
    }

    // MARK: - Pieces

    @ViewBuilder
    private var mediaView: some View {
        if asset.isVideo {
            AssetVideoPlayerView(asset: asset, isActive: isActive, dragTranslation: dragTranslation)
        } else {
            AssetImageView(asset: asset, isActive: isActive)
        }
    }

    private var bottomGradient: some View {
        LinearGradient(
            colors: [.clear, .black.opacity(0.55)],
            startPoint: .center,
            endPoint: .bottom
        )
        .allowsHitTesting(false)
    }

    private var metadataOverlay: some View {
        VStack(alignment: .leading) {
            HStack(spacing: 6) {
                Label(asset.type == .video ? "Vidéo" : "Photo",
                      systemImage: asset.type.systemImage)
                    .labelStyle(.titleAndIcon)
                    .font(.caption.weight(.semibold))
                if let duration = asset.formattedDuration {
                    Text(duration).font(.caption.weight(.semibold))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 1))

            Spacer()

            VStack(alignment: .leading, spacing: 2) {
                if let date = asset.creationDate {
                    Text(date, format: .dateTime.day().month().year())
                        .font(.subheadline.weight(.semibold))
                }
                if let size = asset.formattedFileSize {
                    Text(size).font(.caption)
                }
            }
            .foregroundStyle(.white)
            .shadow(radius: 4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var decisionBadges: some View {
        ZStack {
            badge(text: "GARDER", color: .keepAction, systemImage: "heart.fill")
                .opacity(badgeOpacity(forKeep: true))
                .rotationEffect(.degrees(-12))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(28)

            badge(text: "SUPPRIMER", color: .deleteAction, systemImage: "trash.fill")
                .opacity(badgeOpacity(forKeep: false))
                .rotationEffect(.degrees(12))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(28)
        }
        .allowsHitTesting(false)
    }

    /// Outline-first treatment (colored border + colored text over a dark
    /// translucent backing) rather than a solid colored fill — keeps the
    /// "Tinder" rotated-badge energy while reading on any image, light or dark.
    private func badge(text: String, color: Color, systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .font(.title2.weight(.heavy))
            .foregroundStyle(color)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: Layout.Radius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Layout.Radius.md, style: .continuous)
                    .strokeBorder(color, lineWidth: 3)
            )
    }

    private func badgeOpacity(forKeep: Bool) -> Double {
        let value = forKeep ? dragTranslation : -dragTranslation
        guard value > 0 else { return 0 }
        return Double(min(value / decisionThreshold, 1))
    }
}
