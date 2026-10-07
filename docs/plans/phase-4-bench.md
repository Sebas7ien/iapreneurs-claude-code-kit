# Phase 4 — Bancs

## Détection FR/EN (tâche 6)

> 2026-10-07 · `LanguageDetectionBenchTests` (`JARVIS_LIVE_STT=1 swift test --filter LanguageDetectionBenchTests`)
> 20 phrases FR (voix `Thomas`) + 20 EN (voix `Samantha` / `Daniel`) synthétisées avec `say`, avec 0,5 s de silence
> de chaque côté (comme le VAD), passées dans le vrai `Transcriber` (WhisperKit `large-v3 turbo` + `LanguageResolver`).
> Phrases FR et EN entrelacées pour que le repli sur la « langue précédente » ne masque pas une erreur.
> Le jeu inclut des mots isolés (« Oui », « Yes », « Merci »), des phrases courtes, des anglicismes dans du français
> (meeting, smartphone, podcast, Bitcoin, foot) et une phrase EN fautive (« I goed… »).

**Résultat : 39 / 40 (97,5 %)** — seuil 95 % (38/40) atteint, aucune correction de `LanguageResolver` nécessaire.

| Verdict | Attendu | Détecté | Phrase | Transcription |
|---|---|---|---|---|
| ✅ | fr | fr | Bonjour Jarvis | Bonjour Jarvis. |
| ✅ | en | en | Hello Jarvis | Hello Jarvis. |
| ✅ | fr | fr | Quelle heure est-il ? | Quelle heure est-il? |
| ✅ | en | en | What time is it? | What time is it? |
| ✅ | fr | fr | Ouvre Notes | Ouvre note. |
| ✅ | en | en | Open Notes | Open Notes |
| ✅ | fr | fr | Merci | Merci. |
| ✅ | en | en | Thanks | Thanks. |
| ❌ | fr | en | Oui | Oui. |
| ✅ | en | en | Yes | Yes. |
| ✅ | fr | fr | Non, annule | Non, annule. |
| ✅ | en | en | No, cancel that | No, cancel that. |
| ✅ | fr | fr | Quel temps fait-il à Lyon demain ? | Quel temps fait il à Lyon demain? |
| ✅ | en | en | What is the weather like in London tomorrow? | What is the weather like in London tomorrow? |
| ✅ | fr | fr | Qu'est-ce que j'ai à mon agenda aujourd'hui ? | Qu'est-ce que j'ai à mon agenda aujourd'hui? |
| ✅ | en | en | What do I have on my calendar today? | What do I have on my calendar today? |
| ✅ | fr | fr | Raconte-moi une blague courte. | Raconte-moi une blague courte. |
| ✅ | en | en | Tell me a short joke. | Tell me a short joke. |
| ✅ | fr | fr | Peux-tu m'expliquer comment fonctionne un moteur électrique ? | Peux-tu m'expliquer comment fonctionne un moteur électrique? |
| ✅ | en | en | Can you explain how an electric motor works? | Can you explain how an electric motor works? |
| ✅ | fr | fr | Ouvre Safari et cherche une recette de crêpes. | Ouvre Safari et cherche une recette de crêpes. |
| ✅ | en | en | Open Safari and search for a pancake recipe. | Open Safari and search for a pancake recipe. |
| ✅ | fr | fr | Je voudrais écouter de la musique. | Je voudrais écouter de la musique. |
| ✅ | en | en | I would like to listen to some music. | I would like to listen to some music. |
| ✅ | fr | fr | Ouvre le mail de mon manager | Ouvre le mail de mon manager. |
| ✅ | en | en | I goed to the shop yesterday and buyed some bread. | I go to the shop yesterday and buy'd some bread. |
| ✅ | fr | fr | Fais un meeting avec l'équipe à quinze heures. | Fais un meeting avec l'équipe à 15h. |
| ✅ | en | en | Let's practice English. | Let's practice English. |
| ✅ | fr | fr | Peux-tu me dire le score du match de foot ? | « Peux-tu me dire le score du match de foot? » |
| ✅ | en | en | Can you tell me the score of the football game? | Can you tell me the score of the football game? |
| ✅ | fr | fr | J'ai un nouveau smartphone, il est génial. | J'ai un nouveau smartphone, il est génial. |
| ✅ | en | en | I just bought a new phone, it is great. | I just bought a new phone. It is great. |
| ✅ | fr | fr | Lance le podcast que j'écoutais hier. | Lance le podcast que j'écoutais hier. |
| ✅ | en | en | Play the podcast I was listening to yesterday. | Play the podcast I was listening to yesterday. |
| ✅ | fr | fr | Quel est le prix du Bitcoin aujourd'hui ? | Quel est le prix du bitcoin aujourd'hui? |
| ✅ | en | en | What is the price of Bitcoin today? | What is the price of Bitcoin today? |
| ✅ | fr | fr | Mets un rappel pour le rendez-vous chez le dentiste. | Mais un rappel pour le rendez-vous chez le dentiste. |
| ✅ | en | en | Set a reminder for my dentist appointment. | Set a reminder for my dentist appointment. |
| ✅ | fr | fr | Est-ce que tu m'entends bien ? | Est-ce que tu m'entends bien? |
| ✅ | en | en | Can you hear me well? | Can you hear me well? |

