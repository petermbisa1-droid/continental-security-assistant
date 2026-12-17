
import Foundation
import Security

final class DeviceTokenStore {

    static let shared = DeviceTokenStore()

    private let service = "mw.co.continental.securityassistant"
    private let account = "ios-device-api-token"

    private init() {}

    // Save the device registration token securely.
    @discardableResult
    func save(token: String) -> Bool {

        guard !token.isEmpty,
              let data = token.data(using: .utf8) else {
            return false
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        SecItemDelete(query as CFDictionary)

        var newItem = query

        newItem[kSecValueData as String] = data

        newItem[kSecAttrAccessible as String] =
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly

        let status = SecItemAdd(
            newItem as CFDictionary,
            nil
        )

        return status == errSecSuccess
    }

    // Retrieve the saved registration token.
    func retrieve() -> String? {

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: CFTypeRef?

        let status = SecItemCopyMatching(
            query as CFDictionary,
            &result
        )

        guard status == errSecSuccess,
              let data = result as? Data else {
            return nil
        }

        return String(data: data, encoding: .utf8)
    }

    // Remove the token when the device is unregistered.
    @discardableResult
    func delete() -> Bool {

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let status = SecItemDelete(query as CFDictionary)

        return status == errSecSuccess ||
               status == errSecItemNotFound
    }

    // Check whether a token exists without displaying it.
    func hasToken() -> Bool {
        return retrieve() != nil
    }
}
