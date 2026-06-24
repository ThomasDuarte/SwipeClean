//
//  PermissionView.swift
//  SwipeClean
//
//  Shown when photo access is missing — explains why and deep-links to Settings.
//

import SwiftUI
import UIKit

/// Empty-state view for the `denied` / `empty` cases of the launch screen.
struct PermissionView: View {

    enum Style {
        case denied
        case empty
    }

    let style: Style

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: icon)
        } description: {
            Text(message)
        } actions: {
            if style == .denied {
                Button("Ouvrir les Réglages") { openSettings() }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private var title: String {
        switch style {
        case .denied: return "Accès aux photos refusé"
        case .empty:  return "Aucun média"
        }
    }

    private var icon: String {
        switch style {
        case .denied: return "lock.fill"
        case .empty:  return "photo.on.rectangle.angled"
        }
    }

    private var message: String {
        switch style {
        case .denied:
            return "SwipeClean a besoin d'accéder à votre photothèque pour la trier. Activez l'accès dans Réglages."
        case .empty:
            return "Votre photothèque ne contient aucune photo ni vidéo à trier."
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
