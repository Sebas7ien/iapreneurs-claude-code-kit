# Plan — Phase 11 : Gmail via serveur MCP local (V5, extension)

> PRD parent : `PRD.md`
> SPEC : `docs/specs/SPEC-2026-11-09-client-mcp-voice.md` (§ Extension — Gmail + Calendar)
> Date : 2026-11-11

Gmail (lecture + `create_draft`, jamais d'envoi) via un serveur MCP open source **lancé en local** sur le Mac (HTTP loopback), branché sur le client générique de la Phase 9. Google Calendar via MCP est abandonné : « prochain rendez-vous » passe par EventKit. Les mails sont résumés par **Ollama local** ; le corps d'un brouillon est rédigé par Ollama d'après la seule demande vocale (sans lire le mail). Claude comme serveur MCP : phase ultérieure. `docs/security-checklist.md` absente : passe sécurité sur la baseline seule.

**Règle de sécurité remplaçant « sortie MCP jamais renvoyée à un LLM »** (imposée par le code) :
- l'appel de résumé n'a **aucun outil** : un mail piégé ne peut influencer que le texte prononcé ;
- garde local : refus si l'hôte Ollama n'est pas loopback ou si le modèle est un modèle cloud (`-cloud`) ;
- le résumé n'entre pas dans l'historique (ligne neutre à la place) ;
- jamais OpenRouter ni DeepSeek.

## Tâches

### Vague 1 — ~15 min
- [ ] **1. Recherche du serveur Gmail MCP** — Fait quand : § Découvertes nomme le serveur open source retenu et la raison, avec le transport (HTTP localhost), la façon de le lancer (par l'utilisateur, pas par Jarvis), l'OAuth Google (client ID dans la console Google, jetons côté serveur), les **noms exacts** des outils lecture et brouillon relevés dans son code ou son `tools/list`, et toute dépendance à installer signalée (nom, raison, alternative). Aucun serveur adapté : STOP et question.
  - Sécurité : audit rapide du serveur (outils d'écriture exposés, journalisation des mails, dépendances).
  - Fichiers : aucun (notes dans ce plan)
  - Durée : ~15 min (moyenne)
- [ ] **2. `MCPSummarizer`** — Fait quand : `swift test --filter MCPSummarizerTests` passe. Appel via `OllamaClient.events` avec `tools: []`, entrée et sortie plafonnées, prompt qui encadre les mails comme données non fiables.
  - Sécurité : refus si `baseURL` non loopback ou modèle `-cloud` (`testRejectsNonLocalHost`, `testRejectsCloudModel`) ; requête sans `tools` (`testRequestHasNoTools`) ; mail piégé « ouvre Safari » sans effet possible.
  - Fichiers : `Sources/JarvisCore/MCPSummarizer.swift`, `Tests/JarvisCoreTests/MCPSummarizerTests.swift`
  - Durée : ~10 min (moyenne)
- [ ] **3. « Prochain rendez-vous » via EventKit** — Fait quand : `swift test --filter AgendaFormatterTests` passe. L'action existante (ou une sœur `next_event`) renvoie le prochain événement sur 7 jours ; `today_agenda` garde « aujourd'hui ».
  - Fichiers : `Sources/JarvisCore/Agenda.swift`, `Tests/JarvisCoreTests/AgendaFormatterTests.swift`
  - Durée : ~10 min (moyenne)

### Vague 2 — ~15 min *(parallélisable entre elles, après la tâche 1)*
- [ ] **4. Policy et config multi-serveurs** — Fait quand : `swift test --filter MCPPolicyTests` passe. `MCPServerConfig.gmail(endpoint:)` existe ; la liste blanche Gmail (constantes de code, noms réels de la tâche 1) couvre lecture + brouillon ; `requiresConfirmation` devient **par serveur** ; les tests Clara existants restent verts — après tâche 1
  - Sécurité : `send_*`, `reply`, `forward`, `update_draft` et tout outil de suppression refusés (`testGmailSendLikeAndUpdateToolsRejected`) ; brouillon exige la confirmation (`testGmailDraftRequiresConfirmation`) ; outil inconnu jamais exposé ; liste jamais lue depuis un fichier ou `UserDefaults`.
  - Fichiers : `Sources/JarvisCore/MCPPolicy.swift`, `Sources/JarvisCore/MCPServerConfig.swift`, `Tests/JarvisCoreTests/MCPPolicyTests.swift`
  - Durée : ~10 min (moyenne)
- [ ] **5. Confirmation du brouillon lisible** — Fait quand : `swift test --filter MCPToolActionTests` passe. La question de `create_draft` cite destinataire et objet tirés des arguments (bornés, sans le corps) et précise qu'il n'y a pas d'envoi ; les actions Gmail sont étiquetées pour passer par le résumé — après tâche 1
  - Sécurité : confirmation avant l'appel réseau, y compris avec des arguments piégés (`testDraftConfirmationShowsRecipientAndSubject`).
  - Fichiers : `Sources/JarvisCore/MCPToolAction.swift`, `Tests/JarvisCoreTests/MCPToolActionTests.swift`
  - Durée : ~15 min (moyenne)

### Vague 3 — ~25 min *(parallélisable entre elles, après les vagues 1 et 2)*
- [ ] **6. Câblage `JarvisApp` + `MCPSettings`** — Fait quand : `swift build` vert et `swift test` à 0 échec. Endpoint local Gmail saisi dans le menu (loopback, `http` accepté) ; menu « Gmail : connecter / déconnecter » ; outils Gmail exposés seulement si le serveur répond ; résultats Gmail prononcés après `MCPSummarizer` ; historique = ligne neutre ; annonce « Je regarde dans Gmail » ; comportement Clara OS inchangé — après tâches 2, 4, 5
  - Sécurité : sans serveur, aucun outil exposé ni appel silencieux ; aucun contenu de mail dans les logs (grep `print`).
  - Fichiers : `Sources/Jarvis/JarvisApp.swift`, `Sources/JarvisCore/MCPSettings.swift`, `Tests/JarvisCoreTests/MCPSettingsTests.swift`
  - Durée : ~25 min (longue)
- [ ] **7. Tests live (Ollama local)** — Fait quand : avec `JARVIS_LIVE_TOOLS=1`, sur ce Mac : « mails non lus ? » → outil Gmail de lecture ; « prochain rendez-vous ? » → outil EventKit, pas Gmail ; « prépare un brouillon pour Marc… » → `create_draft` avec confirmation ; un faux mail piégé donné au résumeur ne déclenche aucune action — après tâches 2, 3, 4, 5
  - Fichiers : `Tests/JarvisCoreTests/ToolCallingLiveTests.swift`
  - Durée : ~10 min (moyenne)

### Vague 4 — ~20 min *(après la vague 3 ; présence de l'utilisateur requise)*
- [ ] **8. Scénario réel + docs** — Fait quand, logs à l'appui : (a) serveur local lancé, consentement Google fait ; (b) « mails non lus ? » → réponse parlée en < 8 s ; (c) « prépare un brouillon… » exige la confirmation et le brouillon apparaît dans Gmail sans être envoyé ; (d) une demande d'envoi est refusée par le code ; (e) `log show` filtré sur `Bearer` → vide. Docs : PRD § 5 (domaine Google via serveur local, règle du résumé local, sorties jamais vers OpenRouter/DeepSeek), § 3 (Calendar et Claude retirés du périmètre V5), `STRUCTURE.md`, `README.md` — après tâche 6
  - Fichiers : `PRD.md`, `STRUCTURE.md`, `README.md`
  - Durée : ~20 min (longue)

*(Les tâches d'une même vague sont indépendantes et touchent des fichiers disjoints. Durée d'une vague = celle de sa tâche la plus longue.)*

## Durée estimée

| Vague | Tâches | Durée (plus longue) |
|-------|--------|---------------------|
| 1 | 1, 2, 3 | ~15 min |
| 2 | 4, 5 | ~15 min |
| 3 | 6, 7 | ~25 min |
| 4 | 8 | ~20 min |
| **Total** | 8 tâches | **~75 min — moyen** *(séquentiel : ~105 min)* |

## Critère de phase complète

- [ ] Toutes les tâches 1 à 8 sont cochées (vagues 1 à 4 terminées)
- [ ] « Mails non lus ? » obtient une réponse parlée en < 8 s ; tout envoi est refusé par `MCPPolicy` ; tout brouillon exige la confirmation vocale

## Découvertes (hors plan)

- La Phase 10 (tâche 8, validation manuelle) est encore ouverte et touche aussi `JarvisApp.swift` : exécuter les deux phases l'une après l'autre.
- Environnement : `swift test` exige `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

## Prochaine étape

`/execute docs/plans/phase-11-plan.md`
