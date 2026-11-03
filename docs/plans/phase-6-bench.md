# Phase 6 — Bancs du mot d'activation

> Voix de Seb, micro du Mac, Whisper `large-v3-v20240930_turbo_632MB`, test `WakeWordBenchLiveTests` (`JARVIS_LIVE_STT=1`).
> **Fichier reconstitué le 2026-11-03** : l'original (synthèse des 4 bancs) a été écrasé par erreur. Les transcriptions brutes viennent de `tmp/`, les taux de `memory/decisions.md` (ADR-002) et de la SPEC. La rédaction de la synthèse est nouvelle.

## Synthèse

| Mot | Résultat | Décision |
|-----|----------|----------|
| « Mac » | 14/30 (47 %) | écarté |
| « Lumino » | 11/25 (44 %) | écarté |
| « Hey Jarvis » | 15/20 exact, 18/20 avec l'alias `Javis`, 19/20 avec « Jarvis » seul accepté (95 %) | **GO** ; seul échec : `Peace.` (#14) |

Mesure finale en conditions réelles (≥ 9/10, 0 faux positif sur 2 min) : à faire (tâche 6).

## Banc « Mac » (2026-11-02)

| # | Cas | Phrase lue | Transcription brute |
|---|-----|------------|---------------------|
| 1 | FR | Mac, quelle heure est-il ? | Hey Mac! |
| 2 | FR | Mac, quelle heure est-il ? | 10 Mac |
| 3 | FR | Mac, quelle heure est-il ? | 10 Macs |
| 4 | FR | Mac, quelle heure est-il ? | (no speech detected) |
| 5 | FR | Mac, quelle heure est-il ? | Hey Mac! |
| 6 | FR | Mac, quelle heure est-il ? | Hey Mac! |
| 7 | FR | Mac, quelle heure est-il ? | Dillimac! |
| 8 | FR | Mac, quelle heure est-il ? | Hey Mac! |
| 9 | FR | Mac, quelle heure est-il ? | Mac. |
| 10 | FR | Mac, quelle heure est-il ? | Hey Mac! |
| 11 | EN | Mac, what's on my agenda? | Hey Mac! |
| 12 | EN | Mac, what's on my agenda? | DMACC |
| 13 | EN | Mac, what's on my agenda? | Merci. | Mac? |
| 14 | EN | Mac, what's on my agenda? | Marc |
| 15 | EN | Mac, what's on my agenda? | Ça va Mac? |
| 16 | EN | Mac, what's on my agenda? | Hey Mike! |
| 17 | EN | Mac, what's on my agenda? | Hey, Mike. |
| 18 | EN | Mac, what's on my agenda? | Dis-moi Mac. |
| 19 | EN | Mac, what's on my agenda? | Restez-le, Mac! |
| 20 | EN | Mac, what's on my agenda? | Mac |
| 21 | Hey FR | Hey Mac, quelle heure est-il ? | Hey Mac! |
| 22 | Hey FR | Hey Mac, quelle heure est-il ? | Mac |
| 23 | Hey FR | Hey Mac, quelle heure est-il ? | Hey Mac! |
| 24 | Hey EN | Hey Mac, what's on my agenda? |  |
| 25 | Hey EN | Hey Mac, what's on my agenda? | Est-ce que tu as le Mac? |
| 26 | Dis FR | Dis Mac, quelle heure est-il ? |  |
| 27 | Dis FR | Dis Mac, quelle heure est-il ? | Hey Mac! |
| 28 | Dis FR | Dis Mac, quelle heure est-il ? | Hey, Marc. |
| 29 | Dis EN | Dis Mac, what's on my agenda? | Marc? |
| 30 | Dis EN | Dis Mac, what's on my agenda? | Hey Mac! |

## Banc « Lumino »

