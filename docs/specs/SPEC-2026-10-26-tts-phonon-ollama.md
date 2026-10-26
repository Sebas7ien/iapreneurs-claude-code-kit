<!--
SPEC pour une évolution. Frozen après /execute. Cap ~80 lignes.
-->

# SPEC — TTS Phonon via Ollama

> **Version cible** : V3
> **Créé le** : 2026-10-26
> **Status** : draft

## Feature

Jarvis parle avec le modèle TTS local Phonon (Gradium), servi par Ollama via l'endpoint OpenAI-compatible `/v1/audio/speech`, au lieu d'`AVSpeechSynthesizer`. Si Ollama ou Phonon est indisponible, repli automatique sur la voix système (aucun silence). Répond à la réserve de la Phase 4 (« voix anglaise à améliorer », voix système en qualité compact) et à l'item Hors scope « TTS local premium ». La voix reste 100 % locale (PRD § 5).

**Critère de succès (1 ligne)** : sur 10 réponses FR/EN, début de la parole < 3 s après la fin du LLM, voix jugée meilleure que Samantha à l'écoute A/B, et repli sur la voix système OK quand Ollama est coupé (0 silence).

## Examples

- **EN** : « Mac, what's on my agenda? » → la réponse est lue avec Phonon, voix naturelle.
- **FR** : « Ouvre Safari » → confirmation parlée avec Phonon, en français.
- **Repli** : Ollama arrêté ou Phonon non téléchargé → la réponse est lue par la voix système, sans erreur bloquante.

## Documentation

- Annonce Ollama « Speech models » : `ollama run phonon "Hello from Ollama."`, voix via `--voice` (ex. `Hugh`), endpoint `/v1/audio/speech` (OpenAI-compatible). Requiert Ollama ≥ 0.40.11 ; installé ici : 0.40.10 (mise à jour nécessaire).
- Doc speech d'Ollama et page modèle `phonon` : à lire en tâche 1 (format audio renvoyé, liste des voix, langues FR/EN, streaming).
- `Sources/JarvisCore/Speaker.swift` : TTS actuel (AVSpeechSynthesizer) ; `VoiceSelector.swift`, `PracticeSettings.swift` : choix de voix et réglages.
- `Sources/JarvisCore/OllamaClient.swift` : client HTTP localhost:11434 existant, à réutiliser.
- `docs/plans/phase-4-bench.md` § Limites : constat voix peu claire.

## Considerations

- **Contrainte** : première tâche du plan = mettre à jour Ollama, `ollama pull phonon`, puis banc : latence, format audio, qualité FR et EN (écoute A/B vs voix système). Si FR indisponible ou latence > 3 s, revoir l'approche (Phonon EN seul, ou Kokoro).
- **Contrainte** : l'API renvoie de l'audio entier ; la lecture par phrase (`SentenceChunker`) doit rester fluide : enchaîner la synthèse de la phrase n+1 pendant la lecture de la phrase n.
- **Risque** : Phonon pris en charge sur macOS seulement pour l'instant (acceptable, app macOS).
- **Risque** : chargement du modèle à froid (premier appel lent) ; envisager un préchauffage au lancement.
- **Piège** : Ollama peut décharger Phonon/le LLM selon la RAM ; mesurer la cohabitation avec `gpt-oss:20b` (13 Go).
- **Contrainte** : `Speaker.speak(_:language:)` garde sa signature ; `stop()` doit aussi interrompre la lecture Phonon (barge-in).
- **Contrainte** : réglage de voix Phonon (FR/EN) dans le menu à côté des voix système ; mettre à jour README.
