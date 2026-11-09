# Agent vocal JARVIS sur Mac (wake word + conversation continue)

Idée discutée le 2026-11-02 : pouvoir appeler JARVIS à la voix depuis le Mac, comme Siri, puis converser sans répéter « Hey Jarvis » à chaque tour.

Note : ce n'est pas lié au portail OptiTempo, c'est un projet JARVIS (cf. skill `infra-jarvis-service`). Noté ici faute de backlog dédié ; à déplacer dans le repo JARVIS / `~/Developpement/jarvis-mac-agent/` quand il existera.

## Faisabilité

Oui, sans « écoute active » au sens cloud : Siri écoute en continu, mais un petit détecteur de mot-clé local (puce basse conso). Sur Mac, aucune restriction d'OS (contrairement à iOS où une app tierce ne peut pas garder le micro en arrière-plan).

## Architecture proposée

```
Micro Mac ─▶ agent local (launchd)
              ├─ wake word « Jarvis » (local)
              ├─ enregistrement jusqu'au silence (VAD)
              ├─ POST audio ─▶ whisper-service ─▶ jarvis-api
              └─ réponse ─▶ kokoro-tts ─▶ lecture sur le Mac
```

## Décisions recommandées (non validées)

- Wake word : openWakeWord (alternative : Porcupine, clé Picovoice).
- Langage : Python (alternative Swift).
- Lancement : LaunchAgent + app menu bar (rumps) avec indicateur et bouton mute.
- Déclencheur de secours : raccourci clavier push-to-talk.
- Dépendances à signaler avant installation : openWakeWord, sounddevice, VAD (silero ou webrtcvad).

## Cohabitation avec les autres usages du micro

Le micro n'est pas exclusif sur macOS (Core Audio mélange les flux), les problèmes sont les effets de bord :

- Visio (Zoom, Meet, Teams, FaceTime) : faux déclenchements du wake word, voice processing qui peut dégrader le flux → pause auto de l'agent quand une app visio utilise le micro (liste de processus ou `kAudioDevicePropertyDeviceIsRunningSomewhere`).
- Casque Bluetooth : le micro passe en HFP (qualité téléphone) → forcer le micro intégré pour l'agent.
- « Dis Siri » et « Jarvis » peuvent se chevaucher → désactiver Siri si inutilisé.
- Écho TTS : le micro capte la voix de JARVIS → ignorer l'audio pendant la lecture TTS (ou casque).
- Bouton mute visible dans la barre de menu, choix explicite du périphérique d'entrée.

## Conversation continue (sans répéter le wake word)

À cadrer : mode « conversation » ouvert après le wake word, qui reste à l'écoute pendant une fenêtre d'inactivité (ex. 20-30 s) après chaque réponse, avec fin explicite (« merci Jarvis », « stop ») et barge-in (pouvoir couper JARVIS en parlant, ce qui exige une annulation d'écho).

## Questions ouvertes

1. Les endpoints `whisper-service` et `jarvis-api` sont-ils joignables depuis le Mac ?
2. Où vit l'agent : nouveau dossier ou repo JARVIS existant ?
3. App menu bar ou daemon sans UI (penchant : menu bar).
4. Durée de la fenêtre de conversation et gestion du barge-in.

## Prochaine étape suggérée

Prototype minimal : détection du wake word et affichage dans le terminal, sans appeler JARVIS.
