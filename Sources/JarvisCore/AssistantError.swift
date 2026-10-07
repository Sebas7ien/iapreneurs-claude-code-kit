import Foundation

/// Everything that can go wrong in a turn, with a sentence to speak in the user's language
/// and a French line for the menu.
public enum AssistantError: Error, Equatable, Sendable {
    case ollamaUnreachable
    case micDenied
    case sttFailed
    case networkOffline

    public func spoken(language: String) -> String {
        let french = language == "fr"
        switch self {
        case .ollamaUnreachable:
            return french ? "Je n'arrive pas à joindre Ollama. Vérifie qu'il est lancé."
                          : "I can't reach Ollama. Please check that it is running."
        case .micDenied:
            return french ? "Je n'ai pas accès au micro. Autorise-le dans les réglages de confidentialité."
                          : "I don't have access to the microphone. Please allow it in the privacy settings."
        case .sttFailed:
            return french ? "Je n'ai pas réussi à comprendre ce que tu as dit. Peux-tu répéter ?"
                          : "I couldn't make out what you said. Could you repeat that?"
        case .networkOffline:
            return french ? "Je n'ai pas de connexion internet pour le moment."
                          : "I don't have an internet connection right now."
        }
    }

    public var menuText: String {
        switch self {
        case .ollamaUnreachable: "Ollama injoignable"
        case .micDenied: "Accès au micro refusé"
        case .sttFailed: "Reconnaissance vocale en échec"
        case .networkOffline: "Réseau coupé"
        }
    }

    /// Classifies a failure raised while answering (LLM or web search).
    public init(answering error: Error) {
        if let error = error as? AssistantError {
            self = error
        } else if error as? OpenRouterError == .offline {
            self = .networkOffline
        } else if let urlError = error as? URLError, urlError.code == .notConnectedToInternet {
            self = .networkOffline
        } else {
            self = .ollamaUnreachable
        }
    }
}
