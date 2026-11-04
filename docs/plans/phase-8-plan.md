# Plan — Phase 8 : Fenêtre de suivi de 60 s

> PRD parent : `PRD.md`
> Date : 2026-11-04

Après une réponse de Jarvis, toute phrase prononcée dans les 60 s est une commande, sans « Hey Jarvis ». Chaque tour réussi relance les 60 s ; « Hey Jarvis X » reste valable dans la fenêtre. Le micro reste coupé pendant que Jarvis parle (`setPaused`), `ConfirmationGate` ne change pas. Pas d'indicateur visuel/sonore (non demandé). Les brouillons `FollowUpWindow` / `wakeLoop` déjà présents dans l'arbre de travail n'ont jamais été compilés : point de départ à vérifier, pas un acquis.

## Tâches

### Vague 1
- [ ] **1. `FollowUpWindow` + `WakeRouter` (purs) + tests** — Fait quand : `swift test --filter "FollowUpWindowTests|WakeRouterTests"` passe, avec des tests pour : fenêtre fermée + phrase sans wake word → ignorée ; fenêtre ouverte + phrase sans wake word → commande ; fenêtre ouverte + « Hey Jarvis X » → commande `X` ; 59 s ouverte / 60 s fermée ; tour réussi relance les 60 s ; « Hey Jarvis » seul → attend la commande suivante.
  - Fichiers : `Sources/JarvisCore/FollowUpWindow.swift`, `Sources/JarvisCore/WakeRouter.swift`, `Tests/JarvisCoreTests/FollowUpWindowTests.swift`, `Tests/JarvisCoreTests/WakeRouterTests.swift`

### Vague 2 *(parallélisable entre elles, après la vague 1)*
- [ ] **2. Brancher `WakeRouter` dans `wakeLoop`** — Fait quand : `swift build` vert ; `matcher.match` n'apparaît plus dans `wakeLoop` ; la fenêtre s'ouvre après la fin de `respond` (parole terminée) ; un tour en erreur (`announce`) n'ouvre pas la fenêtre ; `setPaused(true)` toujours appelé avant la réflexion ; aucun diff sur `Confirmation.swift`.
  - Fichiers : `Sources/Jarvis/JarvisApp.swift`
- [ ] **3. Garde-fou anti-hallucination dans la fenêtre** — Fait quand : un test `WakeRouterTests` montre qu'une transcription vide ou uniquement ponctuation est ignorée fenêtre ouverte, et les tests de la tâche 1 restent verts.
  - Fichiers : `Sources/JarvisCore/WakeRouter.swift`, `Tests/JarvisCoreTests/WakeRouterTests.swift`

### Vague 3 *(après les vagues 1 et 2)*
- [ ] **4. Suite de tests complète** — Fait quand : `swift test` → 0 échec (132 tests avant + les nouveaux).
  - Fichiers : aucun
- [ ] **5. Scénario réel sur le Mac** — Fait quand, logs à l'appui : (a) « Hey Jarvis, quelle heure est-il ? » puis une question sans wake word dans les 60 s → réponse ; (b) silence > 60 s puis phrase sans wake word → ignorée ; (c) Jarvis ne se répond pas à lui-même pendant qu'il parle.
  - Fichiers : aucun
- [ ] **6. Doc** — Fait quand : le README explique la fenêtre de 60 s et `PRD.md` (§3 et §7) ajoute la Phase 8.
  - Fichiers : `README.md`, `PRD.md`

## Critère de phase complète

- [ ] Toutes les tâches 1 à 6 sont cochées (vagues 1 à 3 terminées)
- [ ] Après une réponse, je peux enchaîner pendant 60 s sans redire « Hey Jarvis », et le mode normal revient ensuite

## Prochaine étape

`/execute docs/plans/phase-8-plan.md`
