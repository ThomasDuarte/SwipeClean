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

    /// Drives the "you have pending deletions" sheet shown when the user tries
    /// to leave a session early.
    @State private var showExitConfirmation = false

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
        // Replace the system back button (and its swipe-back gesture) with a
        // custom one so leaving mid-session can flush the pending deletions
        // instead of silently dropping them — otherwise a session abandoned
        // before the queue is exhausted never moves anything to "Récemment
        // supprimés".
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: attemptExit) {
                    Label("Accueil", systemImage: "chevron.backward")
                }
                .disabled(viewModel.isDeleting)
            }
        }
        .confirmationDialog(
            "Supprimer les éléments marqués ?",
            isPresented: $showExitConfirmation,
            titleVisibility: .visible
        ) {
            Button("Supprimer \(viewModel.pendingDeletion.count) éléments · \(viewModel.formattedFreedSpace)",
                   role: .destructive) {
                Task {
                    await viewModel.commitDeletions()
                    // Only leave once the deletion went through; a cancelled
                    // system prompt keeps the user in the session to retry.
                    if viewModel.didDelete { dismiss() }
                }
            }
            Button("Quitter sans supprimer") {
                // Explicit "don't delete" — forget the persisted batch so the
                // home screen won't offer to finish it later.
                viewModel.discardPendingDeletions()
                dismiss()
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Vous avez marqué \(viewModel.pendingDeletion.count) éléments (\(viewModel.formattedFreedSpace)) pour suppression. Ils seront déplacés vers « Récemment supprimés ».")
        }
        .task { await viewModel.prepare() }
        .onDisappear { viewModel.endSession() }
    }

    /// Leaving the session: if deletions are still pending (and not already
    /// committed), ask what to do with them; otherwise pop straight back.
    private func attemptExit() {
        if viewModel.pendingDeletion.isEmpty || viewModel.didDelete {
            dismiss()
        } else {
            showExitConfirmation = true
        }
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

    /// Tinder-style row: a small secondary action (rewind/undo) flanking a
    /// centered, equal-size decision pair, instead of either crowding the
    /// pair directly or hiding in the nav bar — both tried before and both
    /// flagged by the user as confusing. The trailing `Color.clear` mirrors
    /// `undoButton`'s footprint so the pair stays visually centered, the same
    /// way Tinder balances its rewind button with boost on the other side.
    /// Same size for both decision actions — a misclick on "supprimer" is
    /// destructive, so it must not be the smaller, easier-to-miss target.
    private var actionButtons: some View {
        HStack {
            undoButton
            Spacer(minLength: Layout.Spacing.lg)
            HStack(spacing: 44) {
                Button { performSwipe(keep: false) } label: {
                    Image(systemName: "trash.fill")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(Color.deleteAction)
                        .frame(width: 64, height: 64)
                        .background(Color.surfaceElevated, in: Circle())
                        .overlay(Circle().strokeBorder(Color.deleteAction.opacity(0.35), lineWidth: 1.5))
                }
                Button { performSwipe(keep: true) } label: {
                    Image(systemName: "heart.fill")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 64, height: 64)
                        .background(Color.keepAction.gradient, in: Circle())
                        .elevation(.subtle)
                }
            }
            .disabled(isAnimatingOut || viewModel.currentAsset == nil)
            Spacer(minLength: Layout.Spacing.lg)
            Color.clear.frame(width: undoDiameter, height: undoDiameter)
        }
        .padding(.horizontal, Layout.Spacing.xl)
        .padding(.top, 8)
    }

    private let undoDiameter: CGFloat = 44

    /// Filled circular glyph, tinted when active, so it reads as a tappable
    /// control at a glance — a misclick-recovery action is useless if it
    /// blends in. Smaller than the decision pair (44pt vs 64pt) and icon-only,
    /// matching the visual weight Tinder gives its rewind button next to
    /// the larger like/nope pair.
    private var undoButton: some View {
        Button(action: performUndo) {
            Image(systemName: "arrow.uturn.backward")
                .font(.body.weight(.bold))
                .foregroundStyle(viewModel.canUndo ? Color.accentColor : Color.secondary)
                .frame(width: undoDiameter, height: undoDiameter)
                .background(
                    Circle().fill(viewModel.canUndo ? Color.accentColor.opacity(0.15) : Color.surfaceElevated)
                )
        }
        .disabled(isAnimatingOut || !viewModel.canUndo)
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

    /// Reverts the last decision and animates the recovered card flying back
    /// in from the side it was swiped to — a reverted delete re-enters from
    /// the left, a reverted keep from the right — so the motion reads as
    /// "undo" rather than just another forward swipe.
    private func performUndo() {
        guard !isAnimatingOut else { return }
        let result = viewModel.undo()
        guard result != .none else { return }

        isAnimatingOut = true
        let startX: CGFloat = result == .restoredDeleted ? -700 : 700
        dragOffset = CGSize(width: startX, height: 0)
        withAnimation(.spring(response: 0.32, dampingFraction: 0.75)) {
            dragOffset = .zero
        }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            isAnimatingOut = false
        }
    }
}
