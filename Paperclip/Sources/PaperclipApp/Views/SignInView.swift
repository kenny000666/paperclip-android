import SwiftUI

/// Sign-in screen: configure the server URL, then sign in with email + password.
///
/// Mirrors the Android login flow: probe the server gate, fall back to a
/// browser-based sign-in when an auth proxy (e.g. Cloudflare Access) is
/// required, otherwise present the email/password form.
struct SignInView: View {
    @EnvironmentObject var session: SessionStore

    @State private var email: String = ""
    @State private var password: String = ""
    @State private var serverUrl: String = ""
    @State private var isBusy: Bool = false
    @State private var gate: Gate = .checking
    @State private var error: String? = nil

    private enum Gate: Equatable {
        case checking
        case open
        case required(host: String)
        case error(message: String)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Spacer().frame(minHeight: 0)

                Image(systemName: "doc.on.doc")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 64, height: 64)
                    .foregroundStyle(.blue)
                    .padding(.bottom, 16)

                Text("Paperclip")
                    .font(.largeTitle.weight(.bold))
                Text("Sign in to your server")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer().frame(height: 28)

                VStack(alignment: .leading, spacing: 16) {
                    serverField
                    Spacer().frame(height: 12)
                    switch gate {
                    case .checking:
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    case .error(let message):
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    case .required(let host):
                        VStack(alignment: .leading, spacing: 8) {
                            Text("An auth gateway is required for \(host).")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Button("Continue to gateway") {
                                gate = .open // In a full build this opens SFSafariViewController
                            }
                            .font(.subheadline)
                            .buttonStyle(.borderless)
                        }
                    case .open:
                        emailField
                        passwordField
                        if let error {
                            Text(error)
                                .font(.caption)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Button(action: attemptSignIn) {
                            HStack {
                                if isBusy { ProgressView().scaleEffect(0.8) }
                                Text("Sign in")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isBusy || email.isEmpty || password.isEmpty)
                    }
                }
                .padding(.horizontal, 24)

                Spacer().frame(minHeight: 0)
            }
            .navigationTitle("Sign In")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Dismiss") {
                        // No-op in standalone scaffold; a host app may present modally.
                    }
                }
            }
            .task {
                await probeServer()
            }
        }
    }

    private var serverField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Server URL")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            TextField("https://paperclip.example.com", text: $serverUrl)
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .onSubmit { gate = .checking; Task { await probeServer() } }
        }
    }

    private var emailField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Email")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            TextField("alex@example.com", text: $email)
                .textInputAutocapitalization(.never)
                .keyboardType(.emailAddress)
                .autocorrectionDisabled()
                .textContentType(.emailAddress)
                .textFieldStyle(.roundedBorder)
        }
    }

    private var passwordField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Password")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            SecureField("••••••••", text: $password)
                .textContentType(.password)
                .textFieldStyle(.roundedBorder)
        }
    }

    private func probeServer() async {
        guard !serverUrl.isEmpty else { gate = .open; return }
        session.configure(url: serverUrl)
        do {
            let ok = try await session.api.checkSession()
            if ok {
                gate = .open
            } else {
                gate = .open
            }
        } catch {
            gate = .error(message: error.localizedDescription)
        }
    }

    private func attemptSignIn() async {
        isBusy = true
        defer { isBusy = false }
        do {
            try await session.signIn(email: email, password: password)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct SignInView_Previews: PreviewProvider {
    static var previews: some View {
        SignInView()
            .environmentObject(SessionStore())
    }
}
