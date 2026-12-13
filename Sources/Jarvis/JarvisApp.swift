import AppKit
import AVFoundation
import JarvisCore
import os
import ServiceManagement
import SwiftUI

@MainActor
@Observable
final class AssistantModel {
    private var machine = AssistantStateMachine()
    var state: AssistantState { machine.state }
    private let recorder = MicRecorder()
    private let transcriber = Transcriber()
    private let speaker = Speaker()
    /// Last failure shown in the menu; spoken in the language of the last thing heard.
    private(set) var lastError: String?
    private var lastLanguage = "fr"

    /// Reports a failure out loud and in the menu. Walks the state machine to `speaking`, so the caller must `finishTurn()`.
    private func announce(_ error: AssistantError, language: String? = nil) async {
        print("error: \(error)")
        lastError = error.menuText
        wakeListener?.setPaused(true)
        for step in [AssistantState.listening, .thinking, .speaking] where machine.state.canTransition(to: step) {
            transition(to: step)
        }
        await speaker.speak(error.spoken(language: language ?? lastLanguage), language: language ?? lastLanguage)
    }

    /// Manual path: transcribe the captured samples, then answer.
    private func runTurn(samples: [Float]) async {
        let t0 = Date()
        defer { finishTurn() }
        // Whisper hallucinates text ("Thank you.") on silence, so skip near-silent captures.
        guard MicRecorder.levels(of: samples).peak >= 0.02 else {
            print("Silence detected, skipping STT")
            return
        }
        do {
            let heard = try await transcriber.transcribe(samples)
            print(String(format: "+%.2fs STT [%@] %@", Date().timeIntervalSince(t0), heard.language, heard.text))
            lastLanguage = heard.language
            guard !heard.text.isEmpty else { return }
            await respond(to: heard.text, language: heard.language, t0: t0)
        } catch {
            print("Turn failed: \(error)")
            await announce(.sttFailed)
        }
    }

    /// One store shared by the remember/forget actions and the per-turn system prompt.
    private static let memoryStore = FileMemoryStore()
    private static let baseActions: [any Action] = [
        OpenAppAction(), TodayAgendaAction(), NextEventAction(), WebSearchAction(),
        CurrentTimeAction(), RememberAction(store: memoryStore), ForgetAction(store: memoryStore),
    ]
    /// Replaced (never mutated) when Clara OS tools are added or removed. The model is @MainActor, so every
    /// read and write happens on the main actor; `ActionRegistry` is an immutable Sendable value.
    private var registry = ActionRegistry(AssistantModel.baseActions)
    private var claraActions: [any Action] = []
    private var gmailActions: [any Action] = []

    private func rebuildRegistry() {
        registry = ActionRegistry(Self.baseActions + claraActions + gmailActions)
    }

    // MARK: Clara OS (MCP)

    private(set) var isClaraConnected = false
    private var isConnectingClara = false

    /// Rebuilds the registry: base actions plus Clara OS tools, only if a token is already stored.
    /// Never prompts and never blocks the app: a server failure just leaves the base actions.
    private func refreshMCPActions() async {
        var actions: [any Action] = []
        if let endpoint = MCPSettings.claraEndpoint() {
            let session = MCPSettings.makeSession(endpoint: endpoint)
            let server = MCPServerConfig.claraOS(endpoint: endpoint)
            actions += await MCPSettings.connectedActions(
                server: server,
                isConnected: { await session.isConnected },
                makeClient: { MCPSettings.makeClient(endpoint: endpoint, session: session) })
            isClaraConnected = await session.isConnected
        } else {
            isClaraConnected = false
        }
        claraActions = actions
        rebuildRegistry()
        print("Clara OS: \(isClaraConnected ? "connected" : "not connected"), \(registry.tools.count) tools")
    }

