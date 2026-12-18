import Foundation

/**
 * UIKit-only work the game asks for. Every method is called from the main thread; results come
 * back as `GameEvent`s. Port of `PlatformBridge.kt`.
 */
protocol PlatformBridge: AnyObject {
    /** Google sign-in through GoogleSignIn, then Firebase. */
    func signInWithGoogle()

    /** Sign in with Apple, then Firebase. Required by App Store rule 4.8 next to Google sign-in. */
    func signInWithApple()
    func deleteAccount()
    func promptText(_ request: TextPrompt)

    /** A yes/no dialog; a yes comes back as GameEvent.Confirmed with the same id. */
    func confirm(_ request: ConfirmPrompt)
    func share(_ text: String)
    func copyToClipboard(_ text: String)
    func openUrl(_ url: String)

    /** [highValue] picks the high-floor ad unit; check [highRewardedReady] first. */
    func showRewarded(_ placement: RewardPlacement, highValue: Bool)

    /** Shows the preloaded interstitial; the game has already applied the pacing rules. */
    func maybeShowInterstitial(highValue: Bool)
    func showPrivacyOptions()

    /** Mutes ad audio when the game's sound is off. */
    func setAdsMuted(_ muted: Bool)

    /** Opens the App Store purchase sheet for premium; the result arrives as PremiumChanged. */
    func buyPremium()

    /** Asks the App Store to restore premium (App Store review requires a restore control). */
    func restorePurchases()

    /** Safe to call every frame. */
    func rewardedReady() -> Bool
    func highRewardedReady() -> Bool
    func interstitialReady() -> Bool
    func highInterstitialReady() -> Bool
    func privacyOptionsRequired() -> Bool

    /** iOS apps may not quit themselves; kept so the Kotlin call sites port unchanged. Does nothing. */
    func exitToHome()
}

extension PlatformBridge {
    func showRewarded(_ placement: RewardPlacement) { showRewarded(placement, highValue: false) }
    func maybeShowInterstitial() { maybeShowInterstitial(highValue: false) }
}

/**
 * [allowed] filters typed characters one at a time; nil accepts anything. Kotlin's `Regex` becomes
 * an `NSRegularExpression` matched against each single character.
 */
struct TextPrompt {
    let id: String
    let title: String
    let hint: String
    let initial: String
    let maxLength: Int
    var allowed: NSRegularExpression? = nil
}

struct ConfirmPrompt {
    let id: String
    let title: String
    let message: String
    let confirmLabel: String
}

enum RewardPlacement: String, CaseIterable {
    case DOUBLE_GEMS, SECOND_CHANCE, FREE_GEMS
}
