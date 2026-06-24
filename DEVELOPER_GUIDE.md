# DEVELOPER_GUIDE — SwipeClean

> Guide **ultra débutant**. Objectif : ouvrir le projet, le lancer sur simulateur,
> puis sur un vrai iPhone, et savoir débloquer les erreurs courantes — même si
> c'est ta **première app iOS**.
>
> Aucune ligne de code à écrire pour lancer l'app : tout est déjà prêt.

---

## 0. Ce qu'il te faut

| Élément | Détail |
| ------- | ------ |
| Un Mac | macOS récent |
| **Xcode 16 ou plus** | ⚠️ obligatoire (le projet utilise un format récent). Installé : **Xcode 26.5**. |
| (Optionnel) un iPhone | iOS 17 minimum, + son câble |
| (Optionnel) Compte Apple gratuit | pour tester sur ton iPhone |

### Installer Xcode

1. Ouvre le **Mac App Store**.
2. Cherche **Xcode** → **Installer** (c'est gros, ~10–15 Go, prévois du temps).
3. Lance Xcode une fois ; accepte la licence si demandé.
4. Vérifie dans un terminal :
   ```bash
   xcodebuild -version
   ```
   Tu dois voir `Xcode 16.x` ou plus.

---

## 1. Ouvrir le projet dans Xcode

1. Dans le Finder, va dans le dossier `SwipeClean`.
2. Double-clique sur **`SwipeClean.xcodeproj`** (icône bleue).
   > ⚠️ Ouvre le `.xcodeproj`, **pas** un fichier `.swift` tout seul.
3. Xcode s'ouvre. À gauche, le **navigateur de projet** (icône dossier 📁) montre
   l'arborescence : `App`, `Models`, `Services`, `ViewModels`, `Views`, `Resources`.

### Repères visuels dans Xcode

- **En haut à gauche** : le bouton ▶️ (Run) et ⏹️ (Stop).
- **À côté** : `SwipeClean` (le schéma) puis le **device cible** (ex. « iPhone 17 Pro »).
  Clique dessus pour changer de simulateur ou choisir ton iPhone.
- **Panneau de gauche** : navigateur de fichiers.
- **Panneau du bas** : la console (logs, erreurs) — apparaît au lancement.

---

## 2. Lancer sur le simulateur (le plus simple)

1. En haut, à droite de `SwipeClean`, clique sur le nom du device.
2. Choisis un simulateur, par ex. **iPhone 17 Pro** (ou n'importe quel iPhone).
3. Appuie sur **▶️** (ou clavier **⌘R**).
4. Première fois : la compilation prend 1–2 minutes. Le simulateur s'ouvre tout seul.
5. L'app démarre sur l'écran **« Choisissez un mode de tri »**.

### ⚠️ Le simulateur n'a presque pas de photos

C'est normal. Deux options :

- **Ajouter des photos au simulateur** : fais glisser des images depuis le Finder
  **sur la fenêtre du simulateur** → elles arrivent dans l'app Photos simulée.
- Ou teste directement sur un **vrai iPhone** (section 4) pour une vraie photothèque.

> Sans photos, l'app affiche « Aucun média » : c'est le comportement attendu.

### Autoriser l'accès aux photos (popup)

Au premier lancement, iOS demande l'accès à tes photos :

- Choisis **« Autoriser l'accès à toutes les photos »** (recommandé pour trier).
- Si tu refuses, l'app affiche un écran « Accès refusé » avec un bouton
  **Ouvrir les Réglages**.

---

## 3. Utiliser l'app (parcours normal)

1. **Écran d'accueil** : un résumé (nb de photos / vidéos) + 6 modes de tri.
2. Tape un mode (ex. **Plus récent**).
3. **Écran de swipe** :
   - Glisse la carte **vers la droite** = **GARDER** (badge vert).
   - Glisse **vers la gauche** = **SUPPRIMER** (badge rouge).
   - Ou utilise les **boutons** ❤️ (garder) / 🗑️ (supprimer) en bas.
4. En haut : la **progression** (`12 / 240`) et le compteur d'éléments à supprimer
   + l'**espace qui sera libéré**.
5. À la fin : un **récap**. Le bouton rouge **« Supprimer N éléments »** déclenche la
   **confirmation système** d'iOS, puis déplace les éléments dans
   **« Récemment supprimés »** (récupérables 30 jours).

> 🔒 Rien n'est supprimé tant que tu n'as pas validé le bouton final **et** la
> pop-up iOS. Swiper à gauche **marque** seulement.

### Cartes vidéo

Quand la carte du dessus est une **vidéo**, elle démarre automatiquement (son
actif, pas de bouton play) et boucle en fin de lecture. Une fine barre claire en
bas de la carte (au-dessus de la date) indique la progression :

- **Glisse sur la barre** (pas sur le reste de la carte) pour avancer/reculer
  dans la vidéo — la lecture se met en pause pendant que tu fais glisser ton
  doigt, puis reprend où tu as relâché.
- Dès que tu commences à **swiper la carte** (gauche/droite), la vidéo se met en
  pause proprement ; si tu annules le swipe (relâche sans dépasser le seuil), la
  lecture reprend automatiquement.
- La carte suivante (aperçu derrière, légèrement réduit) reste sur son image
  fixe — seule la carte du dessus joue du son/de la vidéo.
- Une icône 🔊 / 🔇 en **haut à droite** de la carte coupe/réactive le son. Ton
  choix est mémorisé : la vidéo suivante (et les prochaines sessions) reprend le
  même réglage.

> ℹ️ Le simulateur n'a presque pas de vidéos par défaut : ajoute-en via
> glisser-déposer comme pour les photos (section 2), ou teste sur un vrai
> iPhone.

---

## 4. Lancer sur un vrai iPhone (iPhone 15 Pro Max, etc.)

C'est ici qu'on a une vraie photothèque à trier.

### 4.1 Connecter et faire confiance

1. Branche l'iPhone au Mac avec le câble.
2. Sur l'iPhone : « Faire confiance à cet ordinateur ? » → **Faire confiance** + code.
3. Active le **Mode Développeur** sur l'iPhone (iOS 16+) :
   **Réglages → Confidentialité et sécurité → Mode développeur → Activer** → redémarrer.

### 4.2 Configurer la signature (compte Apple gratuit)

1. Dans Xcode, sélectionne le projet **SwipeClean** (tout en haut du navigateur, icône bleue).
2. Onglet **Signing & Capabilities**.
3. Coche **Automatically manage signing**.
4. **Team** : choisis ton compte (ou **Add an Account…** → connecte-toi avec ton Apple ID).
5. Si Xcode râle sur le **Bundle Identifier** (`com.swipeclean.app` déjà pris) :
   change-le pour un identifiant unique, par ex. `com.tonnom.swipeclean`.

### 4.3 Lancer

1. En haut, sélectionne **ton iPhone** dans la liste des devices (au lieu d'un simulateur).
2. **▶️** (⌘R).
3. Premier lancement : l'app est installée mais iOS bloque une app « développeur non
   vérifié ». Sur l'iPhone :
   **Réglages → Général → VPN et gestion de l'appareil → [ton Apple ID] → Faire confiance**.
4. Relance l'app depuis l'écran d'accueil de l'iPhone (ou ⌘R à nouveau).
5. Autorise l'accès aux photos → tu peux trier ta vraie photothèque.

> ℹ️ Avec un **compte gratuit**, l'app expire au bout de **7 jours** (il faut
> relancer depuis Xcode). Un compte **Apple Developer payant** lève cette limite.

---

## 5. Débogage : guide des erreurs courantes

### « Signing for "SwipeClean" requires a development team »
→ Section 4.2 : choisis une **Team** dans *Signing & Capabilities*.

### « Failed to register bundle identifier » / Bundle ID déjà utilisé
→ Change le **Bundle Identifier** en quelque chose d'unique : `com.tonnom.swipeclean`.

### L'app affiche « Aucun média »
→ Le device n'a pas de photos. Ajoute des images (simulateur : glisser-déposer) ou
teste sur un vrai iPhone.

### L'app affiche « Accès aux photos refusé »
→ Tu as refusé la permission. Tape **Ouvrir les Réglages** → autorise **Toutes les photos**.
Sur l'iPhone : **Réglages → SwipeClean → Photos → Toutes les photos**.

### Les miniatures restent en chargement (rond qui tourne)
→ Normal quelques instants sur une grosse librairie / iCloud. Si la photo est dans
iCloud non téléchargée, le chargement réseau est autorisé mais peut être lent.

### Une vidéo ne démarre pas / reste sur l'image fixe
→ Vérifie que c'est bien la **carte du dessus** (la carte derrière ne joue jamais).
Si la vidéo est dans iCloud non téléchargée, le chargement réseau est autorisé
mais peut prendre quelques secondes — comme pour les photos.

### Glisser sur la barre de progression déclenche un swipe au lieu de scruber
→ Vérifie que ton doigt part bien **depuis la fine barre claire** en bas de la
carte (pas du reste de la carte). Si ça persiste, regarde `AssetVideoPlayerView.swift`
(`.highPriorityGesture` sur la barre) — la zone de capture du geste a peut-être
besoin d'être agrandie pour ton écran.

### « Untrusted Developer » sur l'iPhone
→ Section 4.3, étape 3 : **Réglages → Général → VPN et gestion de l'appareil → Faire confiance**.

### « This app cannot be installed because its integrity could not be verified » / app expirée
→ Compte gratuit : l'app expire après 7 jours. Relance depuis Xcode (⌘R).

### Build qui échoue après avoir ajouté un fichier
→ Pas besoin de toucher au projet : le dossier `SwipeClean/` est **synchronisé**,
tout `.swift` ajouté dedans est compilé automatiquement. Fais **⌘B** (Build) à nouveau.

### Xcode trop ancien (« unsupported project format » / erreurs bizarres au chargement)
→ Le projet exige **Xcode 16+**. Mets Xcode à jour via le Mac App Store.

### Tout réinitialiser quand ça part en vrille
1. Menu **Product → Clean Build Folder** (⇧⌘K).
2. Ferme Xcode, supprime le dossier de cache si besoin :
   `~/Library/Developer/Xcode/DerivedData`.
3. Rouvre et relance (⌘R).

---

## 6. Lancer les tests

Dans Xcode : **⌘U** (Product → Test). Le résultat s'affiche à gauche (onglet test,
losanges verts = OK).

En terminal :

```bash
xcodebuild -project SwipeClean.xcodeproj -scheme SwipeClean \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

Les tests (`SwipeCleanTests/AssetSortingServiceTests.swift`) vérifient la logique de
tri sans toucher à tes vraies photos. Tu dois voir `** TEST SUCCEEDED **`.

---

## 7. Commandes terminal utiles (optionnel)

```bash
# Vérifier que le projet compile (sans ouvrir Xcode)
xcodebuild -project SwipeClean.xcodeproj -scheme SwipeClean \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build

# Lister les simulateurs disponibles
xcrun simctl list devices available

# Voir quel simulateur est déjà démarré
xcrun simctl list devices booted

# Ajouter des photos de test au simulateur (depuis un dossier d'images)
xcrun simctl addmedia booted /chemin/vers/mes/images/*.png

# Nettoyer le build
xcodebuild -project SwipeClean.xcodeproj -scheme SwipeClean clean
```

### Retester l'app sans ouvrir Xcode

Si un simulateur est **déjà démarré** (visible avec `xcrun simctl list devices
booted`), pas besoin d'ouvrir Xcode pour revoir tes changements : build, install
et lancement se font en trois commandes terminal.

```bash
# 1. Build — xcodebuild veut un nom ou un id de simulateur explicite
#    (même si c'est celui déjà démarré)
xcodebuild -project SwipeClean.xcodeproj -scheme SwipeClean \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build

# 2. Installer le .app frais sur le simulateur démarré
APP_PATH=$(find ~/Library/Developer/Xcode/DerivedData/SwipeClean-*/Build/Products/Debug-iphonesimulator \
  -maxdepth 1 -name "*.app")
