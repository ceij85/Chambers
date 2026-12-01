import Foundation
import Security

/// Keychain-backed credential store for Chambers private endpoints and public API tokens.
/// Never stores tokens in plaintext UserDefaults when persisted in app mode.
public enum ChambersKeychain {
    public enum CredentialAccount: String, CaseIterable, Sendable {
        case inferenceBearerToken = "InferenceBearerToken"
        case voiceBridgeToken = "VoiceBridgeToken"
        case courtListenerToken = "CourtListenerAPIToken"
    }

    private static let service = "com.chambersstudylab.chambers.credentials.v1"

    private static func query(for account: CredentialAccount) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.rawValue
        ]
    }

    public static func read(_ account: CredentialAccount) -> String? {
        var q = query(for: account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8),
              !value.isEmpty else {
            return nil
        }
        return value
    }

    @discardableResult
    public static func save(_ rawValue: String, for account: CredentialAccount) -> Bool {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return clear(account)
        }
        guard let data = trimmed.data(using: .utf8) else { return false }

        let base = query(for: account)
        let updated = SecItemUpdate(base as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if updated == errSecSuccess {
            return true
        }
        if updated == errSecItemNotFound {
            var item = base
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let added = SecItemAdd(item as CFDictionary, nil)
            if added == errSecDuplicateItem {
                return SecItemUpdate(base as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecSuccess
            }
            return added == errSecSuccess
        }
        return false
    }

    @discardableResult
    public static func clear(_ account: CredentialAccount) -> Bool {
        let status = SecItemDelete(query(for: account) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
