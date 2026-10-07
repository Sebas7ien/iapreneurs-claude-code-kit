# Phase 3 — Bench cloud hybride

> Date : 2026-10-07 — `WebSearchLiveTests` (`JARVIS_LIVE_TOOLS=1`) : `say` → Whisper → wake word → Ollama (`gpt-oss:20b`, tool-calling) → OpenRouter `perplexity/sonar`.

## Choix de l'outil : 10/10

| Phrase | Outil choisi | Requête envoyée à Sonar |
|---|---|---|
| FR — quel temps fait-il à Paris aujourd'hui ? | `web_search` ✅ | weather Paris today |
| FR — cherche les dernières nouvelles sur la Ligue des champions | `web_search` ✅ | dernières nouvelles Ligue des Champions |
| FR — cours du Bitcoin en ce moment ? | `web_search` ✅ | current price of Bitcoin |
| FR — capitale de l'Australie ? | aucun ✅ | — |
| FR — raconte-moi une blague courte | aucun ✅ | — |
| EN — latest news about Apple? | `web_search` ✅ | latest news about Apple |
| EN — search the web for the score of the last Lakers game | `web_search` ✅ | score of the last Lakers game |
| EN — weather in London right now? | `web_search` ✅ | current weather in London |
| EN — capital of Canada? | aucun ✅ | — |
| EN — explain what a VPN is in one sentence | aucun ✅ | — |

Aucun `web_search` sur la conversation simple.

## Latence

- Conversation locale (STT + LLM jusqu'au premier texte) : 1,66 à 1,85 s → **< 3 s** ✅.
- Appel Sonar seul (6 recherches) : 1,78 à 2,46 s.
- Recherche de bout en bout, mesurée au micro (log) : outil choisi à +4,1 s, réponse Sonar reçue à +5,96 s, soit ≈ 6 s avant que la réponse commence à être lue (STT + décision d'outil ≈ 4 s, Sonar ≈ 1,9 s). « Je cherche sur le web » est dit pendant l'appel.

## Tokens et coût (champ `usage` d'OpenRouter)

| Mesure | Valeur |
|---|---|
| Recherches | 6 |
| Tokens (entrée + sortie) | 578 au total (≈ 96 par recherche) |
| Coût total | 0,03059 $ |
| **Coût moyen par recherche** | **≈ 0,0051 $** |

Le coût est quasi constant (0,0051 $) quelle que soit la longueur de la réponse : il est dominé par les frais fixes par requête de Sonar, pas par les tokens.

## Estimation mensuelle

10 recherches/jour × 30 jours = 300 recherches × 0,0051 $ ≈ **1,53 $/mois** (≈ 1,30 €).
