import AppKit
import JarvisCore
import SwiftUI

@MainActor
@Observable
final class AssistantModel {
    private var machine = AssistantStateMachine()
    var state: AssistantState { machine.state }
    private let recorder = MicRecorder()
    private let transcriber = Transcriber()
    private let speaker = Speaker()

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
            guard !heard.text.isEmpty else { return }
            await respond(to: heard.text, language: heard.language, t0: t0)
        } catch {
            print("Turn failed: \(error)")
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

    /// Ollama (streamed, with tools) → speak sentence by sentence; tool calls run an action and speak its result.
    private func respond(to text: String, language: String, t0: Date) async {
        func elapsed() -> String { String(format: "+%.2fs", Date().timeIntervalSince(t0)) }
        let client = OllamaClient(model: OllamaSettings.model())
        let (sentences, continuation) = AsyncStream<String>.makeStream()
        let producer = Task {
            var chunker = SentenceChunker()
            var firstToken = true
            var toolCalls: [(name: String, arguments: [String: JSONValue])] = []
            do {
                for try await event in client.events(messages: [ChatMessage(role: "user", content: text)], tools: registry.tools) {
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
            }
            continuation.finish()
        }
        var spokeFirst = false
        for await sentence in sentences {
            if !spokeFirst {
                transition(to: .speaking)
                print("\(elapsed()) SPEECH START (first sentence ready): \(sentence)")
                spokeFirst = true
            } else {
                print("\(elapsed()) speak: \(sentence)")
            }
            await speaker.speak(sentence, language: language)
        }
        _ = await producer.value
        print("\(elapsed()) turn done")
    }

    private func finishTurn() {
        transition(to: .idle)
        wakeListener?.setPaused(false)
    }

    // MARK: Wake word

    private let matcher = WakeWordMatcher()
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
            return
        }
        wakeListener = listener
        print("Wake listening on")
        Task { await wakeLoop(listener) }
    }

    private func wakeLoop(_ listener: WakeWordListener) async {
        var awaitingCommand = false
        for await utterance in listener.utterances {
            guard wakeListener === listener, state == .idle else { continue }
            let t0 = Date()
            do {
                let heard = try await transcriber.transcribe(utterance)
                let levels = MicRecorder.levels(of: utterance)
                print(String(format: "wake: heard [%@] %@ (%.1fs audio, rms=%.4f peak=%.3f, stt %.2fs)", heard.language, heard.text,
                             MicRecorder.duration(of: utterance), levels.rms, levels.peak, Date().timeIntervalSince(t0)))
                var command = heard.text
                if awaitingCommand {
                    awaitingCommand = false
                } else if let match = matcher.match(heard.text) {
                    command = match.command
                } else {
                    continue
                }
                guard !command.isEmpty else {
                    print("wake: wake word alone, waiting for the command")
                    awaitingCommand = true
                    continue
                }
                listener.setPaused(true)
                transition(to: .listening)
                transition(to: .thinking)
                defer { finishTurn() }
                await respond(to: command, language: heard.language, t0: t0)
            } catch {
                print("wake: transcription failed: \(error)")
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
        Task {
            await requestMicAccess()
            print("Loading STT model (first run downloads it)...")
            do {
                try await transcriber.prepare()
                print("STT model ready")
            } catch {
                print("STT model failed: \(error)")
            }
        }
    }

    var isRecording: Bool { state == .listening && !isWakeListening }

    func requestMicAccess() async {
        let granted = await MicRecorder.requestAccess()
        print("Micro access granted: \(granted)")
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
        case .idle: "mic.slash"
        case .listening: "mic.fill"
        case .thinking: "ellipsis.circle"
        case .speaking: "speaker.wave.2.fill"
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

    private func refresh() { hasKey = store.get(KeychainSecretStore.openRouterAccount) != nil }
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
            Button(model.isWakeListening ? "Arrêter l'écoute active" : "Écoute active (« Jarvis »)") { model.toggleWakeListening() }
            Button(model.isRecording ? "Arrêter l'enregistrement" : "Enregistrer") { model.toggleRecording() }
            Button("Tester les voix") { Task { await model.testVoices() } }
            Button("Simuler") { Task { await model.simulate() } }
            Divider()
            OpenRouterKeyView()
            Divider()
            Button("Quitter") { NSApplication.shared.terminate(nil) }
        }
    }
}
