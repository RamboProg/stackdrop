import AuthenticationServices
import CryptoKit
import Foundation
import GoogleSignIn
import UIKit

/**
 * Runs bridge requests on the main thread over [viewController] and reports back through [events].
 * Port of `ActivityBridge.kt`.
 */
final class IOSBridge: NSObject, PlatformBridge {

    /** Presents every dialog and sheet. Held weakly; it owns this bridge. */
    private weak var viewController: UIViewController?
    private let online: OnlineServices
    private let ads: AdsManager
    private let consent: ConsentManager
    private let billing: BillingManager

    /** Set by the view controller once the game exists. */
    var events: (GameEvent) -> Void = { _ in }

    private var privacyRequired = false

    /** The raw nonce of the Sign in with Apple request in flight; Firebase checks its hash. */
    private var appleNonce: String? = nil

    /** The Apple sheet in flight is for deleting the account, not for signing in. */
    private var appleRevoking = false

    /** The latest text prompt's field delegate (UITextField holds it weakly); the next prompt replaces it. */
    private var promptDelegate: PromptFieldDelegate? = nil

    init(
        _ viewController: UIViewController,
        _ online: OnlineServices,
        _ ads: AdsManager,
        _ consent: ConsentManager,
        _ billing: BillingManager
    ) {
        self.viewController = viewController
        self.online = online
        self.ads = ads
        self.consent = consent
        self.billing = billing
        super.init()
    }

    /** Asks for consent on launch where required, then starts loading ads. Never shows an ad. */
    func startAds() {
        consent.gather { [weak self] in
            guard let self = self else { return }
            self.privacyRequired = self.consent.privacyOptionsRequired
            self.ads.start()
        }
    }

    func showRewarded(_ placement: RewardPlacement, highValue: Bool) {
        ads.showRewarded(placement, highValue)
    }

    func maybeShowInterstitial(highValue: Bool) {
        ads.showInterstitial(highValue)
    }

    func showPrivacyOptions() {
        onUi { [weak self] in
            guard let self = self else { return }
            self.consent.showPrivacyOptions { [weak self] in
                guard let self = self else { return }
                self.privacyRequired = self.consent.privacyOptionsRequired
                // Consent given here for the first time lets ads start now instead of next launch.
                if self.consent.canRequestAds { self.ads.start() }
            }
        }
    }

    func buyPremium() {
        onUi { [weak self] in self?.billing.buy() }
    }

    func restorePurchases() {
        onUi { [weak self] in self?.billing.restorePurchases() }
    }

    func setAdsMuted(_ muted: Bool) {
        ads.muted = muted
    }

    func rewardedReady() -> Bool { ads.rewardedReady }

    func highRewardedReady() -> Bool { ads.highRewardedReady }

    func interstitialReady() -> Bool { ads.interstitialReady }

    func highInterstitialReady() -> Bool { ads.highInterstitialReady }

    func privacyOptionsRequired() -> Bool { privacyRequired }

