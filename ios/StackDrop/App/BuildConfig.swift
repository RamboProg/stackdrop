import Foundation

/**
 * Android `BuildConfig` stand-in. Values come from the ios/Config xcconfig files through Info.plist, so
 * Debug and Release differ exactly as the Android build types do.
 */
enum BuildConfig {
    #if DEBUG
    static let DEBUG = true
    #else
    static let DEBUG = false
    #endif

    static let AD_REWARDED_ID = string("SDAdRewardedId")
    static let AD_REWARDED_HIGH_ID = string("SDAdRewardedHighId")
    static let AD_INTERSTITIAL_ID = string("SDAdInterstitialId")
    static let AD_INTERSTITIAL_HIGH_ID = string("SDAdInterstitialHighId")
    static let AD_BANNER_ID = string("SDAdBannerId")
    static let CONSENT_DEBUG_EEA = string("SDConsentDebugEea") == "YES"
    static let USE_EMULATORS = string("SDUseEmulators") == "YES"
    static let EMULATOR_HOST = string("SDEmulatorHost")

    /** Firebase is configured only when GoogleService-Info.plist is in the bundle. */
    static var HAS_FIREBASE_CONFIG: Bool {
        Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil
    }

    static let VERSION_NAME = string("CFBundleShortVersionString")

    private static func string(_ key: String) -> String {
        (Bundle.main.object(forInfoDictionaryKey: key) as? String) ?? ""
    }
}
