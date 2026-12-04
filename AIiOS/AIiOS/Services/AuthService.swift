import Foundation
import FirebaseAuth

@MainActor
final class AuthService: ObservableObject {
    static let shared = AuthService()

    @Published private(set) var currentUser: FirebaseAuth.User? = Auth.auth().currentUser

    /// The user chose "Continue without an account" — everything on-device
    /// (chat, model downloads, routing, Gemini with their own key) works
    /// without signing in; only the profile needs an account. Persisted so the
    /// app opens straight to the main UI next launch. Mirrors Android
    /// AuthService.localOnly.
    @Published private(set) var localOnly: Bool =
        UserDefaults.standard.bool(forKey: AuthService.localOnlyKey)

    private static let localOnlyKey = "auth.localOnly"

    /// Main UI is shown when signed in or in local-only mode.
    var canEnterApp: Bool { currentUser != nil || localOnly }

    private var handle: AuthStateDidChangeListenerHandle?

    private init() {
        handle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor [weak self] in
                self?.currentUser = user
            }
        }
    }

    deinit {
        if let h = handle { Auth.auth().removeStateDidChangeListener(h) }
    }

    var uid: String?   { currentUser?.uid }
    var email: String? { currentUser?.email }

    func continueWithoutAccount() { setLocalOnly(true) }

    /// Leaves local-only mode and returns to the sign-in screen.
    func showSignIn() { setLocalOnly(false) }

    private func setLocalOnly(_ value: Bool) {
        localOnly = value
        UserDefaults.standard.set(value, forKey: Self.localOnlyKey)
    }

    func signIn(email: String, password: String) async throws {
        try await Auth.auth().signIn(withEmail: email, password: password)
        setLocalOnly(false)
    }

    func createAccount(email: String, password: String) async throws -> FirebaseAuth.User {
        let result = try await Auth.auth().createUser(withEmail: email, password: password)
        setLocalOnly(false)
        return result.user
    }

    /// Signing out returns to the sign-in screen, which still offers
    /// "Continue without an account".
    func signOut() throws {
        try Auth.auth().signOut()
        setLocalOnly(false)
    }

    func sendPasswordReset(to email: String) async throws {
        try await Auth.auth().sendPasswordReset(withEmail: email)
    }

    func deleteAccount() async throws {
        guard let user = Auth.auth().currentUser else { return }
        try await user.delete()
    }
}
