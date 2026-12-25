import Foundation
import SwiftUI

/// Authentication and session state for the Paperclip iOS client.
///
/// Wraps `APIClient` and publishes signed-in/out state plus the current `User`.
/// All mutations happen on the main actor so SwiftUI views can observe safely.
@MainActor
class SessionStore: ObservableObject {
    /// Shared API client.
    let api = APIClient.shared

    /// Whether a session is currently established.
    @Published var isSignedIn: Bool = false
    /// The signed-in user, if known.
    @Published var user: User? = nil
    /// Configured base URL (no trailing slash).
    @Published var baseUrl: String = ""
    /// Any error surfaced to the UI during sign-in / session checks.
    @Published var error: String? = nil

    private var checkTask: Task<Void, Never>? = nil

    /// Probe `/auth/get-session` to restore an existing session (cookies/bearer).
    func checkSession() async {
        checkTask?.cancel()
        do {
            try await Task.checkCancellation()
            let ok = try await api.checkSession()
            isSignedIn = ok
            if ok, let payload: SessionPayload = try? await api.get("/auth/get-session") {
                baseUrl = api.baseURL
                self.user = payload.user
            } else {
                isSignedIn = false
                user = nil
            }
        } catch is CancellationError {
            // Superseded by a newer check.
        } catch {
            isSignedIn = false
            user = nil
            self.error = error.localizedDescription
        }
    }

    /// Configure the server base URL and optional bearer token.
    func configure(url: String, token: String? = nil) {
        api.configure(url: url, token: token)
        baseUrl = api.baseURL
        error = nil
    }

    /// Sign in with email + password against `POST /auth/sign-in/email`.
    func signIn(email: String, password: String) async throws {
        error = nil
        // The endpoint returns no meaningful body on success; the session cookie
        // lands in the shared HTTP cookie store. Re-probe the session afterwards.
        let _: EmptyResponse = try await api.post("/auth/sign-in/email",
                                                  body: SignInRequest(email: email.trim(), password: password, rememberMe: true))
        try await checkSession()
        if !isSignedIn {
            throw APIError.authRequired("Sign-in was rejected by the server")
        }
    }
}

/// Empty decodable response for endpoints that return no meaningful body.
private struct EmptyResponse: Decodable {}

/// Payload returned by `GET /auth/get-session`.
private struct SessionPayload: Decodable {
    var user: User
}

    /// Sign out: call `POST /auth/sign-out` and clear local state.
    func signOut() async {
        _ = try? await api.post("/auth/sign-out", body: [:])
        api.markSignedOut()
        isSignedIn = false
        user = nil
        baseUrl = ""
        error = nil
    }

    /// Update the stored user (e.g. after a profile refresh).
    func setUser(_ user: User?) {
        self.user = user
        isSignedIn = user != nil
    }
}

private struct SignInRequest: Encodable {
    var email: String
    var password: String
    var rememberMe: Bool
}

extension String {
    /// Trim whitespace (centralised so sign-in trims consistently).
    func trim() -> String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
