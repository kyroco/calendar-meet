import Foundation
import Security

/// Settings read from Info.plist, filled in at build time from Config.xcconfig.
enum AppConfig {
    static var clientID: String { Bundle.main.object(forInfoDictionaryKey: "GoogleClientID") as? String ?? "" }
    static var keychainGroup: String { Bundle.main.object(forInfoDictionaryKey: "KeychainGroup") as? String ?? "" }

    /// Google's redirect for an "iOS" type client is the client ID reversed.
    static var redirectScheme: String {
        "com.googleusercontent.apps." + clientID.replacingOccurrences(of: ".apps.googleusercontent.com", with: "")
    }
    static var redirectURI: String { redirectScheme + ":/oauthredirect" }

    static let scopes = "openid email https://www.googleapis.com/auth/meetings.space.created"
}

enum MeetError: LocalizedError {
    case notSignedIn
    case google(String)

    var errorDescription: String? {
        switch self {
        case .notSignedIn: return "Open the Calendar Meet app and sign in to Google first."
        case .google(let message): return "Google said: \(message)"
        }
    }
}

struct StoredTokens: Codable {
    var refreshToken: String
    var accessToken: String
    var expiresAt: Date
    var email: String?
}

/// Keeps the Google tokens in a keychain group the app and the extension share.
enum TokenStore {
    private static let account = "google"

    private static func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.kyroco.calendarmeet",
            kSecAttrAccount as String: account,
            kSecAttrAccessGroup as String: AppConfig.keychainGroup,
            kSecUseDataProtectionKeychain as String: true,
        ]
    }

    static func load() -> StoredTokens? {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(StoredTokens.self, from: data)
    }

    static func save(_ tokens: StoredTokens) throws {
        let data = try JSONEncoder().encode(tokens)
        let status = SecItemUpdate(baseQuery() as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var add = baseQuery()
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            let addStatus = SecItemAdd(add as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw MeetError.google("keychain error \(addStatus)") }
        } else if status != errSecSuccess {
            throw MeetError.google("keychain error \(status)")
        }
    }

    static func clear() {
        SecItemDelete(baseQuery() as CFDictionary)
    }
}

enum GoogleAPI {
    private struct TokenResponse: Decodable {
        let access_token: String
        let expires_in: Double
        let refresh_token: String?
        let id_token: String?
    }

    private struct Space: Decodable {
        let meetingUri: String
    }

    private struct ErrorBody: Decodable {
        struct Inner: Decodable { let message: String? }
        let error: Inner?
        let error_description: String?
    }

    /// Trades the one-time code from the sign-in page for tokens, and saves them.
    static func exchange(code: String, verifier: String) async throws -> StoredTokens {
        let response = try await tokenRequest([
            "client_id": AppConfig.clientID,
            "code": code,
            "code_verifier": verifier,
            "grant_type": "authorization_code",
            "redirect_uri": AppConfig.redirectURI,
        ])
        guard let refresh = response.refresh_token else { throw MeetError.google("no refresh token returned") }
        let tokens = StoredTokens(refreshToken: refresh,
                                  accessToken: response.access_token,
                                  expiresAt: Date().addingTimeInterval(response.expires_in - 60),
                                  email: response.id_token.flatMap(emailFromIDToken))
        try TokenStore.save(tokens)
        return tokens
    }

    /// Returns a working access token, refreshing it when it has run out.
    static func accessToken() async throws -> String {
        guard var tokens = TokenStore.load() else { throw MeetError.notSignedIn }
        if tokens.expiresAt > Date() { return tokens.accessToken }
        let response = try await tokenRequest([
            "client_id": AppConfig.clientID,
            "refresh_token": tokens.refreshToken,
            "grant_type": "refresh_token",
        ])
        tokens.accessToken = response.access_token
        tokens.expiresAt = Date().addingTimeInterval(response.expires_in - 60)
        try TokenStore.save(tokens)
        return tokens.accessToken
    }

    /// Creates a new Meet room and returns its join link.
    static func createMeeting() async throws -> URL {
        var request = URLRequest(url: URL(string: "https://meet.googleapis.com/v2/spaces")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("{}".utf8)
        let space: Space = try await send(request)
        guard let url = URL(string: space.meetingUri) else { throw MeetError.google("bad meeting link") }
        return url
    }

    private static func tokenRequest(_ fields: [String: String]) async throws -> TokenResponse {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var form = URLComponents()
        form.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
        request.httpBody = Data((form.percentEncodedQuery ?? "").utf8)
        return try await send(request)
    }

    private static func send<T: Decodable>(_ request: URLRequest) async throws -> T {
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let body = try? JSONDecoder().decode(ErrorBody.self, from: data)
            if status == 400 || status == 401, body?.error_description != nil {
                // An expired or revoked refresh token means signing in again.
                TokenStore.clear()
                throw MeetError.notSignedIn
            }
            throw MeetError.google(body?.error?.message ?? body?.error_description ?? "HTTP \(status)")
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private static func emailFromIDToken(_ token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count > 1 else { return nil }
        var payload = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while payload.count % 4 != 0 { payload += "=" }
        guard let data = Data(base64Encoded: payload),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["email"] as? String
    }
}
