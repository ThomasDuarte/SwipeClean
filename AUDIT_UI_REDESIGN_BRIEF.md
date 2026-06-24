# SwipeClean — Audit UI/UX & brief de refonte graphique

> Document généré pour être soumis à une IA (ou un designer) afin d'obtenir des
> propositions de refonte graphique. Il décrit l'état **actuel** exact de
> l'interface (factuel, basé sur le code SwiftUI réel) puis liste les axes
> ouverts à la refonte. Aucune proposition de design n'est faite ici — c'est
> volontaire : c'est la question posée à l'IA destinataire.

---

## 1. Contexte produit

SwipeClean est une app iOS (SwiftUI, iOS 17+) qui permet de trier sa
photothèque par swipe : droite = garder, gauche = supprimer (suppression
groupée différée en fin de session). MVP fonctionnel, **zéro design system
custom** : tout repose sur les styles système SwiftUI (couleurs sémantiques,
matériaux, SF Symbols, polices système).

3 écrans, 1 flux linéaire :

```
ModeSelectorView ──▶ SwipeSessionView (preparing → swiping → finished/SessionSummaryView)
```

Pas de navigation par onglets, pas de menu, pas de réglages, pas de profil.

---

## 2. Inventaire écran par écran (état actuel réel)

### 2.1 `ModeSelectorView` — écran d'accueil

- `NavigationStack` avec titre natif **« SwipeClean »** (`navigationTitle`,
  style large par défaut, pas de logo, pas de hero visuel).
- Bloc résumé librairie : 2 tuiles côte à côte (`summaryTile`) — icône SF
  Symbol (`photo` / `video`) + compteur + label, fond
  `.quaternary.opacity(0.5)` dans un `RoundedRectangle(cornerRadius: 16)`.
  Aucune image réelle, aucune couleur différenciante entre les deux tuiles.
- Titre de section « Choisissez un mode de tri » en `.headline`, gris/noir
  système.
- Grille 2 colonnes de 6 `ModeCard` (un par `SortMode` : récent, ancien,
  aléatoire, photos seules, vidéos seules, taille décroissante) :
  - icône SF Symbol dans un carré 44×44, fond `.tint.opacity(0.12)`,
    coin 12pt
  - titre `.subheadline.weight(.semibold)`, sous-titre `.caption` gris,
    2 lignes réservées
  - carte entière : fond `.quaternary.opacity(0.5)`, coin 18pt, pas d'ombre,
    pas de bordure
  - **les 6 cartes sont visuellement identiques** (même icône stylée, même
    fond) — seule l'icône SF Symbol et le texte changent.