    /** Shows Google's account picker, then hands the tokens to Firebase. */
    func signInWithGoogle() {
        onUi { [weak self] in
            guard let self = self else { return }
            if !self.online.available {
                self.events(.Toast(message: IOSBridge.NOT_SET_UP))
                return
            }
            // From GoogleService-Info.plist, which may be absent.
            guard let clientId = self.online.googleClientID, let presenter = self.topViewController() else {
                self.events(.Toast(message: IOSBridge.NOT_SET_UP))
                return
            }
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientId)
            GIDSignIn.sharedInstance.signIn(withPresenting: presenter) { [weak self] result, error in
                guard let self = self else { return }
                if let error = error {
                    if let signInError = error as? GIDSignInError, signInError.code == .canceled {
                        // The player backed out of the picker; nothing to say.
                        Log.d(IOSBridge.TAG, "Google sign-in cancelled")
                    } else {
                        Log.w(IOSBridge.TAG, "Google sign-in failed", error)
                        self.events(.AuthFailed(reason: IOSBridge.COULDNT_SIGN_IN))
                    }
                    return
                }
                guard let user = result?.user, let idToken = user.idToken?.tokenString else {
                    Log.w(IOSBridge.TAG, "Google sign-in returned no ID token")
                    self.events(.AuthFailed(reason: IOSBridge.COULDNT_SIGN_IN))
                    return
                }
                self.online.completeGoogleSignIn(idToken, user.accessToken.tokenString)
            }
        }
    }

    /** Apple's sheet, then Firebase. The request carries the SHA-256 of a fresh nonce. */
    func signInWithApple() {
        onUi { [weak self] in
            guard let self = self else { return }
            if !self.online.available {
                self.events(.Toast(message: IOSBridge.APPLE_NOT_SET_UP))
                return
            }
            self.requestApple(revoking: false)
        }
    }

    func confirm(_ request: ConfirmPrompt) {
        onUi { [weak self] in
            guard let self = self else { return }
            let alert = UIAlertController(title: request.title, message: request.message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
            alert.addAction(UIAlertAction(title: request.confirmLabel, style: .default) { [weak self] _ in
                self?.events(.Confirmed(id: request.id))
            })
            self.present(alert)
        }
    }

    /** Two confirmations: deleting is permanent and removes the player's data everywhere. */
    func deleteAccount() {
        onUi { [weak self] in
            guard let self = self else { return }
            let alert = UIAlertController(
                title: "Delete your account?",
                message: "This permanently deletes your name, friend code, friends, ranks and cloud save. " +
                    "Progress on this phone is reset too; only your settings are kept.",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel, handler: nil))
            alert.addAction(UIAlertAction(title: "Continue", style: .default) { [weak self] _ in
                // The first alert is on its way out; the second waits for it.
                DispatchQueue.main.async { self?.confirmDeleteAgain() }
            })
            self.present(alert)
        }
    }

    private func confirmDeleteAgain() {
        let alert = UIAlertController(title: "Are you sure?", message: "This cannot be undone.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Keep my account", style: .cancel, handler: nil))
        alert.addAction(UIAlertAction(title: "Delete forever", style: .destructive) { [weak self] _ in
            guard let self = self else { return }
            if self.online.signedInWithApple {
                // Apple's sheet hands over a fresh authorisation code so the token can be revoked.
                self.requestApple(revoking: true)
                return
            }
            self.events(.Toast(message: "Deleting your account…"))
            self.online.deleteAccount()
        })
        present(alert)
    }

    /** Opens Apple's sheet: to sign in, or ([revoking]) to get the code that revokes the token. */
    private func requestApple(revoking: Bool) {
        guard let nonce = IOSBridge.randomNonce() else {
            events(.AuthFailed(reason: IOSBridge.COULDNT_SIGN_IN))
            return
        }
        appleNonce = nonce
        appleRevoking = revoking
        let request = ASAuthorizationAppleIDProvider().createRequest()
        if !revoking { request.requestedScopes = [.fullName, .email] }
        request.nonce = IOSBridge.sha256(nonce)
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        controller.performRequests()
    }

    func copyToClipboard(_ text: String) {
        onUi { [weak self] in
            UIPasteboard.general.string = text
            // iOS doesn't confirm copies itself (unlike Android 13+), so the game's banner does.
            self?.events(.Toast(message: "Copied"))
        }
    }

    func promptText(_ request: TextPrompt) {
        onUi { [weak self] in
            guard let self = self else { return }
            var answered = false
            let alert = UIAlertController(title: request.title, message: nil, preferredStyle: .alert)
            let fieldDelegate = PromptFieldDelegate(request.maxLength, request.allowed)
            self.promptDelegate = fieldDelegate
            alert.addTextField { field in
                field.text = request.initial
                field.placeholder = request.hint
                field.autocorrectionType = .no
                field.spellCheckingType = .no
                field.smartQuotesType = .no
                field.smartDashesType = .no
                field.autocapitalizationType = .none
                field.returnKeyType = .done
                field.clearButtonMode = .whileEditing
                field.delegate = fieldDelegate
            }
            let submit: () -> Void = { [weak self, weak alert] in
                if answered { return }
                answered = true
                let value = (alert?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                self?.events(.TextEntered(id: request.id, value: value))
            }
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in
                if answered { return }
                answered = true
                self?.events(.TextCancelled(id: request.id))
            })
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in submit() })
            // The return key submits like the OK button.
            fieldDelegate.onReturn = { [weak alert] in
                submit()
                alert?.dismiss(animated: true, completion: nil)
            }
            self.present(alert)
        }
    }

    func share(_ text: String) {
        onUi { [weak self] in
            guard let self = self, let host = self.topViewController() else { return }
            let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
            // iPads show the sheet as a popover, which needs an anchor or it crashes.
            if let popover = sheet.popoverPresentationController {
                popover.sourceView = host.view
                popover.sourceRect = CGRect(x: host.view.bounds.midX, y: host.view.bounds.midY, width: 0, height: 0)
                popover.permittedArrowDirections = []
            }
            host.present(sheet, animated: true, completion: nil)
        }
    }

    func openUrl(_ url: String) {
        onUi { [weak self] in
            guard let target = URL(string: url) else {
                self?.events(.Toast(message: "No browser found"))
                return
            }
            UIApplication.shared.open(target, options: [:]) { [weak self] opened in
                if !opened { self?.events(.Toast(message: "No browser found")) }
            }
        }
    }

    /** iOS apps must not quit themselves, so leaving is the system's job. */
    func exitToHome() {}

    /** Kotlin's runOnUiThread: runs [block] on the main thread after the current frame. */
    private func onUi(_ block: @escaping () -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.viewController != nil else { return }
            block()
        }
    }

    /** The controller on top, so a dialog can open over an ad or another dialog's dismissal. */
    private func topViewController() -> UIViewController? {
        guard var top = viewController else { return nil }
        while let presented = top.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }

    private func present(_ controller: UIViewController) {
        topViewController()?.present(controller, animated: true, completion: nil)
    }

    /** A random string of [length] characters from a URL-safe set, like Firebase's iOS sample. */
    private static func randomNonce(_ length: Int = 32) -> String? {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._")
        var bytes = [UInt8](repeating: 0, count: length)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        if status != errSecSuccess {
            Log.w(TAG, "Couldn't make a nonce: \(status)")
            return nil
        }
        return String(bytes.map { charset[Int($0) % charset.count] })
    }

    private static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    fileprivate static let TAG = "IOSBridge"
    fileprivate static let COULDNT_SIGN_IN = "Couldn't sign in. Try again"
    fileprivate static let NOT_SET_UP = "Google sign-in isn't set up yet"
    fileprivate static let APPLE_NOT_SET_UP = "Apple sign-in isn't set up yet"
}

