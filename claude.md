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
    │   ├── PhotoLibraryService.swift  seul point d'accès à Photos.framework (thumbnails + AVAsset vidéo, item neuf par player)
    │   ├── AssetSortingService.swift  tri/filtre pur, générique sur SortableMedia
    │   ├── DeviceStorageService.swift stockage disque réel (total/libre), indépendant de Photos.framework
    │   └── PendingDeletionStore.swift persistance UserDefaults des suppressions non committées (reprise après force-quit)
    ├── ViewModels/
    │   ├── ModeSelectorViewModel.swift   permissions + chargement librairie + reprise des suppressions interrompues
    │   └── SwipeSessionViewModel.swift   file de cartes + décisions + suppression + préchargement vidéo + persistance du lot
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
        │   (Surface, SurfaceElevated, KeepAction, DeleteAction, ModeRecent/Oldest/Random/Photos/Videos/Size, StatVideos)
        └── Fonts/
            ├── rafale/                Rafale BG.otf + Rafale RU.otf — police essayée, plus active
            └── montserrat/            Regular/Medium/SemiBold/Bold.ttf — police de marque active (Font.display)

SwipeCleanTests/                ← cible de tests (synchronized root group)
├── AssetSortingServiceTests.swift    tests unitaires du tri (mock SortableMedia)
├── DeviceStorageInfoTests.swift      tests du calcul stockage (used/usedFraction)
└── PendingDeletionStoreTests.swift   tests de la persistance des suppressions (UserDefaults isolé)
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
6. **Sortie anticipée** (bouton retour custom de `SwipeSessionView`, avant la fin de
   file) : si des suppressions sont en attente, une feuille de confirmation propose
   « Supprimer N éléments » (→ `commitDeletions()` puis `dismiss()`), « Quitter sans
   supprimer » (→ `discardPendingDeletions()` puis `dismiss()`) ou « Annuler ». On vide
   donc le même lot que le récap, au lieu de perdre silencieusement les décisions de
   swipe en quittant la session.