xcrun simctl install booted "$APP_PATH"

# 3. Lancer (ou relancer) l'app
xcrun simctl launch booted com.swipeclean.app
```

> ℹ️ `booted` cible automatiquement le simulateur déjà ouvert — inutile de
> connaître son UDID. Si l'app était déjà ouverte, `simctl install` la
> remplace par la version fraîchement compilée ; relance-la avec `simctl
> launch` (ou tape directement sur son icône dans le simulateur).

---

## 8. Où est quoi ? (pour modifier le code plus tard)

| Tu veux… | Va dans… |
| -------- | -------- |
| Changer l'écran d'accueil / les modes | `Views/ModeSelectorView.swift` + `Models/SortMode.swift` |
| Modifier le geste de swipe / la pile | `Views/SwipeSessionView.swift` |
| Changer l'apparence d'une carte | `Views/Components/SwipeCardView.swift` |
| Modifier la lecture vidéo (autoplay, boucle, scrub, pause sur swipe) | `Views/Components/AssetVideoPlayerView.swift` |
| Toucher à l'accès Photos / suppression / chargement vidéo | `Services/PhotoLibraryService.swift` |
| Modifier la logique de tri | `Services/AssetSortingService.swift` |
| Logique d'une session (garder/supprimer) | `ViewModels/SwipeSessionViewModel.swift` |
| Ajouter/modifier des tests | `SwipeCleanTests/AssetSortingServiceTests.swift` |

---

## 9. Tester toutes les fonctionnalités (checklist manuelle)

> Le mieux : un **vrai iPhone** avec des photos **et** des vidéos. Sur simulateur,
> ajoute d'abord des médias (voir 9.0), puis déroule la checklist.

### 9.0 Préparer un simulateur avec photos + vidéos

```bash
# Démarre un simulateur
xcrun simctl boot "iPhone 17 Pro"

