//
//  AssetImageView.swift
//  SwipeClean
//
//  Reusable async loader for a `MediaAsset` thumbnail.
//

import SwiftUI

/// Loads and displays the image for a `MediaAsset`, with a placeholder while
/// the Photos request is in flight.
///
/// Reloads automatically when the asset id changes, so it can be reused inside
/// a reused card view as the queue advances.
struct AssetImageView: View {
    let asset: MediaAsset
    var targetSize = CGSize(width: 1080, height: 1440)

    @State private var image: UIImage?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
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
            image = await PhotoLibraryService.shared.image(for: asset, targetSize: targetSize)
        }
    }
}