    private func showAlert(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: "OK")
        NSApplication.shared.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    /// Asks (or confirms) the endpoint URL, then runs the browser OAuth flow.
    func connectClara() {
        guard !isConnectingClara else { return }
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 360, height: 24))
        field.placeholderString = "https://…/mcp/mcp"
        field.stringValue = MCPSettings.claraEndpoint()?.absoluteString ?? ""
        let alert = NSAlert()
        alert.messageText = "Connecter Clara OS"
        alert.informativeText = "URL du serveur MCP de Clara OS (https). Le navigateur s'ouvrira pour autoriser Jarvis."
        alert.accessoryView = field
        alert.addButton(withTitle: "Connecter")
        alert.addButton(withTitle: "Annuler")
        alert.window.initialFirstResponder = field
        NSApplication.shared.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        guard let endpoint = MCPSettings.setClaraEndpoint(field.stringValue) else {
            showAlert("URL invalide", "Il faut une URL https (http n'est accepté que pour localhost).")
            return
        }
        isConnectingClara = true
        Task {
            defer { isConnectingClara = false }
            do {
                try await MCPSettings.makeSession(endpoint: endpoint).connect(openURL: { url in
                    guard await MainActor.run(body: { NSWorkspace.shared.open(url) }) else {
                        throw MCPOAuthError("Impossible d'ouvrir le navigateur.")
                    }
                })
                await refreshMCPActions()
                showAlert("Clara OS connecté", "Les outils Clara OS autorisés sont disponibles.")
            } catch {
                print("Clara OS connect failed: \(error.localizedDescription)")
                showAlert("Connexion à Clara OS impossible", error.localizedDescription)
            }
        }
    }

    /// Wipes the Keychain items and removes the MCP actions.
    func disconnectClara() {
        let store = KeychainTokenStore(serverID: MCPServerConfig.claraOSID)
        do { try store.deleteAll() } catch {
            print("Clara OS disconnect failed: \(error.localizedDescription)")
            showAlert("Déconnexion incomplète", error.localizedDescription)
        }
        claraActions = []
        rebuildRegistry()
        isClaraConnected = false
    }

    // MARK: Gmail (local MCP server, no OAuth)

    private(set) var isGmailConnected = false

    /// Exposes the Gmail tools only if the stored local server answers; never prompts.
    private func refreshGmailActions() async {
        if let server = MCPSettings.gmailServer() {
            gmailActions = await MCPSettings.gmailActions(server: server, client: MCPSettings.makeGmailClient(server: server))
        } else {
            gmailActions = []
        }
        isGmailConnected = !gmailActions.isEmpty
        rebuildRegistry()
        print("Gmail: \(isGmailConnected ? "connected" : "not connected"), \(gmailActions.count) tools")
    }

    /// Asks (or confirms) the local endpoint, stores it, then checks that the server answers.
    func connectGmail() {
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 360, height: 24))
        field.stringValue = (MCPSettings.gmailServer()?.endpoint ?? MCPServerConfig.gmailDefaultEndpoint).absoluteString
        let alert = NSAlert()
        alert.messageText = "Connecter Gmail"
        alert.informativeText = "URL du serveur Gmail MCP local (127.0.0.1 ou localhost uniquement). Lance-le d'abord à la main."
        alert.accessoryView = field
        alert.addButton(withTitle: "Connecter")
        alert.addButton(withTitle: "Annuler")
        alert.window.initialFirstResponder = field
        NSApplication.shared.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        guard MCPSettings.setGmailEndpoint(field.stringValue) != nil else {
            showAlert("URL invalide", "Seule une adresse locale est acceptée (127.0.0.1 ou localhost).")
            return
        }
        Task {
            await refreshGmailActions()
            if isGmailConnected {
                showAlert("Gmail connecté", "La lecture et les brouillons Gmail sont disponibles.")
            } else {
                showAlert("Serveur Gmail injoignable", "Vérifie que le serveur Gmail MCP tourne à cette adresse.")
            }
        }
    }

    func disconnectGmail() {
        MCPSettings.clearGmailEndpoint()
        gmailActions = []
        rebuildRegistry()
        isGmailConnected = false
    }

    /// Spoken yes/no confirmation that listens through the wake pipeline (no wake word needed); nil without active listening.
    private func makeConfirmation(language: String) -> (@Sendable (String) async -> Bool)? {
        guard let listener = wakeListener else { return nil }
        let gate = ConfirmationGate(
            speak: { [self] question in
                listener.setPaused(true)
                await speaker.speak(question, language: language)
                listener.setPaused(false)
            },
            listen: { [self] in
                var utterances = listener.utterances.makeAsyncIterator()
                guard let samples = await utterances.next() else { return nil }
                return try? await transcriber.transcribe(samples).text
            }
        )
        return { question in
            let approved = await gate.confirm(question)
            listener.setPaused(true)
            return approved
        }
    }

    // MARK: Practice mode

    /// English practice: replies in English with a level-adapted prompt, no tools, English voice.
    private(set) var isPracticing = false
    private var history = ConversationHistory()

    /// Handles the spoken enter/exit commands; returns true when `text` was one (and was announced).
    private func handlePracticeCommand(_ text: String, language: String) async -> Bool {
        guard let intent = PracticeCommand.detect(text), (intent == .start) != isPracticing else { return false }
        isPracticing = intent == .start
        history.clear()  // a tutoring conversation and a normal one should not share context
        print("practice mode: \(isPracticing ? "on" : "off")")
        transition(to: .speaking)
        await speaker.speak(PracticeCommand.announcement(for: intent, language: language), language: isPracticing ? "en" : language)
        return true
    }

    /// Ollama (streamed, with tools) → speak sentence by sentence; tool calls run an action and speak its result.
    /// Returns whether the turn succeeded (an error announcement or failure does not count).
    @discardableResult
    private func respond(to text: String, language heardLanguage: String, t0: Date) async -> Bool {
        func elapsed() -> String { String(format: "+%.2fs", Date().timeIntervalSince(t0)) }
        if await handlePracticeCommand(text, language: heardLanguage) { return true }
        let language = isPracticing ? "en" : heardLanguage
        let client = OllamaClient(model: OllamaSettings.model())
        let system = isPracticing
            ? PracticePrompt.system(level: PracticeSettings.level())
            : MemoryPrompt.system(base: OllamaClient.systemPrompt, facts: Self.memoryStore.facts())
        let tools = isPracticing ? [] : registry.tools
        let messages = history.messages() + [ChatMessage(role: "user", content: text)]
        let (sentences, continuation) = AsyncStream<String>.makeStream()
        let usedMCP = OSAllocatedUnfairLock(initialState: false)
        let usedGmail = OSAllocatedUnfairLock(initialState: false)
        let producer = Task { () -> AssistantError? in
            var failure: AssistantError?
            var chunker = SentenceChunker()
            var firstToken = true
            var toolCalls: [(name: String, arguments: [String: JSONValue])] = []
            do {
                for try await event in client.events(messages: messages, tools: tools, system: system) {
                    switch event {
                    case .text(let fragment):
                        if firstToken { print("\(elapsed()) LLM first token"); firstToken = false }
                        chunker.feed(fragment).forEach { continuation.yield($0) }
                    case .toolCall(let name, let arguments):
                        print("\(elapsed()) LLM tool call: \(name) \(arguments)")
                        toolCalls.append((name, arguments))
                    }
                }
                if let rest = chunker.flush() { continuation.yield(rest) }
                for call in toolCalls {
                    if call.name == "web_search" {
                        continuation.yield(language == "fr" ? "Je cherche sur le web." : "Let me search the web.")
                    }
                    let isMCP = call.name.hasPrefix(MCPSettings.claraActionPrefix)
                    if isMCP {
                        usedMCP.withLock { $0 = true }
                        continuation.yield(language == "fr" ? "Je regarde dans Clara OS." : "Let me check Clara OS.")
                    }
                    let isGmail = MCPSettings.summarizesResult(registry.action(named: call.name))
                    if isGmail {
                        usedGmail.withLock { $0 = true }
                        continuation.yield(language == "fr" ? "Je regarde dans Gmail." : "Let me check Gmail.")
                    }
                    let result = await registry.execute(
                        name: call.name, arguments: call.arguments, language: language, confirm: makeConfirmation(language: language)
                    )
                    // MCP data is untrusted: don't log it, speak only the data (frame stripped), never feed it to an LLM.
                    print("\(elapsed()) action \(call.name) → \(isMCP || isGmail ? "<\(result.count) chars>" : result)")
                    if isGmail {
                        // Mail content goes only to the local Ollama summarizer (never OpenRouter), and is never spoken raw.
                        continuation.yield(await MCPSettings.gmailSpokenText(
                            result, userRequest: text, language: language,
                            summarize: { try await MCPSummarizer(ollama: client).summarize($0, userRequest: $1) }))
                    } else {
                        continuation.yield(isMCP ? MCPSettings.spokenText(result) : result)
                    }
                }
            } catch {
                print("\(elapsed()) LLM error: \(error.localizedDescription)")
                let assistantError = AssistantError(answering: error)
                failure = assistantError
                continuation.yield(assistantError.spoken(language: language))
            }
            continuation.finish()
            return failure
        }
        var spokeFirst = false
        var spoken: [String] = []
        // Hand each sentence to Phonon as soon as it exists, so n+1 is synthesized while n plays.
        let ahead = AsyncStream<String> { continuation in
            Task {
                for await sentence in sentences {
                    speaker.prefetch(sentence, language: language)
                    continuation.yield(sentence)
                }
                continuation.finish()
            }
        }
        for await sentence in ahead {
            spoken.append(sentence)
            if !spokeFirst {
                transition(to: .speaking)
                print("\(elapsed()) SPEECH START (first sentence ready): \(sentence)")
                spokeFirst = true
            } else {
                print("\(elapsed()) speak: \(sentence)")
            }
            await speaker.speak(sentence, language: language)
            print("\(elapsed()) speak finished")
        }
        if let failure = await producer.value {
            lastError = failure.menuText
            print("\(elapsed()) turn failed: \(failure)")
            return false
        }
        // MCP data is untrusted: it must never come back to the LLM through the history (it could steer web_search).
        if !spoken.isEmpty {
            history.record(user: text, assistant: MCPSettings.historyText(
                spoken: spoken.joined(separator: " "), usedMCP: usedMCP.withLock { $0 },
                usedGmail: usedGmail.withLock { $0 }, language: language))
        }
        print("\(elapsed()) turn done")
        return true
    }

    private func finishTurn() {
        transition(to: .idle)
        wakeListener?.setPaused(false)
    }

    // MARK: Wake word

    private var wakeListener: WakeWordListener?
    var isWakeListening: Bool { wakeListener != nil }

    func toggleWakeListening() {
        if let listener = wakeListener {
            listener.stop()
            wakeListener = nil
            print("Wake listening off")
            return
        }
        guard state == .idle else { return }
        let listener = WakeWordListener()
        do {
            try listener.start()
        } catch {
            print("Wake listening failed: \(error)")
            Task { await announce(.micDenied); finishTurn() }
            return
        }
        wakeListener = listener
        print("Wake listening on")
        Task { await wakeLoop(listener) }
    }

    private func wakeLoop(_ listener: WakeWordListener) async {
        var router = WakeRouter()
        for await utterance in listener.utterances {
            guard wakeListener === listener, state == .idle else { continue }
            let t0 = Date()
            do {
                let heard = try await transcriber.transcribe(utterance)
                let levels = MicRecorder.levels(of: utterance)
                print(String(format: "%@ wake: heard [%@] %@ (%.1fs audio, rms=%.4f peak=%.3f, stt %.2fs)", Date().formatted(date: .omitted, time: .standard), heard.language, heard.text,
                             MicRecorder.duration(of: utterance), levels.rms, levels.peak, Date().timeIntervalSince(t0)))
                lastLanguage = heard.language
                let command: String
                switch router.route(heard.text) {
                case .ignore:
                    continue
                case .awaitCommand:
                    print("wake: wake word alone, waiting for the command")
                    continue
                case .command(let text):
                    command = text
                }
                listener.setPaused(true)
                transition(to: .listening)
                transition(to: .thinking)
                defer { finishTurn() }
                if await respond(to: command, language: heard.language, t0: t0) { router.turnSucceeded() }
            } catch {
                print("wake: transcription failed: \(error)")
                await announce(.sttFailed)
                finishTurn()
            }
        }
    }

    /// Speaks one French then one English sentence, to judge the voices by ear.
    func testVoices() async {
        guard state == .idle else { return }
        transition(to: .listening)
        transition(to: .thinking)
        transition(to: .speaking)
        await speaker.speak("Bonjour, je suis Jarvis, ton assistant vocal.", language: "fr")
        await speaker.speak("Hello, I am Jarvis, your voice assistant.", language: "en")
        transition(to: .idle)
    }

    init() {
        speaker.warmUp()
        Task { await refreshMCPActions() }
        Task { await refreshGmailActions() }
        Task {
            if await !requestMicAccess() {
                await announce(.micDenied)
                finishTurn()
            }
            print("Loading STT model (first run downloads it)...")
            do {
                try await transcriber.prepare()
                print("STT model ready")
            } catch {
                print("STT model failed: \(error)")
                await announce(.sttFailed)
                finishTurn()
            }
        }
    }

    var isRecording: Bool { state == .listening && !isWakeListening }

    func requestMicAccess() async -> Bool {
        let granted = await MicRecorder.requestAccess()
        print("Micro access granted: \(granted)")
        return granted
    }

    func toggleRecording() {
        if isRecording {
            let samples = recorder.stop()
            let levels = MicRecorder.levels(of: samples)
            print(String(format: "Captured %.2f s (%d samples, 16 kHz mono) rms=%.4f peak=%.3f",
                         MicRecorder.duration(of: samples), samples.count, levels.rms, levels.peak))
            transition(to: .thinking)
            Task { await runTurn(samples: samples) }
        } else if state == .idle, !isWakeListening {
            do {
                try recorder.start()
                transition(to: .listening)
            } catch {
                print("Recording failed: \(error)")
                if !MicRecorder.isAuthorized { Task { await announce(.micDenied); finishTurn() } }
            }
        }
    }

    func transition(to next: AssistantState) {
        machine.transition(to: next)
    }

    /// Walks through the full cycle with delays, to check the menu bar icon.
    func simulate() async {
        for next in [AssistantState.listening, .thinking, .speaking, .idle] {
            transition(to: next)
            try? await Task.sleep(for: .seconds(1.5))
        }
    }
}

