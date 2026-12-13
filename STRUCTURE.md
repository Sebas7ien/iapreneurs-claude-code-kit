# STRUCTURE.md — Carte d'architecture du projet

> Ce fichier est **rempli automatiquement par `/architect`** Étape 6.5 après scaffold du repo. Il est ensuite **lu par `/prime`** au début de chaque session pour charger le contexte d'architecture rapidement.
>
> Tu peux le mettre à jour à la main si tu réorganises le projet après le scaffold initial. `/architect` ne réécrit pas par-dessus si le fichier existe déjà — il appendera dans une section "Modifications post-scaffold" si tu relances l'étape 6.

## Arborescence

<!-- architect:directories -->
- `Sources/Jarvis/` — exécutable : app menu bar SwiftUI, point d'entrée, câblage
- `Sources/JarvisCore/` — bibliothèque testable : routeur local/cloud, détection de langue, garde-fou de confirmation
- `Tests/JarvisCoreTests/` — tests XCTest de JarvisCore
- `scripts/` — scripts du kit + packaging : `build-app.sh` (`dist/Jarvis.app`, signature ad-hoc), `build-pkg.sh` (`dist/Jarvis-<version>.pkg`), `make-icon.swift` (`AppIcon.icns`)
- `docs/`, `memory/`, `templates/` — kit de travail (PRD, plans, brainstorms, ADR)
<!-- /architect:directories -->

## Patterns clés

<!-- architect:patterns -->
- Logique métier dans `JarvisCore` (sans UI, testable) ; `Jarvis` ne fait que du câblage et de l'UI
- Pipeline voix : wake word (VAD + STT) → STT → routeur d'intentions → LLM (Ollama ou OpenRouter) → TTS
- Toute action sensible passe par le garde-fou de confirmation vocale (aucune exécution directe)
- Secrets uniquement dans le Keychain macOS ; réseau limité à Ollama local, OpenRouter (Phase 9) le serveur MCP Clara OS configuré par l'utilisateur et (Phase 11) un serveur Gmail MCP local en loopback
- MCP : `MCPPolicy.authorize` (liste blanche en code) avant tout appel réseau ; sorties MCP encadrées « données non fiables », prononcées mais jamais renvoyées à un LLM, sauf Gmail : résumé par `MCPSummarizer` (Ollama local, sans outils), ligne neutre dans l'historique
<!-- /architect:patterns -->

## Tests

<!-- architect:tests -->
- Tests XCTest dans `Tests/JarvisCoreTests/`, un fichier `{Type}Tests.swift` par type testé
- Lancer : `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test`
  (Xcode.app est installé mais non sélectionné ; les Command Line Tools seuls n'ont ni XCTest ni Testing)
- Pas de Playwright : projet natif, vérification manuelle des parcours voix
<!-- /architect:tests -->

## Conventions d'arborescence

<!-- architect:conventions -->
- Types et fichiers Swift en PascalCase, un type principal par fichier (`LanguageDetector.swift`)
- Cible macOS 14 minimum (`.macOS(.v14)`) ; Swift 6 (tools-version 6.0)
- Code, commentaires et commits en anglais
<!-- /architect:conventions -->

## Intégrations externes

<!-- structure:integrations -->
- Ollama (LLM local, HTTP `localhost:11434`) — livré ; `GET /api/tags` pour lister les modèles du menu
- WhisperKit (STT local) — prévu Phase 1, dépendance à valider avant installation
- OpenRouter (LLM cloud, `perplexity/sonar`, outil `web_search`) — livré Phase 3 ; clé dans le Keychain (`KeychainSecretStore`), saisie via le menu
- EventKit (agenda), NSWorkspace / AppleScript (ouvrir des apps) — prévu Phase 2
- Ollama Phonon (TTS local, `POST /v1/audio/speech`) — V3 en cours ; repli sur la voix système
- Serveurs MCP (Gmail, Calendar, Claude, Clara OS) — V5 ; Phase 9 livre Clara OS seul (HTTP streamable `/mcp/mcp`, OAuth 2.1 PKCE + DCR, redirection loopback) ; config déclarative, liste blanche lecture + brouillons (ADR-004)
<!-- /structure:integrations -->

## Fichiers clés

<!-- structure:key-files -->
- `Package.swift` — définition du package (cibles Jarvis, JarvisCore, JarvisCoreTests)
- `Sources/Jarvis/main.swift` — point d'entrée (placeholder)
- `Sources/JarvisCore/JarvisCore.swift` — placeholder de la bibliothèque
- `Sources/JarvisCore/Action.swift` — protocole `Action` + `ActionRegistry` ; actions : `OpenAppAction`, `TodayAgendaAction`, `WebSearchAction`
- `Sources/JarvisCore/LaunchAtLogin.swift` — `LoginItemService` + `LaunchAtLogin` (logique du toggle « Lancer à la connexion », `SMAppService` côté `Sources/Jarvis/`)
- `Sources/JarvisCore/SecretStore.swift` — `SecretStore` + `KeychainSecretStore` ; `OpenRouterClient.swift` — client Sonar
- `Sources/JarvisCore/PracticeMode.swift` — `PracticeCommand` (entrée/sortie du mode par la voix), `PracticePrompt`, `EnglishLevel` ; `ConversationHistory.swift` — fenêtre de 10 tours en RAM, expire après 5 min
- `Sources/JarvisCore/PracticeSettings.swift`, `OllamaSettings.swift` — réglages `UserDefaults` (niveau, voix FR/EN, modèle Ollama) ; `AssistantError.swift` — erreurs parlées FR/EN + ligne « Dernière erreur » du menu
- `Sources/JarvisCore/MCPClient.swift` (client HTTP streamable), `MCPOAuth.swift` (PKCE, découverte, DCR, jetons), `MCPLoopbackServer.swift` (callback `127.0.0.1`), `MCPAuthSession.swift` (+ `KeychainTokenStore`, `MCPTokenProvider`), `MCPServerConfig.swift` / `MCPPolicy.swift` (config + liste blanche), `MCPToolAction.swift` (`Action`s dynamiques), `MCPSettings.swift` (endpoint, câblage, texte parlé)
- `Sources/JarvisCore/MemoryStore.swift` (`MemoryFact`, `FileMemoryStore`, plafonds 50 faits / 200 caractères), `MemoryActions.swift` (`remember`, `forget` avec confirmation), `MemoryPrompt.swift` (faits injectés comme données non fiables), `CurrentTimeAction.swift` (`current_time`, Europe/Paris) ; `Sources/Jarvis/MemoryMenuView.swift` — sous-menu « Mémoire » (lister, ajouter, oublier)
- `docs/plans/phase-N-bench.md` — mesures par phase (latence, coût)
- `PRD.md` — périmètre et phases ; `memory/decisions.md` — ADR-001
<!-- /structure:key-files -->

## Évolutions livrées (résumé)

<!-- structure:evolutions-summary -->
_(Maintenu par /evoluer après chaque livraison. 1 ligne par évolution livrée, lien vers `docs/specs/SPEC-{date}-{slug}.md`. Vide à l'init.)_
- V3 (2026-10-26) — TTS Phonon via Ollama : `Speaker` passe par Ollama avec repli système (cf `docs/specs/SPEC-2026-10-26-tts-phonon-ollama.md`)
- V5 (2026-11-09) — Client MCP vocal : `JarvisCore` gagne un client MCP et des `Action`s dynamiques filtrées par liste blanche (cf `docs/specs/SPEC-2026-11-09-client-mcp-voice.md`)
<!-- /structure:evolutions-summary -->