| # | Cas | Phrase lue | Transcription brute |
|---|-----|------------|---------------------|
| 1 | FR | Lumino, quelle heure est-il ? | LUMINO |
| 2 | FR | Lumino, quelle heure est-il ? | LUMINO |
| 3 | FR | Lumino, quelle heure est-il ? | Dumino |
| 4 | FR | Lumino, quelle heure est-il ? | LUMINO |
| 5 | FR | Lumino, quelle heure est-il ? | LUMINO |
| 6 | FR | Lumino, quelle heure est-il ? | Lumineux |
| 7 | FR | Lumino, quelle heure est-il ? | LUMINO |
| 8 | FR | Lumino, quelle heure est-il ? |  |
| 9 | FR | Lumino, quelle heure est-il ? | Minou. |
| 10 | FR | Lumino, quelle heure est-il ? | Minou. |
| 11 | EN | Lumino, what's on my agenda? |  |
| 12 | EN | Lumino, what's on my agenda? | Hey Lumineo! |
| 13 | EN | Lumino, what's on my agenda? | LUMINO |
| 14 | EN | Lumino, what's on my agenda? |  |
| 15 | EN | Lumino, what's on my agenda? | « Hey, Lumino! » |
| 16 | EN | Lumino, what's on my agenda? | Hey, Lumino! |
| 17 | EN | Lumino, what's on my agenda? | Hey, Bimino! |
| 18 | EN | Lumino, what's on my agenda? | Hey, Dumino! |
| 19 | EN | Lumino, what's on my agenda? | Hey Lumino! |
| 20 | EN | Lumino, what's on my agenda? | Hey Lumino! |
| 21 | Hey FR | Hey Lumino, quelle heure est-il ? | Hey les minots! |
| 22 | Hey FR | Hey Lumino, quelle heure est-il ? | Hey, Numinok! |
| 23 | Hey FR | Hey Lumino, quelle heure est-il ? | Hey Lumino! |
| 24 | Hey EN | Hey Lumino, what's on my agenda? | Hey, Niminou! |
| 25 | Hey EN | Hey Lumino, what's on my agenda? | Hey, bimino! |

## Banc « Hey Jarvis »

| # | Cas | Phrase lue | Transcription brute |
|---|-----|------------|---------------------|
| 1 | FR | Hey Jarvis, quelle heure est-il ? | Hey Jarvis! | Quel est l'air est-il? |
| 2 | FR | Hey Jarvis, quelle heure est-il ? | Hey Jarvis! |
| 3 | FR | Hey Jarvis, quelle heure est-il ? | Hey Jarvis! |
| 4 | FR | Hey Jarvis, quelle heure est-il ? | Hey Jarvis! |
| 5 | FR | Hey Jarvis, quelle heure est-il ? | Hey Javis! |
| 6 | FR | Hey Jarvis, quelle heure est-il ? | Hey Jarvis |
| 7 | FR | Hey Jarvis, quelle heure est-il ? | Hey Jarvis |
| 8 | FR | Hey Jarvis, quelle heure est-il ? | Hey Jarvis. |
| 9 | FR | Hey Jarvis, quelle heure est-il ? | Hey Jarvis! |
| 10 | FR | Hey Jarvis, quelle heure est-il ? | Hey Jarvis |
| 11 | EN | Hey Jarvis, what's on my agenda? | Hey Jarvis! |
| 12 | EN | Hey Jarvis, what's on my agenda? | Jarvis |
| 13 | EN | Hey Jarvis, what's on my agenda? | Hey Jarvis |
| 14 | EN | Hey Jarvis, what's on my agenda? | Peace. |
| 15 | EN | Hey Jarvis, what's on my agenda? | Hey, Jarvis. |
| 16 | EN | Hey Jarvis, what's on my agenda? | Hey Jarvis |
| 17 | EN | Hey Jarvis, what's on my agenda? | Hey Jarvis |
| 18 | EN | Hey Jarvis, what's on my agenda? | Hey Jarvis |
| 19 | EN | Hey Jarvis, what's on my agenda? | Hey Javis! |
| 20 | EN | Hey Jarvis, what's on my agenda? | Hey Javis! |

## Annexe — second banc « Mac » (2026-11-03)

