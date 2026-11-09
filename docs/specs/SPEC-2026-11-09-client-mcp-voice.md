# SPEC — Client MCP vocal

> **Version cible** : V5
> **Créé le** : 2026-11-09
> **Status** : draft

## Feature

JARVIS devient un client MCP générique : les serveurs sont décrits par une config déclarative, leurs outils (`tools/list`) sont exposés au LLM comme des `Action` dynamiques. Cibles voulues dès la V1 : Gmail, Google Calendar, Claude et Clara OS (projet perso, serveur MCP existant), en **lecture et création de brouillons uniquement**. Brief : `docs/brainstorms/2026-11-09-jarvis-client-mcp.md`.

**Critère de succès (1 ligne)** : une question vocale (« mails non lus ? ») obtient une réponse parlée issue d'un serveur MCP en < 8 s ; un envoi ou une modification est refusé par le code (liste blanche) ; tout brouillon exige la confirmation vocale.

## Examples

- **Lecture** : « Jarvis, mails non lus ? » → outil MCP Gmail en lecture → résumé parlé.
- **Clara OS** : « Où en est X dans Clara OS ? » → outil MCP Clara OS → réponse parlée.
- **Brouillon** : « Prépare un brouillon de réponse à Marc » → confirmation vocale → `create_draft`, jamais d'envoi.
- **Garde-fou** : le LLM tente un outil `send_*` → refusé par la liste blanche, erreur parlée.

## Documentation

- Spécification MCP (JSON-RPC 2.0, transports stdio et HTTP) : à lire en tâche 1 du plan.
- `Sources/JarvisCore/Action.swift` (`Action`, `ActionRegistry`), `OllamaClient.events(messages:tools:)` (`ToolDefinition`), `Confirmation.swift`.
- `Sources/JarvisCore/Agenda.swift` (EventKit) : reste prioritaire pour l'agenda, le MCP Calendar ne le double pas forcément.

## Considerations

- **Hypothèses à lever au /plan** : transport et auth de Clara OS (stdio ou HTTP/SSE) ; serveur MCP Gmail/Calendar utilisable hors claude.ai et OAuth Google dans une app menu bar ; sens de « Claude comme serveur MCP » ; SDK Swift MCP ou client JSON-RPC maison (toute dépendance est à signaler avant install).
- **Contrainte** : liste blanche d'outils par serveur (lecture + `create_draft`) imposée par le code, pas par le prompt.
- **Contrainte** : PRD § 5 et STRUCTURE disent « réseau = Ollama + OpenRouter » ; la feature l'élargit, à réviser. Les e-mails ne partent jamais vers DeepSeek.
- **Risque** : un modèle Ollama local choisit mal parmi 20+ outils ; prévoir un filtrage par requête ou un sous-ensemble par serveur.
- **Risque** : les sorties MCP (mails, agenda) sont des données externes ; injection de prompt vers les outils de brouillon, à traiter dans le plan sécurité.
- **Phasage proposé** : socle générique, puis Clara OS (premier test réel), puis Gmail/Calendar (OAuth), puis Claude.
