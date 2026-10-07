# Phase 5 — Bench packaging

## Tâche 2 — glyphes de barre de menus

| État | Glyphe SF Symbols | Vérification |
|------|-------------------|--------------|
| idle | `moon.zzz` | observé dans la vraie barre de menus (`dist/Jarvis.app` lancée via `open`) |
| listening | `waveform` | symbole résolu par `NSImage(systemSymbolName:)` ; non capturé dans la barre |
| thinking | `ellipsis.circle` | inchangé |
| speaking | `speaker.wave.2.fill` | inchangé |

Limite : l'automatisation du clic sur le menu (« Simuler ») est refusée par macOS (osascript sans accès d'aide) ; seul l'état idle a été capturé en réel. À confirmer à l'œil en lançant « Simuler ».

## Tâches 4 et 6 — vérification manuelle (2026-10-07)

Déclaré par l'utilisateur : installation propre testée de bout en bout (reset TCC, `installer` du `.pkg`, lancement depuis /Applications, permissions, icône, modèle, wake word, « Lancer à la connexion » dans Réglages Système, états de l'icône via « Simuler »). Non observé directement par Claude.

Étape Gatekeeper utilisée (clic droit > Ouvrir ou `xattr`) : à préciser par l'utilisateur.
