# Brainstorm : JARVIS client MCP

## Idée en 1 phrase
Faire de JARVIS un client MCP pour qu'il interroge à la voix des serveurs externes (Gmail, Google Calendar, Claude, Clara OS) en lecture et en création de brouillons.

## Besoin clarifié
- Pour qui : usage personnel (moi seul), comme le reste de JARVIS.
- Pour quoi : poser des questions vocales du type « mails non lus ? », « mon prochain rendez-vous ? », « où en est X dans Clara OS ? », sans ouvrir une app.
- Contexte : feature à greffer sur JARVIS existant (Phases 1-8 livrées, tool-calling Ollama déjà en place).
- Niveau d'action : **lecture + brouillons uniquement**. Jamais d'envoi ni de modification directe ; la confirmation vocale existante reste obligatoire pour toute création de brouillon.
- Cibles : Gmail, Google Calendar, Claude (serveur MCP à interroger), Clara OS (projet perso, serveur MCP déjà existant). Les quatre sont voulus dès la V1.

## Contraintes connues
- Stack native Swift/SwiftUI, secrets dans le Keychain, LLM Ollama local par défaut.
- Confirmation vocale obligatoire pour les actions (déjà dans `Confirmation.swift`).
- Pas de dépendance ajoutée sans la signaler (un SDK MCP Swift en serait une).
- Mode de connexion non tranché (laissé ouvert).

## Points d'intégration repérés dans le code
- `Action` (protocole, `run(arguments:language:)`) + `ActionRegistry` : chaque outil MCP peut être exposé comme une `Action` dynamique.
- `OllamaClient.events(messages:tools:)` gère déjà les `ToolDefinition` : les outils MCP découverts (`tools/list`) se mappent vers ce format.
- `Agenda.swift` (EventKit) fait déjà du calendrier local : à garder en priorité pour l'agenda, le MCP Calendar ne le double pas forcément.
- `Package.swift` n'a que WhisperKit : un client MCP est soit un SDK, soit un petit client JSON-RPC maison.

## Alternatives explorées
- **Config fichier + serveurs à moi** (stdio local ou HTTP, tokens Keychain) : simple, maîtrisé, adapté à Clara OS et à un MCP Gmail/Calendar tiers. Probablement la base.
- **Réutiliser les connecteurs claude.ai** : évite de refaire l'OAuth Google, mais couplage à un compte et à un flux d'auth non conçu pour une app tierce. À vérifier.
- **Tout passer par Claude comme intermédiaire** (JARVIS appelle Claude, qui appelle les MCP) : une seule intégration, mais dépend du réseau et du coût, et contredit l'esprit « local d'abord ».

## Direction recommandée
- Construire un **client MCP générique** (config déclarative des serveurs, découverte des outils, exposition au LLM comme `Action`s), puis brancher les quatre serveurs par configuration plutôt que par code spécifique.
- Un **garde-fou central** : liste blanche des outils autorisés par serveur (lecture + `create_draft` seulement), pour que « pas d'envoi » soit imposé par le code et non par le prompt.
- Découper la livraison en phases malgré le « tout en parallèle » voulu : le socle est commun, Clara OS (déjà en MCP) sert de premier test réel, puis Gmail/Calendar (OAuth), puis Claude.

## Hypothèses encore à valider
- [ ] Quel transport expose Clara OS (stdio ou HTTP/SSE) et quelle auth ?
- [ ] Existe-t-il un serveur MCP Gmail/Calendar utilisable hors claude.ai, et comment gérer l'OAuth Google dans une app menu bar ?
- [ ] Que signifie « Claude comme serveur MCP » : quel serveur, quels outils ?
- [ ] Un modèle Ollama local choisit-il correctement parmi 20+ outils MCP ? Sinon, filtrer les outils selon la requête ou sélectionner un sous-ensemble par serveur.
- [ ] Faut-il un SDK Swift MCP officiel ou un client JSON-RPC minimal maison (impact sur la règle « signaler les dépendances ») ?
- [ ] Les sorties MCP (mails, agenda) contiennent des données externes : risque d'injection de prompt vers les outils de brouillon. À traiter dans le plan sécurité.

## Inspirations (si Phase B faite)
Phase B non faite (recherche web non demandée). Exploration de la codebase seulement, voir « Points d'intégration ».

## Prochaine étape suggérée
Voir le handoff ci-dessous (choix utilisateur).
