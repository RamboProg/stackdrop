import AppTrackingTransparency
import Foundation
import UIKit
import UserMessagingPlatform

/**
 * Google's User Messaging Platform: asks for consent where the law requires it (the message is set
 * up in AdMob → Privacy & messaging) before any ad is requested. Main thread only.
 *
 * iOS adds Apple's App Tracking Transparency prompt: once consent allows ads, the player is asked
 * about tracking (only while the answer is still undetermined) before ads start. When an IDFA
 * explainer message is published in AdMob, UMP shows that prompt itself and the request here then
 * returns at once. Port of `ConsentManager.kt`.
 */
final class ConsentManager {

    /** Presents the consent forms. Held weakly; the view controller owns everything here. */
    private weak var viewController: UIViewController?

    private let info = ConsentInformation.shared

    init(_ viewController: UIViewController) {
        self.viewController = viewController
    }

    var canRequestAds: Bool { info.canRequestAds }

    var privacyOptionsRequired: Bool {
        info.privacyOptionsRequirementStatus == .required
    }

    /** Updates consent, shows the form if needed, and calls [onReady] once ads may be requested. */
    func gather(_ onReady: @escaping () -> Void) {
        let params = RequestParameters()
        params.isTaggedForUnderAgeOfConsent = false
        if BuildConfig.CONSENT_DEBUG_EEA {
            // Opt-in (Config/*.xcconfig: CONSENT_DEBUG_EEA = YES): act as if the device were in the
            // EEA so the form can be tested from anywhere. Simulators are test devices already; a
            // real phone needs its hashed ID in testDeviceIdentifiers (printed by UMP in the log).
            let debug = DebugSettings()
            debug.geography = .EEA
            params.debugSettings = debug
        }
        info.requestConsentInfoUpdate(with: params) { [weak self] error in
            guard let self = self else { return }
            if let error = error {
                let e = error as NSError
                Log.w(ConsentManager.TAG, "Consent update failed: \(e.code) \(e.localizedDescription)")
                if self.info.canRequestAds { self.afterTracking(onReady) }
                return
            }
            ConsentForm.loadAndPresentIfRequired(from: self.viewController) { [weak self] error in
                guard let self = self else { return }
                if let error = error {
                    let e = error as NSError
                    Log.w(ConsentManager.TAG, "Consent form: \(e.code) \(e.localizedDescription)")
                }
                if self.info.canRequestAds { self.afterTracking(onReady) }
            }
        }
        // Consent given in an earlier session lets ads load without waiting for the update. The
        // tracking prompt never shows from here, so it can't overlap the consent form.
        if info.canRequestAds && ATTrackingManager.trackingAuthorizationStatus != .notDetermined {
            onReady()
        }
    }

    func showPrivacyOptions(_ onClosed: @escaping () -> Void) {
        ConsentForm.presentPrivacyOptionsForm(from: viewController) { error in
            if let error = error {
                let e = error as NSError
                Log.w(ConsentManager.TAG, "Privacy options: \(e.code) \(e.localizedDescription)")
            }
            onClosed()
        }
    }

    /**
     * Asks for tracking permission while the answer is undetermined, then calls [onReady] on the
     * main thread whatever the answer; ads without tracking are still ads.
     */
    private func afterTracking(_ onReady: @escaping () -> Void) {
        if ATTrackingManager.trackingAuthorizationStatus != .notDetermined {
            onReady()
            return
        }
        ATTrackingManager.requestTrackingAuthorization { _ in
            DispatchQueue.main.async { onReady() }
        }
    }

    private static let TAG = "Consent"
}