// MARK: - Sign in with Apple

extension IOSBridge: ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        let nonce = appleNonce
        appleNonce = nil
        if appleRevoking {
            appleRevoking = false
            let code = (authorization.credential as? ASAuthorizationAppleIDCredential)?.authorizationCode
                .flatMap { String(data: $0, encoding: .utf8) }
            events(.Toast(message: "Deleting your account…"))
            online.deleteAccount(appleAuthorizationCode: code)
            return
        }
        guard
            let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
            let rawNonce = nonce,
            let tokenData = credential.identityToken,
            let idToken = String(data: tokenData, encoding: .utf8)
        else {
            Log.w(IOSBridge.TAG, "Sign in with Apple returned no identity token")
            events(.AuthFailed(reason: IOSBridge.COULDNT_SIGN_IN))
            return
        }
        // Apple shares the name on the first sign-in only; OnlineServices passes it on at once.
        online.completeAppleSignIn(idToken, rawNonce, credential.fullName)
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        appleNonce = nil
        if appleRevoking {
            // Without Apple's code the token can't be revoked, so the account stays; the player can
            // try again. Cancelling here means "keep my account".
            appleRevoking = false
            if let authError = error as? ASAuthorizationError, authError.code == .canceled { return }
            Log.w(IOSBridge.TAG, "Apple authorisation for deletion failed", error)
            events(.Toast(message: "Couldn't delete. Try again"))
            return
        }
        if let authError = error as? ASAuthorizationError, authError.code == .canceled {
            // The player closed Apple's sheet; nothing to say.
            Log.d(IOSBridge.TAG, "Sign in with Apple cancelled")
            return
        }
        Log.w(IOSBridge.TAG, "Sign in with Apple failed", error)
        events(.AuthFailed(reason: IOSBridge.COULDNT_SIGN_IN))
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        if let window = viewController?.view.window { return window }
        return UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.windows.first(where: { $0.isKeyWindow }) }
            .first ?? UIWindow()
    }
}

// MARK: - Text prompt filtering

/**
 * Android's InputFilters for the prompt field: keeps only typed characters that [allowed] matches
 * one at a time, and cuts what doesn't fit within [maxLength], counted in UTF-16 units like
 * Android's LengthFilter.
 */
private final class PromptFieldDelegate: NSObject, UITextFieldDelegate {
    private let maxLength: Int
    private let allowed: NSRegularExpression?
    var onReturn: () -> Void = {}

    init(_ maxLength: Int, _ allowed: NSRegularExpression?) {
        self.maxLength = maxLength
        self.allowed = allowed
        super.init()
    }

    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        // Leave keyboard composition (marked text) alone; it is filtered once committed.
        if textField.markedTextRange != nil { return true }
        let current = (textField.text ?? "") as NSString
        var kept = ""
        for ch in string where matches(ch) {
            kept.append(ch)
        }
        let room = max(0, maxLength - (current.length - range.length))
        if (kept as NSString).length > room {
            var cut = ""
            for ch in kept {
                if (cut as NSString).length + String(ch).utf16.count > room { break }
                cut.append(ch)
            }
            kept = cut
        }
        if kept == string { return true }
        textField.text = current.replacingCharacters(in: range, with: kept)
        // Put the cursor right after what was inserted.
        let offset = range.location + (kept as NSString).length
        if let position = textField.position(from: textField.beginningOfDocument, offset: offset) {
            textField.selectedTextRange = textField.textRange(from: position, to: position)
        }
        return false
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        onReturn()
        return false
    }

    private func matches(_ ch: Character) -> Bool {
        guard let allowed = allowed else { return true }
        let s = String(ch)
        let full = NSRange(location: 0, length: (s as NSString).length)
        guard let match = allowed.firstMatch(in: s, options: [.anchored], range: full) else { return false }
        return match.range == full
    }
}
