import GoogleSignIn
import UIKit

/**
 * Owns the window with the GameViewController and forwards the scene lifecycle to it, the way
 * Android calls MainActivity's onResume, onPause and onDestroy.
 */
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    private var game: GameViewController? { window?.rootViewController as? GameViewController }

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.backgroundColor = .black
        window.rootViewController = GameViewController()
        self.window = window
        window.makeKeyAndVisible()

        // A Google sign-in redirect that launched the app.
        for context in connectionOptions.urlContexts {
            _ = GIDSignIn.sharedInstance.handle(context.url)
        }
    }

    /** Google sign-in returns to the app through its reversed client ID URL scheme. */
    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        for context in URLContexts {
            _ = GIDSignIn.sharedInstance.handle(context.url)
        }
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        game?.onResume()
    }

    func sceneWillResignActive(_ scene: UIScene) {
        game?.onPause()
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        game?.onDestroy()
    }
}
