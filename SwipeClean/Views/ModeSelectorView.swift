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
    @Environment(\.scenePhase) private var scenePhase

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                wordmark
                content
            }
            .background(Color.surface.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $selectedMode) { mode in
                SwipeSessionView(viewModel: viewModel.makeSession(for: mode))
            }
            // `.task`/`.onAppear` must live on this root content, not on the
            // `NavigationStack` itself: the stack container never disappears
            // when a session is pushed/popped, so a modifier attached to it
            // (outside this closure) would only fire once, ever. This inner
            // `VStack` does follow the push/pop lifecycle, so `.onAppear`
            // correctly refires when popping back from a session.
            .task {
                // Only run the first-load flow once.
                if viewModel.state == .idle {
                    await viewModel.onAppear()
                }
            }
            .onAppear {
                // Runs on every appearance — including popping back from a
                // session — so the freed space shows up without a relaunch.
                refreshLibraryAndStorage()
            }
            // `.onAppear` only covers in-app navigation (pushing/popping a
            // session). Switching to the Photos app — e.g. to restore items
            // from "Récemment supprimés" — and back doesn't remount this view
            // at all, so without this the screen could be stuck on `.empty`
            // forever after a delete-everything session. `scenePhase` catches
            // that resume-from-background case too.
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    refreshLibraryAndStorage()
                }
            }
        }
    }

    private func refreshLibraryAndStorage() {
        viewModel.refreshDeviceStorage()
        // Re-sync the library too, so assets a session just deleted (or the
        // user removed/restored directly in Photos) don't go stale here.
        // No-op while not on `.ready`/`.empty` — the initial load is driven
        // by the `.task` above.
        Task { await viewModel.refreshLibraryIfLoaded() }
    }

    /// Brand header. Lives above the state switch (not in the nav bar) so it
    /// stays at full size on every state — loading, permission, ready — instead
    /// of being squeezed into the ~44pt inline title bar. Same `Font.display`
    /// (Montserrat) as every other title-level element in the app — see
    /// `DesignSystem.swift`.
    private var wordmark: some View {
        Text("swipeclean")
            .font(.display(28))
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, Layout.Spacing.sm)
            .padding(.bottom, Layout.Spacing.xs)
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
            VStack(alignment: .leading, spacing: Layout.Spacing.xl) {
                if !viewModel.resumableDeletions.isEmpty {
                    resumeBanner
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                librarySummary
                VStack(alignment: .leading, spacing: Layout.Spacing.sm) {
                    Text("Choisissez un mode de tri")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    modeGrid
                }
            }
            .padding()
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: viewModel.resumableDeletions.count)
        }
    }

    // MARK: - Interrupted-session recovery

    /// Non-blocking recovery prompt for a session that was force-quit before its
    /// deletions were committed — shown only while such items still exist. A
    /// banner (not a modal alert) so it informs without hijacking the launch:
    /// the user finishes the cleanup when they choose, or dismisses it with the
    /// ✕. Tinted with `deleteAction` since the offered action is destructive.
    private var resumeBanner: some View {
        let count = viewModel.resumableDeletions.count
        return HStack(spacing: Layout.Spacing.md) {
            Image(systemName: "trash.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.deleteAction)
                .frame(width: 38, height: 38)
                .background(Color.deleteAction.opacity(0.15), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text("Session interrompue")
                    .font(.subheadline.weight(.semibold))
                Text("\(count) élément\(count > 1 ? "s" : "") en attente de suppression")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: Layout.Spacing.sm)

            if viewModel.isCommittingResume {
                ProgressView()
            } else {
                Button {
                    Task { await viewModel.commitResumableDeletions() }
                } label: {
                    Text("Supprimer").font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.deleteAction)
                .controlSize(.small)

                Button {
                    withAnimation { viewModel.discardResumableDeletions() }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(Color.surface, in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(Layout.Spacing.md)
        .background(Color.surfaceElevated, in: RoundedRectangle(cornerRadius: Layout.Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Layout.Radius.lg, style: .continuous)
                .strokeBorder(Color.deleteAction.opacity(0.3), lineWidth: 1)
        )
    }

    // MARK: - Library summary

    private var librarySummary: some View {
        VStack(spacing: Layout.Spacing.lg) {
            HStack(spacing: 0) {
                summaryStat(count: viewModel.photoCount, label: "Photos", systemImage: "photo", tint: .accentColor)
                Divider().frame(height: 30)
                summaryStat(count: viewModel.videoCount, label: "Vidéos", systemImage: "video", tint: Color("StatVideos"))
            }
            if let storage = viewModel.deviceStorage {
                Divider()
                storageRow(storage)
                    .padding(.horizontal, Layout.Spacing.lg)
            }
        }
        .padding(.vertical, Layout.Spacing.lg)
        .frame(maxWidth: .infinity)
        .background(Color.surfaceElevated, in: RoundedRectangle(cornerRadius: Layout.Radius.lg, style: .continuous))
    }

    private func summaryStat(count: Int, label: String, systemImage: String, tint: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(tint.opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 0) {
                Text("\(count)").font(.display(20)).monospacedDigit()
                Text(label).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Device storage

    /// Real disk usage, shown right under the photo/video counts so the
    /// user can connect "I have N photos" with "here's the actual space
    /// they're worth" — and watch the bar move after a session frees some.
    private func storageRow(_ storage: DeviceStorageInfo) -> some View {
        VStack(alignment: .leading, spacing: Layout.Spacing.sm) {
            HStack {
                Label("Stockage de l'iPhone", systemImage: "internaldrive")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Self.storageFormatter.string(fromByteCount: storage.free)) libres sur \(Self.storageFormatter.string(fromByteCount: storage.total))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.surface)
                    Capsule()
                        .fill(Color.accentColor)
                        .frame(width: proxy.size.width * storage.usedFraction)
                }
            }
            .frame(height: 6)
        }
    }

    private static let storageFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter
    }()

    // MARK: - Mode grid

    /// The two hero modes (most likely to be used) get full-width cards at the
    /// top and bottom; the other four share a smaller 2-column grid in between,
    /// each with its own identity color so the six modes stop looking interchangeable.
    /// Explicit order for the grid (rather than relying on `SortMode.allCases`
    /// order) so it can be tuned independently of the enum's declaration order.
    private let gridModes: [SortMode] = [.oldest, .recent, .photosOnly, .videosOnly]

    private var modeGrid: some View {
        VStack(spacing: 14) {
            modeButton(for: .sizeDescending, hero: true)
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(gridModes) { mode in
                    modeButton(for: mode, hero: false)
                }
            }
            modeButton(for: .random, hero: true)
        }
    }

    private func modeButton(for mode: SortMode, hero: Bool) -> some View {
        Button {
            selectedMode = mode
        } label: {
            ModeCard(mode: mode, hero: hero)
        }
        .buttonStyle(.plain)
    }
}

/// A single tappable mode tile. The hero variant (full width, horizontal
/// layout) is used once for the most likely mode; the standard variant fills
/// the grid for the rest.
private struct ModeCard: View {
    let mode: SortMode
    var hero: Bool = false

    var body: some View {
        if hero {
            heroLayout
        } else {
            standardLayout
        }
    }

    private var heroLayout: some View {
        HStack(spacing: Layout.Spacing.lg) {
            icon(size: 52, iconFont: .title2)
            VStack(alignment: .leading, spacing: 4) {
                Text(mode.title)
                    .font(.display(19))
                Text(mode.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(Layout.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surfaceElevated, in: RoundedRectangle(cornerRadius: Layout.Radius.xl, style: .continuous))
    }

    private var standardLayout: some View {
        VStack(alignment: .leading, spacing: 10) {
            icon(size: 44, iconFont: .title2)
            VStack(alignment: .leading, spacing: 2) {
                Text(mode.title)
                    .font(.display(15))
                    .foregroundStyle(.primary)
                Text(mode.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Layout.Spacing.lg)
        .background(Color.surfaceElevated, in: RoundedRectangle(cornerRadius: Layout.Radius.lg, style: .continuous))
    }

    private func icon(size: CGFloat, iconFont: Font) -> some View {
        Image(systemName: mode.systemImage)
            .font(iconFont)
            .foregroundStyle(mode.tintColor)
            .frame(width: size, height: size)
            .background(mode.tintColor.opacity(0.16), in: RoundedRectangle(cornerRadius: Layout.Radius.md, style: .continuous))
    }
}

#Preview {
    ModeSelectorView()
}
