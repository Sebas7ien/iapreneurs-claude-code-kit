# Plan — Phase 12 : Client Linux Python + installeur Xubuntu

> PRD parent : `PRD.md`
> Date : 2026-12-14

Nouvelle app Python dans `linux/` (même repo, le code Swift n'est pas touché), cible Xubuntu 26.04 (XFCE, X11), CPU seul. Périmètre : socle vocal (wake word « Hey Jarvis », STT, Ollama local, TTS, FR/EN auto, icône de zone de notification) + installeur avec icône et lanceur bureau. Hors phase : Gmail, Clara OS, mémoire, agenda, OpenRouter (phases suivantes).

**Dépendances ajoutées (validées par l'utilisateur)** : `faster-whisper` (STT, alt. whisper.cpp), `sounddevice` (micro), `piper-tts` (TTS, repli `espeak-ng`), PyGObject + AyatanaAppIndicator3 (apt), `httpx`, `pytest`.

## Tâches

### Vague 1 — ~10 min
- [ ] **1. Amender le PRD** — Fait quand : `PRD.md` remplace « macOS uniquement » par « macOS (app Swift) + Linux (client Python `linux/`) » et ajoute la Phase 12 en §7.
  - Fichiers : `PRD.md`
  - Durée : ~2 min (courte)
- [ ] **2. Squelette `linux/` + config + client Ollama** — Fait quand : `linux/pyproject.toml` et `linux/src/jarvis_linux/{config,ollama}.py` existent ; la config suit XDG (`~/.config/jarvis`) ; `pytest linux/tests/test_ollama.py` passe avec un faux serveur HTTP, flux de réponse compris. Vérifier dès cette tâche que `faster-whisper`/`ctranslate2` et `piper-tts` ont des wheels pour le Python de Xubuntu 26.04.
  - Fichiers : `linux/pyproject.toml`, `linux/src/jarvis_linux/config.py`, `linux/src/jarvis_linux/ollama.py`, `linux/tests/test_ollama.py`
  - Durée : ~10 min (moyenne)
- [ ] **3. Portage de la logique pure** — Fait quand : `wakeword.py`, `language.py` et `confirmation.py` reprennent les cas des tests Swift (`WakeWordMatcherTests`, `ConfirmationTests`) et `PYTHONPATH=linux/src pytest linux/tests/test_logic.py` passe.
  - Fichiers : `linux/src/jarvis_linux/{wakeword,language,confirmation}.py`, `linux/tests/test_logic.py`
  - Durée : ~10 min (moyenne)
- [ ] **6. Icône + lanceur bureau** — Fait quand : `linux/assets/jarvis.svg` et les PNG 48/128/256 (extraits de `dist/AppIcon.icns` avec `sips`) existent ; `linux/assets/jarvis.desktop` (`Exec=jarvis-linux`, `Icon=jarvis`, `Categories=Utility;`, `StartupNotify=true`) passe `desktop-file-validate`.
  - Fichiers : `linux/assets/jarvis.svg`, `linux/assets/jarvis-{48,128,256}.png`, `linux/assets/jarvis.desktop`
  - Durée : ~10 min (moyenne)

### Vague 2 — ~20 min *(parallélisable entre elles, après la vague 1)*
- [ ] **4. Micro + VAD + STT** — Fait quand : `audio.py` et `stt.py` capturent le micro, segmentent la parole et transcrivent avec détection FR/EN ; `pytest linux/tests/test_stt.py` passe sur 2 WAV fixtures (1 FR, 1 EN) avec la bonne langue renvoyée. — après tâche 2
  - Fichiers : `linux/src/jarvis_linux/{audio,stt}.py`, `linux/tests/test_stt.py`, `linux/tests/fixtures/*.wav`
  - Durée : ~20 min (longue)
- [ ] **5. TTS Piper + repli espeak-ng** — Fait quand : `tts.py` expose `speak(text, lang)` ; les tests passent avec le moteur mocké, y compris le repli sur `espeak-ng` quand Piper est absent. — après tâche 2
  - Fichiers : `linux/src/jarvis_linux/tts.py`, `linux/tests/test_tts.py`
  - Durée : ~10 min (moyenne)

### Vague 3 — ~20 min
- [ ] **7. Boucle d'assistant + icône de zone de notification** — Fait quand : `jarvis-linux` (point d'entrée) enchaîne wake word, STT, Ollama, TTS ; l'icône change d'état (écoute / réflexion / parle) et le menu a « Quitter » ; un test de bout en bout avec STT, LLM et TTS mockés passe. — après tâches 3, 4, 5
  - Fichiers : `linux/src/jarvis_linux/{assistant,tray,__main__}.py`, `linux/tests/test_assistant.py`
  - Durée : ~20 min (longue)

### Vague 4 — ~20 min
- [ ] **8. `install.sh` / `uninstall.sh` + README Linux + test Docker** — Fait quand :
  - `linux/install.sh` installe les paquets apt (`python3-venv python3-gi gir1.2-ayatanaappindicator3-0.1 libportaudio2 espeak-ng`), crée un venv dans `~/.local/share/jarvis` (`--system-site-packages`), télécharge les modèles Whisper et Piper avec vérification SHA-256, copie les icônes dans `~/.local/share/icons/hicolor/`, installe le `.desktop` dans `~/.local/share/applications/` et sur `~/Desktop` (exécutable, `metadata::trusted`), met à jour le cache d'icônes, et propose `--autostart` (lancement à la connexion).
  - Idempotent (2e exécution sans casse) ; `uninstall.sh` retire tout sans toucher à `~/.config/jarvis`.
  - Aucun `curl | sh` ; Ollama est seulement vérifié, avec un message d'aide s'il manque.
  - `shellcheck` passe ; `docker run ubuntu:26.04 linux/install.sh --no-gui --dry-run` puis un vrai run sans GUI réussissent.
  - `linux/README.md` documente installation, désinstallation et la checklist de test manuel sur Xubuntu.
  - Sécurité : modèles vérifiés par checksum, aucune écriture hors `$HOME` sauf `apt`, `sudo` uniquement pour `apt`, aucun secret dans le script.
  - Fichiers : `linux/install.sh`, `linux/uninstall.sh`, `linux/README.md`, `linux/tests/docker-install-test.sh`
  - Durée : ~20 min (longue)

*(Les tâches d'une même vague sont indépendantes et touchent des fichiers disjoints. La durée d'une vague = celle de sa tâche la plus longue.)*

## Durée estimée

| Vague | Tâches | Durée (plus longue) |
|-------|--------|---------------------|
| 1 | 1, 2, 3, 6 | ~10 min |
| 2 | 4, 5 | ~20 min |
| 3 | 7 | ~20 min |
| 4 | 8 | ~20 min |
| **Total** | 8 tâches | **~70 min — moyen** *(séquentiel : ~102 min)* |

## Risques

1. **Python de Xubuntu 26.04** : wheels `faster-whisper`/`ctranslate2` et `piper-tts` à vérifier (tâche 2).
2. **Icône de zone de notification XFCE** : exige le plugin StatusNotifier du panneau (normalement présent sur Xubuntu).
3. **Validation réelle impossible pour l'instant** (pas encore sur Linux) : le « Fait quand » repose sur tests unitaires, `shellcheck`, `desktop-file-validate` et run Docker sans GUI. Micro, audio, icône sur le bureau et double-clic restent à valider à la main sur Xubuntu (checklist du README) ; à noter comme réserve à la clôture.

## Critère de phase complète

- [ ] Toutes les tâches 1 à 8 sont cochées (vagues 1 à 4 terminées)
- [ ] Sur Xubuntu, `./install.sh` crée une icône « Jarvis » sur le bureau et dans le menu des applications ; un double-clic lance l'app, qui répond à « Hey Jarvis » à voix haute *(validation manuelle)*

## Prochaine étape

`/execute docs/plans/phase-12-plan.md`
