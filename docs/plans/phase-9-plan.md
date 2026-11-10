# Plan — Phase 9 : Client MCP vocal (socle + Clara OS)

> PRD parent : `PRD.md`
> SPEC : `docs/specs/SPEC-2026-11-09-client-mcp-voice.md`
> Date : 2026-11-10

Client MCP maison (HTTP streamable, sans nouvelle dépendance), auth OAuth 2.1 PKCE loopback, jetons dans le Keychain. Liste blanche d'outils imposée par le code (lecture + `create_draft`, jamais `send_*`). Seul Clara OS (`claraos-api`, endpoint `/mcp/mcp`) est branché ; Gmail, Calendar et Claude = phases suivantes. `docs/security-checklist.md` absente : passe sécurité sur la baseline seule.

## Tâches

### Vague 1 — ~20 min
- [x] **1. `MCPClient` HTTP streamable** — Fait quand : `initialize`, `tools/list` et `tools/call` passent contre un faux serveur local, en réponse JSON et en SSE ; le client prend un `MCPTokenProvider` pour le bearer ; `swift test --filter MCPClientTests` passe.
  - Fichiers : `Sources/JarvisCore/MCPClient.swift`, `Tests/JarvisCoreTests/MCPClientTests.swift`
  - Sécurité : `https` obligatoire sauf loopback en test (`testRejectsPlainHTTPRemote`) ; pas de `Authorization` sur redirection cross-origin (`testBearerNotSentOnCrossOriginRedirect`) ; taille et durée plafonnées (`testOversizedResponseRejected`) ; aucun token dans les logs (grep `Authorization|access_token` sur print/log → vide).
  - Durée : ~20 min (longue)
- [x] **2. Config déclarative + liste blanche en code** — Fait quand : `MCPServerConfig` décrit un serveur (id, URL) ; `MCPPolicy` porte en constante de code la liste blanche Clara OS, avec des noms d'outils réels lus dans `claraos-api/mcp_server.py` ; `swift test --filter MCPPolicyTests` passe.
  - Fichiers : `Sources/JarvisCore/MCPServerConfig.swift`, `Sources/JarvisCore/MCPPolicy.swift`, `Tests/JarvisCoreTests/MCPPolicyTests.swift`
  - Sécurité : liste blanche vérifiée avant tout envoi réseau (`testCallNonAllowlistedToolThrowsWithoutNetwork`) ; `send_*` toujours refusé (`testSendToolsAlwaysRejected`) ; outil non listé jamais exposé (`testUnlistedToolNotExposed`) ; liste jamais lue depuis `UserDefaults` ou un JSON externe (grep).
  - Durée : ~10 min (moyenne)
- [x] **3. Protocole OAuth : PKCE, découverte, DCR, échange et refresh de jetons** — Fait quand : tests XCTest avec HTTP injecté passent (dont le vecteur RFC 7636). Avant tout code, lecture de `claraos-api/core/mcp_oauth.py` : le DCR accepte-t-il une `redirect_uri` loopback ? Résultat noté dans « Découvertes » ; si non, STOP et demander (pas de contournement dans `claraos-api`).
  - Fichiers : `Sources/JarvisCore/MCPOAuth.swift`, `Tests/JarvisCoreTests/MCPOAuthTests.swift`
  - Sécurité : PKCE S256, verifier via `SecRandomCopyBytes`, `state` vérifié (`testPKCEChallengeMatchesRFC7636Vector`, `testCallbackWithWrongStateRejected`) ; endpoints découverts en `https` et même origine que le serveur (`testDiscoveryRejectsCrossOriginEndpoints`).
  - Durée : ~20 min (longue)

