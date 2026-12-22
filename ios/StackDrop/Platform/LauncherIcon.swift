import UIKit

/**
 * Switches the home-screen icon between the regular and the gold premium one. Android enables
 * exactly one of two launcher aliases in the manifest; iOS has the primary `AppIcon` and the
 * alternate `AppIconPremium` (both in Assets.xcassets, listed in
 * ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES).
 *
 * iOS refuses the change while the app is in the background, and every change shows a system
 * alert, so callers apply it while the app is active, and an icon that is already current is
 * never set again. Main thread only.
 */
enum LauncherIcon {

    private static let PREMIUM = "AppIconPremium"

    static func apply(_ premium: Bool) {
        let app = UIApplication.shared
        guard app.supportsAlternateIcons else { return }
        guard app.applicationState == .active else { return }
        // nil is the primary icon.
        let target: String? = premium ? PREMIUM : nil
        if app.alternateIconName == target { return }
        app.setAlternateIconName(target) { error in
            if let error = error {
                Log.w("LauncherIcon", "Could not switch the app icon", error)
            }
        }
    }
}
