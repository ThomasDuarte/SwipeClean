# SwipeClean — Contexte projet (claude.md)

> Application iOS SwiftUI pour trier rapidement sa photothèque par **swipe**.
> Swipe droite = **garder** · Swipe gauche = **supprimer** (→ « Récemment supprimés »).

Ce fichier est la **source de vérité** pour les règles, conventions, l'architecture et
les décisions techniques. **Il doit être mis à jour à chaque modification du projet**
(voir la règle d'auto-maintenance en bas).

---

## 1. Stack technique

| Couche            | Choix                                   |
| ----------------- | --------------------------------------- |
| UI                | SwiftUI (100 %) — UIKit seulement si indispensable |
| Architecture      | MVVM                                    |
| Concurrence       | Swift Concurrency (`async/await`, `@MainActor`) |
| Observation       | `@Observable` (framework Observation, iOS 17+) |
| Accès photos      | Photos.framework (`PHAsset`, `PHImageManager`, `PHPhotoLibrary`) |
| Lecture vidéo     | AVFoundation (`AVPlayer`, `AVPlayerLayer`) — pas d'AVKit (contrôles custom) |
| Cible déploiement | iOS **17.0** minimum                    |
| Format projet     | `objectVersion = 77` + **PBXFileSystemSynchronizedRootGroup** (Xcode 16+) |
| Backend           | **Aucun** — tout est local             |
| Dépendances       | **Aucune** (pas de SPM/CocoaPods/Carthage) |

> ⚠️ Outils requis : **Xcode 16 ou plus** (le projet utilise les « synchronized
> groups »). Testé avec Xcode 26.5 / SDK iOS 26.5.

---

## 2. Arborescence

```
SwipeClean/
├── claude.md                  ← ce fichier (règles + archi + décisions)
├── DEVELOPER_GUIDE.md         ← guide pas-à-pas pour débutant
├── .gitignore
├── SwipeClean.xcodeproj/      ← projet Xcode (dossier synchronisé)
└── SwipeClean/                ← tout le code source (synchronized root group)
    ├── App/
    │   └── SwipeCleanApp.swift        @main — point d'entrée
    ├── Models/
    │   ├── MediaType.swift            enum photo/vidéo
    │   ├── MediaAsset.swift           wrapper value-type d'un PHAsset
    │   ├── SortableMedia.swift        protocole minimal pour le tri (testable)
    │   └── SortMode.swift             les 6 modes de tri
    ├── Services/
    │   ├── PhotoLibraryService.swift  seul point d'accès à Photos.framework (thumbnails + AVPlayerItem vidéo)
    │   └── AssetSortingService.swift  tri/filtre pur, générique sur SortableMedia
    ├── ViewModels/
    │   ├── ModeSelectorViewModel.swift   permissions + chargement librairie
    │   └── SwipeSessionViewModel.swift   file de cartes + décisions + suppression + préchargement vidéo
    ├── Views/
    │   ├── ModeSelectorView.swift     écran de lancement (choix du mode)
    │   ├── SwipeSessionView.swift     écran de swipe (pile de cartes)
    │   └── Components/
    │       ├── AssetImageView.swift        chargement async de la miniature (photo + poster vidéo)
    │       ├── AssetVideoPlayerView.swift  lecture vidéo autoplay/boucle + barre de scrub
    │       ├── VideoPlayerLayerView.swift  bridge UIViewRepresentable vers AVPlayerLayer (sans chrome AVKit)
    │       ├── SwipeCardView.swift        une carte média + badges GARDER/SUPPRIMER
    │       ├── SessionSummaryView.swift    récap + suppression groupée finale
    │       └── PermissionView.swift        état « accès refusé » / « vide »
    └── Resources/
        └── Assets.xcassets/           AppIcon + AccentColor

SwipeCleanTests/                ← cible de tests (synchronized root group)
└── AssetSortingServiceTests.swift  tests unitaires du tri (mock SortableMedia)
```

> Comme le dossier `SwipeClean/` est un **synchronized root group**, tout fichier
> ajouté/déplacé y est automatiquement pris en compte par Xcode — **inutile de
> toucher au `project.pbxproj`** pour ajouter un fichier Swift.

---

## 3. Architecture (MVVM)

```
        View (SwiftUI)                ViewModel (@Observable)            Service
  ┌───────────────────────┐     ┌──────────────────────────┐     ┌────────────────────┐
  │ ModeSelectorView       │────▶│ ModeSelectorViewModel    │────▶│ PhotoLibraryService │
  │ SwipeSessionView       │────▶│ SwipeSessionViewModel    │────▶│ AssetSortingService │
  └───────────────────────┘     └──────────────────────────┘     └────────────────────┘
        rendu + gestes              état + logique métier            I/O Photos + tri pur
```

**Règles de couches :**

- **View** : présentation et gestes uniquement. Aucune logique métier, aucun appel
  direct à Photos. Détient uniquement l'état d'animation transitoire (ex. `dragOffset`).
- **ViewModel** : `@MainActor @Observable`. Détient l'état durable + la logique.
  Orchestme les services. Ne connaît pas SwiftUI (pas d'`import SwiftUI`).
- **Service** : sans état d'UI. `PhotoLibraryService` encapsule **tout** Photos.framework ;
  `AssetSortingService` est **pur** (mêmes entrées → mêmes sorties, sauf `.random`) et
  **générique** sur `SortableMedia` → testable sans `PHAsset`.

**Flux d'une session :**

1. `ModeSelectorView` apparaît → VM demande la permission puis charge tous les `MediaAsset`.
2. L'utilisateur choisit un `SortMode` → navigation vers `SwipeSessionView` avec un
   `SwipeSessionViewModel` construit à partir des assets + du mode.
3. `prepare()` calcule l'ordre (et les tailles si `sizeDescending`).
4. Swipe droite → `keep()` · swipe gauche → `delete()` (marque seulement).
5. En fin de file → `SessionSummaryView` → `commitDeletions()` supprime **en un seul
   lot** via `PHAssetChangeRequest.deleteAssets` (une seule confirmation système).

**Lecture vidéo dans la carte :**

- `SwipeCardView` bascule entre `AssetImageView` (photo) et `AssetVideoPlayerView`
  (vidéo) selon `asset.isVideo`. Seule la carte du dessus reçoit `isActive: true` —
  la carte suivante (aperçu derrière) reste sur son poster, aucun second `AVPlayer`
  ne tourne en arrière-plan.
- `AssetVideoPlayerView` charge un `AVPlayerItem` via
  `PhotoLibraryService.playerItem(for:)`, joue en boucle (`AVPlayerItemDidPlayToEndTime`
  → `seek(to: .zero)` + replay), et expose une barre de scrub avec
  `.highPriorityGesture` pour ne pas entrer en conflit avec le `DragGesture` de
  décision (garder/supprimer) porté par `SwipeSessionView`.
- `dragTranslation` (déjà transmis pour les badges GARDER/SUPPRIMER) est aussi
  observé par le lecteur : au-delà d'une zone morte de quelques points, le swipe en
  cours met le `AVPlayer` en pause ; un retour à zéro (swipe annulé) relance la lecture.
- Bouton mute/unmute (coin haut-droit de la carte) : `@AppStorage("isVideoMuted")`
  pilote `player.isMuted`, persistant entre les cartes et les lancements de l'app.
- `SwipeSessionViewModel.prefetchUpcoming()` déclenche
  `PhotoLibraryService.prefetchPlayerItem(for:)` pour la **prochaine** vidéo
  uniquement (mise en cache `NSCache` par id) — assez pour un autoplay instantané
  à l'arrivée en tête de pile, sans bufferiser plusieurs vidéos en parallèle.

---

## 4. Conventions de code

- **Nommage** : `PascalCase` types, `camelCase` membres. Suffixes `…View`,
  `…ViewModel`, `…Service`. Un type principal par fichier, fichier nommé comme le type.
- **MVVM strict** : pas d'`import Photos` hors `Services/` ; pas d'`import SwiftUI`
  dans les `ViewModels/`.
- **Concurrence** : ViewModels `@MainActor`. Tâches lourdes (fetch, calcul de tailles)
  via `Task.detached` ; `PhotoLibraryService` est volontairement non-isolé (thread-safe).
- **`@Observable`** plutôt que `ObservableObject`. Dans les vues :
  `@State private var viewModel = …`.
- **Pas de `any`/`as!` non justifié.** Optionnels gérés explicitement.
- **Localisation** : textes UI en **français**.
- **Commentaires** : expliquent le *pourquoi* (décisions, pièges), pas le *quoi*.
- **Accès Photos** : toujours passer par `PhotoLibraryService` (jamais `PHAsset` direct
  dans une View/VM, sauf l'`id`/métadonnées déjà copiées dans `MediaAsset`).

---

## 5. Décisions techniques (et pourquoi)

| Décision | Raison |
| -------- | ------ |
| **Synchronized root group** (objectVersion 77) | Ajout de fichiers sans éditer le `.pbxproj` → moins d'erreurs, scalable. |
| **`MediaAsset` value-type** enveloppant `PHAsset` | Le reste de l'app ne dépend pas de Photos ; identité/hash basés sur `localIdentifier` (peu coûteux). |
| **`fileSize` paresseux** (`nil` par défaut) | Lire `PHAssetResource` pour 10k+ assets est coûteux ; on ne calcule qu'au besoin (mode taille, ou à la suppression d'une carte). |
| **Suppression différée en lot** | `deleteAssets` déclenche une confirmation système ; un seul lot = une seule pop-up (UX standard type Slidebox), au lieu d'une par photo. |
| **`PHCachingImageManager` + préchargement** | Swipe fluide sur grande librairie : on pré-charge les ~6-8 cartes suivantes. |
| **`deliveryMode = .highQualityFormat`** pour `image()` | Le callback est appelé **une seule fois** → compatible `withCheckedContinuation` (un seul `resume`). |
| **iOS 17 + `@Observable`** | Cible iPhone 15+ ; modèle d'observation moderne, moins de boilerplate que `ObservableObject`. |
| **`SWIFT_VERSION = 5.0`** | Évite les erreurs de concurrence stricte de Swift 6 sur le singleton/`@MainActor` pour un MVP qui compile direct. |
| **Permissions via `INFOPLIST_KEY_*`** | `GENERATE_INFOPLIST_FILE = YES` : pas de fichier `Info.plist` séparé à maintenir. |
| **`AssetSortingService` générique sur `SortableMedia`** | Découple le tri de Photos : les tests injectent un mock sans devoir construire de `PHAsset` (impossible publiquement). |
| **`AVPlayerLayer` brut (pas `AVKit.VideoPlayer`)** | `VideoPlayer` impose ses propres contrôles ; on a besoin d'une barre de scrub custom et d'un autoplay sans bouton, donc bridge minimal via `UIViewRepresentable`. |
| **Une seule vidéo active à la fois** (`isActive` sur la carte du dessus seulement) | Décoder/jouer plusieurs vidéos en parallèle dans la pile serait coûteux en mémoire/CPU pour un gain UX nul (la carte du dessous n'est jamais visible en lecture). |
| **Boucle automatique systématique (pas de bouton)** | Comportement attendu type aperçu vidéo (Tinder/TikTok) ; pas de bénéfice à exposer un toggle pour un MVP. |
| **Son actif par défaut + bouton mute persistant (`@AppStorage`)** | Décision produit explicite : pas de coupure automatique, mais l'utilisateur peut couper le son depuis la carte ; le choix est mémorisé (UserDefaults) pour ne pas avoir à le refaire à chaque vidéo. |
| **Préchargement vidéo limité à la prochaine carte** (`NSCache` dans `PhotoLibraryService`) | `AVPlayerItem` est nettement plus lourd qu'une miniature ; précharger au-delà d'une vidéo gaspillerait réseau/mémoire pour un swipe qui n'arrivera peut-être jamais jusque là. |
| **Barre de scrub en `.highPriorityGesture`** | Le `DragGesture` de décision (garder/supprimer) est porté par la carte entière ; sans priorité explicite, un drag démarré sur la barre risquerait d'être capté par le swipe parent. |
| **`setUpPlayer()` gardé par `isActive`, `tearDown()` systématique avant tout nouvel asset** | Bug corrigé : la position « carte suivante » dans `SwipeSessionView` ne disparaît jamais (`if let next`), donc `.onDisappear` seul ne nettoyait pas l'ancien `AVPlayer` quand son `asset` changeait. Un `AVPlayer` était alors construit même pour la carte inactive ; combiné au cache d'`AVPlayerItem` de `PhotoLibraryService`, le même item finissait attaché à deux `AVPlayer` → crash (`NSInvalidArgumentException`). Désormais aucun `AVPlayer` n'est créé hors `isActive`, et `.task(id: asset.id)` appelle `tearDown()` avant toute nouvelle tentative. |

---

## 6. Permissions & confidentialité

- Clé d'usage : `NSPhotoLibraryUsageDescription` (injectée via build setting
  `INFOPLIST_KEY_NSPhotoLibraryUsageDescription`).
- Accès demandé : **`.readWrite`** (nécessaire pour supprimer).
- Statuts gérés : `authorized`, `limited`, `notDetermined`, `denied`/`restricted`.
- **Aucune** donnée ne quitte l'appareil. Pas de réseau, pas de stockage tiers.

---

## 7. Périmètre actuel vs. évolutions

**Implémenté (MVP) :**
- Permissions + chargement complet de la librairie.
- 6 modes de tri (récent, ancien, aléatoire, photos, vidéos, taille décroissante).
- Pile de cartes swipe (geste + boutons), badges GARDER/SUPPRIMER.
- Photos **et** vidéos (miniature + durée + badge type).
- Lecture vidéo autoplay + boucle dans la carte, avec barre de scrub et pause
  automatique pendant un swipe (`AssetVideoPlayerView`). Son actif par défaut,
  avec bouton mute/unmute (coin haut-droit de la carte) dont le choix est
  mémorisé entre les vidéos et les sessions.
- Préchargement de la prochaine vidéo (`AVPlayerItem`) pour un autoplay sans délai.
- Suppression groupée en fin de session + récap (nombre + espace libéré).
- Tests unitaires de `AssetSortingService` (cible `SwipeCleanTests`, 8 tests).

**Évolutions prévues (non incluses) :**
- Annuler (undo) le dernier swipe.
- Reprise de session / progression persistée.
- Tri par album, par lieu, doublons.
- Tests sur les ViewModels (permission/decisions) — services Photos à mocker.

---

## 8. Build & run (résumé — détails dans DEVELOPER_GUIDE.md)

```bash
# Build simulateur (vérification rapide)
xcodebuild -project SwipeClean.xcodeproj -scheme SwipeClean \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build
```

Ou : ouvrir `SwipeClean.xcodeproj` dans Xcode → choisir un simulateur → ⌘R.

> ⚠️ Le **simulateur** n'a presque pas de photos : ajoutez-en via glisser-déposer,
> ou testez sur un **iPhone réel** pour une vraie librairie.

### Tests

```bash
# Lance la cible SwipeCleanTests sur simulateur
xcodebuild -project SwipeClean.xcodeproj -scheme SwipeClean \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

Ou dans Xcode : **⌘U**. Les tests couvrent les 6 modes de tri + cas limites
(dates/tailles manquantes, entrée vide) via un mock `SortableMedia` — **aucun accès
Photos requis**, donc rapides et déterministes (sauf vérification d'invariants pour
`.random`).

---

## 9. 🔁 Règle d'auto-maintenance (CRITIQUE)

À **chaque** modification du projet (nouvelle feature, refactor, changement de stack) :

1. Mettre à jour **`claude.md`** (cette doc : archi, conventions, décisions, périmètre).
2. Mettre à jour **`DEVELOPER_GUIDE.md`** si l'impact concerne le setup/run/debug.

Une modification n'est **pas terminée** tant que la documentation n'a pas suivi.
