import AppKit
import JarvisCore
import SwiftUI

/// Menu sub-menu listing the facts Jarvis remembers. Each fact can be forgotten with one click
/// (no voice confirmation: it is a deliberate click), and new facts can be typed in a small dialog.
/// Fact contents are never logged.
struct MemoryMenuView: View {
    private let store = FileMemoryStore()
    @State private var facts: [MemoryFact] = []

    var body: some View {
        Menu("Mémoire (\(facts.count))") {
            if facts.isEmpty {
                Text("Mémoire vide")
            } else {
                ForEach(facts) { fact in
                    Button("Oublier : \(Self.truncated(fact.text))") {
                        forget(fact)
                    }
                }
            }
            Divider()
            Button("Ajouter un fait…") {
                promptForFact()
                refresh()
            }
        }
        .onAppear(perform: refresh)
    }

    private static func truncated(_ text: String, limit: Int = 40) -> String {
        text.count > limit ? String(text.prefix(limit)) + "…" : text
    }

    private func refresh() { facts = store.facts() }

    private func forget(_ fact: MemoryFact) {
        do {
            try store.remove(id: fact.id)
        } catch {
            print("Memory remove failed")
            showError("Impossible d'oublier ce fait (écriture impossible).")
        }
        refresh()
    }

    private func promptForFact() {
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        field.placeholderString = "Ex. : mon chat s'appelle Misty"
        let alert = NSAlert()
        alert.messageText = "Ajouter un fait"
        alert.informativeText = "Jarvis s'en souviendra (\(FileMemoryStore.maxFactLength) caractères max)."
        alert.accessoryView = field
        alert.addButton(withTitle: "Ajouter")
        alert.addButton(withTitle: "Annuler")
        alert.window.initialFirstResponder = field
        NSApplication.shared.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            try store.add(field.stringValue)
        } catch let error as MemoryError {
            print("Memory add failed")
            showError(Self.message(for: error))
        } catch {
            print("Memory add failed")
            showError(Self.message(for: .writeFailed))
        }
    }

    private static func message(for error: MemoryError) -> String {
        switch error {
        case .empty: "Le fait est vide."
        case .tooLong: "Le fait est trop long (\(FileMemoryStore.maxFactLength) caractères max)."
        case .full: "La mémoire est pleine (\(FileMemoryStore.maxFacts) faits max). Oublie un fait avant d'en ajouter."
        case .writeFailed: "Impossible d'enregistrer le fait (écriture impossible)."
        }
    }

    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Mémoire"
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        NSApplication.shared.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
