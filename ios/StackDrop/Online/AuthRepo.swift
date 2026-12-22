import Foundation
import FirebaseAuth

/**
 * Firebase Auth: a silent anonymous account that can be upgraded to Google, or on iOS also to
 * Sign in with Apple. Both providers share the same link-or-switch flow.
 */
final class AuthRepo {

    enum GoogleOutcome {
        /** The guest account became a Google (or Apple) account; same uid, nothing to migrate. */
        case Linked

        /**
         * The account already existed, so the device switched to it; progress must be merged.
         * [guestToken] proves ownership of the guest account left behind, so the server can delete it;
         * nil when it could not be fetched.
         */
        case Switched(guestToken: String?)
    }

    private let auth: Auth

    init(_ auth: Auth) {
        self.auth = auth
    }

    var uid: String? { auth.currentUser?.uid }

    /** Signs in anonymously if nobody is signed in. Throws when offline; callers retry later. */
    func ensureSignedIn() async throws -> AccountSnapshot {
        if let user = auth.currentUser { return snapshot(user) }
        let user = try await auth.signInAnonymously().user
        return snapshot(user)
    }

    func current() -> AccountSnapshot {
        guard let user = auth.currentUser else { return AccountSnapshot.SIGNED_OUT }
        return snapshot(user)
    }

    /** iOS: GoogleSignIn hands over an access token too, which the Firebase credential takes. */
    func signInWithGoogle(_ idToken: String, _ accessToken: String) async throws -> GoogleOutcome {
        let credential = GoogleAuthProvider.credential(withIDToken: idToken, accessToken: accessToken)
        return try await signInWith(credential, "Google")
    }

    /**
     * The Apple sibling of [signInWithGoogle]. [rawNonce] is the nonce whose SHA-256 went into the
     * Apple request. [fullName] is only sent by Apple on the very first authorisation, so when it is
     * there it is also stored as the Firebase display name, where [googleName] finds it on later launches.
     */
    func signInWithApple(_ idToken: String, _ rawNonce: String, _ fullName: PersonNameComponents?) async throws -> GoogleOutcome {
        let credential = OAuthProvider.appleCredential(withIDToken: idToken, rawNonce: rawNonce, fullName: fullName)
        let outcome = try await signInWith(credential, "Apple")
        if let name = AuthRepo.displayName(fullName) { await storeDisplayName(name) }
        return outcome
    }

    /** Links [credential] to the guest account, or switches to the account that already owns it. */
    private func signInWith(_ credential: AuthCredential, _ provider: String) async throws -> GoogleOutcome {
        var signInCredential = credential
        var guestToken: String? = nil
        if let user = auth.currentUser, user.isAnonymous {
            do {
                try await user.link(with: credential)
                return .Linked
            } catch let e as NSError where AuthRepo.isCollision(e) {
                // This account already has its own progress; switch to it and merge. The guest's
                // token must be fetched now: after the switch the guest can't be reached.
                Log.i(AuthRepo.TAG, "\(provider) account already exists; switching to it (\(e))")
                // An Apple credential can be used only once (its nonce is spent by the failed link);
                // Firebase hands back a fresh one for the sign-in.
                if let updated = e.userInfo[AuthRepo.UPDATED_CREDENTIAL_KEY] as? AuthCredential {
                    signInCredential = updated
                }
                guestToken = await guestTokenOf(user)
            }
        }
        try await auth.signIn(with: signInCredential)
        return .Switched(guestToken: guestToken)
    }

    /** The name on the signed-in Google (or Apple) account, as the provider has it; nil for a guest. */
    func googleName() -> String? {
        guard let user = auth.currentUser else { return nil }
        guard let provider = user.providerData.first(where: {
            $0.providerID == AuthRepo.GOOGLE_PROVIDER_ID || $0.providerID == AuthRepo.APPLE_PROVIDER_ID
        }) else { return nil }
        if let name = provider.displayName, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        return user.displayName
    }

    /** True when the signed-in account came from Sign in with Apple. */
    var usesApple: Bool {
        auth.currentUser?.providerData.contains { $0.providerID == AuthRepo.APPLE_PROVIDER_ID } ?? false
    }

    /**
     * iOS only: App Store rule 5.1.1(v) wants the Sign in with Apple token revoked when the account
     * is deleted. [authorizationCode] comes from a fresh Apple authorisation.
     */
    func revokeApple(_ authorizationCode: String) async throws {
        try await auth.revokeToken(withAuthorizationCode: authorizationCode)
    }

    func signOut() {
        do {
            try auth.signOut()
        } catch {
            Log.w(AuthRepo.TAG, "Firebase sign-out failed", error)
        }
    }

    private func guestTokenOf(_ user: User) async -> String? {
        do {
            return try await user.getIDToken(forcingRefresh: false)
        } catch {
            Log.w(AuthRepo.TAG, "Couldn't get the guest token; the guest account stays behind", error)
            return nil
        }
    }

    /** Keeps Apple's one-time name on the Firebase user, unless it already has a display name. */
    private func storeDisplayName(_ name: String) async {
        guard let user = auth.currentUser else { return }
        if let existing = user.displayName, !existing.isEmpty { return }
        let change = user.createProfileChangeRequest()
        change.displayName = name
        do {
            try await change.commitChanges()
        } catch {
            Log.w(AuthRepo.TAG, "Couldn't store the Apple name on the account", error)
        }
    }

    private func snapshot(_ user: User) -> AccountSnapshot {
        AccountSnapshot(uid: user.uid, anonymous: user.isAnonymous, email: user.email)
    }

    /** Apple's name parts as one display name ("Mohamed Ismail"); nil when Apple sent none. */
    static func displayName(_ fullName: PersonNameComponents?) -> String? {
        guard let fullName = fullName else { return nil }
        let text = PersonNameComponentsFormatter.localizedString(from: fullName, style: .default)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /** Android's FirebaseAuthUserCollisionException covers these three codes. */
    private static func isCollision(_ e: NSError) -> Bool {
        guard e.domain == AuthRepo.AUTH_ERROR_DOMAIN else { return false }
        return e.code == AuthErrorCode.credentialAlreadyInUse.rawValue
            || e.code == AuthErrorCode.emailAlreadyInUse.rawValue
            || e.code == AuthErrorCode.accountExistsWithDifferentCredential.rawValue
    }

    private static let TAG = "Auth"
    private static let GOOGLE_PROVIDER_ID = "google.com"
    private static let APPLE_PROVIDER_ID = "apple.com"

    // The values behind FirebaseAuth's AuthErrors.domain and AuthErrors.userInfoUpdatedCredentialKey,
    // spelled out so this file doesn't depend on which of their Swift spellings the SDK exports.
    private static let AUTH_ERROR_DOMAIN = "FIRAuthErrorDomain"
    private static let UPDATED_CREDENTIAL_KEY = "FIRAuthErrorUserInfoUpdatedCredentialKey"
}