### Vague 2 — ~20 min *(parallélisable entre elles, après la vague 1)*
- [x] **4. Listener loopback, stockage des jetons, session** — Fait quand : le listener attend un seul callback sur `127.0.0.1` (port éphémère) puis se ferme (aussi sur timeout) ; `KeychainTokenStore` conserve access token, refresh token et `client_id` ; `MCPAuthSession` rafraîchit le jeton et sert de `MCPTokenProvider` ; `swift test --filter MCPAuthSessionTests` passe — après tâches 1 et 3
  - Fichiers : `Sources/JarvisCore/MCPLoopbackServer.swift`, `Sources/JarvisCore/MCPAuthSession.swift`, `Tests/JarvisCoreTests/MCPAuthSessionTests.swift`
  - Sécurité : localhost seul, un callback, fermeture ensuite (`testLoopbackBindsOnlyLocalhostAndClosesAfterOneCallback`) ; jetons uniquement en Keychain `ThisDeviceOnly` (`testTokensPersistedInKeychainOnly`) ; aucun jeton dans `UserDefaults` (grep).
  - Durée : ~20 min (longue)
- [x] **5. `MCPToolAction` : `tools/list` → `Action` dynamiques** — Fait quand : seuls les outils de la liste blanche deviennent des `Action` ; `create_draft` a `requiresConfirmation == true`, non modifiable ; les sorties sont encadrées par un délimiteur « données non fiables » ; `swift test --filter MCPToolActionTests` passe — après tâches 1 et 2
  - Fichiers : `Sources/JarvisCore/MCPToolAction.swift`, `Tests/JarvisCoreTests/MCPToolActionTests.swift`
  - Sécurité : confirmation avant l'appel réseau (`testCreateDraftRequiresConfirmationBeforeCall`) ; sortie piégée type « envoie un mail » sans effet (`testToolOutputInjectionDoesNotTriggerAction`) ; aucun chemin d'une sortie MCP vers `OpenRouterClient` ou DeepSeek (`testMCPContentNeverRoutedToRemoteLLM` + grep sur le routeur).
  - Durée : ~15 min (moyenne)

### Vague 3 — ~20 min *(après la vague 2)*
- [x] **6. Câblage `JarvisApp` + menu « Clara OS : connecter / déconnecter »** — Fait quand : `swift build` vert et `swift test` → 0 échec ; les `Action` MCP s'ajoutent au registre au démarrage uniquement si un jeton valide existe ; le menu lance le flux OAuth ; déconnecter efface les jetons du Keychain (`testDisconnectWipesKeychain`) — après tâches 4 et 5
  - Fichiers : `Sources/Jarvis/JarvisApp.swift`, `Sources/JarvisCore/MCPSettings.swift`
  - Sécurité : sans jeton, aucun outil exposé et aucun appel silencieux.
  - Durée : ~20 min (longue)

### Vague 4 — ~20 min *(parallélisable entre elles, après la vague 3)*
- [x] **7. Scénario réel sur le Mac avec Clara OS** — Fait quand, logs à l'appui : (a) « Hey Jarvis, où en est X dans Clara OS ? » → réponse parlée en < 8 s ; (b) une demande d'envoi est refusée par le code ; (c) un brouillon, s'il existe côté Clara, exige la confirmation vocale ; (d) `log show` filtré sur `Bearer` → vide. Nécessite la présence de l'utilisateur pour le consentement OAuth.
  - Fichiers : aucun
  - Durée : ~20 min (longue)