- États non « ready » : `ProgressView` + texte centré (chargement/permission),
  ou `ContentUnavailableView` natif (refus d'accès / bibliothèque vide) — voir
  §2.4.

**Constat** : écran 100% fonctionnel, zéro identité visuelle. Couleur d'accent
= bleu système par défaut (`AccentColor` = RGB ≈ 0.09/0.62/0.95, jamais
retouché depuis sa création par Xcode). Pas de logo, pas d'app icon réelle
(le slot `AppIcon.appiconset` ne référence aucune image — icône Xcode par
défaut/vide à l'install).

### 2.2 `SwipeSessionView` — écran de tri

- Titre de nav inline = nom du mode choisi (ex. « Plus récent »).
- **Phase preparing** : `ProgressView` linéaire (220pt max) + texte
  (« Préparation… » ou « Calcul des tailles… X % »), centré plein écran.
- **Phase swiping** :
  - **Header de progression** : `ProgressView` linéaire pleine largeur
    (tint = accent), puis ligne `compteur / total` à gauche et, si des
    suppressions sont en attente, un `Label` rouge `trash` + compteur +
    espace libéré formaté à droite. Typographie `.caption.weight(.medium)`
    grise.
  - **Pile de cartes** (`SwipeDeck`) : carte active + carte suivante en
    aperçu (`scaleEffect(0.94)`, `opacity(0.85)`) derrière, légère rotation
    proportionnelle au drag (`width/18`°). Geste de drag horizontal, seuil de
    décision 110pt, animation de sortie `easeOut(0.28s)` vers ±700pt.
  - **Boutons d'action** sous la pile : 2 cercles 68×68, fond `.thinMaterial`,
    bordure 1.5pt colorée à 30% d'opacité — `trash.fill` rouge (supprimer) à
    gauche, `heart.fill` vert (garder) à droite. Pas de bouton « annuler »,
    pas de bouton « passer/skip », pas de bouton retour visible pendant le
    swipe (uniquement le back natif de la nav bar).
- **Carte média** (`SwipeCardView`, cf. §2.3) occupe l'essentiel de l'écran.

**Constat** : interaction principale (le swipe) est fluide et soignée
(gestion fine de l'état d'animation/drag), mais l'habillage visuel autour
(header, boutons) reste très « UIKit système » — aucun style propre à la
marque SwipeClean.

### 2.3 `SwipeCardView` — la carte média (cœur visuel de l'app)

- Fond noir, coin 24pt continu, fine bordure blanche 8% opacité, ombre noire
  25% / rayon 18 / décalage Y 10 — c'est l'élément le plus « designé » de
  l'app actuellement.
- Dégradé noir en bas (clear → noir 55%) pour la lisibilité du texte overlay.
- **Overlay métadonnées** (coin haut-gauche) : pill `.ultraThinMaterial` avec
  label « Photo »/« Vidéo » + durée si vidéo ; en bas à gauche, date
  (jour/mois/année) + taille fichier formatée, texte blanc + ombre.
- **Badges de décision** (`GARDER` vert / `SUPPRIMER` rouge), style
  « Tinder » classique : `Label` gras avec icône, fond coloré 85%, bordure
  blanche 3pt, rotation ±12°, apparition progressive avec le drag — seul
  élément réellement « ludique »/marqué de l'app.
- Média : `AssetImageView` (photo) ou `AssetVideoPlayerView` (vidéo).

### 2.4 Composants secondaires

- **`AssetImageView`** : placeholder gris 15% + `ProgressView` pendant le
  chargement ; fallback « Aperçu indisponible » avec icône
  `photo.badge.exclamationmark` si l'asset échoue. Pas d'effet de transition
  (fade) à l'arrivée de l'image.
- **`AssetVideoPlayerView`** : lecture autoplay/boucle, bouton mute/unmute en
  haut à droite (cercle noir 45% opacité, icône `speaker.*`), barre de scrub
  fine (capsule blanche sur fond blanc 25%) positionnée à 64pt du bas — zone
  de hit élargie via `highPriorityGesture`.
- **`SessionSummaryView`** (fin de session) : icône système
  (`checkmark.circle.fill` ou `sparkles`) 64pt en hiérarchique, titre + sous-
  titre, 2 tuiles stats (Gardés / À supprimer, même style que
  `summaryTile`), CTA principal `.borderedProminent` rouge (« Supprimer N
  éléments · taille ») ou bleu (« Terminé »), CTA secondaire texte
  (« Tout garder »).
- **`PermissionView`** : `ContentUnavailableView` 100% natif (icône SF Symbol
  + titre + description + bouton « Ouvrir les Réglages »). Aucune
  personnalisation.

### 2.5 Identité visuelle actuelle — synthèse

| Élément | État actuel |
| --- | --- |
| Palette | Couleurs sémantiques système uniquement (`.tint`, `.red`, `.green`, `.secondary`, `.quaternary`) — pas de palette de marque |
| Couleur d'accent | Bleu système par défaut, jamais personnalisé |
| Typographie | 100% police système (San Francisco), tailles sémantiques (`.title2`, `.headline`, `.caption`…) — aucune police custom, aucune échelle typographique définie |
| Iconographie | 100% SF Symbols — aucune icône custom |
| App icon | Slot vide (`AppIcon.appiconset` sans image) |
| Logo / wordmark | Aucun — le nom « SwipeClean » n'apparaît qu'en texte de `navigationTitle` |
| Matériaux/élévation | `.thinMaterial`/`.ultraThinMaterial`/`.quaternary.opacity()` génériques, une seule vraie ombre portée (la carte) |
| Coins | Incohérents : 12, 16, 18, 24pt selon le composant, sans règle d'échelle |
| Dark mode | Géré passivement (couleurs sémantiques système) — jamais testé/adapté explicitement |
| Animations/micro-interactions | Présentes seulement sur le swipe (rotation, badges, sortie de carte) ; rien sur le reste de l'app (apparition de liste, transitions d'écran, feedback de tap) |
| Accessibilité | Pas de `Dynamic Type` testé spécifiquement, pas de `accessibilityLabel` custom relevé sur les boutons d'action (icônes seules), pas de réduction de mouvement gérée |

---

## 3. Forces actuelles à préserver

1. La carte de swipe (`SwipeCardView`) est déjà le composant le plus identifiable :
   structure full-bleed + dégradé + badges rotés. Bonne base à raffiner plutôt
   qu'à jeter.
2. Logique d'état déjà séparée proprement de l'UI (MVVM strict) → une refonte
   visuelle peut se faire **sans toucher aux ViewModels/Services**, seulement
   aux Views.
3. Perf déjà travaillée (cache glissant, `SwipeDeck` isolant le drag) → la
   refonte ne doit pas réintroduire de re-render coûteux sur le header pendant
   le geste.

## 4. Faiblesses / axes ouverts pour la refonte

1. **Absence totale d'identité de marque** : pas de palette, pas de
   typographie, pas de logo/icône d'app. C'est le point n°1 à adresser.
2. **Écran d'accueil interchangeable avec n'importe quelle app système** :
   les 6 `ModeCard` sont cliniques, sans hiérarchie visuelle (le mode
   « Aléatoire » a autant de poids visuel que « Taille décroissante » alors
   que ce sont des usages très différents en fréquence probable).
3. **Aucun moment de plaisir/gratification hors du swipe** : l'écran de
   résumé (`SessionSummaryView`) est fonctionnel mais plat — pas de
   célébration proportionnelle à l'effort (ex. gros nettoyage = pas plus
   « fêté » qu'un petit).
4. **Boutons d'action génériques** : les deux cercles `.thinMaterial` sous la
   pile pourraient mieux exprimer la marque (forme, taille relative, retour
   haptique implicite suggéré par le visuel).
5. **Incohérence des rayons de coin et des fonds** (`.quaternary.opacity(0.5)`
   répété partout sans variation) — pas de grille d'élévation/coins définie.
6. **Dark mode non vérifié visuellement** — à valider explicitement dans la
   refonte (le fond noir de la carte fonctionne déjà bien en dark, moins
   certain pour le reste).
7. **Pas de mode/option d'accessibilité visible** (contraste des badges
   GARDER/SUPPRIMER sur fond clair non testé, taille de cible des boutons
   d'action à 68pt = correcte mais à confirmer avec Dynamic Type).
8. **Pas d'écran de réglages/à propos** — non demandé pour le MVP, mais à
   garder en tête si la refonte introduit une marque/un thème (un futur écran
   réglages devra hériter du même système visuel).

---

## 5. Contraintes techniques à respecter dans toute proposition

- **SwiftUI uniquement**, pas d'UIKit sauf bridge strictement nécessaire
  (`UIViewRepresentable` déjà utilisé pour `AVPlayerLayer` — à garder tel
  quel, ne pas re-designer la couche vidéo bas niveau).
- **Aucune dépendance externe** (pas de SPM/CocoaPods) — toute police/icône
  custom doit être embarquée en asset, pas via un package.
- **iOS 17 minimum**, `@Observable` (pas `ObservableObject`).
- **MVVM strict** : la refonte doit rester dans `Views/` (et éventuellement
  `Views/Components/`) ; ne pas proposer de logique métier dans les vues.
- Le **français** reste la langue de l'UI.
- La **carte vidéo** (`AssetVideoPlayerView`) a des contraintes de robustesse
  fortes (anti-NaN, gestion `.failed`, single-player) — toute proposition
  touchant son habillage visuel doit composer autour, pas remplacer, cette
  logique.
- Respecter le pattern d'isolation du `dragOffset` dans `SwipeDeck` (perf) —
  ne pas remonter cet état plus haut dans l'arborescence.

---

## 6. Ce qui est demandé à l'IA destinataire

À partir de l'audit ci-dessus, proposer une **refonte graphique complète**
de SwipeClean couvrant :

1. **Identité de marque** : palette de couleurs (avec variante dark mode),
   typographie (système ou custom embarquable), traitement du nom/logo,
   nouvelle `AccentColor`, piste pour l'app icon.
2. **Système de design minimal** : échelle de rayons de coin, échelle
   d'élévation/ombres, règles d'espacement, à appliquer de façon cohérente
   sur les 3 écrans existants.
3. **Refonte de `ModeSelectorView`** : comment hiérarchiser visuellement les
   6 modes de tri, comment rendre le résumé de bibliothèque plus engageant.
4. **Refonte de `SwipeSessionView`/`SwipeDeck`** : header de progression,
   boutons d'action, sans dégrader la fluidité du geste de swipe ni les
   optimisations de re-render existantes.
5. **Refonte de `SwipeCardView`** : faire évoluer l'overlay
   métadonnées/badges en gardant la structure full-bleed + dégradé qui
   fonctionne déjà.
6. **Refonte de `SessionSummaryView`** : proposer un moment de clôture plus
   marquant/gratifiant.
7. **Cas limites visuels** : `PermissionView` (refus d'accès/bibliothèque
   vide), états de chargement, fallback image indisponible, vidéo
   corrompue — comment les habiller sans complexifier la logique existante.
8. Pour chaque proposition, préciser **l'impact d'implémentation SwiftUI**
   (composants à créer/modifier, faisabilité avec les seuls outils système
   ou besoin d'assets custom).

La réponse attendue est un plan de refonte argumenté (pas du code), modulaire
écran par écran, que l'on pourra ensuite faire implémenter incrémentalement
sans casser la logique métier existante.
