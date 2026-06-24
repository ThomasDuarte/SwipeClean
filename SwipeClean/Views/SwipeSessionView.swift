//
//  SwipeSessionView.swift
//  SwipeClean
//
//  The triage screen: a swipeable card stack with keep/delete decisions and a
//  closing summary that commits deletions to Photos.
//

import SwiftUI

/// Hosts one swipe session. Owns only transient gesture state; all durable state
/// lives in the `SwipeSessionViewModel`.
struct SwipeSessionView: View {

    @State var viewModel: SwipeSessionViewModel
    @Environment(\.dismiss) private var dismiss

    /// Live drag offset of the top card.
    @State private var dragOffset: CGSize = .zero
    /// Locks input while a card animates off-screen.
    @State private var isAnimatingOut = false

    /// Drag distance that commits a decision.
    private let decisionThreshold: CGFloat = 110

    var body: some View {
        Group {
            switch viewModel.phase {
            case .preparing: preparingView
            case .swiping:   swipingView
            case .finished:  SessionSummaryView(viewModel: viewModel) { dismiss() }
            }
        }
        .navigationTitle(viewModel.mode.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.prepare() }
        .onDisappear { viewModel.endSession() }
    }

    // MARK: - Preparing

    private var preparingView: some View {
        VStack(spacing: 16) {
            ProgressView(value: viewModel.preparingProgress)
                .progressViewStyle(.linear)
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
            cardStack
            actionButtons
        }
        .padding(.bottom, 8)
    }

    private var progressHeader: some View {
        VStack(spacing: 8) {
            ProgressView(value: viewModel.progress)
                .tint(.accentColor)
            HStack {
                Text("\(viewModel.reviewedCount) / \(viewModel.totalCount)")
                Spacer()
                if !viewModel.pendingDeletion.isEmpty {
                    Label("\(viewModel.pendingDeletion.count) · \(viewModel.formattedFreedSpace)",
                          systemImage: "trash")
                        .foregroundStyle(.red)
                }
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal)
        .padding(.top, 8)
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

    private var actionButtons: some View {
        HStack(spacing: 40) {
            circleButton(systemImage: "trash.fill", tint: .red) { performSwipe(keep: false) }
            circleButton(systemImage: "heart.fill", tint: .green) { performSwipe(keep: true) }
        }
        .padding(.top, 8)
        .disabled(isAnimatingOut || viewModel.currentAsset == nil)
    }

    private func circleButton(systemImage: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 68, height: 68)
                .background(.thinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(tint.opacity(0.3), lineWidth: 1.5))
        }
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
