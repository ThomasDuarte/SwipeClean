//
//  AssetImageView.swift
//  SwipeClean
//
//  Reusable async loader for a `MediaAsset` thumbnail.
//

import SwiftUI

/// Loads and displays the image for a `MediaAsset`, with a placeholder while
/// the Photos request is in flight and a graceful fallback if it can't be loaded.
///
/// Reloads automatically when the asset id changes, so it can be reused inside
/// a reused card view as the queue advances.
struct AssetImageView: View {
    let asset: MediaAsset
    var targetSize = CGSize(width: 1080, height: 1440)

    /// Only the active (top) card responds to pinch-to-zoom — the dimmed
    /// preview card behind isn't meant to be interactive.
    var isActive: Bool = false

    @State private var image: UIImage?
    /// `true` once a load completed with no image — e.g. an asset that became
    /// unavailable or an iCloud original that failed to download. Without this we
    /// would spin forever; the card stays usable so the user can still decide.
    @State private var didFail = false

    /// Zoom level committed from the previous pinch; persists after the
    /// fingers lift so the photo stays zoomed until the user pinches back
    /// out. `gestureScale` is the transient multiplier for the pinch in
    /// progress — `@GestureState` resets it to 1 automatically on release,
    /// which is why it's kept separate from `committedScale`.
    @State private var committedScale: CGFloat = 1
    @GestureState private var gestureScale: CGFloat = 1

    private var scale: CGFloat {
        min(max(committedScale * gestureScale, 1), 4)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                } else if didFail {
                    fallback
                        .frame(width: proxy.size.width, height: proxy.size.height)
                } else {
                    ZStack {
                        Rectangle().fill(.gray.opacity(0.15))
                        ProgressView()
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
            .scaleEffect(scale)
            // Masked out (not removed) when inactive via `including:` —
            // keeps the gesture's identity stable across `isActive` flips
            // instead of attaching/detaching a different gesture instance.
            .gesture(magnificationGesture, including: isActive ? .all : .none)
        }
        .task(id: asset.id) {
            // Reset for the (possibly) new asset, then load. `.task(id:)` cancels
            // and restarts on id change, so a stale failure can't stick.
            didFail = false
            committedScale = 1
            let loaded = await PhotoLibraryService.shared.image(for: asset, targetSize: targetSize)
            // Animate the swap explicitly — the state change happens off a plain
            // async task, so without this the image would just pop in.
            withAnimation(.easeOut(duration: 0.25)) {
                image = loaded
                didFail = (loaded == nil)
            }
        }
    }

    private var magnificationGesture: some Gesture {
        // `MagnifyGesture` (iOS 17+) replaces the deprecated `MagnificationGesture`.
        // Its value carries the factor in `.magnification`, same semantics as before.
        MagnifyGesture()
            .updating($gestureScale) { value, state, _ in state = value.magnification }
            .onEnded { value in
                committedScale = min(max(committedScale * value.magnification, 1), 4)
            }
    }

    private var fallback: some View {
        ZStack {
            Rectangle().fill(.gray.opacity(0.15))
            VStack(spacing: 8) {
                Image(systemName: "photo.badge.exclamationmark")
                    .font(.largeTitle)
                Text("Aperçu indisponible")
                    .font(.caption)
            }
            .foregroundStyle(.secondary)
        }
    }
}
