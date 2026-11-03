# Plan — Phase 7 : TTS Phonon via Ollama (V3)

> PRD parent : `PRD.md` · SPEC : `docs/specs/SPEC-2026-10-26-tts-phonon-ollama.md`
> Date : 2026-11-03

Architecture (révisée après le banc de la tâche 1) : **Phonon pour l'anglais seulement**, voix `Elodie-Rose` (modèle `phonon`). Le français reste sur la voix système **Aurélie (Enhanced)** : les modèles `phonon:fr` / `multilingual` n'ont que la voix `default`, jugée trop peu naturelle. `PhononClient` (JarvisCore) → `POST localhost:11434/v1/audio/speech` (réponse WAV 24 kHz mono). `Speaker` joue l'audio (AVAudioPlayer) pour `en` et retombe sur AVSpeechSynthesizer à la moindre erreur. Signature `speak(_:language:)` inchangée.

## Tâches

### Vague 1
- [x] **1. Prérequis et banc Phonon** — Fait quand : `ollama --version` ≥ 0.40.11, `ollama list` montre `phonon`, et `docs/plans/phase-7-bench.md` consigne format audio, voix, latence à froid et à chaud, qualité FR. *(Fait : Ollama 0.40.14, `phonon` + `phonon:fr` + `phonon:multilingual` installés, voir le bench. Décision utilisateur : EN = Phonon `Elodie-Rose`, FR = voix système Aurélie Enhanced.)*
  - Fichiers : `docs/plans/phase-7-bench.md`

### Vague 2 *(après la vague 1)*
- [x] **2. PhononClient** — Fait quand : `PhononClient.speech(text:voice:)` construit le POST (modèle `phonon`, entrée, voix, `response_format` `wav`) et renvoie les `Data` audio ; réponse non-200, timeout et corps vide lèvent chacun une erreur typée ; `PhononClientTests` passent avec une `URLSession` simulée.
  - Fichiers : `Sources/JarvisCore/PhononClient.swift`, `Tests/JarvisCoreTests/PhononClientTests.swift`
- [x] **3. PhononSettings** — Fait quand : `PhononSettings` expose l'activation (activée par défaut), le modèle (`phonon`) et la voix anglaise (`Elodie-Rose` par défaut), sans réglage de voix française ; `PhononSettingsTests` passent.
  - Fichiers : `Sources/JarvisCore/PhononSettings.swift`, `Tests/JarvisCoreTests/PhononSettingsTests.swift`

### Vague 3 *(après la vague 2)*
- [x] **4. Speaker : lecture Phonon avec repli** — Fait quand : `Speaker.speak` tente Phonon **uniquement pour la langue `en`** (le français passe directement par la voix système), joue l'audio et rend la main à la fin ; toute erreur Phonon (Ollama coupé, modèle absent, audio illisible) relance la même phrase en voix système, sans silence ni crash ; `stop()` coupe aussi la lecture Phonon ; la décision Phonon/repli est testée dans `SpeakerFallbackTests` avec des fakes — après tâches 2, 3
  - Fichiers : `Sources/JarvisCore/Speaker.swift`, `Tests/JarvisCoreTests/SpeakerFallbackTests.swift`
- [x] **5. Menu : interrupteur Phonon et voix française Aurélie** — Fait quand : le menu a un interrupteur « Voix Phonon (anglais) » qui écrit `PhononSettings` ; la voix française sélectionnée dans le menu de voix existant est Aurélie (Enhanced) (`com.apple.voice.enhanced.fr-FR.Aurelie`), car `VoiceSelector` choisirait sinon Audrey à qualité égale (ordre d'identifiant) ; `swift build` passe et le menu est vu dans l'app lancée — après tâche 3
  - Fichiers : `Sources/Jarvis/JarvisApp.swift`

### Vague 4 *(après la vague 3)*
- [x] **6. Enchaînement des phrases et préchauffage** — Fait quand : pendant la lecture de la phrase n, la synthèse de la phrase n+1 est lancée, écart entre phrases < 0,5 s mesuré dans le banc ; un appel de préchauffage de `phonon` au lancement évite la latence du premier appel à froid (3,1 s mesurée) ; `stop()` annule les synthèses en attente ; `swift test` passe — après tâches 4, 5
  - Fichiers : `Sources/JarvisCore/Speaker.swift`, `Sources/Jarvis/JarvisApp.swift`
- [x] **7. Banc live et README** — Fait quand : `PhononLiveTests` (ignoré par défaut, activé par variable d'environnement, comme `WakePipelineLiveTests`) mesure la latence de 10 phrases EN (le FR passe par la voix système) et la consigne dans `phase-7-bench.md` ; le README documente Ollama ≥ 0.40.11, `ollama pull phonon` et le repli — après tâche 4
  - Fichiers : `Tests/JarvisCoreTests/PhononLiveTests.swift`, `README.md`, `docs/plans/phase-7-bench.md`

## Critère de phase complète

- [x] Toutes les tâches 1 à 7 sont cochées (vagues 1 à 4 terminées)
- [x] 10 réponses FR/EN : début de la parole < 3 s après la fin du LLM, EN Elodie-Rose meilleure que Samantha et FR Aurélie meilleure que la voix précédente, à l'écoute A/B (par l'utilisateur), Ollama coupé = 0 silence (repli vérifié)
- [x] `swift test` : 0 échec

## Prochaine étape

`/execute docs/plans/phase-7-plan.md`

## Validation Phase 7

### Méthode utilisée
- C : tests automatiques et bancs live sur Ollama local, vérification manuelle par l'utilisateur (menu, écoute A/B, réponses réelles).

### Tests réalisés
- [x] `swift test` : 156 tests, 0 échec, 13 ignorés (bancs live)
- [x] Latence Phonon à chaud, 10 phrases EN : 0,049 à 0,070 s
- [x] Écart entre phrases enchaînées : ~0,15 ms (< 0,5 s)
- [x] Repli Ollama injoignable : voix système, pas de silence
- [x] Passe sécurité : WARN, mineurs seulement
- [x] Menu, écoute A/B et début de la parole < 3 s : vérifiés par l'utilisateur

### Verdict
- **✅ OK**
