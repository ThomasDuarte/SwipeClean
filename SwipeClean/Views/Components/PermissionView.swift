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
            Label {
                Text(title)
            } icon: {
                layeredIcon
            }
        } description: {
            Text(message)
        } actions: {
            if style == .denied {
                Button("Ouvrir les Réglages") { openSettings() }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    /// Two stacked SF Symbols (a faint one offset behind the main one) instead
    /// of the single flat system icon — zero extra assets, still 100% system
    /// symbols, just a bit more "designed" than the default.
    private var layeredIcon: some View {
        ZStack {
            Image(systemName: secondaryIcon)
                .font(.system(size: 40))
                .foregroundStyle(Color.accentColor.opacity(0.35))
                .offset(x: 10, y: 10)
            Image(systemName: icon)
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)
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

    private var secondaryIcon: String {
        switch style {
        case .denied: return "photo.stack"
        case .empty:  return "sparkles"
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
