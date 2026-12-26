import Foundation
import Security

public actor KeychainStore {
    public static let shared = KeychainStore()

    private let service = "com.nhclient.ios.auth"
    private let apiKeyAccount = "nhentai_api_key"
    private let validKeyDefaultsKey = "nhclient.auth.apiKeyValid"

    public init() {}

    public func saveApiKey(_ key: String, validated: Bool) {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8) else { return }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: apiKeyAccount
        ]
        SecItemDelete(query as CFDictionary)

        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(addQuery as CFDictionary, nil)

        UserDefaults.standard.set(validated, forKey: validKeyDefaultsKey)
    }

    public func getApiKey() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: apiKeyAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func hasApiKey() -> Bool {
        guard let key = getApiKey() else { return false }
        return !key.isEmpty
    }

    public func isApiKeyValid() -> Bool {
        hasApiKey() && UserDefaults.standard.bool(forKey: validKeyDefaultsKey)
    }

    public func setApiKeyValid(_ valid: Bool) {
        UserDefaults.standard.set(valid, forKey: validKeyDefaultsKey)
    }

    public func authorizationHeader() -> String? {
        guard isApiKeyValid(), let key = getApiKey(), !key.isEmpty else { return nil }
        return "Key \(key)"
    }

    public func clear() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: apiKeyAccount
        ]
        SecItemDelete(query as CFDictionary)
        UserDefaults.standard.set(false, forKey: validKeyDefaultsKey)
    }
}
