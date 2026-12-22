import UIKit

/**
 * The one screen of the app: the game view above a strip reserved for the banner. Creates the
 * online, ads and billing services and wires their events into the game. Port of `MainActivity.kt`;
 * SceneDelegate forwards the scene lifecycle as onResume / onPause / onDestroy.
 */
final class GameViewController: UIViewController {

    private var gameView: GameView!
    private var online: OnlineServices!
    private var ads: AdsManager!
    private var billing: BillingManager!

    /** Main-thread copy of the premium flag; the game keeps its own through PremiumChanged events. */
    private var premium = false

    private var bannerSlot: BannerSlot!

    /** The strip's top edge: banner height above the home indicator area, or the screen bottom when gone. */
    private var slotShownTop: NSLayoutConstraint!
    private var slotGoneTop: NSLayoutConstraint!

    private var destroyed = false

    override func viewDidLoad() {
        super.viewDidLoad()
        UIApplication.shared.isIdleTimerDisabled = true
        view.backgroundColor = .black

        // The last known answer from the App Store, so a premium player never sees the banner strip flash.
        premium = SaveData().premium

        online = OnlineServices()
        ads = AdsManager(self)
        ads.premium = premium
        billing = BillingManager(self)
        let bridge = IOSBridge(self, online, ads, ConsentManager(self), billing)
        let gameView = GameView(bridge, online)
        self.gameView = gameView
        bridge.events = { [weak gameView] event in gameView?.post(event) }
        online.events = { [weak gameView] event in gameView?.post(event) }
        ads.events = { [weak gameView] event in gameView?.post(event) }

        // The game fills the screen above a strip reserved for the banner. The strip runs on under
        // the home indicator so the banner itself sits clear of it.
        let slotView = UIView()
        bannerSlot = BannerSlot(slotView)
        slotView.backgroundColor = GameViewController.uiColor(GameViewController.BANNER_STRIP)
        slotView.clipsToBounds = true
        gameView.translatesAutoresizingMaskIntoConstraints = false
        slotView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(gameView)
        view.addSubview(slotView)
        slotShownTop = slotView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        slotGoneTop = slotView.topAnchor.constraint(equalTo: view.bottomAnchor)
        NSLayoutConstraint.activate([
            gameView.topAnchor.constraint(equalTo: view.topAnchor),
            gameView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            gameView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            gameView.bottomAnchor.constraint(equalTo: slotView.topAnchor),
            slotView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            slotView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            slotView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        bannerSlot.onLayoutChange = { [weak self] in self?.applyBannerSlot() }
        ads.attachBannerSlot(bannerSlot)
        applyBannerSlot()

        // The CI screenshot run (-SDScreenshotDemo YES) skips consent and ads, whose dialogs would
        // cover the game in every screenshot.
        if !UserDefaults.standard.bool(forKey: "SDScreenshotDemo") { bridge.startAds() }
        billing.start()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // The banner width is the view's real width, known only once it is laid out.
        ads?.resizeBannerSlot()
    }

    private func applyBannerSlot() {
        let shown = bannerSlot.visible
        slotShownTop.constant = -bannerSlot.bannerHeight
        if shown {
            slotGoneTop.isActive = false
            slotShownTop.isActive = true
        } else {
            slotShownTop.isActive = false
            slotGoneTop.isActive = true
        }
        view.setNeedsLayout()
    }

    // MARK: - Lifecycle (forwarded by SceneDelegate)

    func onResume() {
        if destroyed { return }
        gameView.onResumeGame()
        online.onResume()
        ads.resume()
        billing.refresh()
        // Android swaps the launcher icon when the player leaves; iOS only allows it while the app
        // is active, so the icon catches up here. LauncherIcon skips an icon that is already set.
        DispatchQueue.main.async { [weak self] in
            guard let self = self, !self.destroyed else { return }
            LauncherIcon.apply(self.premium)
        }
    }

    /** Game.onPause posts GameEvent.AppPaused, so a run in progress lands on its pause screen. */
    func onPause() {
        if destroyed { return }
        ads.pause()
        gameView.onPauseGame()
    }

    func onDestroy() {
        if destroyed { return }
        destroyed = true
        gameView.release()
        online.close()
        ads.release()
        billing.end()
    }

    // MARK: - System chrome

    override var prefersStatusBarHidden: Bool { true }

    override var prefersHomeIndicatorAutoHidden: Bool { true }

    /** The left edge swipe is the game's Back, so iOS asks for a second swipe before its own gesture. */
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .left }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

    private static func uiColor(_ c: Int) -> UIColor {
        UIColor(
            red: CGFloat(Color.red(c)) / 255,
            green: CGFloat(Color.green(c)) / 255,
            blue: CGFloat(Color.blue(c)) / 255,
            alpha: CGFloat(Color.alpha(c)) / 255
        )
    }

    private static let BANNER_STRIP = 0xFF0E0C18
}

// MARK: - Billing

extension GameViewController: BillingManagerListener {

    func onPremiumChanged(_ owned: Bool) {
        premium = owned
        ads.premium = owned
        gameView.post(.PremiumChanged(owned: owned))
        // Only takes effect while the app is active; otherwise the next onResume applies it.
        LauncherIcon.apply(owned)
    }

    func onPrice(_ price: String?) {
        gameView.post(.PremiumPrice(price: price))
    }

    func onMessage(_ message: String) {
        gameView.post(.Toast(message: message))
    }
}
