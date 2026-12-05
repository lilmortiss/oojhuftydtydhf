import Foundation
import Security
import Combine

@MainActor
final class AuthManager: ObservableObject {
    static let shared = AuthManager()
    @Published private(set) var isConnected: Bool

    private let service = "com.example.AniWave.animelib"
    private let account = "bearer-token"

    private init() {
        isConnected = Self.readToken(service: service, account: account) != nil
    }

    var token: String? { Self.readToken(service: service, account: account) }

    func saveToken(_ token: String) throws {
        let cleaned = token.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "Bearer ", with: "", options: [.anchored, .caseInsensitive])
        guard !cleaned.isEmpty else { throw AuthError.emptyToken }
        let data = Data(cleaned.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var insert = query
        insert[kSecValueData as String] = data
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(insert as CFDictionary, nil)
        guard status == errSecSuccess else { throw AuthError.keychain(status) }
        isConnected = true
    }

    func disconnect() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        isConnected = false
    }

    private static func readToken(service: String, account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    enum AuthError: LocalizedError {
        case emptyToken
        case keychain(OSStatus)
        var errorDescription: String? {
            switch self {
            case .emptyToken: return "Не удалось найти токен. Убедись, что вход на AnimeLib выполнен."
            case .keychain(let status): return "Не удалось безопасно сохранить токен (Keychain: \(status))."
            }
        }
    }
}
