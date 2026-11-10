# Plan — Phase 9 : Client MCP vocal (socle + Clara OS)

> PRD parent : `PRD.md`
> SPEC : `docs/specs/SPEC-2026-11-09-client-mcp-voice.md`
> Date : 2026-11-10

Client MCP maison (HTTP streamable, sans nouvelle dépendance), auth OAuth 2.1 PKCE loopback, jetons dans le Keychain. Liste blanche d'outils imposée par le code (lecture + `create_draft`, jamais `send_*`). Seul Clara OS (`claraos-api`, endpoint `/mcp/mcp`) est branché ; Gmail, Calendar et Claude = phases suivantes. `docs/security-checklist.md` absente : passe sécurité sur la baseline seule.

## Tâches

### Vague 1 — ~20 min
- [ ] **1. `MCPClient` HTTP streamable** — Fait quand : `initialize`, `tools/list` et `tools/call` passent contre un faux serveur local, en réponse JSON et en SSE ; le client prend un `MCPTokenProvider` pour le bearer ; `swift test --filter MCPClientTests` passe.
  - Fichiers : `Sources/JarvisCore/MCPClient.swift`, `Tests/JarvisCoreTests/MCPClientTests.swift`
  - Sécurité : `https` obligatoire sauf loopback en test (`testRejectsPlainHTTPRemote`) ; pas de `Authorization` sur redirection cross-origin (`testBearerNotSentOnCrossOriginRedirect`) ; taille et durée plafonnées (`testOversizedResponseRejected`) ; aucun token dans les logs (grep `Authorization|access_token` sur print/log → vide).
  - Durée : ~20 min (longue)
- [ ] **2. Config déclarative + liste blanche en code** — Fait quand : `MCPServerConfig` décrit un serveur (id, URL) ; `MCPPolicy` porte en constante de code la liste blanche Clara OS, avec des noms d'outils réels lus dans `claraos-api/mcp_server.py` ; `swift test --filter MCPPolicyTests` passe.
  - Fichiers : `Sources/JarvisCore/MCPServerConfig.swift`, `Sources/JarvisCore/MCPPolicy.swift`, `Tests/JarvisCoreTests/MCPPolicyTests.swift`
  - Sécurité : liste blanche vérifiée avant tout envoi réseau (`testCallNonAllowlistedToolThrowsWithoutNetwork`) ; `send_*` toujours refusé (`testSendToolsAlwaysRejected`) ; outil non listé jamais exposé (`testUnlistedToolNotExposed`) ; liste jamais lue depuis `UserDefaults` ou un JSON externe (grep).
  - Durée : ~10 min (moyenne)
- [ ] **3. Protocole OAuth : PKCE, découverte, DCR, échange et refresh de jetons** — Fait quand : tests XCTest avec HTTP injecté passent (dont le vecteur RFC 7636). Avant tout code, lecture de `claraos-api/core/mcp_oauth.py` : le DCR accepte-t-il une `redirect_uri` loopback ? Résultat noté dans « Découvertes » ; si non, STOP et demander (pas de contournement dans `claraos-api`).
  - Fichiers : `Sources/JarvisCore/MCPOAuth.swift`, `Tests/JarvisCoreTests/MCPOAuthTests.swift`
  - Sécurité : PKCE S256, verifier via `SecRandomCopyBytes`, `state` vérifié (`testPKCEChallengeMatchesRFC7636Vector`, `testCallbackWithWrongStateRejected`) ; endpoints découverts en `https` et même origine que le serveur (`testDiscoveryRejectsCrossOriginEndpoints`).
  - Durée : ~20 min (longue)

