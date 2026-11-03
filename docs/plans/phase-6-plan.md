# Plan — Phase 6 : Mot d'activation « Hey Jarvis » (V2)

> PRD parent : `PRD.md` · SPEC : `docs/specs/SPEC-2026-10-07-wakeword-mac.md` · ADR-002
> Date : 2026-10-07

## Décisions de cadrage

- Banc et mesure finale avec la **vraie voix de Seb** (micro du Mac), FR et EN. Les voix `say` ne servent qu'aux tests automatisés.
- **Révision 2026-11-02** : « Mac » (47 %) et « Lumino » (44 %) écartés par le banc ; retenu **« Hey Jarvis »** (95 % avec alias `Javis` et « Jarvis » seul). Voir `phase-6-bench.md`.
- Le matcher existant accepte déjà « Hey Jarvis » et `Javis` ; menu et README disent déjà « Jarvis ».
- Repli : si les faux positifs sont inacceptables, STOP et retour au PRD § 4 (moteur dédié).

## Tâches

- [x] **1. Banc de transcription avec la vraie voix** — banc `WakeWordBenchLiveTests`, `phase-6-bench.md` (4 bancs : Mac, Lumino, Hey Jarvis).
- [x] **2. Décision go/no-go** — GO avec « Hey Jarvis » (19/20), consigné dans `phase-6-bench.md`.
- [x] **3. Tests sur transcriptions réelles d'abord** — Fait quand : `WakeWordMatcherTests.swift` ajoute les transcriptions du banc n°4 (`Hey Jarvis!`, `Hey, Jarvis.`, `Hey Javis!`, `Jarvis`) → déclenchent avec la bonne commande ; `Peace.`, `Thank you.`, `Merci.`, `Hey Mike!`, `Marc arrive` → ne déclenchent pas ; les cas déjà présents restent. Les ajouts qui échouent sur le code actuel sont listés (sinon, dire qu'ils passent déjà).
- [x] **4. Ajuster `WakeWordMatcher.swift` si besoin** — Fait quand : les tests de la tâche 3 passent et `swift test` complet est vert ; aucun changement de code si les tests passaient déjà.
- [x] **5. Test live synthétique** — Fait quand : `WakePipelineLiveTests.swift` utilise « Hey Jarvis » et passe avec `JARVIS_LIVE_STT=1`.
- [x] **6. Mesure finale en conditions réelles** — Fait quand : `phase-6-bench.md` consigne ≥ 9/10 déclenchements sur « Hey Jarvis, quelle heure est-il ? » à voix normale (écoute active réelle, logs relevés par Claude) et 0 faux positif sur 2 min de bruit et de parole, dont des phrases qui citent « Jarvis » sans l'appeler. Seb fait les essais.

## Critère de phase complète

- [ ] Toutes les tâches 1 à 6 sont cochées
- [ ] ≥ 9/10 déclenchements et 0 faux positif sur 2 min
- [ ] Menu et README cohérents avec « Hey Jarvis »

## Prochaine étape

`/execute docs/plans/phase-6-plan.md`