7. **Persistance + reprise après force-quit** : chaque swipe gauche/undo écrit les
   `localIdentifier` du lot dans `PendingDeletionStore` (UserDefaults). Si l'app est
   **tuée** en cours de session (aucun code de teardown ne tourne au force-quit, et iOS
   interdit toute suppression silencieuse/en arrière-plan), le lot survit. Au prochain
   lancement, `ModeSelectorViewModel.refreshResumableDeletions()` recoupe ces ids avec la
   librairie déjà chargée et, s'il en reste, l'accueil affiche une **bannière non
   bloquante** « Session interrompue — N en attente » → « Supprimer » (commit groupé) ou
   « ✕ » (oubli). Le store est purgé à la suppression réelle (`commitDeletions` /
   `commitResumableDeletions`) **et** à tout abandon explicite (`discardPendingDeletions` /
   `discardResumableDeletions`), de sorte que la bannière n'apparaît **que** pour une
   vraie interruption — jamais pour une session quittée proprement.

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
  `PhotoLibraryService.prefetchVideoAsset(for:)` pour la **prochaine** vidéo
  uniquement (cache `NSCache` d'**`AVAsset`** borné à `countLimit = 3`, par id) —
  assez pour un autoplay instantané à l'arrivée en tête de pile, sans bufferiser
  plusieurs vidéos en parallèle. Le cache est vidé (`clearVideoAssetCache()`) en fin
  de session. **`playerItem(for:)` construit un `AVPlayerItem` neuf à chaque appel**
  à partir de l'`AVAsset` mis en cache — jamais d'item réutilisé (voir la décision
  « cache d'`AVAsset` » en section 5).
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
| **Flush du lot de suppression à la sortie anticipée** (bouton retour custom dans `SwipeSessionView` + `confirmationDialog`) plutôt que de ne committer qu'en fin de file | Bug remonté par l'utilisateur : personne ne trie toute sa photothèque d'un coup ; en quittant une session en cours (changer de mode, reprendre plus tard), les swipes gauche n'étaient **jamais** appliqués — `pendingDeletion` était simplement abandonné (`onDisappear` ne fait que vider les caches). On intercepte donc le retour : `.navigationBarBackButtonHidden(true)` masque le bouton système (et son geste de swipe-back, ce qui évite en prime une perte accidentelle), remplacé par un `ToolbarItem(.topBarLeading)` qui appelle `attemptExit()`. Si `pendingDeletion` est vide ou déjà committé → `dismiss()` direct ; sinon une feuille propose Supprimer / Quitter sans supprimer / Annuler. On réutilise le **même** `commitDeletions()` groupé (donc un seul prompt système, conforme à la décision « suppression différée en lot ») au lieu de supprimer photo par photo au fil des swipes. Un prompt système annulé laisse l'utilisateur dans la session (`if viewModel.didDelete { dismiss() }`). S'applique à toutes les phases (le bouton custom vit sur le `Group` racine), ce qui couvre aussi le cas « récap atteint mais retour système au lieu du bouton Supprimer ». |
| **Persistance du lot dans `PendingDeletionStore` (UserDefaults) + bannière de reprise sur l'accueil**, plutôt que de supprimer à la fermeture de l'app ou de tout perdre au force-quit | 2ᵉ question utilisateur : « et si la personne **tue l'app** sans Back ni fin de file ? ». Contrainte iOS dure : `PHAssetChangeRequest.deleteAssets` **exige** une confirmation au premier plan — **aucune** API de suppression silencieuse/en arrière-plan — et un force-quit (swipe up) n'appelle **pas** `applicationWillTerminate`. Supprimer « au moment où l'app meurt » est donc impossible. Seule solution robuste : **persister au fil de l'eau** (un petit write UserDefaults à chaque swipe gauche/undo, survit même à un crash, pas seulement au force-quit) puis **re-proposer au lancement**. Choix d'UI : **bannière non bloquante** (pas d'alerte modale qui agresse à chaque ouverture) — informe sans détourner le lancement, l'utilisateur finit le nettoyage quand il veut ou l'oublie via « ✕ ». **Validation sans 2ᵉ fetch Photos** : `refreshResumableDeletions()` recoupe les ids persistés avec `assets` (déjà en mémoire, rechargé à chaque apparition de l'accueil) → synchrone, pas de race ni de flash, et tout asset supprimé/restauré entre-temps dans Photos sort de la liste. **Anti-nag** : le store est purgé à la suppression réelle *et* à tout abandon explicite (« Quitter sans supprimer », « Tout garder », « ✕ »), donc la bannière n'apparaît que pour une vraie interruption. Le `PendingDeletionStore` est en Foundation pur (pas d'`import Photos`) pour rester utilisable par les deux VM sans violer la règle MVVM. |
| **`PHCachingImageManager` + fenêtre glissante** | Swipe fluide sur grande librairie : on pré-charge les ~8 cartes suivantes **et** on `stopCaching` celles qui sortent de la fenêtre (`updateThumbnailCache`, diff par id). Le `stopCaching` est essentiel : sinon le manager garde toutes les miniatures jamais préparées → mémoire non bornée. |
| **`deliveryMode = .highQualityFormat`** pour `image()` | Le callback est appelé **une seule fois** → compatible `withCheckedContinuation` (un seul `resume`). |
| **iOS 17 + `@Observable`** | Cible iPhone 15+ ; modèle d'observation moderne, moins de boilerplate que `ObservableObject`. |
| **`SWIFT_VERSION = 5.0`** | Évite les erreurs de concurrence stricte de Swift 6 sur le singleton/`@MainActor` pour un MVP qui compile direct. |
| **Permissions via `INFOPLIST_KEY_*`** | `GENERATE_INFOPLIST_FILE = YES` : pas de fichier `Info.plist` séparé à maintenir. |
| **Statut d'autorisation exposé via un enum applicatif `PhotoLibraryService.PhotoAccess`** (`granted`/`notDetermined`/`denied`) au lieu de `PHAuthorizationStatus` brut | Audit : `ModeSelectorViewModel` importait `Photos` juste pour brancher sur `PHAuthorizationStatus`, ce qui violait la règle MVVM « pas d'`import Photos` hors `Services/` ». Le service mappe maintenant le statut système (`.authorized`/`.limited` → `granted`, `.denied`/`.restricted`/`@unknown` → `denied`) vers un enum métier ; le VM raisonne dessus sans connaître Photos.framework. Comportement identique (limited traité comme authorized, restricted comme denied). |
| **Rafraîchissement silencieux de la librairie au retour sur l'écran d'accueil** (`ModeSelectorViewModel.refreshLibraryIfLoaded()`, appelé depuis `.onAppear`) | Audit, bug corrigé : la librairie n'était chargée **qu'une fois**, donc après une session ayant supprimé des médias, les `PHAsset` supprimés restaient dans `assets` en mémoire. Une **session suivante** les réaffichait (miniature « Aperçu indisponible ») et, surtout, leur re-suppression faisait **échouer tout le lot** `deleteAssets` (Photos refuse de supprimer un asset déjà retiré). On re-fetch donc en arrière-plan à chaque réapparition de l'écran (no-op au premier affichage, gardé sur `.ready`) : pas de flash de chargement, seuls les compteurs se mettent à jour ; bascule en `.empty` si plus aucun média. La décision initiale « chargement unique » est donc explicitement levée. |
| **`.task`/`.onAppear` du chargement/rafraîchissement attachés au `VStack` racine *à l'intérieur* du `NavigationStack`, pas au `NavigationStack` lui-même** | Bug corrigé : ces deux modificateurs étaient chaînés après le `}` fermant du `NavigationStack` (donc appliqués au conteneur de navigation). Le conteneur ne disparaît jamais quand une session est poussée puis dépilée — seul son contenu racine suit le cycle push/pop — donc `.onAppear` (et `refreshLibraryIfLoaded()`) ne se déclenchait qu'une seule fois, au tout premier lancement de l'app, jamais au retour d'une session. Symptôme observé : après suppression de **tous** les médias (bien déplacés vers « Récemment supprimés » côté Photos), l'écran d'accueil continuait d'afficher l'ancien compteur et l'ancienne liste. Déplacer les deux modificateurs sur le `VStack` (qui, lui, suit bien le push/pop) restaure le rafraîchissement à chaque retour. |
| **`AssetSortingService` générique sur `SortableMedia`** | Découple le tri de Photos : les tests injectent un mock sans devoir construire de `PHAsset` (impossible publiquement). |
| **`AVPlayerLayer` brut (pas `AVKit.VideoPlayer`)** | `VideoPlayer` impose ses propres contrôles ; on a besoin d'une barre de scrub custom et d'un autoplay sans bouton, donc bridge minimal via `UIViewRepresentable`. |
| **Une seule vidéo active à la fois** (`isActive` sur la carte du dessus seulement) | Décoder/jouer plusieurs vidéos en parallèle dans la pile serait coûteux en mémoire/CPU pour un gain UX nul (la carte du dessous n'est jamais visible en lecture). |
| **Boucle automatique systématique (pas de bouton)** | Comportement attendu type aperçu vidéo (Tinder/TikTok) ; pas de bénéfice à exposer un toggle pour un MVP. |
| **Son actif par défaut + bouton mute persistant (`@AppStorage`)** | Décision produit explicite : pas de coupure automatique, mais l'utilisateur peut couper le son depuis la carte ; le choix est mémorisé (UserDefaults) pour ne pas avoir à le refaire à chaque vidéo. |
| **Cache d'`AVAsset` (pas d'`AVPlayerItem`) + `AVPlayerItem` neuf à chaque player** (`PhotoLibraryService.videoAssetCache`, `playerItem(for:)` mint un item à chaque appel) | **Crash corrigé** (`NSInvalidArgumentException — An AVPlayerItem cannot be associated with more than one instance of AVPlayer`), reproduit par l'utilisateur en **like → undo** sur une vidéo. La cause racine : le service mettait en cache l'`AVPlayerItem` lui-même, or un `AVPlayerItem` ne peut être lié qu'à **un seul** `AVPlayer` dans toute sa vie. Au retour sur une carte (undo), `setUpPlayer()` récupérait l'item encore en cache alors que l'ancien `AVPlayer` n'était pas encore désalloué (retenu un instant par ses observateurs / la course de désallocation ARC) → `AVPlayer(playerItem:)` levait l'exception. Les garde-fous existants (idempotence `isSettingUp`/`player == nil`, `tearDown()` avant chaque asset) ne pouvaient pas fermer cette fenêtre, car le problème n'était pas *deux players pour une carte* mais *un item partagé entre l'ancien et le nouveau player*. Correctif définitif : on ne met plus en cache que l'`AVAsset` (librement partageable entre items) via `requestAVAsset(forVideo:)`, et `playerItem(for:)` fabrique un `AVPlayerItem` **neuf** à chaque fois — il devient impossible qu'un item soit attaché à deux players. La partie coûteuse (résolution de l'asset Photos, iCloud) reste cachée, donc un revisit reste instantané. En complément, `tearDown()` appelle `replaceCurrentItem(with: nil)` pour libérer les ressources de décodage sans attendre la désallocation. |
| **Préchargement vidéo limité à la prochaine carte** (`NSCache` d'`AVAsset` dans `PhotoLibraryService`) | Un `AVAsset` résolu (et son éventuel téléchargement iCloud) est nettement plus lourd qu'une miniature ; précharger au-delà d'une vidéo gaspillerait réseau/mémoire pour un swipe qui n'arrivera peut-être jamais jusque là. |
| **Barre de scrub en `.highPriorityGesture`** | Le `DragGesture` de décision (garder/supprimer) est porté par la carte entière ; sans priorité explicite, un drag démarré sur la barre risquerait d'être capté par le swipe parent. |
| **`setUpPlayer()` gardé par `isActive`, `tearDown()` systématique avant tout nouvel asset** | Bug corrigé : la position « carte suivante » dans `SwipeSessionView` ne disparaît jamais (`if let next`), donc `.onDisappear` seul ne nettoyait pas l'ancien `AVPlayer` quand son `asset` changeait. Un `AVPlayer` était alors construit même pour la carte inactive, gaspillant CPU/mémoire à décoder une vidéo invisible. Désormais aucun `AVPlayer` n'est créé hors `isActive`, et `.task(id: asset.id)` appelle `tearDown()` avant toute nouvelle tentative. (Le crash `NSInvalidArgumentException` historiquement associé à ce chemin est désormais traité à la racine par le cache d'`AVAsset` + item neuf par player — voir la décision dédiée.) |
| **`setUpPlayer()` idempotent + annulable** (`player == nil`, `isSettingUp`, `!Task.isCancelled && isActive` après l'`await`) | Renforce la correction ci-dessus contre les courses : un swipe rapide pouvait faire revenir `.task`/`onChange(isActive)` pendant l'`await` du player item et soit reconstruire un 2ᵉ player (re-crash), soit attacher un player à une carte déjà partie → `AVPlayer` + observateur périodique orphelins (fuite). On refuse donc tout 2ᵉ player et on abandonne si la carte n'est plus là. |
| **Garde `isFinite` sur tout temps vidéo** (`currentTime`, `scrubFraction`, `seek`, largeur de scrub) | Un `AVPlayer` peut renvoyer un `CMTime` indéfini (`NaN`) sur un asset bizarre/instable ; un `NaN` transmis à une API CoreGraphics (frame de la barre) plante le rendu. On filtre donc avant tout calcul de layout ou `seek`. |
| **Fallback poster sur vidéo `.failed`** (KVO `\.status`, options `[.initial, .new]`) | Une vidéo corrompue/illisible renvoie un `AVPlayerItem` qui passe `.failed` au lieu de jouer ; on retombe sur la miniature au lieu d'une carte noire bloquée — la décision garder/supprimer reste possible. `.initial` **en plus** de `.new` pour que le statut soit évalué dès l'attache (et pas seulement à un changement ultérieur), afin de rattraper un item qui échoue très tôt. |
| **Pause/reprise vidéo au franchissement de zone morte** (`pausedByDrag`) | Réagir à chaque tick de `dragTranslation` multipliait les appels `play()/pause()` ; on n'agit qu'à la transition et on ne relance que ce que le drag a mis en pause (pas d'écrasement d'un autre état). |
| **`countLimit = 3` sur le cache `AVAsset` + purge en fin de session** | NSCache évince sous pression mémoire, mais un plafond explicite rend déterministe une longue session riche en vidéos ; `clearVideoAssetCache()` libère les assets (et leurs ressources iCloud/décodage) à la sortie. |
| **Progress de `resolveFileSizes` throttlé (~1 %)** | Un callback par asset sur 10k+ éléments inondait le main actor de milliers de `Task { @MainActor }` → étape de préparation saccadée. On ne notifie que ~100 fois. |
| **`SwipeDeck` isolant `dragOffset`** | `dragOffset` en `@State` au niveau de `SwipeSessionView` ré-évaluait **tout** le `body` (dont l'entête qui appelle `ByteCountFormatter`) à chaque tick de geste. Sortir l'état de drag dans une sous-vue limite le ré-render au paquet de cartes. |
| **Fallback « Aperçu indisponible » dans `AssetImageView`** | Si `image(for:)` renvoie `nil` (asset disparu, original iCloud non téléchargeable), on affichait un spinner infini ; on montre désormais un placeholder et la carte reste utilisable. |
| **Tokens de design dans `Views/Theme/DesignSystem.swift`** (couleurs, `Layout.Radius`/`Layout.Spacing`, `Elevation`, `Font.display`) | Avant la refonte graphique, les rayons (12/16/18/24) et fonds (`.quaternary.opacity(0.5)`) étaient dupliqués sans règle dans chaque vue. Centraliser ces valeurs en un seul fichier permet une identité visuelle cohérente sans toucher aux ViewModels/Services. |
| **Couleurs en `Assets.xcassets` (Surface, SurfaceElevated, Mode*, KeepAction, DeleteAction)** plutôt qu'en `Color(hex:)` codé en dur | Variantes light/dark définies une fois dans l'asset catalog → adaptation automatique au mode sombre, pas de logique de couleur conditionnelle dans les vues. |
| **Palette `Mode*` désaturée (tons "muted") plutôt que couleurs primaires saturées** | L'écran d'accueil affiche jusqu'à 6 teintes `Mode*` simultanément (2 cartes hero + 4 icônes de grille) ; en couleurs pleinement saturées ça ressemblait à une roue chromatique et donnait une impression de désordre. Chaque teinte a été désaturée (mélange vers son propre niveau de luminance, ~45% en clair / ~35% en sombre) en conservant la teinte d'origine — la différenciation par mode reste intacte, mais les 6 couleurs lisent comme une famille cohérente plutôt que comme des couleurs concurrentes. `ModeRecent` (= `AccentColor`) n'a pas été touché : c'est l'ancre de la palette. |
| **Nouvel asset `StatVideos`** (au lieu de réutiliser `ModeVideos`) pour l'icône « Vidéos » du bandeau de résumé bibliothèque (`librarySummary` dans `ModeSelectorView`) | Le bandeau n'affiche que 2 stats (Photos en `.accentColor`, vivace) côte à côte — pas 6 comme la grille de modes. Réutiliser `ModeVideos` (désaturé, ~47 % de saturation, pensé pour cohabiter avec 5 autres teintes) y rendait l'icône vidéo visuellement terne/anémique face à l'icône photo. `StatVideos` reprend la même teinte (teal) calée sur la saturation/luminosité de `AccentColor` (~60 % sat / ~90 % value) — cohérence interne du bandeau sans toucher à la palette désaturée de la grille de modes. |
| **`ModeCard` (hero et standard) : fond/bordure teintés par `mode.tintColor` supprimés, toutes les cartes en `Color.surfaceElevated` neutre** | Même après désaturation, les 6 fonds/bordures `Mode*` restaient visibles **simultanément** sur l'écran d'accueil (2 hero + 4 grille) → impression de pollution visuelle remontée par l'utilisateur. La couleur de mode ne sert plus qu'à teinter la pastille d'icône (32–44pt, `opacity(0.16)` sur le fond + `foregroundStyle` sur le glyphe) — un seul repère coloré par carte au lieu de deux (fond + bordure), et zéro fond teinté visible en même temps que les voisins. La différenciation par mode reste intacte (icône + texte), juste moins criarde. |
| **`ModeRandom` recoloré du mauve-rosé (#B86E89) vers un violet (#9B6BD1)** | Le mauve-rosé d'origine partageait la famille de teinte (rouge) de `DeleteAction` → le bouton « Aléatoire » se lisait comme une action à éviter, alors que c'est un mode neutre/ludique. Le violet reste distinct de l'indigo `ModeRecent`/`AccentColor` tout en sortant clairement de la famille rouge. |
| **Bandeau résumé bibliothèque sur `Color.surfaceElevated` (neutre) au lieu d'un fond teinté dédié** | Une couleur de fond supplémentaire à cet endroit s'ajoutait aux teintes `Mode*` juste en dessous → une couche de bruit visuel de plus sans information supplémentaire (les puces Photos/Vidéos portent déjà leur propre couleur). `SurfaceElevated2` (devenu inutilisé) a été supprimé du catalogue et du design system plutôt que laissé orphelin. |
| **`Color.keepAction`/`Color.deleteAction` dans `DesignSystem.swift`** au lieu de `.green`/`.red` système répétés dans chaque vue | Audit de cohérence : le rouge « supprimer » et le vert « garder » étaient déclinés différemment selon l'écran (`.red` simple vs `.red.opacity(0.12)` vs `.green.gradient`), sans source unique. Un seul token par action garantit la même teinte partout (badges, boutons, pastille d'attente, stats de fin de session) et reste ajustable en un point (asset catalog) si la marque évolue. |
| **`.tint` système remplacé par `Color.accentColor` explicite** (wordmark, `PermissionView`, icône de célébration) | Les deux écritures pointent vers le même `AccentColor`, mais leur coexistence dans le code donnait l'impression de deux couleurs différentes à l'inspection. `Color.accentColor` est utilisé partout pour lever l'ambiguïté ; `.tint` reste réservé aux modificateurs qui en ont besoin techniquement (ex. `ProgressView().tint(.white)` pour le contraste sur fond coloré). À noter : `.foregroundStyle(.maCouleurCustom)` ne type-check pas pour une extension `Color` perso (contrairement à `.red`/`.green` qu'Apple expose directement sur `ShapeStyle`) — toujours écrire `Color.deleteAction`/`Color.keepAction` en toutes lettres dans un contexte `foregroundStyle`/`tint`, le raccourci ne fonctionne que là où le paramètre est typé `Color` explicitement (ex. `tint: Color`). |
| **`SortMode.tintColor` en extension dans `DesignSystem.swift` (pas sur `SortMode` lui-même)** | `SortMode` (Models/) reste pur Foundation, sans `import SwiftUI` — la couleur est un détail de présentation, pas du modèle. |
| **Wordmark sorti de la nav bar, au-dessus du `switch` d'état dans `ModeSelectorView`** | L'ancien wordmark vivait dans `ToolbarItem(.principal)`, contraint par la hauteur ~44pt de la barre inline — impossible de l'agrandir sans le faire rogner. En le sortant comme frère du `content` commuté (au lieu de l'intégrer à `readyView`), il reste visible et à taille fixe sur **tous** les états (chargement, permission refusée/vide, prêt), pas seulement une fois la bibliothèque chargée. |
| **Wordmark centré, sans icône** | La combinaison police arrondie grasse + icône coche est le réflexe visuel de tout gabarit "généré par IA" — peu différenciant. Un wordmark texte seul, centré, suffit une fois la police de marque en place (voir ligne suivante). |
| **Police de marque embarquée**, utilisée par `Font.display` pour **tout** élément de niveau titre (wordmark, titres de `ModeCard`, titre de `SessionSummaryView`, chiffres clés) | Décision initiale "pas de police custom" abandonnée à la demande explicite de l'utilisateur. Pour une vraie homogénéité, la police remplace `Font.display` (avant : SF Pro `design: .rounded`) au lieu de n'habiller que le wordmark — un seul endroit à faire évoluer si la police change encore. Le corps de texte (descriptions, labels, captions) reste en SF Pro système. |
| **"Choisissez un mode de tri" sorti de `Font.display`, repassé en `.subheadline.weight(.semibold)` + `.foregroundStyle(.secondary)`, et rapproché de `modeGrid` (spacing `xl`→`sm` vers la grille, `xl` conservé vers `librarySummary`)** | En `Font.display(17, weight: .semibold)`, ce label était à la fois plus petit/léger que les titres de `ModeCard` (19pt bold) qu'il introduit — donc sans hiérarchie claire — et séparé par le même espace (`xl`) de ses deux voisins, ce qui le faisait flotter au lieu de lire comme l'en-tête de la grille. Démoté en label secondaire (même traitement que "Stockage de l'iPhone") et rapproché de la grille : l'espacement asymétrique (large au-dessus, court en-dessous) l'attache visuellement à ce qu'il annonce. |
| **Actuellement Montserrat** (`Resources/Fonts/montserrat/*.ttf` — Regular/Medium/SemiBold/Bold, licence OFL, upstream `github.com/JulietaUla/Montserrat`), après un essai avec « Rafale » (`Resources/Fonts/rafale/*.otf`, toujours bundlée mais plus enregistrée) | Comparaison de polices de marque demandée par l'utilisateur. Montserrat fournit un fichier statique par graisse → `Font.display(weight:)` sélectionne vraiment une police différente par poids (`montserratName(for:)` dans `DesignSystem.swift`), contrairement à Rafale qui n'avait qu'une seule graisse statique (le paramètre `weight` était silencieusement ignoré). Pour revenir à Rafale ou tester une autre police : changer la liste dans `SwipeCleanApp.registerBrandFonts()` + le nom résolu dans `Font.display`. |
| **Police enregistrée à l'exécution (`CTFontManagerRegisterFontsForURL` dans `SwipeCleanApp.init`)** plutôt que via `UIAppFonts` dans Info.plist | Le projet utilise `GENERATE_INFOPLIST_FILE = YES` (plist synthétisé depuis des build settings `INFOPLIST_KEY_*`), qui n'a pas de mécanisme propre pour une clé de type tableau comme `UIAppFonts`. L'enregistrement à l'exécution évite d'introduire un fichier Info.plist géré à la main. Conséquence : `Font.custom(…)` ne s'affiche pas dans les **Xcode Previews** (qui n'exécutent pas `SwipeCleanApp.init`) — fallback silencieux sur la police système, sans crash. |
| **Badges GARDER/SUPPRIMER en style outline (bordure + texte colorés, fond noir translucide)** au lieu du remplissage plein « Tinder » d'origine | Reste lisible sur n'importe quelle image (clair ou sombre) tout en gardant l'énergie ludique des badges rotés. |
| **Boutons d'action de même taille** (64×64 chacun), hiérarchie via le style seulement (« garder » plein, « supprimer » outline) | Version précédente : « garder » nettement plus grand (76pt) que « supprimer » (56pt). Retour utilisateur — un bouton « supprimer » plus petit augmente le risque de misclick sur une action destructive, ce qui est l'inverse de l'ergonomie recherchée. La différenciation garder/supprimer reste lisible par le remplissage (plein vs outline) et la couleur, sans pénaliser la taille de la cible tactile. |
| **`KeepAction` recoloré du vert vers le bleu système iOS** (`#007AFF` clair / `#0A84FF` sombre — mêmes valeurs que `systemBlue`) | Vert vs rouge (`DeleteAction`) est la pire paire de couleurs pour le daltonisme rouge-vert (~8 % des hommes) — exactement les utilisateurs les plus exposés au risque de misclick. Un essai intermédiaire en indigo-violet (teinte de `AccentColor`) a été jugé par l'utilisateur visuellement faible et peu contrasté avec le rouge. Le bleu système offre le contraste froid/chaud le plus net avec le rouge, sans ambiguïté daltonisme, et reprend un code couleur iOS déjà familier (action positive/primaire = bleu, destructive = rouge). |
| **Chevron retiré des `ModeCard` hero** (« Taille décroissante », « Aléatoire ») | Le chevron suggérait une navigation supplémentaire (sous-écran, liste) alors que toute la carte est déjà tappable et lance directement la session de tri — signal trompeur sans rôle fonctionnel. |
| **`ParticleBurst` en pur SwiftUI (`onAppear` + `withAnimation`)** dans `SessionSummaryView`, sans CAEmitter | Quelques cercles animés une seule fois suffisent pour une micro-célébration proportionnelle au nombre de suppressions, sans dépendance ni coût de rendu continu. |
| **Stockage disque réel affiché sous le compte Photos/Vidéos** (`DeviceStorageService` + `ModeSelectorViewModel.deviceStorage`), rafraîchi via `.onAppear` (pas `.task`) sur `ModeSelectorView` | Objectif produit : donner une idée concrète de l'espace récupérable en supprimant des photos. `.onAppear` (et non le `.task` à exécution unique) pour que la barre/le chiffre se mettent à jour **dès le retour** sur l'écran d'accueil après une session ayant supprimé des médias, sans relancer l'app. Service volontairement séparé de `PhotoLibraryService` : c'est une lecture système (`URLResourceValues` de volume), sans rapport avec Photos.framework. **Caveat simulateur** : le Simulateur iOS n'a pas de stockage propre, il lit le disque du Mac hôte — les chiffres vus en Simulateur sont donc réels mais correspondent au Mac, pas à un iPhone ; sur un vrai appareil ils reflètent le vrai stockage iPhone. Ce n'est pas un bug. |
| **`SessionSummaryView` : pas de mesure réelle avant/après suppression, libellé « (estimé) » + mention explicative** | `PHAssetChangeRequest.deleteAssets` ne fait que déplacer les médias vers « Récemment supprimés » — iOS ne libère le disque qu'après 30 jours ou une purge manuelle de cet album. Une mesure `DeviceStorageService` juste avant/après `commitDeletions()` afficherait donc quasi toujours un delta de 0, à l'opposé de l'effet recherché. Le chiffre affiché reste la somme des `fileSize` des éléments supprimés (estimation), avec le suffixe « (estimé) » et une légende « Libéré réellement une fois « Récemment supprimés » vidé » dès que `didDelete` est vrai. |
| **Annuler le dernier swipe : un seul niveau d'historique** (`decisionHistory: [Bool]` dans `SwipeSessionViewModel`, pas une pile complète d'actions) | Le besoin exprimé est de rattraper un *misclick* immédiat (mauvais bouton, ou sens de swipe inversé), pas de naviguer librement dans l'historique de la session. Un simple booléen « la dernière décision était une suppression ? » suffit à savoir quoi annuler (`pendingDeletion.removeLast()` ou `keptCount -= 1`) et de quel côté ré-animer la carte (`UndoResult.restoredDeleted`/`.restoredKept`), sans la complexité d'une pile de snapshots. |
| **Bouton undo dans la rangée garder/supprimer, disposition façon Tinder** (petit, 44×44, flanquant la paire 64×64 centrée, avec un `Color.clear` du même gabarit en miroir à droite pour garder la paire centrée) | Trois placements précédents rejetés par retour utilisateur : bande dédiée sous la carte (jugée pas convaincante), pill texte « Annuler » superposée à la rangée (trop large), bouton dans `.toolbar { .topBarTrailing }` (confondu avec le chevron système « retour à l'accueil »). Demande explicite de s'inspirer de Tinder : action secondaire plus petite à côté de la paire principale plutôt qu'isolée ailleurs sur l'écran. |
| **Icône undo sur fond circulaire teinté** (`Color.accentColor.opacity(0.15)` actif / `Color.surfaceElevated` inactif) plutôt qu'un simple glyphe nu | Un glyphe SF Symbol nu (style par défaut) se fondait dans son environnement — retour utilisateur « peu visible ». Le disque teinté donne un repère visuel net (cible tappable) sans la largeur d'une pill texte. |
| **Undo limité à l'écran de swipe (`.swiping`)** | Dès que la file est épuisée, `SwipeSessionView` bascule sur `SessionSummaryView` (le `SwipeDeck` qui porte le bouton n'existe plus) — rattraper un misclick sur la *dernière* carte avant le récap n'est pas couvert pour l'instant (voir « Évolutions prévues »). |
| **Pinch-to-zoom limité aux photos, pas aux vidéos** (`AssetImageView`, gesture masquée via `.gesture(_:including:)` plutôt qu'ajoutée/retirée) | Demande explicite portait sur les photos. `including: isActive ? .all : .none` garde la gesture toujours attachée (identité stable) mais l'éteint sur la carte de prévisualisation (`isActive == false`) plutôt que de conditionner sa présence — évite tout re-attachement de gesture quand une carte devient active. |
| **`MagnifyGesture` (iOS 17+) au lieu de `MagnificationGesture`** | Audit : `MagnificationGesture` est déprécié depuis iOS 17 (= cible du projet). `MagnifyGesture` a la même sémantique, le facteur étant porté par `value.magnification`. Comportement de zoom inchangé, plus d'avertissement de dépréciation. |
| **Zoom non-persistant entre cartes, mais persistant entre pincements sur la même carte** (`committedScale` réinitialisé dans `.task(id: asset.id)`, `gestureScale` en `@GestureState` séparé) | Le niveau de zoom doit survivre au relâchement des doigts (sinon « pincer pour zoomer » ne zoome jamais réellement, juste pendant le geste) mais pas changer de carte en carte (une vieille zoom level resterait incohérente sur une nouvelle photo). `@GestureState` réinitialise automatiquement le multiplicateur transitoire à chaque relâchement ; seul `committedScale` (persistant) doit être remis à 1 explicitement au changement d'asset. |
| **Zoom borné à ×1–×4, sans pan** | Le besoin exprimé est de zoomer pour vérifier un détail, pas de naviguer dans l'image comme dans Photos. Le zoom est centré (`.scaleEffect`, pas d'offset géré), borné pour rester lisible ; ajouter un pan demanderait de désambiguïser un drag à un doigt du geste de décision garder/supprimer porté par la carte — complexité non demandée. |
| **AppIcon généré : « S » Montserrat Bold blanc sur dégradé indigo→violet** (mêmes teintes que `AccentColor` clair/sombre), rendu en PNG 1024×1024 via `ImageRenderer` (script Swift ponctuel, pas de dépendance ajoutée au projet) | Le slot `AppIcon.appiconset` n'avait aucune image assignée. Une lettre seule sur fond dégradé reprend la palette de marque déjà en place (cohérent avec le choix du wordmark sans icône en page d'accueil) et reste lisible à très petite taille (Springboard, Réglages). PNG sans canal alpha (`CGImageAlphaInfo.noneSkipLast`) — exigence App Store pour l'icône d'app. |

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
- Permissions + chargement complet de la librairie, re-synchronisée
  silencieusement à chaque retour sur l'écran d'accueil (les assets supprimés
  par une session ne traînent plus en mémoire).
- 6 modes de tri (récent, ancien, aléatoire, photos, vidéos, taille décroissante).
- Pile de cartes swipe (geste + boutons), badges GARDER/SUPPRIMER.
- Photos **et** vidéos (miniature + durée + badge type).
- Lecture vidéo autoplay + boucle dans la carte, avec barre de scrub et pause
  automatique pendant un swipe (`AssetVideoPlayerView`). Son actif par défaut,
  avec bouton mute/unmute (coin haut-droit de la carte) dont le choix est
  mémorisé entre les vidéos et les sessions.
- Préchargement de la prochaine vidéo (`AVAsset`) pour un autoplay sans délai.
- **Annuler le dernier swipe** (`SwipeSessionViewModel.undo()` + petit bouton dans
  la rangée garder/supprimer, disposition façon Tinder, sur `SwipeDeck`) : revient
  sur la carte précédente en remettant à zéro la décision
  (retire l'asset de `pendingDeletion` ou décrémente `keptCount`), pour rattraper un
  mistap sur le mauvais bouton/sens de swipe. Un seul niveau d'historique (pas de pile
  multi-undo) — `decisionHistory: [Bool]` retient juste si la dernière décision était
  une suppression, pour savoir quoi annuler et de quel côté ré-animer la carte.
  Disponible uniquement pendant `.swiping` (le bouton disparaît avec l'écran une fois
  la file épuisée).
- **Pinch-to-zoom sur les photos** (`AssetImageView`, actif seulement sur la carte du
  dessus) : permet de vérifier un détail avant de décider, zoom ×1–×4 centré sans
  pan, remis à zéro à chaque changement de carte.
- Suppression groupée en fin de session + récap (nombre + espace libéré).
- **Flush des suppressions à la sortie anticipée** : quitter une session en cours
  (bouton retour custom de `SwipeSessionView`) avec des swipes gauche en attente
  ouvre une feuille « Supprimer N éléments / Quitter sans supprimer / Annuler ».
  « Supprimer » réutilise le `commitDeletions()` groupé (un seul prompt système),
  puis revient à l'accueil ; on ne perd donc plus les décisions de tri quand on
  s'arrête avant la fin de la file.
- **Reprise après force-quit** : le lot de suppressions est persisté au fil de l'eau
  (`PendingDeletionStore`, UserDefaults). Si l'app est tuée en cours de session (iOS
  interdit toute suppression silencieuse), l'accueil affiche au prochain lancement une
  bannière non bloquante « Session interrompue — N en attente » → « Supprimer » (commit
  groupé) ou « ✕ » (oubli). La bannière n'apparaît que pour une vraie interruption (le
  store est purgé à toute suppression réelle ou tout abandon explicite).
- Stockage réel de l'iPhone (libre/total + barre) affiché sous le compte
  Photos/Vidéos de l'écran d'accueil (`DeviceStorageService`), rafraîchi à
  chaque retour sur l'écran — donne une idée concrète de l'espace récupéré
  après une session de suppression.
- Tests unitaires (cible `SwipeCleanTests`, 18 tests) : `AssetSortingService`
  (8 — 6 modes + cas limites), `DeviceStorageInfo` (5 — `used`/`usedFraction`,
  division par zéro, `free > total`, disque plein) et `PendingDeletionStore`
  (5 — vide initial, ordre préservé, persistance inter-instances, purge, write vide).
- Identité visuelle propre (voir `AUDIT_UI_REDESIGN_BRIEF.md` pour l'audit qui l'a
  motivée) : accent violet-indigo, surfaces dédiées (light/dark), palette de couleurs
  par mode de tri, deux cartes « hero » mises en avant dans la grille de modes,
  badges/boutons restylés, micro-célébration en fin de session.

**Stabilité / production (durci) :**
- Mémoire bornée : fenêtre de cache miniatures glissante (`start`/`stopCaching`),
  cache `AVAsset` plafonné + purgé en fin de session.
- Préparation fluide : progress de `resolveFileSizes` throttlé (pas de flood du main actor).
- Ré-render limité : état de drag isolé dans `SwipeDeck` (l'entête ne se recalcule
  plus à chaque tick).
- Vidéo anti-crash : **cache d'`AVAsset` + `AVPlayerItem` neuf par player** (un item
  n'est jamais partagé entre deux `AVPlayer` → plus de crash sur like/undo), gardes
  `isFinite` (NaN → CoreGraphics), `setUpPlayer()` idempotent + annulable,
  `replaceCurrentItem(nil)` au teardown, fallback poster sur item `.failed`.
- Swipe ↔ vidéo : pause/reprise propre au franchissement de la zone morte.
- Cas limites gérés : asset non chargé (placeholder), vidéo corrompue (poster),
  swipe rapide (verrou `isAnimatingOut`), suppression annulée (message d'erreur).

**Évolutions prévues (non incluses) :**
- Undo multi-niveaux (historique au-delà du dernier swipe) et undo accessible depuis
  l'écran de récap (`SessionSummaryView`) si le dernier swipe a fini la file.
- Reprise de la **position** exacte dans le swipe (carte N, gardés…) : seules les
  *suppressions* en attente sont aujourd'hui persistées et re-proposées, pas l'avancée
  dans la file.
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
