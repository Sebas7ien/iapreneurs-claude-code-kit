import Foundation
import Security

public protocol SecretStore: Sendable {
    func get(_ account: String) -> String?
    func set(_ value: String, for account: String) throws
    func delete(_ account: String) throws
}

public struct SecretStoreError: Error, LocalizedError, Equatable {
    public let status: OSStatus
    public var errorDescription: String? { "Keychain error (OSStatus \(status))." }
}

/// Generic-password items in the macOS Keychain, scoped by `service`.
public struct KeychainSecretStore: SecretStore {
    public static let defaultService = "com.jarvis-anglais.secrets"
    public static let openRouterAccount = "openrouter-api-key"

    public let service: String

    public init(service: String = KeychainSecretStore.defaultService) {
        self.service = service
    }

    private func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    public func get(_ account: String) -> String? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func set(_ value: String, for account: String) throws {
        let data = Data(value.utf8)
        let status = SecItemUpdate(query(account) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw SecretStoreError(status: status) }
        var q = query(account)
        q[kSecValueData as String] = data
        let added = SecItemAdd(q as CFDictionary, nil)
        guard added == errSecSuccess else { throw SecretStoreError(status: added) }
    }

    public func delete(_ account: String) throws {
        let status = SecItemDelete(query(account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw SecretStoreError(status: status) }
    }
}
