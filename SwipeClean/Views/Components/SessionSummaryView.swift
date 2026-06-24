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

            Image(systemName: viewModel.didDelete ? "checkmark.circle.fill" : "sparkles")
                .font(.system(size: 64))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)

            VStack(spacing: 6) {
                Text(viewModel.didDelete ? "Nettoyage terminé !" : "Session terminée")
                    .font(.title2.weight(.bold))
                Text("Vous avez trié \(viewModel.totalCount) éléments.")
                    .foregroundStyle(.secondary)
            }

            statsRow

            Spacer(minLength: 0)

            actions
        }
        .padding(24)
        .navigationBarBackButtonHidden(viewModel.isDeleting)
    }

    private var statsRow: some View {
        HStack(spacing: 14) {
            statTile(value: "\(viewModel.keptCount)",
                     label: "Gardés",
                     systemImage: "heart.fill",
                     tint: .green)
            statTile(value: "\(viewModel.pendingDeletion.count)",
                     label: "À supprimer",
                     systemImage: "trash.fill",
                     tint: .red)
        }
    }

    private func statTile(value: String, label: String, systemImage: String, tint: Color) -> some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage).font(.title2).foregroundStyle(tint)
            Text(value).font(.title3.weight(.bold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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
                Text(error).font(.footnote).foregroundStyle(.red)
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
            .tint(.red)
            .controlSize(.large)
            .disabled(viewModel.isDeleting)

            Button("Tout garder", role: .cancel, action: onDone)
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
