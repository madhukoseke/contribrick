import Foundation
import Security

/// Keeps the GitHub token where other apps and backups can't reach it.
enum Keychain {
    private static let item: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: "Contribrick",
        kSecAttrAccount: "github-token",
    ]

    static var token: String? {
        var found: CFTypeRef?
        let query = item.merging([kSecReturnData: true]) { $1 }
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Returns whether it worked.
    static func save(_ token: String) -> Bool {
        deleteToken()
        let new = item.merging([
            kSecValueData: Data(token.utf8),
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]) { $1 }
        return SecItemAdd(new as CFDictionary, nil) == errSecSuccess
    }

    static func deleteToken() {
        SecItemDelete(item as CFDictionary)
    }
}
