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
    │   ├── AssetSortingService.swift  tri/filtre pur, générique sur SortableMedia
    │   └── DeviceStorageService.swift stockage disque réel (total/libre), indépendant de Photos.framework
    ├── ViewModels/
    │   ├── ModeSelectorViewModel.swift   permissions + chargement librairie
    │   └── SwipeSessionViewModel.swift   file de cartes + décisions + suppression + préchargement vidéo
    ├── Views/
    │   ├── ModeSelectorView.swift     écran de lancement (choix du mode)
    │   ├── SwipeSessionView.swift     écran de swipe (pile de cartes)
    │   ├── Theme/
    │   │   └── DesignSystem.swift     tokens partagés : couleurs, rayons, espacement, élévation, typo
    │   └── Components/
    │       ├── AssetImageView.swift        chargement async de la miniature (photo + poster vidéo)
    │       ├── AssetVideoPlayerView.swift  lecture vidéo autoplay/boucle + barre de scrub
    │       ├── VideoPlayerLayerView.swift  bridge UIViewRepresentable vers AVPlayerLayer (sans chrome AVKit)
    │       ├── SwipeCardView.swift        une carte média + badges GARDER/SUPPRIMER
    │       ├── SessionSummaryView.swift    récap + suppression groupée finale
    │       └── PermissionView.swift        état « accès refusé » / « vide »
    └── Resources/
        ├── Assets.xcassets/           AppIcon + AccentColor + couleurs du design system
        │   (Surface, SurfaceElevated, KeepAction, DeleteAction, ModeRecent/Oldest/Random/Photos/Videos/Size)
        └── Fonts/rafale/              Rafale BG.otf + Rafale RU.otf — police de marque (Font.display)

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
  cours met le `AVPlayer` en pause ; un retour à zéro (swipe annulé) relance la
  lecture. La pause/reprise n'agit **qu'au franchissement** de la zone morte (drapeau
  `pausedByDrag`), pas à chaque tick du geste, et ne relance que ce que le drag a
  lui-même mis en pause.
- **Vidéo corrompue / illisible** : `requestPlayerItem` renvoie quand même un
  `AVPlayerItem`, mais son `status` passe à `.failed`. `AssetVideoPlayerView` observe
  ce statut (KVO `\.status`) et, à l'échec, bascule sur le poster (`AssetImageView`)
  au lieu d'une carte noire — la carte reste swipable.
- **Anti-crash du lecteur** : toute valeur temporelle issue du player est filtrée
  (`isFinite`) avant d'alimenter `currentTime`, la largeur de la barre de scrub
  (API CoreGraphics) ou un `seek` — un `NaN`/`±inf` ferait planter le rendu.
  `setUpPlayer()` est idempotent et annulable : refuse de construire un second
  `AVPlayer` (`player == nil`, `isSettingUp`) et, après l'`await` du player item,
  vérifie `!Task.isCancelled && isActive` avant de s'attacher — sinon un swipe rapide
  laisserait un `AVPlayer` + ses observateurs orphelins (fuite mémoire).
- Bouton mute/unmute (coin haut-droit de la carte) : `@AppStorage("isVideoMuted")`
  pilote `player.isMuted`, persistant entre les cartes et les lancements de l'app.
- `SwipeSessionViewModel.prefetchUpcoming()` déclenche
  `PhotoLibraryService.prefetchPlayerItem(for:)` pour la **prochaine** vidéo
  uniquement (cache `NSCache` borné à `countLimit = 3`, par id) — assez pour un
  autoplay instantané à l'arrivée en tête de pile, sans bufferiser plusieurs vidéos
  en parallèle. Le cache est vidé (`clearPlayerItemCache()`) en fin de session.
