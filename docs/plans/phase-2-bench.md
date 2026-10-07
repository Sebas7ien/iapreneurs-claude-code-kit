# Phase 2 — Validation tool-calling et latence

> 2026-10-07 · `gpt-oss:20b` (`think: "low"`, modèle préchauffé) · Whisper `large-v3-v20240930_turbo_632MB`
> Pipeline synthétique : `say` (Thomas FR / Samantha EN) → STT → matcher « Jarvis » → Ollama avec outils `open_app` + `today_agenda`.
> Test : `JARVIS_LIVE_TOOLS=1 swift test --filter ToolCallingLiveTests`.
> « 1er événement » = premier fragment de texte ou premier `tool_call`, mesuré depuis la fin de la phrase (STT inclus).
> Les actions ne sont pas exécutées ici (seul le choix d'outil et la résolution de l'app sont vérifiés).

| Phrase | Transcrit | Outil choisi | STT | 1er événement | OK |
|---|---|---|---|---|---|
| FR — Jarvis, ouvre Notes. | Jarvi, ouvre note. | open_app → Notes | 1,07 s | 2,65 s | ✅ |
| FR — Jarvis, lance Safari. | Jarvi, Lensafari. | open_app → **introuvable** (« Lensafari ») | 1,00 s | 2,45 s | ✅ outil / ⚠️ STT |
| FR — qu'est-ce que j'ai aujourd'hui dans mon agenda ? | identique | today_agenda | 1,15 s | 2,25 s | ✅ |
| FR — capitale de l'Australie (conversation) | Jarvie, … | aucun | 1,09 s | 2,05 s | ✅ |
| FR — blague courte (conversation) | Jarvie, … | aucun | 1,06 s | 1,87 s | ✅ |
| EN — Jarvis, open Safari. | Jarvis. Open Safari. | open_app → Safari | 1,00 s | 2,25 s | ✅ |
| EN — Jarvis, launch Visual Studio Code. | identique | open_app → Visual Studio Code | 1,00 s | 2,50 s | ✅ |
| EN — what's on my agenda today? | identique | today_agenda | 1,01 s | 2,15 s | ✅ |
| EN — capital of Canada (conversation) | identique | aucun | 1,03 s | 1,61 s | ✅ |
| EN — VPN en une phrase (conversation) | identique | aucun | 1,07 s | 1,74 s | ✅ |

## Résultat

- Bon outil sur **10/10**, aucun faux outil sur les 4 phrases de conversation.
- Conversation simple : 1er fragment de texte entre 1,6 s et 2,1 s après la fin de la phrase (< 3 s).
- Action : décision d'outil en 2,2 à 2,7 s ; s'y ajoute la durée de l'action (ouverture d'app, lecture EventKit), non mesurée ici.
- Limite : la voix de synthèse + Whisper a mal transcrit « lance Safari » (« Lensafari ») → app introuvable. Un alias dans
  `aliases.json` ou un vrai micro règle probablement le cas ; à surveiller à l'usage réel.
