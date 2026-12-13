# PRD — jarvis-anglais

**Niveau** : STANDARD

## 1. Vision

Assistant vocal de bureau pour macOS, à écoute active par wake word, qui converse en
français et en anglais (détection automatique), exécute des actions sur le Mac et répond
à voix haute. LLM local (Ollama) par défaut, cloud (OpenRouter) en renfort. Usage perso.

## 2. Personas

- **Seb (unique utilisateur)** — travaille sur Mac toute la journée. Veut déléguer à la
  voix des actions courantes, s'entraîner à l'anglais à l'oral, et faire des recherches
  sans quitter son travail. Douleur : changer de contexte pour ouvrir/chercher/demander.

## 3. Scope actuel (V1)

### Core
- [x] Écoute active : wake word « Jarvis » (VAD + STT local), réponse vocale
- [x] Conversation fluide FR/EN avec détection automatique de la langue
- [x] Ouvrir des applications à la voix
- [x] Résumé des tâches/événements du jour (agenda)
- [x] Mode apprentissage de l'anglais (conversation, corrections orales)
- [x] Recherche via LLM cloud (OpenRouter, Perplexity Sonar)
- [x] Mot d'activation « Hey Jarvis » (transcription fiable, ≥ 9/10)
- [x] TTS local premium via Ollama Phonon (anglais), repli voix système (V3)
- [x] Fenêtre de suivi de 60 s : après une réponse, enchaîner sans « Hey Jarvis » (V4)
- [ ] Client MCP : interroger Gmail et Clara OS à la voix, lecture + brouillons Gmail (V5)
  - [x] Phase 9 : socle client MCP + Clara OS en lecture
  - [ ] Phase 11 : Gmail via serveur MCP local (lecture + brouillons, jamais d'envoi) ; prochain rendez-vous via EventKit (Calendar MCP et Claude retirés de V5)
- [ ] Mémoire locale, heure et météo du lieu mémorisé : « retiens que… », « oublie… », « quelle heure est-il ? », météo sans lieu (V6)

### Technique
- [x] App Swift/SwiftUI « menu bar » (icône d'état : écoute / réflexion / parle)
- [x] STT local WhisperKit ; TTS voix système (AVSpeechSynthesizer)
- [x] LLM local Ollama (HTTP localhost) + routeur local/cloud selon l'intention
- [x] Clé OpenRouter dans le Keychain macOS
- [x] Permissions macOS gérées : Micro, Calendriers, Rappels (Automation non requise par NSWorkspace ; à ajouter si une action AppleScript arrive)
- [ ] Package `.pkg` installant l'app dans /Applications

## 4. Hors scope (différé)

- [ ] Rédaction d'e-mails — V2 ; brouillon uniquement, jamais d'envoi auto
- [x] TTS local premium (ex. Kokoro) — V2, après avoir jugé les voix système → déplacé en V3 (Phonon via Ollama)
- [ ] Moteur wake word dédié (Porcupine / openWakeWord) — si batterie/faux positifs gênent
- [ ] Écoute continue sans mot d'activation — trop de faux déclenchements
- [ ] Notarisation Apple / distribution à d'autres — usage perso uniquement

## 5. Constraints non-négociables

- macOS uniquement ; usage personnel, mono-utilisateur
- Toute action destructive ou sortante exige une confirmation vocale explicite
- Aucun envoi automatique d'e-mail ou de message
- Aucune clé en clair dans le repo ni dans les préférences (Keychain)
- Voix (STT + TTS) traitée en local ; seul le texte de la requête part vers le cloud
- Mémoire locale uniquement (JSON dans Application Support/Jarvis, 0600), jamais envoyée au cloud hors requête `web_search`
- DeepSeek réservé aux demandes non sensibles (serveurs hors UE), jamais les e-mails
- Réseau : Ollama local, OpenRouter, et (Phase 9) le serveur MCP Clara OS + son serveur d'autorisation OAuth (même origine que l'API Clara, URL saisie dans le menu) ; écoute loopback `127.0.0.1` le temps du consentement OAuth ; (Phase 11) serveur Gmail MCP local en loopback, lancé à la main, seul à contacter Google
- Client MCP : liste blanche d'outils en lecture imposée par le code, jamais d'envoi (`send_*`, SMS, WhatsApp, Telegram refusés) ; sorties MCP jamais envoyées à OpenRouter ni DeepSeek ; jetons OAuth de Jarvis uniquement dans le Keychain (ceux de Google restent en clair côté serveur Gmail local)
- Mails : résumés par Ollama local seulement (sans outils, hôte loopback, modèle non cloud), jamais gardés dans l'historique
- Anglais et français : conversation fluide dans les deux

## 6. Success Criteria

- Wake word → début de la réponse vocale en < 3 s sur requête locale simple
- Détection FR/EN correcte sur ≥ 95 % de 40 phrases de test (20 FR, 20 EN)
- Aucune action sensible exécutée sans confirmation (vérifié sur les cas du périmètre)
- Faux déclenchements du wake word : < 1 par heure en bureau calme
- Installation : le `.pkg` produit une app lançable depuis Applications, sans terminal
- Coût OpenRouter mensuel mesuré et jugé acceptable

## 7. Implementation Phases

- **Phase 1 — Boucle voix de bout en bout** ✅ Terminée le 2026-10-07 : app menu bar, wake word, WhisperKit, Ollama,
  TTS système, FR/EN auto. Valide les hypothèses STT/latence/modèle Ollama sur ce Mac.
- **Phase 2 — Actions Mac + confirmation** ✅ Terminée le 2026-10-07 : ouvrir des apps, agenda du jour, permissions,
  garde-fou de confirmation vocale.
- **Phase 3 — Cloud hybride** ✅ Terminée le 2026-10-07 : OpenRouter, outil `web_search` (le LLM local route),
  recherche Sonar, clé dans le Keychain.
- **Phase 4 — Apprentissage de l'anglais + polish** ✅ Terminée le 2026-10-07 : mode apprentissage (commande vocale,
  1 correction max), historique en RAM, réglages (modèle, voix, niveau), erreurs parlées FR/EN, banc FR/EN 39/40.
  Réserve : « Jarvis » est souvent mal transcrit par Whisper (écoute active à retravailler), voix anglaise à améliorer.