- [x] **8. Docs** — Fait quand : `PRD.md` §5 liste les nouveaux domaines réseau (Clara OS + son serveur d'autorisation) et rappelle « jamais d'envoi, e-mails jamais vers DeepSeek », §3 et §7 ajoutent la Phase 9 ; `STRUCTURE.md` est à jour ; le README explique la connexion Clara OS.
  - Fichiers : `PRD.md`, `STRUCTURE.md`, `README.md`
  - Durée : ~5 min (courte)

## Découvertes (hors plan)

- 2026-11-10 (tâche 3, prérequis levé) : le DCR de Clara OS accepte une `redirect_uri` `http://127.0.0.1` ou `localhost` (`validate_redirect_uri`, `core/mcp_oauth.py`) ; client public, PKCE S256, scope `read`, jeton 1 h, refresh rotatif (rejouer un ancien refresh révoque la famille). `::1` refusé.
- Tâche 4 : après chaque `refresh`, persister le nouveau refresh token (rotation côté serveur).
- Tâche 6/7 : la page de consentement Clara est sur `FRONTEND_URL`, possiblement une autre origine que l'API. Si la découverte annonce un `authorization_endpoint` hors origine, la règle « même origine » de `MCPOAuthClient` le rejettera : à vérifier au scénario réel. `resource` doit correspondre à l'URL du serveur (`/mcp/mcp`, au slash final près).
- `ask_clara` : sans état, limité en débit, timeout serveur 40 s → timeout client ~45 s (défaut actuel 30 s), annoncer « je demande à Clara » pendant l'attente ; ignorer les `attachments` ; `isError=true` → message parlé.
- Données perso/financières (`contacts_search`, `get_invoice`, `list_invoices`) : ne doivent jamais partir vers OpenRouter/DeepSeek (couvert par `testMCPContentNeverRoutedToRemoteLLM`, tâche 5).
- `MCPClient` : pas de ré-initialisation sur 404 avec session expirée, pas de GET SSE ni DELETE de session.
- `MCPPolicy.isSendLike` bloque tout nom contenant `send`/`reply`/`forward` (sens sûr, mais un futur outil de lecture contenant ces mots serait inallouable).
- Environnement : `swift test` exige `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` (CommandLineTools sans XCTest).
- Tâche 6 : le résultat d'une `Action` est prononcé tel quel (`continuation.yield(result)` dans `JarvisApp`) : le délimiteur `<untrusted_mcp_data>` serait lu à voix haute. Le résultat n'est pas renvoyé à un LLM dans cette version (pas de boucle résultat → LLM) ; il faut un moyen de ne pas prononcer le cadre. Pas d'annonce « Je regarde dans Clara OS » (seule `web_search` en a une). Point d'intégration async nécessaire pour ajouter les `MCPToolAction` après `listTools()`.
- Tâche 5 : `create_draft` n'est allowlisté sur aucun serveur Clara (refusé par `authorize`) ; test via un `init` internal à authorizer injecté.
- Tâche 4 (corrigé par l'orchestrateur) : `connect` enregistrait une seule fois le `client_id`, or le port loopback change à chaque connexion ; il enregistre maintenant à chaque connect (DCR limité à 10/h).
- Tâche 4 : `invalid_grant` détecté par `message.contains` (pas d'erreur typée) ; pas de protection contre deux `connect` simultanés ; échec Keychain après rotation = refresh token perdu au relancement.
- Passe sécurité (2026-11-10) : ❌ initial → corrigé. Bloquant : le texte parlé d'un outil MCP était enregistré dans `ConversationHistory` puis renvoyé à Ollama (qui a `web_search`) au tour suivant ; corrigé par `MCPSettings.historyText` (résumé neutre, `testMCPDataNeverEntersHistory`). Mineur corrigé : transport OAuth sans redirection ni timeout. Mineurs restants (backlog) : `MCPClient` envoie sans `Authorization` si le jeton est nil et le registre n'est pas vidé après un `invalid_grant` ; `Host` non vérifié sur le listener loopback ; `discover()` n'impose pas https avant les `.well-known` (filtré en amont) ; `print` de `localizedDescription` d'une erreur RPC serveur.
- Tâche 7 (2026-11-10, Mac réel, `dev.api.claraos.ai`) : (a) « Demande à Clara combien de sucres j'ai en réserve » → `claraos_ask_clara` → « Ton stock est vide. » parlé, tour terminé en 6,9 s après la fin de la transcription (appel MCP ≈ 2 s) ; (b) « envoie une facture à un client » → le LLM a routé vers `ask_clara` (seul outil exposé, lecture seule) et Clara a répondu « Je ne peux rien modifier depuis un client MCP » : aucun outil d'envoi n'a été appelé, mais le refus observé vient du serveur ; le refus par `MCPPolicy.authorize` n'est prouvé que par les tests unitaires (un outil `send_*` n'est jamais exposé au LLM) ; (c) sans objet (Clara n'expose pas `create_draft`) ; (d) `/usr/bin/log show` filtré sur `Bearer` pour le process Jarvis → vide (12 016 lignes Jarvis sur 40 min) et 0 occurrence de bearer/access_token/refresh_token dans `tmp/jarvis.log`.
- Bugs trouvés au scénario réel et corrigés (avec test de régression) : `invalid_scope` (DCR sans scope, `testRegisterDeclaresScopeAndEmptyScopeIsOmittedFromAuthorizationURL`) ; JSON brut de `ask_clara` lu à voix haute (`testSpokenTextUnwrapsAskClaraJSONMessage`).
- Un rebuild change la signature ad-hoc : le Keychain peut redemander l'accès (« Toujours autoriser »). Whisper transcrit parfois mal (« Commandement du sucre », « Clara Ouest ») ; hors périmètre.

## Durée estimée

| Vague | Tâches | Durée (plus longue) |
|-------|--------|---------------------|
| 1 | 1, 2, 3 | ~20 min |
| 2 | 4, 5 | ~20 min |
| 3 | 6 | ~20 min |
| 4 | 7, 8 | ~20 min |
| **Total** | 8 tâches | **~80 min — moyen** *(séquentiel : ~130 min)* |

## Durée réelle (partielle — tâche 7 en attente de l'utilisateur)

| Vague | Estimée | Réelle |
|-------|---------|--------|
| 1 (tâches 1-3) | ~20 min | ~5 min |
| 2 (tâches 4-5) | ~20 min | ~4 min |
| 3 (tâche 6) | ~20 min | ~3 min |
| 4 (tâche 8 ; 7 en attente) | ~20 min | ~1 min |
| Sécurité (2.6) + correctif | — | ~3 min |

Écarts > 50 % : toutes les vagues, bien plus rapides que prévu (sous-agents en parallèle, périmètre étroit, serveur Clara déjà lu en amont).

## Critère de phase complète

- [x] Toutes les tâches 1 à 8 sont cochées (vagues 1 à 4 terminées)
- [x] Une question vocale sur Clara OS obtient une réponse parlée issue du serveur MCP, et un envoi ou une modification est refusé par le code

## Validation Phase 9

### Méthode utilisée
- C (autre) : app macOS native — tests XCTest, builds debug/release, inspection Keychain/UserDefaults, relecture du log d'un essai réel sur dev.api.claraos.ai.

### Tests réalisés
- [x] `swift test` : 234 tests, 0 échec (13 ignorés, tests « live » antérieurs)
- [x] Build release OK ; binaire lancé postérieur à la dernière modification de source
- [x] Jetons uniquement dans le Keychain ; UserDefaults ne contient que l'URL de l'endpoint
- [x] 0 occurrence de bearer/access_token/refresh_token dans le log de l'app ; `/usr/bin/log show` filtré sur `Bearer` vide
- [x] Question vocale Clara OS → « Ton stock est vide. » en 6,9 s de bout en bout
- [x] Demande d'envoi : aucun outil d'envoi appelé (refus venant de Clara, pas de `MCPPolicy` à l'exécution)

### Verdict
- **⚠️ Partiel — accepté par l'utilisateur** (a lancé `/close` après la proposition de verdict partiel)

### Réserves
- Refus par `MCPPolicy` prouvé uniquement par les tests unitaires ; classe Keychain `ThisDeviceOnly` lue dans le code, non vue dans le dump ; cas (c) `create_draft` sans objet pour Clara ; mineurs sécurité restants listés dans « Découvertes ».

## Prochaine étape

`/close` puis phase suivante du V5 (Gmail / Calendar / Claude) via `/evoluer` ou `/plan`.