- **Fenêtre de cache glissante** (miniatures) : `updateThumbnailCache()` ne garde
  préchargées que les ~8 cartes à venir. À chaque avance, on `startCaching` les
  nouvelles et on `stopCaching` celles qui sortent de la fenêtre (diff par id) —
  sans ce `stopCaching`, `PHCachingImageManager` conserverait **toutes** les
  miniatures jamais préparées et la mémoire exploserait sur une grosse photothèque.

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
| **`PHCachingImageManager` + fenêtre glissante** | Swipe fluide sur grande librairie : on pré-charge les ~8 cartes suivantes **et** on `stopCaching` celles qui sortent de la fenêtre (`updateThumbnailCache`, diff par id). Le `stopCaching` est essentiel : sinon le manager garde toutes les miniatures jamais préparées → mémoire non bornée. |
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
| **`setUpPlayer()` idempotent + annulable** (`player == nil`, `isSettingUp`, `!Task.isCancelled && isActive` après l'`await`) | Renforce la correction ci-dessus contre les courses : un swipe rapide pouvait faire revenir `.task`/`onChange(isActive)` pendant l'`await` du player item et soit reconstruire un 2ᵉ player (re-crash), soit attacher un player à une carte déjà partie → `AVPlayer` + observateur périodique orphelins (fuite). On refuse donc tout 2ᵉ player et on abandonne si la carte n'est plus là. |
| **Garde `isFinite` sur tout temps vidéo** (`currentTime`, `scrubFraction`, `seek`, largeur de scrub) | Un `AVPlayer` peut renvoyer un `CMTime` indéfini (`NaN`) sur un asset bizarre/instable ; un `NaN` transmis à une API CoreGraphics (frame de la barre) plante le rendu. On filtre donc avant tout calcul de layout ou `seek`. |
| **Fallback poster sur vidéo `.failed`** (KVO `\.status`) | Une vidéo corrompue/illisible renvoie un `AVPlayerItem` qui passe `.failed` au lieu de jouer ; on retombe sur la miniature au lieu d'une carte noire bloquée — la décision garder/supprimer reste possible. |
| **Pause/reprise vidéo au franchissement de zone morte** (`pausedByDrag`) | Réagir à chaque tick de `dragTranslation` multipliait les appels `play()/pause()` ; on n'agit qu'à la transition et on ne relance que ce que le drag a mis en pause (pas d'écrasement d'un autre état). |
| **`countLimit = 3` sur le cache `AVPlayerItem` + purge en fin de session** | NSCache évince sous pression mémoire, mais un plafond explicite rend déterministe une longue session riche en vidéos ; `clearPlayerItemCache()` libère les buffers de décodage à la sortie. |
| **Progress de `resolveFileSizes` throttlé (~1 %)** | Un callback par asset sur 10k+ éléments inondait le main actor de milliers de `Task { @MainActor }` → étape de préparation saccadée. On ne notifie que ~100 fois. |
| **`SwipeDeck` isolant `dragOffset`** | `dragOffset` en `@State` au niveau de `SwipeSessionView` ré-évaluait **tout** le `body` (dont l'entête qui appelle `ByteCountFormatter`) à chaque tick de geste. Sortir l'état de drag dans une sous-vue limite le ré-render au paquet de cartes. |
| **Fallback « Aperçu indisponible » dans `AssetImageView`** | Si `image(for:)` renvoie `nil` (asset disparu, original iCloud non téléchargeable), on affichait un spinner infini ; on montre désormais un placeholder et la carte reste utilisable. |
| **Tokens de design dans `Views/Theme/DesignSystem.swift`** (couleurs, `Layout.Radius`/`Layout.Spacing`, `Elevation`, `Font.display`) | Avant la refonte graphique, les rayons (12/16/18/24) et fonds (`.quaternary.opacity(0.5)`) étaient dupliqués sans règle dans chaque vue. Centraliser ces valeurs en un seul fichier permet une identité visuelle cohérente sans toucher aux ViewModels/Services. |
| **Couleurs en `Assets.xcassets` (Surface, SurfaceElevated, Mode*, KeepAction, DeleteAction)** plutôt qu'en `Color(hex:)` codé en dur | Variantes light/dark définies une fois dans l'asset catalog → adaptation automatique au mode sombre, pas de logique de couleur conditionnelle dans les vues. |
| **Palette `Mode*` désaturée (tons "muted") plutôt que couleurs primaires saturées** | L'écran d'accueil affiche jusqu'à 6 teintes `Mode*` simultanément (2 cartes hero + 4 icônes de grille) ; en couleurs pleinement saturées ça ressemblait à une roue chromatique et donnait une impression de désordre. Chaque teinte a été désaturée (mélange vers son propre niveau de luminance, ~45% en clair / ~35% en sombre) en conservant la teinte d'origine — la différenciation par mode reste intacte, mais les 6 couleurs lisent comme une famille cohérente plutôt que comme des couleurs concurrentes. `ModeRecent` (= `AccentColor`) n'a pas été touché : c'est l'ancre de la palette. |
| **Fond des cartes hero (`ModeCard`) allégé** (`tintColor.opacity(0.14→0.10)`, bordure `0.35→0.22`) | Avec la désaturation ci-dessus, les anciennes opacités redevenaient trop discrètes ; réajustées pour garder un hero visible mais calme. |
| **Bandeau résumé bibliothèque sur `Color.surfaceElevated` (neutre) au lieu d'un fond teinté dédié** | Une couleur de fond supplémentaire à cet endroit s'ajoutait aux teintes `Mode*` juste en dessous → une couche de bruit visuel de plus sans information supplémentaire (les puces Photos/Vidéos portent déjà leur propre couleur). `SurfaceElevated2` (devenu inutilisé) a été supprimé du catalogue et du design system plutôt que laissé orphelin. |
| **`Color.keepAction`/`Color.deleteAction` dans `DesignSystem.swift`** au lieu de `.green`/`.red` système répétés dans chaque vue | Audit de cohérence : le rouge « supprimer » et le vert « garder » étaient déclinés différemment selon l'écran (`.red` simple vs `.red.opacity(0.12)` vs `.green.gradient`), sans source unique. Un seul token par action garantit la même teinte partout (badges, boutons, pastille d'attente, stats de fin de session) et reste ajustable en un point (asset catalog) si la marque évolue. |
| **`.tint` système remplacé par `Color.accentColor` explicite** (wordmark, `PermissionView`, icône de célébration) | Les deux écritures pointent vers le même `AccentColor`, mais leur coexistence dans le code donnait l'impression de deux couleurs différentes à l'inspection. `Color.accentColor` est utilisé partout pour lever l'ambiguïté ; `.tint` reste réservé aux modificateurs qui en ont besoin techniquement (ex. `ProgressView().tint(.white)` pour le contraste sur fond coloré). À noter : `.foregroundStyle(.maCouleurCustom)` ne type-check pas pour une extension `Color` perso (contrairement à `.red`/`.green` qu'Apple expose directement sur `ShapeStyle`) — toujours écrire `Color.deleteAction`/`Color.keepAction` en toutes lettres dans un contexte `foregroundStyle`/`tint`, le raccourci ne fonctionne que là où le paramètre est typé `Color` explicitement (ex. `tint: Color`). |
| **`SortMode.tintColor` en extension dans `DesignSystem.swift` (pas sur `SortMode` lui-même)** | `SortMode` (Models/) reste pur Foundation, sans `import SwiftUI` — la couleur est un détail de présentation, pas du modèle. |
| **Wordmark sorti de la nav bar, au-dessus du `switch` d'état dans `ModeSelectorView`** | L'ancien wordmark vivait dans `ToolbarItem(.principal)`, contraint par la hauteur ~44pt de la barre inline — impossible de l'agrandir sans le faire rogner. En le sortant comme frère du `content` commuté (au lieu de l'intégrer à `readyView`), il reste visible et à taille fixe sur **tous** les états (chargement, permission refusée/vide, prêt), pas seulement une fois la bibliothèque chargée. |
| **Wordmark centré, sans icône** | La combinaison police arrondie grasse + icône coche est le réflexe visuel de tout gabarit "généré par IA" — peu différenciant. Un wordmark texte seul, centré, suffit une fois la police de marque en place (voir ligne suivante). |
| **Police de marque "Rafale" embarquée** (`Resources/Fonts/rafale/*.otf`), utilisée par `Font.display` pour **tout** élément de niveau titre (wordmark, "Choisissez un mode de tri", titres de `ModeCard`, titre de `SessionSummaryView`, chiffres clés) | Décision initiale "pas de police custom" abandonnée à la demande explicite de l'utilisateur, qui a fourni les fichiers `.otf`. Pour une vraie homogénéité, la police remplace `Font.display` (avant : SF Pro `design: .rounded`) au lieu de n'habiller que le wordmark — un seul endroit à faire évoluer si la police change encore. Le corps de texte (descriptions, labels, captions) reste en SF Pro système : la police a des coupures de trait ("stencil") qui restent lisibles aux tailles de titre testées mais ne sont pas faites pour du texte courant long. |
| **Police enregistrée à l'exécution (`CTFontManagerRegisterFontsForURL` dans `SwipeCleanApp.init`)** plutôt que via `UIAppFonts` dans Info.plist | Le projet utilise `GENERATE_INFOPLIST_FILE = YES` (plist synthétisé depuis des build settings `INFOPLIST_KEY_*`), qui n'a pas de mécanisme propre pour une clé de type tableau comme `UIAppFonts`. L'enregistrement à l'exécution évite d'introduire un fichier Info.plist géré à la main. Conséquence : `Font.custom("Rafale-BG", …)` ne s'affiche pas dans les **Xcode Previews** (qui n'exécutent pas `SwipeCleanApp.init`) — fallback silencieux sur la police système, sans crash. |
| **Badges GARDER/SUPPRIMER en style outline (bordure + texte colorés, fond noir translucide)** au lieu du remplissage plein « Tinder » d'origine | Reste lisible sur n'importe quelle image (clair ou sombre) tout en gardant l'énergie ludique des badges rotés. |
| **Boutons d'action asymétriques** (« garder » plein/grand, « supprimer » outline/petit) | Exprime visuellement que « garder » est l'issue la plus fréquente/attendue ; « supprimer » reste accessible mais demande un geste plus délibéré. |
| **`ParticleBurst` en pur SwiftUI (`onAppear` + `withAnimation`)** dans `SessionSummaryView`, sans CAEmitter | Quelques cercles animés une seule fois suffisent pour une micro-célébration proportionnelle au nombre de suppressions, sans dépendance ni coût de rendu continu. |
| **Stockage disque réel affiché sous le compte Photos/Vidéos** (`DeviceStorageService` + `ModeSelectorViewModel.deviceStorage`), rafraîchi via `.onAppear` (pas `.task`) sur `ModeSelectorView` | Objectif produit : donner une idée concrète de l'espace récupérable en supprimant des photos. `.onAppear` (et non le `.task` à exécution unique) pour que la barre/le chiffre se mettent à jour **dès le retour** sur l'écran d'accueil après une session ayant supprimé des médias, sans relancer l'app. Service volontairement séparé de `PhotoLibraryService` : c'est une lecture système (`URLResourceValues` de volume), sans rapport avec Photos.framework. |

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
- Stockage réel de l'iPhone (libre/total + barre) affiché sous le compte
  Photos/Vidéos de l'écran d'accueil (`DeviceStorageService`), rafraîchi à
  chaque retour sur l'écran — donne une idée concrète de l'espace récupéré
  après une session de suppression.
- Tests unitaires de `AssetSortingService` (cible `SwipeCleanTests`, 8 tests).
- Identité visuelle propre (voir `AUDIT_UI_REDESIGN_BRIEF.md` pour l'audit qui l'a
  motivée) : accent violet-indigo, surfaces dédiées (light/dark), palette de couleurs
  par mode de tri, deux cartes « hero » mises en avant dans la grille de modes,
  badges/boutons restylés, micro-célébration en fin de session.

**Stabilité / production (durci) :**
- Mémoire bornée : fenêtre de cache miniatures glissante (`start`/`stopCaching`),
  cache `AVPlayerItem` plafonné + purgé en fin de session.
- Préparation fluide : progress de `resolveFileSizes` throttlé (pas de flood du main actor).
- Ré-render limité : état de drag isolé dans `SwipeDeck` (l'entête ne se recalcule
  plus à chaque tick).
- Vidéo anti-crash : gardes `isFinite` (NaN → CoreGraphics), `setUpPlayer()`
  idempotent + annulable, fallback poster sur item `.failed`.
- Swipe ↔ vidéo : pause/reprise propre au franchissement de la zone morte.
- Cas limites gérés : asset non chargé (placeholder), vidéo corrompue (poster),
  swipe rapide (verrou `isAnimatingOut`), suppression annulée (message d'erreur).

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
