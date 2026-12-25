import SwiftUI

/// Entry point for the Paperclip native iOS client.
///
/// The app roots in the sign-in flow. Once a session is established the
/// dashboard/issues flow would be mounted here. This scaffold keeps the
/// surface small and reviewable: sign in, then a placeholder dashboard.
@main
struct PaperclipApp: App {
    @StateObject private var session = SessionStore()

    var body: some Scene {
        WindowGroup {
            Group {
                if session.isSignedIn {
                    DashboardView()
                } else {
                    SignInView()
                }
            }
            .environmentObject(session)
            .task {
                await session.checkSession()
            }
        }
    }
}