# Ajoute des photos ET au moins une vidéo (Photos accepte .jpg/.png/.mov/.mp4)
xcrun simctl addmedia booted ~/Images/*.jpg ~/Films/clip.mov
```

> 💡 Pas de vidéo sous la main ? Enregistre 3 s d'écran (⌘ + une capture vidéo),
> ou exporte un court `.mov` depuis Photos sur Mac, puis `addmedia`.

### 9.1 Checklist

| Fonctionnalité | Comment tester | Résultat attendu |
| -------------- | -------------- | ---------------- |
| **Permission accordée** | 1er lancement → « Autoriser l'accès complet » | Écran d'accueil avec le compte photos / vidéos |
| **Permission refusée** | 1er lancement → refuser (ou Réglages → SwipeClean → Aucun) | Écran « Accès aux photos refusé » + bouton **Ouvrir les Réglages** |
| **Photothèque vide** | Simulateur neuf sans média, accès accordé | Écran « Aucun média » |
| **Accès limité** | Réglages → SwipeClean → Photos → **Photos sélectionnées** | L'app ne trie que la sélection, sans crash |
| **6 modes de tri** | Tape chaque mode | Récent/Ancien/Aléatoire/Photos/Vidéos/Taille → file ordonnée cohérente |
| **Mode Taille** | Tape **Taille décroissante** | Étape « Calcul des tailles… X % » fluide, puis cartes des plus lourdes aux plus légères |
| **Swipe geste** | Glisse une carte droite / gauche | Badge **GARDER** (vert) / **SUPPRIMER** (rouge) qui s'intensifie, la carte part |
| **Swipe annulé** | Glisse un peu puis relâche avant le seuil | La carte revient au centre (ressort) |
| **Boutons** | Tape ❤️ / 🗑️ en bas | Même effet que le swipe |
| **Progression** | Pendant le tri | Compteur `n / total` + barre + (si suppressions) « k · espace » en rouge |
| **Vidéo autoplay** | Arrive sur une carte vidéo | Lecture auto, en boucle, son actif par défaut |
| **Mute** | Tape 🔊/🔇 (haut-droit) | Coupe/réactive le son ; le choix tient sur la vidéo suivante et au prochain lancement |
| **Scrub** | Glisse **sur la fine barre** en bas | Pause pendant le glissé, reprise au point relâché (pas de swipe déclenché) |
| **Pause sur swipe** | Commence à swiper une carte vidéo | La vidéo se met en pause ; annule le swipe → elle reprend |
| **Carte suivante** | Regarde la carte derrière | Reste sur l'image fixe (aucun son/lecture en double) |
| **Récap fin de session** | Trie jusqu'au bout | Écran récap : Gardés / À supprimer |
| **Suppression groupée** | Récap → « Supprimer N éléments » | **Une seule** pop-up système, puis « Nettoyage terminé ! » |
| **Tout garder** | Récap → « Tout garder » | Retour à l'accueil, rien de supprimé |
| **Annuler la pop-up** | Récap → Supprimer → **Annuler** dans la pop-up iOS | Message « La suppression a été annulée ou a échoué. », rien de supprimé |

---

## 10. Reproduire / valider les cas limites

Ces scénarios couvrent les bugs durcis pour la stabilité. Pour chacun : **résultat
attendu = aucun crash**.

### Swipe pendant la lecture vidéo
1. Arrive sur une carte vidéo (lecture en cours).
2. Commence à glisser lentement vers la gauche **sans** atteindre le seuil.
   → La vidéo se met en pause dès que tu dépasses ~4 pt.
3. Relâche → le swipe s'annule → **la vidéo reprend** exactement.
4. Recommence mais dépasse le seuil → la carte part, la **suivante** démarre.

### Suppression rapide multiple
- Tape 🗑️ (ou swipe gauche) **très vite**, plusieurs fois d'affilée.
  → Les cartes partent **une par une** (l'entrée est verrouillée pendant l'animation,
  `isAnimatingOut`), le compteur s'incrémente sans doublon, aucune carte sautée.
- Va jusqu'au récap → **un seul** lot de suppression à la fin.

### Asset non chargé / miniature indisponible
- Sur un **vrai iPhone**, prends une photo **iCloud** non téléchargée, active le
  **mode Avion**, lance un tri.
  → Si le chargement échoue, la carte affiche **« Aperçu indisponible »** (au lieu
  d'un spinner infini) et reste swipable.
- Astuce réseau : **Réglages → Développeur → Network Link Conditioner** (profil
  « 100% Loss ») simule l'échec sans couper tout le réseau.

### Vidéo corrompue ou illisible
- Difficile à forcer proprement (Photos valide à l'import). Le plus réaliste :
  vidéo **iCloud non téléchargée** + réseau coupé (mode Avion / 100% Loss).
  → Le player reçoit un item dont le `status` passe à `.failed` ; l'app **retombe
  sur le poster** (image fixe) au lieu d'une carte noire, et la décision
  garder/supprimer reste possible.
- Vérifie dans la console Xcode qu'il **n'y a pas** d'exception
  `AVFoundationErrorDomain` non gérée qui ferait planter l'app.

### Valeurs temporelles aberrantes (NaN)
- Concerne surtout les vidéos très courtes / instables. Vérifie qu'aucun message
  `Error: this application... invalid numeric value (NaN, or not-a-number) to
  CoreGraphics API` n'apparaît dans la console pendant la lecture/le scrub : les
  gardes `isFinite` (dans `AssetVideoPlayerView`) doivent l'empêcher.

### Quitter une session en cours
- Pendant le tri, tape **< Retour**.
  → Pas de crash ; en revenant, une nouvelle session repart proprement (le cache
  vidéo et les miniatures sont libérés via `endSession()`).

---

## 11. Clean build Xcode (quand la compilation déraille)

À faire si tu vois des erreurs incohérentes, des fichiers « fantômes », ou après un
gros changement :

1. **Product → Clean Build Folder** (**⇧⌘K**).
2. Si ça persiste, supprime les caches dérivés :
   ```bash
   rm -rf ~/Library/Developer/Xcode/DerivedData/SwipeClean-*
   ```
3. Ferme puis rouvre Xcode, relance **⌘B** (build) ou **⌘R** (run).

En terminal (sans Xcode) :

```bash
# Nettoyer puis rebuild
xcodebuild -project SwipeClean.xcodeproj -scheme SwipeClean clean
xcodebuild -project SwipeClean.xcodeproj -scheme SwipeClean \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build
```

> ℹ️ Le dossier `SwipeClean/` étant **synchronisé**, un fichier `.swift` ajouté est
> compilé automatiquement — pas besoin de toucher au `.pbxproj`. Si un nouveau
> fichier n'est « pas vu », un **⇧⌘K** puis rebuild suffit presque toujours.

---

## 12. Réinitialiser le simulateur iOS

Utile pour repartir d'une photothèque propre, re-tester la **1ʳᵉ** pop-up de
permission, ou débloquer un simulateur corrompu.

### Effacer contenu & réglages (UI)
Simulateur → menu **Device → Erase All Content and Settings…** (efface photos,
réglages, apps, permissions).

### En terminal

```bash
# Éteindre tous les simulateurs
xcrun simctl shutdown all

# Effacer UN simulateur (repart à zéro : ni photos, ni permissions, ni app)
xcrun simctl erase "iPhone 17 Pro"

# …ou TOUS d'un coup
xcrun simctl erase all
```

### Réinitialiser **uniquement** la permission photos (sans tout effacer)

```bash
# Repasse l'accès photos à « non déterminé » → la pop-up réapparaîtra
xcrun simctl privacy booted reset photos com.swipeclean.app

# (ou accorder directement, selon la version d'iOS du simulateur)
xcrun simctl privacy booted grant photos com.swipeclean.app
```

> ⚠️ Sur certaines versions du simulateur, `grant photos` ne suffit pas et la
> **pop-up système** s'affiche quand même au lancement : choisis alors
> **« Autoriser l'accès complet »** à la main. C'est attendu.

> 🔁 Après un `erase`, le simulateur n'a **plus de photos** : ré-ajoute des médias
> avec `xcrun simctl addmedia` (voir 9.0) avant de retester le tri.

---

> 📌 **Après toute modification**, mets à jour `claude.md` **et** ce
> `DEVELOPER_GUIDE.md` (règle d'auto-maintenance du projet).
