# Phase 1 — Benchmark modèle Ollama

> 2026-10-06 · Mac 38,7 Go RAM, Apple Silicon · `gpt-oss:20b` (13 Go) · modèle déjà chargé (échauffement fait)
> Prompt système identique à `OllamaClient.systemPrompt`. Script : mesure sur `/api/chat` en streaming.
> « 1er token » = premier fragment de **contenu** (ce que Jarvis peut commencer à dire) ; le 1er chunk
> (réflexion incluse) arrive en ~0,3 s dans tous les cas.

## Défaut (réflexion `medium`)

| Prompt | 1er token | Total |
|---|---|---|
| FR — capitale de l'Australie | 2,49 s | 2,59 s |
| EN — apprendre le vocabulaire | 3,72 s | 7,07 s |
| FR — blague courte | 2,73 s | 3,62 s |
| EN — VPN en une phrase | 3,85 s | 4,73 s |
| FR — heure à Tokyo | 6,89 s | 7,78 s |

→ 4/5 au-dessus de 3 s : le modèle « réfléchit » avant de répondre.

## `think: "low"`

| Prompt | 1er token | Total |
|---|---|---|
| FR — capitale de l'Australie | 0,67 s | 1,08 s |
| EN — apprendre le vocabulaire | 0,69 s | 3,90 s |
| FR — blague courte | 1,11 s | 2,03 s |
| EN — VPN en une phrase | 0,79 s | 1,70 s |
| FR — heure à Tokyo | 2,04 s | 2,36 s |

→ 5/5 sous 3 s (max 2,04 s). Qualité : réponses correctes et courtes ; une réponse EN plus longue (3,9 s au total).

## Décision

- Modèle retenu : `gpt-oss:20b` avec `think: "low"` (paramètre `think` de `OllamaClient`, défaut `"low"`).
  Pas besoin de modèle 3-8B, donc aucun `pull`.
- Modèle configurable : `UserDefaults`, clé `ollamaModel` (`OllamaSettings.model()`), défaut `gpt-oss:20b`.
- Si l'on bascule vers un modèle non « thinking », créer le client avec `think: nil`.
- Limite : le 1er appel après inactivité recharge le modèle en mémoire (le test live à froid a pris ~27 s).
  À traiter en Phase 4 (keep-alive / préchauffage).