### Vague 2 — ~20 min *(parallélisable entre elles, après la vague 1)*
- [ ] **4. Listener loopback, stockage des jetons, session** — Fait quand : le listener attend un seul callback sur `127.0.0.1` (port éphémère) puis se ferme (aussi sur timeout) ; `KeychainTokenStore` conserve access token, refresh token et `client_id` ; `MCPAuthSession` rafraîchit le jeton et sert de `MCPTokenProvider` ; `swift test --filter MCPAuthSessionTests` passe — après tâches 1 et 3
  - Fichiers : `Sources/JarvisCore/MCPLoopbackServer.swift`, `Sources/JarvisCore/MCPAuthSession.swift`, `Tests/JarvisCoreTests/MCPAuthSessionTests.swift`
  - Sécurité : localhost seul, un callback, fermeture ensuite (`testLoopbackBindsOnlyLocalhostAndClosesAfterOneCallback`) ; jetons uniquement en Keychain `ThisDeviceOnly` (`testTokensPersistedInKeychainOnly`) ; aucun jeton dans `UserDefaults` (grep).
  - Durée : ~20 min (longue)
- [ ] **5. `MCPToolAction` : `tools/list` → `Action` dynamiques** — Fait quand : seuls les outils de la liste blanche deviennent des `Action` ; `create_draft` a `requiresConfirmation == true`, non modifiable ; les sorties sont encadrées par un délimiteur « données non fiables » ; `swift test --filter MCPToolActionTests` passe — après tâches 1 et 2
  - Fichiers : `Sources/JarvisCore/MCPToolAction.swift`, `Tests/JarvisCoreTests/MCPToolActionTests.swift`
  - Sécurité : confirmation avant l'appel réseau (`testCreateDraftRequiresConfirmationBeforeCall`) ; sortie piégée type « envoie un mail » sans effet (`testToolOutputInjectionDoesNotTriggerAction`) ; aucun chemin d'une sortie MCP vers `OpenRouterClient` ou DeepSeek (`testMCPContentNeverRoutedToRemoteLLM` + grep sur le routeur).
  - Durée : ~15 min (moyenne)

### Vague 3 — ~20 min *(après la vague 2)*
- [ ] **6. Câblage `JarvisApp` + menu « Clara OS : connecter / déconnecter »** — Fait quand : `swift build` vert et `swift test` → 0 échec ; les `Action` MCP s'ajoutent au registre au démarrage uniquement si un jeton valide existe ; le menu lance le flux OAuth ; déconnecter efface les jetons du Keychain (`testDisconnectWipesKeychain`) — après tâches 4 et 5
  - Fichiers : `Sources/Jarvis/JarvisApp.swift`, `Sources/JarvisCore/MCPSettings.swift`
  - Sécurité : sans jeton, aucun outil exposé et aucun appel silencieux.
  - Durée : ~20 min (longue)

### Vague 4 — ~20 min *(parallélisable entre elles, après la vague 3)*
- [ ] **7. Scénario réel sur le Mac avec Clara OS** — Fait quand, logs à l'appui : (a) « Hey Jarvis, où en est X dans Clara OS ? » → réponse parlée en < 8 s ; (b) une demande d'envoi est refusée par le code ; (c) un brouillon, s'il existe côté Clara, exige la confirmation vocale ; (d) `log show` filtré sur `Bearer` → vide. Nécessite la présence de l'utilisateur pour le consentement OAuth.
  - Fichiers : aucun
  - Durée : ~20 min (longue)
- [ ] **8. Docs** — Fait quand : `PRD.md` §5 liste les nouveaux domaines réseau (Clara OS + son serveur d'autorisation) et rappelle « jamais d'envoi, e-mails jamais vers DeepSeek », §3 et §7 ajoutent la Phase 9 ; `STRUCTURE.md` est à jour ; le README explique la connexion Clara OS.
  - Fichiers : `PRD.md`, `STRUCTURE.md`, `README.md`
  - Durée : ~5 min (courte)

## Durée estimée

| Vague | Tâches | Durée (plus longue) |
|-------|--------|---------------------|
| 1 | 1, 2, 3 | ~20 min |
| 2 | 4, 5 | ~20 min |
| 3 | 6 | ~20 min |
| 4 | 7, 8 | ~20 min |
| **Total** | 8 tâches | **~80 min — moyen** *(séquentiel : ~130 min)* |

## Critère de phase complète

- [ ] Toutes les tâches 1 à 8 sont cochées (vagues 1 à 4 terminées)
- [ ] Une question vocale sur Clara OS obtient une réponse parlée issue du serveur MCP, et un envoi ou une modification est refusé par le code

## Prochaine étape

`/execute docs/plans/phase-9-plan.md`
