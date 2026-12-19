import Foundation
import GoogleSignIn
import Security
import UIKit

/// The Google account the player is signed in with, as the server reports it.
struct AccountInfo: Codable, Equatable {
    let name: String?
    let email: String?
}

enum GoogleAuth {
    /// True once the iOS OAuth client id has been put in the project (GOOGLE_CLIENT_ID).
    static var isConfigured: Bool {
        (Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String)?.isEmpty == false
    }

    /// Shows Google's sign-in sheet and returns the ID token to send to our server.
    @MainActor
    static func idToken() async throws -> String {
        guard let presenter = topViewController() else { throw GoogleAuthError.noWindow }
        let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
        guard let token = result.user.idToken?.tokenString else { throw GoogleAuthError.noToken }
        return token
    }

    static func isCancel(_ error: Error) -> Bool {
        let e = error as NSError
        return e.domain == kGIDSignInErrorDomain && e.code == GIDSignInError.canceled.rawValue
    }

    @MainActor
    private static func topViewController() -> UIViewController? {
        let window = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first
        var top = window?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}

enum GoogleAuthError: Error {
    case noWindow, noToken
}

/// The server's session token lives in the Keychain, not in UserDefaults.
enum Keychain {
    private static let service = "app.chess.practice.ios"

    static func get(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func set(_ account: String, _ value: String?) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        guard let value, let data = value.data(using: .utf8) else { return }
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
}
