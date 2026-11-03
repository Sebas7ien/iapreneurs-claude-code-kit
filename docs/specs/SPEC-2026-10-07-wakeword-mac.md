<!-- frozen: 2026-11-03 -->
<!--
SPEC pour une évolution. Frozen après /execute. Cap ~80 lignes.
-->

# SPEC — Mot d'activation « Hey Jarvis »

> **Version cible** : V2
> **Créé le** : 2026-10-07
> **Status** : draft
> **Révision 2026-11-02** : le banc (docs/plans/phase-6-bench.md) écarte « Mac » (47 %) et « Lumino » (44 %) ; retenu : **« Hey Jarvis »** (95 % avec alias `Javis` et « Jarvis » seul). Le nom de fichier garde « mac » pour l'historique.

## Feature

Rendre l'écoute active fiable avec le mot d'activation « Hey Jarvis ». Seul, « Jarvis » était mal transcrit (« Service », « Quel âge », réserve de la Phase 4) ; le préfixe « Hey » donne à Whisper le contexte qui manquait. Usage perso, FR et EN.

**Critère de succès (1 ligne)** : sur 10 « Hey Jarvis, quelle heure est-il ? » à voix normale, ≥ 9 déclenchent l'écoute active, avec 0 faux positif sur 2 min de bruit ou de parole.

## Examples

- **FR** : « Hey Jarvis, ouvre Safari » → l'écoute active se déclenche, la commande « ouvre Safari » est exécutée.
- **EN** : « Hey Jarvis, what's on my agenda? » → déclenchement, réponse en anglais.
- **Non-déclenchement** : « je pensais que ce film parlait de Jarvis » ou une conversation qui cite Jarvis → aucune réaction.

## Documentation

- `Sources/JarvisCore/WakeWordMatcher.swift` : matcher actuel (alias + distance d'édition).
- `docs/plans/phase-4-bench.md` § Limites : constat « Jarvis » mal transcrit.
- `Tests/JarvisCoreTests/WakeWordMatcherTests.swift`, `WakePipelineLiveTests.swift` : tests existants à adapter.

## Considerations

- **Mesuré** : « Hey Jarvis » 15/20 exact, 18/20 avec l'alias `Javis`, 19/20 avec « Jarvis » seul accepté. Seul échec : `Peace.`.
- **Risque** : accepter « Jarvis » seul augmente les faux positifs ; position limitée aux premiers mots (règle existante) et mesure de faux positifs en tâche 6.
- **Existant** : `WakeWordMatcher` accepte déjà « Hey Jarvis » et `Javis` (distance d'édition ≤ 1). Le code change peu ; la valeur de la phase est la mesure et les tests sur transcriptions réelles.
- **Repli** : si les faux positifs sont inacceptables en tâche 6, revenir au PRD § 4 (moteur wake word dédié).
- Menu et README disent déjà « Jarvis » : pas de changement de libellé.