- **Phase 5 — Packaging** ✅ Terminée le 2026-10-07 : `Jarvis.app` signée ad-hoc, `.pkg` vers /Applications, « Lancer à la connexion »,
  icônes, README d'installation. Réserve : test d'installation propre déclaré par l'utilisateur, non observé par Claude.
- **Phase 9 — Client MCP vocal (socle + Clara OS)** ✅ Terminée le 2026-11-10 : client HTTP streamable maison, OAuth 2.1 PKCE loopback, jetons Keychain, liste blanche en code, menu « Connecter Clara OS… ». Scénario réel validé sur dev.api.claraos.ai ; refus d'envoi prouvé par les tests, pas à l'exécution (cf docs/plans/phase-9-plan.md).

**V2 (livré le 2026-11-03)** — Mot d'activation « Hey Jarvis » (cf docs/specs/SPEC-2026-10-07-wakeword-mac.md). Réserve : mesure réelle 4/6 au premier coup (5/6 avec « Et Jarvis »), 0 faux positif ; ≥ 9/10 sur 10 essais non démontré, accepté par l'utilisateur.
**V3 (livré le 2026-11-03)** — TTS Phonon via Ollama, anglais seulement (voix Elodie-Rose) ; français sur la voix système Aurélie Enhanced ; repli voix système (cf docs/specs/SPEC-2026-10-26-tts-phonon-ollama.md)
**V4 (livré le 2026-11-09)** — Fenêtre de suivi de 60 s après une réponse : commandes sans « Hey Jarvis », relancée à chaque tour réussi (cf docs/plans/phase-8-plan.md)
**V5 (en cours)** — Client MCP vocal (cf docs/specs/SPEC-2026-11-09-client-mcp-voice.md) ; extension Gmail (2026-11-10)

## 8. Risks & Mitigations

- **Risque** : Whisper gère mal le changement de langue en milieu de phrase → **Mitigation** :
  tester en Phase 1 ; détection par segment, repli sur la langue de la phrase précédente.
- **Risque** : wake word par STT = CPU/batterie élevés, mal transcrit → **Mitigation** :
  VAD en amont ; migrer vers Porcupine/openWakeWord si dépassé.
- **Risque** : voix système FR/EN de qualité insuffisante → **Mitigation** : TTS premium en V2.
- **Risque** : modèle Ollama trop lent selon la RAM → **Mitigation** : choisir un modèle
  plus petit ; mesurer en Phase 1 ; basculer cloud si besoin.
- **Risque** : `.pkg` non notarisé bloqué par Gatekeeper → **Mitigation** : installation
  locale sans quarantaine, ou clic droit > Ouvrir ; notariser seulement si distribué.
- **Risque** : Claude Pro inutilisable comme backend (conditions Anthropic, non vérifié) →
  **Mitigation** : OpenRouter / API ; vérifier les conditions avant tout contournement.