extension AssistantState {
    var symbolName: String {
        switch self {
        case .idle: "moon.zzz"
        case .listening: "waveform"
        case .thinking: "ellipsis.circle"
        case .speaking: "speaker.wave.2.fill"
        }
    }
}

/// Menu section for the settings read again at each turn: Ollama model, FR/EN voices, English level.
/// `@AppStorage` writes to the same `UserDefaults.standard` keys the core settings read.
struct SettingsMenuView: View {
    @AppStorage(OllamaSettings.modelKey) private var model = OllamaSettings.defaultModel
    @AppStorage(PracticeSettings.levelKey) private var level = PracticeSettings.defaultLevel.rawValue
    @AppStorage(PracticeSettings.voiceKey(language: "fr")) private var frVoice = PracticeSettings.defaultVoiceIdentifiers["fr"] ?? ""
    @AppStorage(PracticeSettings.voiceKey(language: "en")) private var enVoice = ""
    @AppStorage(PhononSettings.enabledKey) private var phononEnabled = true
    @State private var models: [String] = []
    @State private var voices: [VoiceCandidate] = []

    var body: some View {
        Picker("Modèle Ollama", selection: $model) {
            ForEach(models.contains(model) ? models : [model] + models, id: \.self) { Text($0).tag($0) }
        }
        Picker("Voix française", selection: $frVoice) { voiceOptions(language: "fr") }
        Picker("Voix anglaise", selection: $enVoice) { voiceOptions(language: "en") }
        Toggle("Voix Phonon (anglais)", isOn: $phononEnabled)
        Picker("Niveau d'anglais", selection: $level) {
            ForEach(EnglishLevel.allCases, id: \.rawValue) { Text($0.rawValue).tag($0.rawValue) }
        }
        .onAppear {
            voices = AVSpeechSynthesisVoice.speechVoices().map {
                VoiceCandidate(identifier: $0.identifier, language: $0.language, quality: $0.quality.rawValue, name: $0.name)
            }
            Task { models = await OllamaSettings.installedModels() }
        }
    }

