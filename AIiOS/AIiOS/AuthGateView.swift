import SwiftUI

/// Routes to SignInView or the main app: the main app when signed in OR when
/// the user chose "Continue without an account" (local-only mode).
struct AuthGateView: View {
    @EnvironmentObject private var authService: AuthService

    var body: some View {
        Group {
            if authService.canEnterApp {
                RootView()
            } else {
                SignInView()
            }
        }
        .onAppear {
            if let uid = authService.currentUser?.uid {
                UserProfileService.shared.startListening(uid: uid)
            }
        }
        .onChange(of: authService.currentUser?.uid) { _, uid in
            if let uid {
                UserProfileService.shared.startListening(uid: uid)
            } else {
                UserProfileService.shared.stopListening()
            }
        }
    }
}
