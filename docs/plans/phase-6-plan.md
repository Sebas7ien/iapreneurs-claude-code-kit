# Plan — Phase 6 : Mot d'activation « Mac » (V2)

> PRD parent : `PRD.md` · SPEC : `docs/specs/SPEC-2026-10-07-wakeword-mac.md` · ADR-002
> Date : 2026-10-07

## Décisions de cadrage

- Banc et mesure finale avec la **vraie voix de Seb** (micro du Mac), FR et EN. Les voix `say` ne servent qu'aux tests automatisés.
- Déclencheurs : « Mac » en 1er mot, ou précédé d'un préfixe « Hey » / « Dis » (« Hey Mac, … », « Dis Mac, … »). « Mac » plus loin dans la phrase est ignoré.
- Alias : uniquement ceux observés au banc, égalité stricte, pas de distance d'édition.
- Repli : si ≥ 9/10 est hors d'atteinte, STOP et retour au PRD § 4 (moteur dédié).

## Tâches

- [ ] **1. Banc de transcription avec la vraie voix** — Fait quand : un test live `WakeWordBenchLiveTests` (activé par `JARVIS_LIVE_STT=1`) enregistre au micro 10 essais FR (« Mac, quelle heure est-il ? ») et 10 EN (« Mac, what's on my agenda? ») plus des variantes « Hey Mac » et « Dis Mac », et `docs/plans/phase-6-bench.md` liste chaque transcription brute avec les variantes observées.
- [ ] **2. Décision go/no-go** (après 1) — Fait quand : `phase-6-bench.md` donne le taux de reconnaissance avec alias candidats, et conclut GO (≥ 9/10 atteignable) ou STOP (retour `/evoluer` vers un moteur dédié).
- [ ] **3. Tests unitaires d'abord** — Fait quand : `WakeWordMatcherTests.swift` couvre les cas ci-dessous et `swift test --filter WakeWordMatcherTests` échoue sur le code actuel. Déclenche : « Mac, ouvre Safari », « Hey Mac, … », « Dis Mac, … », alias retenus. Ne déclenche pas : « mon Mac est lent », « sur mon Mac, ouvre… », « Max arrive », « mat », « mag », « Jarvis ».
- [ ] **4. Réécrire `WakeWordMatcher.swift`** — Fait quand : mot « mac » + alias mesurés en égalité stricte, position 1er mot ou après préfixe Hey/Dis, les tests de la tâche 3 passent et `swift test` complet est vert.
- [ ] **5. Libellés, README et tests live** — Fait quand : le menu affiche « Écoute active (« Mac ») » (`JarvisApp.swift:427`), le README et `WakePipelineLiveTests.swift` sont adaptés, `grep -rn "« Jarvis »" Sources README.md` ne renvoie plus de mot d'activation, et le test live synthétique passe avec `JARVIS_LIVE_STT=1`.
- [ ] **6. Mesure finale en conditions réelles** — Fait quand : `phase-6-bench.md` consigne ≥ 9/10 déclenchements sur « Mac, quelle heure est-il ? » à voix normale, dont des essais « Hey Mac » / « Dis Mac », et 0 faux positif sur 2 min de bruit et de parole (dont des phrases pièges sur « Mac »). Seb fait les essais, Claude relève les logs.

## Critère de phase complète

- [ ] Toutes les tâches 1 à 6 sont cochées
- [ ] ≥ 9/10 déclenchements et 0 faux positif sur 2 min
- [ ] Aucune mention de « Jarvis » comme mot d'activation dans le menu et le README

## Prochaine étape

`/execute docs/plans/phase-6-plan.md`