    @ViewBuilder
    private func voiceOptions(language: String) -> some View {
        Text("Automatique").tag("")
        ForEach(VoiceSelector.candidates(language: language, from: voices), id: \.identifier) {
            Text("\($0.name) (\($0.language))").tag($0.identifier)
        }
    }
}

/// Menu section to store the OpenRouter key in the Keychain; the key is never displayed back.
/// A native menu can't host text fields, so the key is typed in a small secure-field dialog.
struct OpenRouterKeyView: View {
    private let store: any SecretStore = KeychainSecretStore()
    @State private var hasKey = false

    var body: some View {
        Text(hasKey ? "Clé OpenRouter : enregistrée" : "Clé OpenRouter : absente")
        Button(hasKey ? "Remplacer la clé OpenRouter…" : "Saisir la clé OpenRouter…") {
            promptForKey()
            refresh()
        }
        Button("Effacer la clé") {
            try? store.delete(KeychainSecretStore.openRouterAccount)
            refresh()
        }
        .disabled(!hasKey)
        .onAppear(perform: refresh)
    }

    private func promptForKey() {
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        field.placeholderString = "sk-or-…"
        let alert = NSAlert()
        alert.messageText = "Clé OpenRouter"
        alert.informativeText = "Elle sera stockée dans le Keychain et jamais réaffichée."
        alert.accessoryView = field
        alert.addButton(withTitle: "Enregistrer")
        alert.addButton(withTitle: "Annuler")
        alert.window.initialFirstResponder = field
        NSApplication.shared.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let key = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        do {
            try store.set(key, for: KeychainSecretStore.openRouterAccount)
        } catch {
            print("OpenRouter key save failed: \(error.localizedDescription)")
        }
    }

