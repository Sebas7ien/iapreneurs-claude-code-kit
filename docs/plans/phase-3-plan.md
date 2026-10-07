# Plan — Phase 3 : Cloud hybride

> PRD parent : `PRD.md`
> Date : 2026-10-07

## Décisions de cadrage

- Routeur : outil `web_search(query)` ajouté au tool-calling Ollama (Phase 2) ; le LLM local décide seul d'appeler le cloud. Pas de classifieur ni de mots-clés.
- Cloud : OpenRouter, modèle `perplexity/sonar`, appel non streamé, réponse courte et orale (sans markdown ni URL).
- Clé : `SecretStore` adossé au Keychain ; `SecureField` dans le menu de l'icône, jamais réaffichée.
- Repli : pas de bascule de la conversation vers le cloud ; clé absente/invalide ou réseau coupé → phrase parlée explicite.
- Confidentialité : annonce « je cherche sur le web » sans confirmation ; seul le texte de la requête part (ni historique, ni audio), vérifié par test.
- Aucune nouvelle dépendance (`Security.framework`, `URLSession`).

## Tâches

- [x] **1. `SecretStore` + Keychain** — Fait quand : le protocole `SecretStore` (`get`/`set`/`delete`) et `KeychainSecretStore` (service dédié à Jarvis) existent, et `SecretStoreTests` passe sur un faux en mémoire et sur un aller-retour réel dans le Keychain avec un service de test unique, nettoyé en fin de test.
- [x] **2. `OpenRouterClient` (Sonar)** — Fait quand : `OpenRouterClient.search(query:language:)` envoie `POST /api/v1/chat/completions` avec `Bearer` et renvoie le texte ; `OpenRouterClientTests` (URLProtocol mocké) couvre succès, 401 (clé invalide), 402/429 (crédit/quota) et réseau coupé avec des erreurs typées lisibles ; un test affirme que le corps envoyé ne contient que le modèle, le prompt système et la requête, et que la clé n'apparaît dans aucun message d'erreur.
- [x] **3. `WebSearchAction`** — Fait quand : l'action `web_search(query)` suit le protocole `Action` avec `requiresConfirmation == false` ; clé absente → phrase parlée « configure la clé OpenRouter dans le menu » (FR/EN) ; succès → réponse Sonar nettoyée (markdown, `[1]`, URLs retirés) ; `WebSearchActionTests` passe (clé absente, succès, erreur 401, requête vide).
- [x] **4. Saisie de la clé dans le menu** — Fait quand : le menu de l'icône contient un `SecureField` « Clé OpenRouter » avec boutons Enregistrer/Effacer et un état « clé enregistrée / absente » sans afficher la clé ; après enregistrement, `security find-generic-password -s <service>` retrouve l'entrée ; `swift build` passe.
- [x] **5. Branchement dans la boucle vocale** — Fait quand : `AssistantModel` enregistre `WebSearchAction` avec `open_app` et `today_agenda` ; le prompt système d'Ollama décrit quand utiliser `web_search` (faits récents, actualité, questions web) sinon répondre directement ; Jarvis dit « Je cherche sur le web » (ou équivalent EN) avant l'appel ; au micro, une question d'actualité en FR et en EN donne une réponse parlée dans la bonne langue.
- [x] **6. Validation outil, latence et coût** — Fait quand : 10 phrases (5 FR, 5 EN, recherche et conversation mélangées) passent dans le vrai pipeline, le bon outil est choisi sur ≥ 9/10 (aucun `web_search` sur la conversation simple), et latence bout en bout, tokens et coût par recherche (champ `usage` d'OpenRouter) sont consignés dans `docs/plans/phase-3-bench.md` avec une estimation du coût mensuel pour 10 recherches/jour ; la conversation locale reste < 3 s.

## Critère de phase complète

- [x] Toutes les tâches 1 à 6 sont cochées
- [x] `swift test` : 0 échec (tests live OpenRouter ignorés sans clé)
- [x] La clé n'est que dans le Keychain : ni repo, ni `UserDefaults`, ni logs (`grep` propre)
- [x] « Jarvis, cherche … » renvoie une réponse Sonar à voix haute, au micro, en FR et en EN
- [x] Coût OpenRouter mesuré et consigné (critère de succès du PRD)

## Notes

- Les tâches 5 et 6 exigent une vraie clé OpenRouter créditée, saisie par l'utilisateur via le menu (tâche 4).
- Au `/close` : cocher « LLM local Ollama + routeur local/cloud », « Clé OpenRouter dans le Keychain », « Recherche via LLM cloud » ; mettre à jour STRUCTURE.md.
- Hors scope : DeepSeek, repli de conversation vers le cloud.

## Validation Phase 3

- Méthode : C (tests automatisés + banc live avec vraie clé + vérification manuelle au micro)
- `swift test` : 89 tests, 0 échec ; choix d'outil 10/10 ; 6 recherches Sonar réelles FR/EN ; clé absente du repo, des logs et des `UserDefaults` ; coût ≈ 0,0051 $/recherche consigné dans `phase-3-bench.md` ; « Jarvis, cherche… » OK au micro (saisie de la clé via la boîte de dialogue du menu)
- **Verdict : ✅ OK** (2026-10-07)

## Prochaine étape

`/plan Phase 4`

## Découvertes (hors plan)

- 2026-10-07 : un `SecureField` ne s'affiche pas dans un `MenuBarExtra` au style menu (lignes grisées) ; la clé se saisit donc via une `NSAlert` avec `NSSecureTextField` (tâche 4 ajustée).
