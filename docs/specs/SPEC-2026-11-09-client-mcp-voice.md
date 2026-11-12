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

## Extension — Gmail + Calendar (2026-11-10)

> Phase 9 a livré le socle et Clara OS en lecture. Cette extension branche Gmail et Google Calendar sur le même client générique.

### Feature

Brancher Gmail (lecture + `create_draft`) et Google Calendar (lecture) via un **serveur MCP tiers open source en HTTP**, déclaré par la config existante (`MCPServerConfig`), sans code spécifique par serveur.

**Critère de succès** : « mails non lus ? » et « mon prochain rendez-vous ? » obtiennent une réponse parlée en < 8 s ; tout outil d'envoi (`send_*`, `reply`, `forward`) est refusé par `MCPPolicy` ; tout brouillon exige la confirmation vocale.

### Examples

- « Jarvis, mails non lus ? » → outil Gmail en lecture → résumé parlé.
- « Quel est mon prochain rendez-vous ? » → outil Calendar en lecture → réponse parlée (EventKit local reste prioritaire pour l'agenda du jour).
- « Prépare un brouillon de réponse à Marc » → confirmation vocale → `create_draft`, jamais d'envoi.

### Hypothèses à lever au /plan (tâche 1 = recherche)

- [ ] Quel serveur MCP Gmail/Calendar open source en HTTP ; quel OAuth Google dans une app menu bar (jetons dans le Keychain).
- [ ] Noms exacts des outils lecture / brouillon, pour la liste blanche de `MCPPolicy` (constantes en code, jamais lues d'une config).
- [ ] Sélection d'outils par requête ou par serveur : un modèle Ollama local choisit mal parmi 20+ outils.
- [ ] Domaines réseau nouveaux à ajouter au PRD § 5 ; les e-mails ne partent jamais vers DeepSeek ni OpenRouter.

### Considerations

- Les sorties Gmail (mails) sont des données externes non fiables : encadrées, prononcées, jamais renvoyées à un LLM (même règle que Clara OS).
- Le brouillon est le seul outil d'écriture ; injection de prompt via le contenu d'un mail vers `create_draft` à traiter dans le plan sécurité.
- ADR et mise à jour de STRUCTURE.md : après le choix du serveur, par `/close`.
