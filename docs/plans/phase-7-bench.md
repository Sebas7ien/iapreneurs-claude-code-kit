# Bench Phase 7 — TTS Phonon via Ollama

> Date : 2026-11-03 · Machine : Mac Apple Silicon, Ollama 0.40.14

## Prérequis
- Ollama 0.40.10 → 0.40.14 (mise à jour par l'utilisateur).
- `ollama pull phonon` a d'abord échoué : le démon choisissait l'IPv6 vers le stockage Cloudflare R2 (`network is unreachable`), alors que l'IPv4 répondait. Contournement : IPv6 coupée sur le Wi-Fi le temps du pull (`networksetup -setv6off Wi-Fi`), puis remise en automatique.
- Modèles installés : `phonon` (112 Mo), `phonon:fr` (122 Mo), `phonon:multilingual` (122 Mo). Licence CC BY-NC pour FR/multilingue : OK en usage perso.

## API `POST /v1/audio/speech`
- Corps : `{"model","input","voice"}`. `response_format` : `wav` (défaut) ou `pcm` ; `speed` et `instructions` non supportés (400).
- Réponse : `audio/wav`, PCM 16 bits, mono, 24 000 Hz (AVAudioPlayer le lit directement).
- Voix inconnue : 400 avec la liste des voix disponibles.

## Latence (phrase courte, voix Hugh)
| Appel | Temps |
|---|---|
| EN, à froid (chargement du modèle) | 3,13 s |
| EN, à chaud | 0,08 s |
| FR `phonon:fr` (voix `default`) | 0,09 à 0,21 s |
| FR `multilingual`, à froid | 2,4 s |

→ Le préchauffage au lancement est nécessaire (3,13 s à froid dépasse le seuil de 3 s).

## Voix
- Modèle `phonon` (EN) : 38 voix nommées (Zoey, Freya, Elodie-Rose, The Snow Queen…).
- `phonon:fr` et `phonon:multilingual` : une seule voix, `default` ; toute voix nommée → 400. Pas de voix française nommée, pas de clonage, pas de réglage de style.
- Avec Hugh, le français a un accent américain (modèle EN).

## Écoutes (par l'utilisateur)
- EN retenue : **Elodie-Rose** (après écoute de 38 voix, puis Zoey / Snow Queen / Elodie-Rose / Freya).
- FR : voix Phonon `default` écartée (pas assez naturelle). Voix système comparées ; **Aurélie (Enhanced)** retenue (Enhanced, pas Premium).
- Siri : voix modernes non exposées aux apps (ni `say` ni `AVSpeechSynthesizer`).

## Décision
EN = Phonon `Elodie-Rose` ; FR = voix système Aurélie (Enhanced). À noter : `VoiceSelector` prendrait Audrey avant Aurélie à qualité égale (ordre d'identifiant) → sélection explicite d'Aurélie dans le menu (tâche 5).

## Mesures finales (tâches 6-7, `JARVIS_LIVE_TTS=1 swift test --filter PhononLiveTests`)
- Latence à chaud, 10 phrases EN (Elodie-Rose) : min 0,047 s, médiane 0,057 s, max 0,064 s.
- Écart entre phrases enchaînées (synthèse de n+1 lancée avant la fin de n), 4 phrases : 0,06 / 0,14 / 0,09 ms, soit très inférieur au seuil de 0,5 s.
- Préchauffage au lancement (`Speaker.warmUp()`) : évite les 3,1 s du premier appel à froid.
- Repli Ollama coupé : couvert par `SpeakerFallbackTests` (fakes) ; pas rejoué en live.
