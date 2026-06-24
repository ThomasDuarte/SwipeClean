//
//  ModeSelectorView.swift
//  SwipeClean
//
//  Mandatory launch screen: pick a triage mode, then start a swipe session.
//

import SwiftUI

/// The app's first screen. Handles the permission/loading lifecycle, shows a
/// library summary and the grid of `SortMode`s, and navigates into a session.
struct ModeSelectorView: View {

    @State private var viewModel = ModeSelectorViewModel()
    @State private var selectedMode: SortMode?

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("SwipeClean")
                .navigationDestination(item: $selectedMode) { mode in
                    SwipeSessionView(viewModel: viewModel.makeSession(for: mode))
                }
        }
        .task {
            // Only run the first-load flow once.
            if viewModel.state == .idle {
                await viewModel.onAppear()
            }
        }
    }

    // MARK: - State routing

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle, .requestingPermission, .loading:
            loadingView
        case .denied:
            PermissionView(style: .denied)
        case .empty:
            PermissionView(style: .empty)
        case .ready:
            readyView
        }
    }

    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
            Text(viewModel.state == .requestingPermission
                 ? "Autorisation en cours…"
                 : "Chargement de la photothèque…")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var readyView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                librarySummary
                Text("Choisissez un mode de tri")
                    .font(.headline)
                modeGrid
            }
            .padding()
        }
    }

    private var librarySummary: some View {
        HStack(spacing: 12) {
            summaryTile(count: viewModel.photoCount, label: "Photos", systemImage: "photo")
            summaryTile(count: viewModel.videoCount, label: "Vidéos", systemImage: "video")
        }
    }

    private func summaryTile(count: Int, label: String, systemImage: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(count)").font(.title3.weight(.bold)).monospacedDigit()
                Text(label).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var modeGrid: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(SortMode.allCases) { mode in
                Button {
                    selectedMode = mode
                } label: {
                    ModeCard(mode: mode)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// A single tappable mode tile in the grid.
private struct ModeCard: View {
    let mode: SortMode

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: mode.systemImage)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 44, height: 44)
                .background(.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(mode.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(mode.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

#Preview {
    ModeSelectorView()
}
