import Foundation
import DeviceCheck
import FirebaseAppCheck
import FirebaseCore

// Port of the two AppCheckFactory.kt files (app/src/debug and app/src/release). Android picks one by
// source set; here the DEBUG compilation condition does the same. Must be installed with
// AppCheck.setAppCheckProviderFactory before FirebaseApp.configure() (OnlineServices does this).

#if DEBUG

/**
 * Debug builds use the App Check debug provider. On first launch it prints a debug token to the
 * Xcode console ("App Check debug token: ..."); register it in the Firebase console.
 */
func appCheckProviderFactory() -> AppCheckProviderFactory {
    AppCheckDebugProviderFactory()
}

#else

/** Release builds prove they are the genuine app through App Attest, or DeviceCheck where App Attest is missing. */
func appCheckProviderFactory() -> AppCheckProviderFactory {
    StackDropAppCheckProviderFactory()
}

/** The iOS stand-in for PlayIntegrityAppCheckProviderFactory. */
final class StackDropAppCheckProviderFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> AppCheckProvider? {
        if DCAppAttestService.shared.isSupported, let attest = AppAttestProvider(app: app) {
            return attest
        }
        return DeviceCheckProvider(app: app)
    }
}

#endif
