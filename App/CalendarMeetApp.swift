import AuthenticationServices
import CryptoKit
import SwiftUI

@main
struct CalendarMeetApp: App {
    var body: some Scene {
        WindowGroup("Calendar Meet") {
            ContentView().frame(width: 420, height: 260)
        }
        .windowResizability(.contentSize)
    }
}

struct ContentView: View {
    @State private var email: String? = TokenStore.load()?.email
    @State private var signedIn = TokenStore.load() != nil
    @State private var message = ""
    @State private var busy = false
    private let signIn = SignIn()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Google Meet for Calendar").font(.title2.bold())
            if AppConfig.clientID.hasPrefix("REPLACE_ME") {
                Text("Add your Google client ID to Config.xcconfig and rebuild.").foregroundStyle(.red)
            } else if signedIn {
                Text("Signed in as \(email ?? "your Google account").")
                Text("In Calendar, open an event, click Location or Video Call, and pick Google Meet.")
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Make a test meeting") { run { message = "Created \(try await GoogleAPI.createMeeting().absoluteString)" } }
                    Button("Sign out") { TokenStore.clear(); signedIn = false; email = nil; message = "" }
                }
            } else {
                Text("Sign in once so Calendar can create Meet links for you.")
                Button("Sign in with Google") {
                    run {
                        let tokens = try await signIn.start()
                        email = tokens.email
                        signedIn = true
                        message = ""
                    }
                }
            }
            if !message.isEmpty { Text(message).textSelection(.enabled).font(.callout) }
            Spacer()
        }
        .padding(20)
        .disabled(busy)
    }

    private func run(_ work: @escaping () async throws -> Void) {
        busy = true
        Task {
            do { try await work() } catch { message = error.localizedDescription }
            busy = false
        }
    }
}

/// Google sign-in in a browser sheet, using PKCE so no client secret is needed.
@MainActor
final class SignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    func start() async throws -> StoredTokens {
        let verifier = Self.randomString()
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URL
        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: AppConfig.clientID),
            URLQueryItem(name: "redirect_uri", value: AppConfig.redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: AppConfig.scopes),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent"),
        ]

        let callback: URL = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: components.url!, callbackURLScheme: AppConfig.redirectScheme) { url, error in
                if let url { continuation.resume(returning: url) } else { continuation.resume(throwing: error ?? MeetError.notSignedIn) }
            }
            session.presentationContextProvider = self
            session.start()
        }

        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard let code = items.first(where: { $0.name == "code" })?.value else {
            throw MeetError.google(items.first(where: { $0.name == "error" })?.value ?? "sign-in was cancelled")
        }
        return try await GoogleAPI.exchange(code: code, verifier: verifier)
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        NSApplication.shared.keyWindow ?? ASPresentationAnchor()
    }

    private static func randomString() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64URL
    }
}

private extension Data {
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
