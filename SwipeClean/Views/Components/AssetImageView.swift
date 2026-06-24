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

    @State private var image: UIImage?
    /// `true` once a load completed with no image — e.g. an asset that became
    /// unavailable or an iCloud original that failed to download. Without this we
    /// would spin forever; the card stays usable so the user can still decide.
    @State private var didFail = false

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
        }
        .task(id: asset.id) {
            // Reset for the (possibly) new asset, then load. `.task(id:)` cancels
            // and restarts on id change, so a stale failure can't stick.
            didFail = false
            let loaded = await PhotoLibraryService.shared.image(for: asset, targetSize: targetSize)
            // Animate the swap explicitly — the state change happens off a plain
            // async task, so without this the image would just pop in.
            withAnimation(.easeOut(duration: 0.25)) {
                image = loaded
                didFail = (loaded == nil)
            }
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
