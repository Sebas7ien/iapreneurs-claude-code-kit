# Plan — Phase 2 : Actions Mac + confirmation

> PRD parent : `PRD.md`
> Date : 2026-10-07

## Décisions de cadrage

- Intention : tool-calling Ollama (`open_app`, `today_agenda`) ; sans `tool_calls`, conversation Phase 1 inchangée.
- Agenda : événements du jour + rappels dus ou en retard (EventKit, permissions Calendriers + Rappels).
- Confirmation : mécanisme générique (`requiresConfirmation` par action) ; aucune action actuelle confirmée, prouvé par une action factice en test.
- Apps : apps installées par nom, recherche floue, alias dans `~/Library/Application Support/Jarvis/aliases.json`.
- Aucune nouvelle dépendance (AppKit, EventKit).
- À trancher : la permission « Automation » du PRD n'est pas requise par `NSWorkspace` ; à décocher du PRD ou reporter à la première action AppleScript (au `/close`).

## Tâches

- [x] **1. Tool-calling dans `OllamaClient`** — Fait quand : `stream` accepte une liste d'outils et émet des événements `.text` / `.toolCall(name, arguments)`, `OllamaClientTests` (URLProtocol mocké) couvre un `tool_calls` et un flux texte seul, les tests existants passent, et un test live avec un outil factice renvoie un `toolCall` avec `gpt-oss:20b`.
- [x] **2. Cadre d'actions (`Action`, `ActionRegistry`)** — Fait quand : un protocole `Action` (nom, schéma JSON, `requiresConfirmation`, `run(arguments) -> String`) et un registre qui exécute un `toolCall` existent, `ActionRegistryTests` passe (outil inconnu, arguments invalides, erreur d'action → message lisible).
- [x] **3. `OpenAppAction` + `AppResolver`** — Fait quand : `AppResolver` retrouve une app par nom exact, flou (« visual studio » → Visual Studio Code) ou alias de `aliases.json`, `AppResolverTests` passe sur un faux catalogue, et `open_app("Notes")` lance réellement Notes via `NSWorkspace`.
- [x] **4. Garde-fou de confirmation vocale** — Fait quand : `YesNoParser` (oui / ouais / vas-y / yes / yeah / go ahead → oui ; non / annule / no / cancel → non ; le reste → ambigu) et `ConfirmationGate` (pose la question, écoute, timeout 8 s) sont testés par `ConfirmationTests` avec STT et voix simulés : seul un « oui » exécute, tout le reste annule.
- [x] **5. Agenda : événements + rappels du jour** — Fait quand : `AgendaProvider` (EventKit) lit les événements d'aujourd'hui et les rappels dus ou en retard, `Info.plist` contient `NSCalendarsFullAccessUsageDescription` et `NSRemindersFullAccessUsageDescription`, `AgendaFormatterTests` passe (journée vide, un événement, plusieurs, rappel en retard), la popup de permission apparaît au premier usage et un refus donne une phrase parlée explicite.
- [x] **6. Branchement dans la boucle vocale** — Fait quand : `AssistantModel.respond` passe par le tool-calling, la confirmation écoute via le pipeline wake word existant (sans re-déclencher le mot d'activation), et au micro « Jarvis, ouvre Notes » ouvre Notes, « Jarvis, what's on my agenda today? » répond à voix haute en anglais, et une question de conversation simple démarre à l'oral en < 3 s.
- [x] **7. Validation tool-calling et latence** — Fait quand : 10 phrases (5 FR, 5 EN, actions et conversation mélangées) passent dans le vrai pipeline, le bon outil est choisi sur ≥ 9/10 (aucun faux outil sur la conversation), et les latences sont consignées dans `docs/plans/phase-2-bench.md`.

## Critère de phase complète

- [x] Toutes les tâches 1 à 7 sont cochées
- [x] `swift test` : 0 échec
- [x] « Jarvis, ouvre Notes » et « Jarvis, qu'est-ce que j'ai aujourd'hui ? » fonctionnent de bout en bout au micro
- [x] Une action factice marquée sensible ne s'exécute jamais sans « oui »

## Validation Phase 2

- Méthode : C (tests automatisés + tests live synthétiques + vérification manuelle au micro)
- `swift test` : 74 tests, 0 échec ; choix d'outil 10/10 ; « ouvre Notes » et agenda FR/EN OK au micro ; popup de permission OK en `.app`
- **Verdict : ✅ OK** (2026-10-07)

## Prochaine étape

`/execute docs/plans/phase-2-plan.md`

## État d'exécution (2026-10-07)

- Tâches 1 à 4 et 7 : cochées, vérifiées (tests + tests live).
- Mise à jour : tâches 5 et 6 validées à la main par l'utilisateur (popup de permission apparue, agenda lu, « ouvre Notes » OK au micro) une fois l'app lancée comme `.app` signé ad hoc.
- Tâche 5 (avant validation manuelle) : code, `Info.plist` et `AgendaFormatterTests` OK ; chemin « accès refusé » vérifié en live (phrase parlée explicite, le runner de test n'a pas de popup). **Reste à vérifier à la main** : la popup de permission au premier usage dans l'app.
- Tâche 6 : câblage fait (`AssistantModel.respond` en tool-calling, confirmation via le listener wake word), `swift build` OK. **Reste à vérifier au micro** : « Jarvis, ouvre Notes », « Jarvis, what's on my agenda today? », conversation < 3 s (≈ 1,6–2,1 s mesuré en synthétique).

## Découvertes (hors plan)

- 2026-10-07 : lancé en binaire nu (`swift run`), EventKit renvoie `notDetermined` puis `false` sans popup ni erreur. Il faut un vrai bundle `.app` (signé ad hoc) pour que TCC affiche la popup Calendriers/Rappels. À intégrer au script de build `.app` / `.pkg` de la Phase 5 (Info.plist avec `CFBundleExecutable`, `CFBundlePackageType`, `LSUIElement`).
- 2026-10-07 : Whisper entend parfois « Jarvis » de travers (« Service », « Jarvie ») → wake word manqué ; à durcir dans `WakeWordMatcher`.
- 2026-10-07 : la permission « Automation » du PRD n'est pas requise par `NSWorkspace` (cf. cadrage) — à trancher au `/close`.
- 2026-10-07 : STT synthétique « lance Safari » → « Lensafari » ; envisager un fallback flou plus tolérant dans `AppResolver` si ça se reproduit au micro.
