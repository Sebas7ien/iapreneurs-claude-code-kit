import AppKit
import AVFoundation
import JarvisCore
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

    private let registry = ActionRegistry([OpenAppAction(), TodayAgendaAction(), WebSearchAction()])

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
        let system = isPracticing ? PracticePrompt.system(level: PracticeSettings.level()) : OllamaClient.systemPrompt
        let tools = isPracticing ? [] : registry.tools
        let messages = history.messages() + [ChatMessage(role: "user", content: text)]
        let (sentences, continuation) = AsyncStream<String>.makeStream()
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
                    let result = await registry.execute(
                        name: call.name, arguments: call.arguments, language: language, confirm: makeConfirmation(language: language)
                    )
                    print("\(elapsed()) action \(call.name) → \(result)")
                    continuation.yield(result)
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
        if !spoken.isEmpty { history.record(user: text, assistant: spoken.joined(separator: " ")) }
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
            OpenRouterKeyView()
            Divider()
            LaunchAtLoginView()
            Button("Quitter") { NSApplication.shared.terminate(nil) }
        }
    }
}