**Échec** : « Oui » seul, détecté `en` (transcrit tout de même « Oui. »). Un mot isolé de 0,3 s ne donne pas assez
de signal à Whisper pour identifier la langue. Sans conséquence : la confirmation vocale (`ConfirmationGate`) compare
le texte transcrit, pas la langue, et en mode apprentissage la langue est forcée à `en`.

**Constat annexe** : sans silence autour de l'audio, 6 phrases courtes sortaient avec un texte vide (langue correcte
mais rien transcrit). Le chemin réel passe par le VAD, qui garde du silence autour de l'énoncé : non concerné.

## Mode apprentissage au micro (tâche 7)

> 2026-10-07 · app lancée depuis `.build/debug/Jarvis`, Ollama `gpt-oss:20b` (`think: low`), niveau B1 (défaut),
> micro du MacBook en entrée, tours en mode « Enregistrer » (sans « Jarvis », voir limites). Latences mesurées depuis
> la fin de l'enregistrement : STT (~1 s) + premier token LLM + début de la parole (« SPEECH START »).

### Session 1 (5 tours)

| # | Ce que j'ai dit (STT) | Réponse de Jarvis | Début de parole |
|---|---|---|---|
| 1 | « Let's practice English » | mode activé (`practice mode: on`), annonce parlée | — |
| 2 | « Yesterday I go to the cinema with my friend » | « I went to the cinema yesterday with my friend. What movie did you see? **Small tip: we say "I went" instead of "I go" for past events.** » | 2,97 s |
| 4 | « What did **they** just **hear**? » (mal compris par Whisper) | « I'm not sure what you're referring to… » | 4,70 s |
| 5 | « Stop practice. » | mode désactivé (`practice mode: off`) | — |

Le tour 3 (phrase correcte) a été ignoré comme silence. Le tour 4 n'a pas testé l'historique : Whisper a changé la question.

### Session 2 (série refaite)

| # | Ce que j'ai dit (STT) | Réponse de Jarvis | Début de parole |
|---|---|---|---|
| 1 | « Quelle est la capitale de l'Australie ? » (hors mode apprentissage) | « La capitale de l'Australie est Canberra. » | **2,68 s** |
| 2 | « Let's practice English. » | mode activé | — |
| 3 | « I like playing tennis on Sunday. » (phrase correcte) | « That sounds fun! Do you usually play alone or with friends? » (pas de correction, comme prévu) | 2,38 s |
| 4 | « what I did I just say » | « I think you meant "what I just said." What did you say about tennis? » | 3,07 s |
| 5 | « What did this just say? » (relance) | « **It said you like playing tennis on Sunday.** Do you play on other days too? » | 2,17 s |
| 6 | « Stop practice. » | mode désactivé | — |

### Verdict par critère

- Entrée par la voix : ✅ (`Let's practice English`, deux fois)
- Réponses en anglais au bon niveau (B1) : ✅ phrases courtes, vocabulaire courant
- Correction « Small tip » sur une phrase fautive : ✅ (« I go » → « I went »), une seule correction, aucune sur la phrase correcte
- Historique : ✅ « What did this just say? » → « you like playing tennis on Sunday » (le tour 4 de la session 2 s'y réfère aussi : « What did you say about tennis? »)
- Sortie par la voix : ✅ (deux fois)
- Latence < 3 s sur requête locale simple : ✅ 2,68 s (capitale de l'Australie). En mode apprentissage : 2,17 à 3,07 s ; 4,70 s une fois sur le tour mal compris, à surveiller.

### Limites et constats

- **« Jarvis » mal transcrit** : Whisper rend « Jarvis » par « Service » ou « Quel âge », donc l'écoute active ne déclenche pas. Les tests passent par « Enregistrer ». Hors périmètre de la phase 4, à traiter à part.
- **Casque Bluetooth** : avec le casque comme entrée **et** sortie, l'arrêt du micro fait basculer le profil audio et coupe le début de la réponse (« Je n'arrive pas… »). Corrigé côté utilisateur en prenant le micro du Mac en entrée. La parole est correcte avec une entrée intégrée.
- **Voix peu claire** : toutes les voix anglaises installées sont en qualité compact. Le choix automatique prend Samantha, peu naturelle. Une voix Enhanced/Premium améliorerait la compréhension des corrections.
- **Fautes de transcription** : Whisper corrige parfois les fautes de l'élève (« I go » conservé ici, mais « Sundays » → « Sunday »), ce qui peut masquer une erreur à corriger.