Les phrases affichées et dites semblent décalées sur plusieurs essais (#11-13, #21) : indicatif seulement. « Mac » simple : 16/20 ; total 20/30. Confirme l'écartement de « Mac ».

| # | Cas | Phrase lue | Transcription brute |
|---|-----|------------|---------------------|
| 1 | FR | Mac, quelle heure est-il ? | Hey Mac, quelle heure est-il? |
| 2 | FR | Mac, quelle heure est-il ? | Mac, quelle heure est-il? |
| 3 | FR | Mac, quelle heure est-il ? | Mac, quelle heure est-il? |
| 4 | FR | Mac, quelle heure est-il ? | Mac, quelle heure est-il? |
| 5 | FR | Mac, quelle heure est-il ? | Mac, quelle heure est-il? |
| 6 | FR | Mac, quelle heure est-il ? | Mac, quelle heure est-il? |
| 7 | FR | Mac, quelle heure est-il ? | Mac, quelle heure est-il? |
| 8 | FR | Mac, quelle heure est-il ? | Mac, quelle heure est-il? |
| 9 | FR | Mac, quelle heure est-il ? | Quelle heure est-il? |
| 10 | FR | Mac, quelle heure est-il ? | Mac, quelle heure est-il? |
| 11 | EN | Mac, what's on my agenda? | Mac, quelle heure est-il? |
| 12 | EN | Mac, what's on my agenda? | Quelle heure est-il? |
| 13 | EN | Mac, what's on my agenda? | Mac, quelle heure est-il? |
| 14 | EN | Mac, what's on my agenda? | Mac, what's on my engine down? |
| 15 | EN | Mac, what's on my agenda? | Mac, wat en mayen jada? |
| 16 | EN | Mac, what's on my agenda? | Mac what is on my agenda. |
| 17 | EN | Mac, what's on my agenda? | Mac, what's on my agenda? |
| 18 | EN | Mac, what's on my agenda? | what's on my agenda? |
| 19 | EN | Mac, what's on my agenda? | What on my Mac, what on my end-and-up? |
| 20 | EN | Mac, what's on my agenda? | Mac, what's on my agenda? |
| 21 | Hey FR | Hey Mac, quelle heure est-il ? | what is on my agenda. |
| 22 | Hey FR | Hey Mac, quelle heure est-il ? | Mac Watson Mayanjada |
| 23 | Hey FR | Hey Mac, quelle heure est-il ? | Mark Watanumayenjada |
| 24 | Hey EN | Hey Mac, what's on my agenda? | Hey, Mike. |
| 25 | Hey EN | Hey Mac, what's on my agenda? | Hey Mac! |
| 26 | Dis FR | Dis Mac, quelle heure est-il ? | Hey, Mike. |
| 27 | Dis FR | Dis Mac, quelle heure est-il ? | Hey Mac! |
| 28 | Dis FR | Dis Mac, quelle heure est-il ? | Mac |
| 29 | Dis EN | Dis Mac, what's on my agenda? | 10 Mac |
| 30 | Dis EN | Dis Mac, what's on my agenda? | Dilimac |

## Mesure finale en conditions réelles (2026-11-03, tâche 6)

Écoute active réelle (`.build/debug/Jarvis`), log `tmp/phase-6-live.log`.

- « Hey Jarvis, quelle heure est-il ? » : 6 essais relevés (pas 10). 4 déclenchés au premier coup (« Hey/Hé Jarvis »), 1 raté (« Quelle heure est-il ? », mot d'activation non transcrit), 1 récupéré en deux temps (« Et Jarvis ? » puis la commande).
- Faux positifs : 0 sur une quinzaine de phrases citant « Jarvis » (« Jarvis, c'est génial », « Jervis il fait des choses géniales », « jarvistes ? », etc.). Durée exacte non mesurée (environ 1 à 2 min).
- **Validé par Seb sans compléter les 10 essais ni les 2 min** : le critère ≥ 9/10 n'est pas démontré sur 10 essais (4/6 au premier coup, 5/6 avec « Et Jarvis »).
