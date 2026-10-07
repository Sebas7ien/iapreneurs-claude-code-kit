# Plan — Phase 4 : Apprentissage de l'anglais + polish

> PRD parent : `PRD.md`
> Date : 2026-10-07

## Décisions de cadrage

- Activation du mode apprentissage : commande vocale uniquement (« Jarvis, let's practice English » / « stop practice »), détectée par code (déterministe, testable), pas par le LLM. Le menu affiche seulement un indicateur, pas de bouton.
- Corrections : réponse naturelle en anglais, puis au plus une erreur marquante signalée (« Small tip: we say… »).
- Réglages du menu : modèle Ollama, voix FR et EN, niveau d'anglais (A2/B1/B2). Le mot d'activation reste « Jarvis » en dur.
- Erreurs : phrase parlée dans la bonne langue + dernière erreur affichée dans le menu.
- Mémoire de conversation : fenêtre glissante en RAM (10 derniers tours), vidée après 5 min d'inactivité et à la fermeture de l'app, rien sur disque. S'applique aussi hors mode apprentissage.
- Outils (`open_app`, `today_agenda`, `web_search`) désactivés en mode apprentissage.
- Aucune nouvelle dépendance.

## Tâches

- [x] **1. `ConversationHistory`** — Fait quand : un type testable garde les 10 derniers tours (user et assistant) et se vide après 5 min d'inactivité, avec une horloge injectable ; `OllamaClient.events` accepte un prompt système en paramètre ; `ConversationHistoryTests` couvre le plafond, l'expiration et le vidage.
- [x] **2. `PracticeMode` (logique pure)** — Fait quand : un détecteur FR/EN d'entrée et de sortie du mode existe (≥ 6 formulations testées, variantes de transcription Whisper incluses), `PracticePrompt.system(level:)` produit le prompt « réponds en anglais, niveau X, 1 correction max », et `PracticeModeTests` passe.
- [x] **3. Branchement dans la boucle vocale** — Fait quand : `AssistantModel` utilise l'historique pour tous les tours ; en mode apprentissage il utilise le prompt d'apprentissage, retire les outils et force la voix `en` ; Jarvis annonce l'entrée et la sortie à voix haute ; le menu affiche « Mode apprentissage : actif » ; `swift build` passe.
- [x] **4. Réglages dans le menu** — Fait quand : le menu contient trois sélecteurs — modèle Ollama (liste via `GET /api/tags`, repli sur le modèle par défaut si Ollama est éteint), voix FR et voix EN (via `VoiceSelector`), niveau d'anglais — stockés dans `UserDefaults` (`OllamaSettings` et un `PracticeSettings` équivalent) et relus au tour suivant sans relancer l'app ; les tests couvrent la persistance et le décodage de `/api/tags`.
- [x] **5. Gestion d'erreurs parlée + menu** — Fait quand : un `AssistantError` unique couvre Ollama injoignable, micro refusé, STT en échec et réseau coupé ; chaque cas donne une phrase parlée FR/EN et une ligne « Dernière erreur » dans le menu ; les `print()` d'erreur de `JarvisApp.swift` passent par ce chemin ; `AssistantErrorTests` vérifie le texte FR et EN de chaque cas ; vérifié en vrai avec Ollama arrêté : la phrase est prononcée et l'app ne reste pas bloquée en `thinking`.
- [x] **6. Banc de détection FR/EN (40 phrases)** — Fait quand : 20 phrases FR et 20 EN (synthétisées avec `say`, dont des phrases courtes et des mots anglais dans du français) passent dans le vrai `Transcriber` + `LanguageResolver` avec ≥ 38/40 langues correctes (≥ 95 %), résultats et échecs consignés dans `docs/plans/phase-4-bench.md` ; si le seuil n'est pas atteint, correction dans `LanguageResolver` avec un test de régression.
- [x] **7. Validation du mode apprentissage au micro** — Fait quand : une session réelle de 5 tours montre l'entrée par la voix, des réponses en anglais au bon niveau, au moins une correction « Small tip » sur une phrase volontairement fautive et la sortie par la voix ; une question de suivi prouve que l'historique fonctionne (« what did I just say? ») ; latence < 3 s sur requête locale simple ; le tout consigné dans `phase-4-bench.md`.

## Critère de phase complète

- [x] Toutes les tâches 1 à 7 sont cochées
- [x] `swift test` : 0 échec
- [ ] « Jarvis, let's practice English » → conversation avec corrections → « stop practice », au micro
- [x] Ollama arrêté ou micro refusé → Jarvis le dit dans la bonne langue *(Ollama arrêté testé au réel en FR et EN ; micro refusé couvert par `AssistantErrorTests` seulement)*

## Notes

- Au `/close` : cocher « Conversation fluide FR/EN » et « Mode apprentissage de l'anglais » dans le PRD ; mettre à jour STRUCTURE.md.
- Hors scope : mot d'activation configurable, historique persistant sur disque, corrections à la demande, bouton de bascule dans le menu.

## Découvertes (hors plan)

- 2026-10-07 : `OpenRouterKeyView.refresh()` lisait la valeur de la clé à chaque ouverture du menu → demande du mot de passe Trousseau (binaire non signé) qui a bloqué le clavier. Corrigé avec `SecretStore.exists` (lecture des attributs seulement, sans prompt), à la demande de l'utilisateur.

## Prochaine étape

`/execute docs/plans/phase-4-plan.md`
