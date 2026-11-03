# Plan — Phase 7 : TTS Phonon via Ollama (V3)

> PRD parent : `PRD.md` · SPEC : `docs/specs/SPEC-2026-10-26-tts-phonon-ollama.md`
> Date : 2026-11-03

Architecture : `PhononClient` (JarvisCore) → `POST localhost:11434/v1/audio/speech`. `Speaker` joue l'audio (AVAudioPlayer) et retombe sur AVSpeechSynthesizer à la moindre erreur. Signature `speak(_:language:)` inchangée. Voix FR/EN réglables dans le menu.

## Tâches

### Vague 1
- [ ] **1. Prérequis et banc Phonon** — Fait quand : `ollama --version` ≥ 0.40.11 (mise à jour faite par l'utilisateur), `ollama list` montre `phonon`, et `docs/plans/phase-7-bench.md` consigne, mesurés par curl sur `/v1/audio/speech` : format audio renvoyé, noms de voix, latence sur une phrase courte à froid et à chaud, FR intelligible ou non. Si FR absent ou latence > 3 s : stop, retour au SPEC.
  - Fichiers : `docs/plans/phase-7-bench.md`

### Vague 2 *(après la vague 1)*
- [ ] **2. PhononClient** — Fait quand : `PhononClient.speech(text:voice:)` construit le POST (modèle `phonon`, entrée, voix, format du banc) et renvoie les `Data` audio ; réponse non-200, timeout et corps vide lèvent chacun une erreur typée ; `PhononClientTests` passent avec une `URLSession` simulée.
  - Fichiers : `Sources/JarvisCore/PhononClient.swift`, `Tests/JarvisCoreTests/PhononClientTests.swift`
- [ ] **3. PhononSettings** — Fait quand : `PhononSettings` expose l'activation (activée par défaut), la clé de voix par langue (`phonon.voice.fr` / `.en`) avec une voix par défaut issue du banc, et la liste des voix connues ; `PhononSettingsTests` passent.
  - Fichiers : `Sources/JarvisCore/PhononSettings.swift`, `Tests/JarvisCoreTests/PhononSettingsTests.swift`

### Vague 3 *(après la vague 2)*
- [ ] **4. Speaker : lecture Phonon avec repli** — Fait quand : `Speaker.speak` tente Phonon, joue l'audio et rend la main à la fin ; toute erreur Phonon (Ollama coupé, modèle absent, audio illisible) relance la même phrase en voix système, sans silence ni crash ; `stop()` coupe aussi la lecture Phonon ; la décision Phonon/repli est testée dans `SpeakerFallbackTests` avec des fakes — après tâches 2, 3
  - Fichiers : `Sources/JarvisCore/Speaker.swift`, `Tests/JarvisCoreTests/SpeakerFallbackTests.swift`
- [ ] **5. Menu : activer Phonon et choisir les voix** — Fait quand : le menu a un interrupteur « Voix Phonon » et un choix de voix FR et EN qui écrivent `PhononSettings` ; `swift build` passe et le menu est vu dans l'app lancée — après tâche 3
  - Fichiers : `Sources/Jarvis/JarvisApp.swift`

### Vague 4 *(après la vague 3)*
- [ ] **6. Enchaînement des phrases et préchauffage** — Fait quand : pendant la lecture de la phrase n, la synthèse de la phrase n+1 est lancée, écart entre phrases < 0,5 s mesuré dans le banc ; un appel de préchauffage au lancement évite la latence du premier appel à froid ; `stop()` annule les synthèses en attente ; `swift test` passe — après tâches 4, 5
  - Fichiers : `Sources/JarvisCore/Speaker.swift`, `Sources/Jarvis/JarvisApp.swift`
- [ ] **7. Banc live et README** — Fait quand : `PhononLiveTests` (ignoré par défaut, activé par variable d'environnement, comme `WakePipelineLiveTests`) mesure la latence de 10 phrases FR/EN et la consigne dans `phase-7-bench.md` ; le README documente Ollama ≥ 0.40.11, `ollama pull phonon` et le repli — après tâche 4
  - Fichiers : `Tests/JarvisCoreTests/PhononLiveTests.swift`, `README.md`, `docs/plans/phase-7-bench.md`

## Critère de phase complète

- [ ] Toutes les tâches 1 à 7 sont cochées (vagues 1 à 4 terminées)
- [ ] 10 réponses FR/EN : début de la parole < 3 s après la fin du LLM, voix meilleure que Samantha à l'écoute A/B (par l'utilisateur), Ollama coupé = 0 silence (repli vérifié)
- [ ] `swift test` : 0 échec

## Prochaine étape

`/execute docs/plans/phase-7-plan.md`