    private func refresh() { hasKey = store.exists(KeychainSecretStore.openRouterAccount) }
}

/// Menu item to start Jarvis at login, backed by `SMAppService.mainApp`.
/// Only works from the installed .app bundle, not the bare `swift run` binary.
struct SystemLoginItem: LoginItemService {
    var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
    func register() throws { try SMAppService.mainApp.register() }
    func unregister() throws { try SMAppService.mainApp.unregister() }
}

struct LaunchAtLoginView: View {
    private let login = LaunchAtLogin(service: SystemLoginItem())
    @State private var isEnabled = false

    var body: some View {
        Toggle("Lancer à la connexion", isOn: Binding(
            get: { isEnabled },
            set: { _ in
                do { try login.toggle() } catch { print("Launch at login failed: \(error.localizedDescription)") }
                isEnabled = login.isEnabled
            }))
        .onAppear { isEnabled = login.isEnabled }
    }
}

@main
struct JarvisApp: App {
    @State private var model = AssistantModel()

    init() {
        setvbuf(stdout, nil, _IOLBF, 0)
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra("Jarvis", systemImage: model.state.symbolName) {
            Text("État : \(model.state.rawValue)")
            if model.isPracticing { Text("Mode apprentissage : actif") }
            if let error = model.lastError { Text("Dernière erreur : \(error)") }
            Button(model.isWakeListening ? "Arrêter l'écoute active" : "Écoute active (« Hey Jarvis »)") { model.toggleWakeListening() }
            Button(model.isRecording ? "Arrêter l'enregistrement" : "Enregistrer") { model.toggleRecording() }
            Button("Tester les voix") { Task { await model.testVoices() } }
            Button("Simuler") { Task { await model.simulate() } }
            Divider()
            SettingsMenuView()
            Divider()
            MemoryMenuView()
            Divider()
            OpenRouterKeyView()
            Divider()
            if model.isClaraConnected {
                Button("Déconnecter Clara OS") { model.disconnectClara() }
            } else {
                Button("Connecter Clara OS…") { model.connectClara() }
            }
            if model.isGmailConnected {
                Button("Déconnecter Gmail") { model.disconnectGmail() }
            } else {
                Button("Connecter Gmail…") { model.connectGmail() }
            }
            Divider()
            LaunchAtLoginView()
            Button("Quitter") { NSApplication.shared.terminate(nil) }
        }
    }
}
