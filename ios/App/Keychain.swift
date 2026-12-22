import Foundation
import GitHubGraph
import Security

/// Keeps the GitHub token where other apps and backups can't reach it.
enum Keychain {
    private static let item: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: "Contribrick",
        kSecAttrAccount: "github-token",
    ]

    static var token: GitHubClient.Token? {
        var found: CFTypeRef?
        let query = item.merging([kSecReturnData: true]) { $1 }
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return try? JSONDecoder().decode(GitHubClient.Token.self, from: data)
    }

    /// Returns whether it worked.
    static func save(_ token: GitHubClient.Token) -> Bool {
        guard let data = try? JSONEncoder().encode(token) else { return false }
        deleteToken()
        let new = item.merging([
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]) { $1 }
        return SecItemAdd(new as CFDictionary, nil) == errSecSuccess
    }

    static func deleteToken() {
        SecItemDelete(item as CFDictionary)
    }
}
