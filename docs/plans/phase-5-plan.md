# Plan — Phase 5 : Packaging

> PRD parent : `PRD.md`
> Date : 2026-10-07

## Décisions de cadrage

- Signature ad-hoc. Les permissions TCC peuvent être redemandées après un rebuild : accepté.
- Modèle Whisper téléchargé au 1er lancement, pas embarqué.
- App `LSUIElement` (pas d'icône Dock). L'item « Quitter » existe déjà.
- `.pkg` non notarisé, installe `Jarvis.app` dans /Applications.
- Test d'installation sur le même compte : `installer`, `tccutil reset`, suppression de l'entrée Keychain de test, lancement depuis /Applications.
- Icônes : icône d'app `.icns` + glyphes de barre de menus distincts de `mic.fill`/`mic.slash` (évite la confusion avec le témoin micro du système). Aucune nouvelle dépendance.
- Hors plan : réserve Phase 4 (mot d'activation « Jarvis » mal transcrit, voix anglaise).

## Tâches

- [x] **1. Info.plist complet** — Fait quand : `Sources/Jarvis/Info.plist` contient `CFBundleExecutable=Jarvis`, `CFBundlePackageType=APPL`, `CFBundleShortVersionString`, `CFBundleVersion`, `LSUIElement=true`, `LSMinimumSystemVersion=14.0` et `CFBundleIconFile=AppIcon` ; `plutil -lint` passe ; `swift build` passe toujours.
- [x] **2. Icônes** — Fait quand : `scripts/make-icon.swift` génère `AppIcon.icns` (via `iconutil`, toutes tailles) ; les 4 états de la barre de menus utilisent des glyphes distincts de `mic.fill`/`mic.slash` ; `swift build` passe ; capture de la barre de menus pour chaque état consignée dans le bench.
- [x] **3. Script `scripts/build-app.sh`** — Fait quand : il produit `dist/Jarvis.app` (binaire release dans `Contents/MacOS`, Info.plist et icône dans `Contents/Resources`), signé ad-hoc ; `codesign --verify --deep --strict dist/Jarvis.app` retourne 0 ; `open dist/Jarvis.app` lance l'app et l'icône apparaît dans la barre de menus.
- [x] **4. Lancement à la connexion** — Fait quand : un item de menu « Lancer à la connexion » (cochable) appelle `SMAppService.mainApp` register/unregister et reflète l'état réel à la réouverture du menu ; un test couvre la logique d'état derrière un protocole injectable ; vérifié dans Réglages Système > Éléments de connexion.
- [x] **5. Script `scripts/build-pkg.sh`** — Fait quand : il enchaîne `build-app.sh` puis `pkgbuild --install-location /Applications` (+ `productbuild`) pour produire `dist/Jarvis-<version>.pkg` ; `pkgutil --payload-files` liste `Jarvis.app` ; le script sort en code ≠ 0 avec un message si `swift build` ou `codesign` échoue.
- [x] **6. Installation propre** — Fait quand : après `tccutil reset` (Microphone, Calendar, Reminders) pour `local.jarvis-anglais`, suppression de l'entrée Keychain de test et de l'ancienne app, `sudo installer -pkg dist/Jarvis-*.pkg -target /` place `/Applications/Jarvis.app` ; lancée via `open /Applications/Jarvis.app`, l'app demande le micro, affiche l'icône, charge/télécharge le modèle et le wake word répond ; l'étape Gatekeeper (clic droit > Ouvrir ou `xattr`) est consignée dans `docs/plans/phase-5-bench.md`.
- [x] **7. Documentation d'installation** — Fait quand : `README.md` décrit en moins de 15 lignes build (`scripts/build-pkg.sh`), installation, contournement Gatekeeper, permissions à accorder et téléchargement du modèle au 1er lancement ; `STRUCTURE.md` mentionne les scripts de packaging.

## Critère de phase complète

- [x] Toutes les tâches 1 à 7 sont cochées
- [x] `swift test` : 0 échec
- [x] Le `.pkg` produit une app lançable depuis Applications, sans terminal (critère de succès du PRD)

## Prochaine étape

`/execute docs/plans/phase-5-plan.md`

## Validation Phase 5

- Méthode : C (tests automatisés + scripts par Claude, installation manuelle par l'utilisateur)
- `swift test` 126 tests, 0 échec ; `codesign --verify` 0 ; `.pkg` produit et listé ; échec propre si `codesign` casse
- Installation propre, permissions, icône, modèle, wake word, élément de connexion : déclarés par l'utilisateur
- Verdict : **✅ OK**
