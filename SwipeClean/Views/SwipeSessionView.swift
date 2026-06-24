//
//  SwipeSessionView.swift
//  SwipeClean
//
//  The triage screen: a swipeable card stack with keep/delete decisions and a
//  closing summary that commits deletions to Photos.
//

import SwiftUI

/// Hosts one swipe session. Owns the durable session state (via the view model)
/// and routes between its phases; the interactive deck lives in `SwipeDeck`.
struct SwipeSessionView: View {

    @State var viewModel: SwipeSessionViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            switch viewModel.phase {
            case .preparing: preparingView
            case .swiping:   swipingView
            case .finished:  SessionSummaryView(viewModel: viewModel) { dismiss() }
            }
        }
        .background(Color.surface.ignoresSafeArea())
        .navigationTitle(viewModel.mode.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.prepare() }
        .onDisappear { viewModel.endSession() }
    }

    // MARK: - Preparing

    private var preparingView: some View {
        VStack(spacing: 16) {
            CapsuleProgressBar(value: viewModel.preparingProgress)
                .frame(maxWidth: 220)
            Text(viewModel.mode.requiresFileSize
                 ? "Calcul des tailles… \(Int(viewModel.preparingProgress * 100)) %"
                 : "Préparation…")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Swiping

    private var swipingView: some View {
        VStack(spacing: 0) {
            progressHeader
            // The deck holds the live drag offset, so a swipe re-renders only the
            // cards — not this header, which would otherwise re-run
            // `ByteCountFormatter` on every gesture tick.
            SwipeDeck(viewModel: viewModel)
        }
        .padding(.bottom, 8)
    }

    private var progressHeader: some View {
        VStack(spacing: 10) {
            CapsuleProgressBar(value: viewModel.progress)
            HStack {
                (Text("\(viewModel.reviewedCount)").font(.display(15, weight: .semibold))
                 + Text(" / \(viewModel.totalCount)").font(.subheadline))
                    .foregroundStyle(.secondary)
                Spacer()
                if !viewModel.pendingDeletion.isEmpty {
                    pendingDeletionPill
                }
            }
        }
        .padding(.horizontal)
        .padding(.top, 8)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: viewModel.pendingDeletion.count)
    }

    private var pendingDeletionPill: some View {
        Label("\(viewModel.pendingDeletion.count) · \(viewModel.formattedFreedSpace)", systemImage: "trash.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.deleteAction)
            .padding(.horizontal, Layout.Spacing.sm)
            .padding(.vertical, 4)
            .background(Color.deleteAction.opacity(0.12), in: Capsule())
            .transition(.scale(scale: 0.7).combined(with: .opacity))
    }
}

/// Slim capsule progress bar shared by the preparing and swiping phases, so
/// the visual language stays consistent from the first loading state to the
/// swipe header.
private struct CapsuleProgressBar: View {
    let value: Double
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.surfaceElevated)
                Capsule()
                    .fill(LinearGradient(colors: [.accentColor, .accentColor.opacity(0.55)],
                                          startPoint: .leading, endPoint: .trailing))
                    .frame(width: proxy.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: height)
    }
}

/// The interactive card stack plus its action buttons.
///
/// Holds the transient gesture state (`dragOffset`, `isAnimatingOut`) itself so
/// that dragging invalidates only this subtree. Keeping it out of
/// `SwipeSessionView` stops the progress header from rebuilding on every
/// gesture tick (the header is plain `@State`-free and only reacts to committed
/// decisions).
private struct SwipeDeck: View {

    let viewModel: SwipeSessionViewModel

    /// Live drag offset of the top card.
    @State private var dragOffset: CGSize = .zero
    /// Locks input while a card animates off-screen.
    @State private var isAnimatingOut = false

    /// Drag distance that commits a decision.
    private let decisionThreshold: CGFloat = 110

    var body: some View {
        VStack(spacing: 0) {
            cardStack
            actionButtons
        }
    }

    private var cardStack: some View {
        ZStack {
            // Card behind, revealed as the top one leaves.
            if let next = viewModel.nextAsset {
                SwipeCardView(asset: next)
                    .scaleEffect(0.94)
                    .opacity(0.85)
            }

            if let current = viewModel.currentAsset {
                SwipeCardView(asset: current, isActive: true, dragTranslation: dragOffset.width)
                    .offset(dragOffset)
                    .rotationEffect(.degrees(Double(dragOffset.width / 18)))
                    .gesture(dragGesture)
                    // Re-identify per asset so the view resets between cards.
                    .id(current.id)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxHeight: .infinity)
    }

    /// Asymmetric on purpose: "garder" is the prominent, filled action (the
    /// expected outcome for most cards); "supprimer" is the smaller, outline-
    /// only action — a more deliberate tap for a destructive choice.
    private var actionButtons: some View {
        HStack(spacing: 44) {
            Button { performSwipe(keep: false) } label: {
                Image(systemName: "trash.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.deleteAction)
                    .frame(width: 56, height: 56)
                    .background(Color.surfaceElevated, in: Circle())
                    .overlay(Circle().strokeBorder(Color.deleteAction.opacity(0.35), lineWidth: 1.5))
            }
            Button { performSwipe(keep: true) } label: {
                Image(systemName: "heart.fill")
                    .font(.title.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 76, height: 76)
                    .background(Color.keepAction.gradient, in: Circle())
                    .elevation(.subtle)
            }
        }
        .padding(.top, 8)
        .disabled(isAnimatingOut || viewModel.currentAsset == nil)
    }

    // MARK: - Gesture

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard !isAnimatingOut else { return }
                dragOffset = value.translation
            }
            .onEnded { value in
                guard !isAnimatingOut else { return }
                if value.translation.width > decisionThreshold {
                    performSwipe(keep: true)
                } else if value.translation.width < -decisionThreshold {
                    performSwipe(keep: false)
                } else {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                        dragOffset = .zero
                    }
                }
            }
    }

    /// Animates the top card off-screen, then records the decision.
    private func performSwipe(keep: Bool) {
        guard !isAnimatingOut, viewModel.currentAsset != nil else { return }
        isAnimatingOut = true

        let endX: CGFloat = keep ? 700 : -700
        withAnimation(.easeOut(duration: 0.28)) {
            dragOffset = CGSize(width: endX, height: dragOffset.height)
        }

        // Commit after the animation, then reset for the next card.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(220))
            if keep { viewModel.keep() } else { viewModel.delete() }
            dragOffset = .zero
            isAnimatingOut = false
        }
    }
}
