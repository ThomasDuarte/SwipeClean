//
//  SessionSummaryView.swift
//  SwipeClean
//
//  Closing screen of a session: recap of decisions + the single batch deletion.
//

import SwiftUI

/// Shown when the queue is exhausted. Lets the user commit (or skip) the
/// deletions accumulated during the session.
struct SessionSummaryView: View {

    @State var viewModel: SwipeSessionViewModel

    /// Called when the user is done and wants to return to the mode selector.
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: 28) {
            Spacer(minLength: 0)

            celebration

            VStack(spacing: 6) {
                Text(viewModel.didDelete ? "Nettoyage terminé !" : "Session terminée")
                    .font(.display(22))
                Text("Vous avez trié \(viewModel.totalCount) éléments.")
                    .foregroundStyle(.secondary)
            }

            heroStat
            secondaryStats

            Spacer(minLength: 0)

            actions
        }
        .padding(24)
        .background(Color.surface.ignoresSafeArea())
    }

    /// A checkmark/sparkles icon, with a small particle burst layered behind
    /// it once deletions are actually committed — proportional to how much
    /// was cleaned, so a big cleanup feels more rewarding than a tiny one.
    private var celebration: some View {
        ZStack {
            if viewModel.didDelete {
                ParticleBurst(count: burstParticleCount)
            }
            Image(systemName: viewModel.didDelete ? "checkmark.circle.fill" : "sparkles")
                .font(.system(size: 64))
                .foregroundStyle(Color.accentColor)
                .symbolRenderingMode(.hierarchical)
        }
        .frame(height: 90)
    }

    private var burstParticleCount: Int {
        min(6 + viewModel.pendingDeletion.count / 5, 16)
    }

    /// The single most rewarding number — the space freed up — gets the
    /// largest, most prominent treatment instead of sharing equal weight
    /// with the kept/deleted counts.
    private var heroStat: some View {
        VStack(spacing: 4) {
            Text(viewModel.pendingDeletion.isEmpty ? "—" : viewModel.formattedFreedSpace)
                .font(.display(40))
                .foregroundStyle(viewModel.pendingDeletion.isEmpty ? Color.secondary : Color.accentColor)
            Text(viewModel.didDelete ? "espace libéré (estimé)" : "espace à libérer")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if viewModel.didDelete {
                // `deleteAssets` only moves media to "Récemment supprimés" —
                // iOS doesn't reclaim the disk space until that album is
                // purged (30 days, or the user empties it), so the figure
                // above is a size estimate, not a measured-after delta.
                Text("Libéré réellement une fois « Récemment supprimés » vidé")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var secondaryStats: some View {
        HStack(spacing: Layout.Spacing.md) {
            statPill(value: viewModel.keptCount, label: "gardés", tint: .keepAction, systemImage: "heart.fill")
            statPill(value: viewModel.pendingDeletion.count,
                     label: viewModel.didDelete ? "supprimés" : "à supprimer",
                     tint: .deleteAction,
                     systemImage: "trash.fill")
        }
    }

    private func statPill(value: Int, label: String, tint: Color, systemImage: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage).font(.caption).foregroundStyle(tint)
            Text("\(value)").font(.subheadline.weight(.semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, Layout.Spacing.md)
        .padding(.vertical, 8)
        .background(Color.surfaceElevated, in: Capsule())
    }

    @ViewBuilder
    private var actions: some View {
        if viewModel.didDelete {
            doneButton
        } else if viewModel.pendingDeletion.isEmpty {
            Text("Rien à supprimer — tout a été gardé.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            doneButton
        } else {
            if let error = viewModel.errorMessage {
                Text(error).font(.footnote).foregroundStyle(Color.deleteAction)
            }
            Button {
                Task { await viewModel.commitDeletions() }
            } label: {
                HStack {
                    if viewModel.isDeleting { ProgressView().tint(.white) }
                    Text(viewModel.isDeleting
                         ? "Suppression…"
                         : "Supprimer \(viewModel.pendingDeletion.count) éléments · \(viewModel.formattedFreedSpace)")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.deleteAction)
            .controlSize(.large)
            .disabled(viewModel.isDeleting)

            Button("Tout garder", role: .cancel) {
                // Declining the batch must also forget the persisted record,
                // otherwise the launch screen would re-offer it on next start.
                viewModel.discardPendingDeletions()
                onDone()
            }
            .disabled(viewModel.isDeleting)
        }
    }

    private var doneButton: some View {
        Button("Terminé", action: onDone)
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .frame(maxWidth: .infinity)
    }
}

/// A handful of small dots that scatter outward and fade once, on appear.
/// Pure SwiftUI (no particle/emitter API) so it costs nothing beyond a
/// one-shot animation of a few circles.
private struct ParticleBurst: View {
    let count: Int

    @State private var animate = false

    var body: some View {
        ZStack {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(color(for: index))
                    .frame(width: 6, height: 6)
                    .offset(animate ? offset(for: index) : .zero)
                    .opacity(animate ? 0 : 1)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.9)) {
                animate = true
            }
        }
    }

    private func offset(for index: Int) -> CGSize {
        let angle = (Double(index) / Double(count)) * 2 * .pi
        let distance: CGFloat = 70
        return CGSize(width: cos(angle) * distance, height: sin(angle) * distance)
    }

    private func color(for index: Int) -> Color {
        [Color.accentColor, .keepAction, Color("ModeOldest")][index % 3]
    }
}
