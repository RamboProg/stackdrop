import Foundation
import GoogleMobileAds
import UIKit

/**
 * Shows an adaptive banner in the strip below the game, and keeps rewarded and interstitial ads
 * preloaded to show on request, each from a normal and a high-floor ad unit; never waits for a load.
 * A reward is reported as RewardEarned as soon as it is earned, and AdClosed follows when the ad is
 * gone, which is when the game applies it. Loading, showing and the readiness flags all live on the
 * main thread, which is also where the game runs on iOS. Port of `AdsManager.kt`.
 */
final class AdsManager: NSObject, BannerViewDelegate {

    var events: (GameEvent) -> Void = { _ in }

    /** Presents full-screen ads and owns the banner. Held weakly; it owns this manager. */
    private weak var viewController: UIViewController?

    private var started = false

    /** Set when the app goes away; late load callbacks then drop their ad and stop retrying. */
    fileprivate private(set) var released = false

    private lazy var rewarded = rewardedSlot("Rewarded ad", BuildConfig.AD_REWARDED_ID, AdsManager.RETRY_MS)
    private lazy var highRewarded =
        rewardedSlot("High value rewarded ad", BuildConfig.AD_REWARDED_HIGH_ID, AdsManager.HIGH_RETRY_MS)
    private lazy var interstitial =
        interstitialSlot("Interstitial", BuildConfig.AD_INTERSTITIAL_ID, AdsManager.RETRY_MS)
    private lazy var highInterstitial =
        interstitialSlot("High value interstitial", BuildConfig.AD_INTERSTITIAL_HIGH_ID, AdsManager.HIGH_RETRY_MS)

    var rewardedReady: Bool { rewarded.ready }
    var highRewardedReady: Bool { highRewarded.ready }
    var interstitialReady: Bool { interstitial.ready }
    var highInterstitialReady: Bool { highInterstitial.ready }

    private var bannerSlot: BannerSlot? = nil
    private var banner: BannerView? = nil
    private var sdkReady = false

    init(_ viewController: UIViewController) {
        self.viewController = viewController
        super.init()
    }

    /** Premium players get no banner and no interstitials; rewarded ads stay available as an option. */
    var premium = false {
        didSet {
            let value = premium
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                if value {
                    self.removeBanner()
                    self.interstitial.clear()
                    self.highInterstitial.clear()
                } else {
                    self.loadBanner()
                    self.interstitial.load()
                    self.highInterstitial.load()
                }
            }
        }
    }

    /** Ad sound follows the game: none when the player turned sound off. */
    var muted = false {
        didSet {
            let value = muted
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                if self.sdkReady { MobileAds.shared.isApplicationMuted = value }
            }
        }
    }

    /** Called once consent allows ads. */
    func start() {
        if started { return }
        started = true
        MobileAds.shared.start(completionHandler: { [weak self] _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if self.released { return }
                self.sdkReady = true
                MobileAds.shared.isApplicationMuted = self.muted
                self.rewarded.load()
                self.highRewarded.load()
                self.interstitial.load()
                self.highInterstitial.load()
                self.loadBanner()
            }
        })
    }

    /**
     * The strip at the bottom of the screen the banner lives in. Its height is reserved up front so
     * the game area never jumps when the banner arrives.
     */
    func attachBannerSlot(_ slot: BannerSlot) {
        bannerSlot = slot
        slot.bannerHeight = bannerSize().size.height
        slot.visible = !premium
    }

    /**
     * Re-measures the reserved strip once the view has its real width (iOS lays the view out after
     * attachBannerSlot). Safe to call on every layout pass; nothing changes when the width didn't.
     */
    func resizeBannerSlot() {
        guard let slot = bannerSlot else { return }
        slot.bannerHeight = bannerSize().size.height
    }

    /** Android pauses the banner's refresh while the app is away; GoogleMobileAds does this itself on iOS. */
    func pause() {}

    func resume() {}

    private func bannerSize() -> AdSize {
        // The full width in points, like Android's widthPixels / density.
        let width = viewController?.view.window?.bounds.width ?? viewController?.view.bounds.width ?? 0
        return currentOrientationAnchoredAdaptiveBanner(width: width)
    }

    private func loadBanner() {
        guard let slot = bannerSlot else { return }
        if released || !sdkReady || premium || banner != nil { return }
        slot.visible = true
        let size = bannerSize()
        let view = BannerView(adSize: size)
        view.adUnitID = BuildConfig.AD_BANNER_ID
        view.rootViewController = viewController
        view.delegate = self
        view.translatesAutoresizingMaskIntoConstraints = false
        slot.view.addSubview(view)
        NSLayoutConstraint.activate([
            view.centerXAnchor.constraint(equalTo: slot.view.centerXAnchor),
            view.topAnchor.constraint(equalTo: slot.view.topAnchor),
            view.widthAnchor.constraint(equalToConstant: size.size.width),
            view.heightAnchor.constraint(equalToConstant: size.size.height),
        ])
        banner = view
        view.load(Request())
    }

    func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
        // The BannerView retries on its own refresh cycle; the reserved strip just stays empty.
        let e = error as NSError
        Log.i(AdsManager.TAG, "Banner not loaded: \(e.code) \(e.localizedDescription)")
    }

    private func removeBanner() {
        banner?.delegate = nil
        banner?.removeFromSuperview()
        banner = nil
        if let slot = bannerSlot {
            slot.view.subviews.forEach { $0.removeFromSuperview() }
            slot.visible = false
        }
    }

    func showRewarded(_ placement: RewardPlacement, _ highValue: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let slot = highValue ? self.highRewarded : self.rewarded
            guard let ad = slot.take() else {
                self.events(.AdClosed(placement: placement))
                slot.load()
                return
            }
            Log.i(AdsManager.TAG, "Showing: \(slot.label)")
            let callback = self.fullScreenCallback(placement) { [weak slot] in slot?.load() }
            slot.callback = callback
            ad.fullScreenContentDelegate = callback
            ad.present(from: self.viewController, userDidEarnRewardHandler: { [weak self] in
                self?.events(.RewardEarned(placement: placement))
            })
        }
    }

    func showInterstitial(_ highValue: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let slot = highValue ? self.highInterstitial : self.interstitial
            guard let ad = slot.take() else {
                self.events(.AdClosed(placement: nil))
                slot.load()
                return
            }
            Log.i(AdsManager.TAG, "Showing: \(slot.label)")
            let callback = self.fullScreenCallback(nil) { [weak slot] in slot?.load() }
            slot.callback = callback
            ad.fullScreenContentDelegate = callback
            ad.present(from: self.viewController)
        }
    }

    private func fullScreenCallback(_ placement: RewardPlacement?, _ reload: @escaping () -> Void) -> FullScreenCallback {
        FullScreenCallback(
            onShowed: { [weak self] in self?.events(.AdShown(placement: placement)) },
            onDismissed: { [weak self] in
                self?.events(.AdClosed(placement: placement))
                reload()
            },
            onFailedToShow: { [weak self] error in
                let e = error as NSError
                Log.w(AdsManager.TAG, "Ad failed to show: \(e.code) \(e.localizedDescription)")
                self?.events(.AdClosed(placement: placement))
                reload()
            }
        )
    }

    private func rewardedSlot(_ label: String, _ unitId: String, _ retryMs: Int) -> AdSlot<RewardedAd> {
        AdSlot<RewardedAd>(self, label, retryMs, { true }) { onLoaded, onFailed in
            RewardedAd.load(with: unitId, request: Request(), completionHandler: { ad, error in
                if let ad = ad {
                    onLoaded(ad)
                } else {
                    onFailed(error ?? NSError(domain: "Ads", code: -1))
                }
            })
        }
    }

    // Premium players never see interstitials, so none is loaded for them.
    private func interstitialSlot(_ label: String, _ unitId: String, _ retryMs: Int) -> AdSlot<InterstitialAd> {
        AdSlot<InterstitialAd>(self, label, retryMs, { [weak self] in !(self?.premium ?? true) }) { onLoaded, onFailed in
            InterstitialAd.load(with: unitId, request: Request(), completionHandler: { ad, error in
                if let ad = ad {
                    onLoaded(ad)
                } else {
                    onFailed(error ?? NSError(domain: "Ads", code: -1))
                }
            })
        }
    }

    fileprivate var isStarted: Bool { started }

    /** Loaded ads go stale after about an hour; replace them a little before that. */
    fileprivate func scheduleRefresh(_ reload: @escaping () -> Void) {
        postDelayed(AdsManager.MAX_AGE_MS + 1_000, reload)
    }

    fileprivate func postDelayed(_ delayMs: Int, _ block: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(delayMs)) { [weak self] in
            // Stands in for Handler.removeCallbacksAndMessages: nothing runs after release.
            guard let self = self, !self.released else { return }
            block()
        }
    }

    fileprivate func fresh(_ loadedAt: Int) -> Bool {
        currentTimeMillis() - loadedAt < AdsManager.MAX_AGE_MS
    }

    func release() {
        released = true
        rewarded.clear()
        highRewarded.clear()
        interstitial.clear()
        highInterstitial.clear()
        banner?.delegate = nil
        banner?.removeFromSuperview()
        banner = nil
    }

    fileprivate static let TAG = "Ads"
    fileprivate static let MAX_AGE_MS = 55 * 60_000
    fileprivate static let RETRY_MS = 60_000

    // High-floor units often have no ad at that price, so they are asked less often.
    fileprivate static let HIGH_RETRY_MS = 5 * 60_000
}

/**
 * The strip below the game that holds the banner; the iOS stand-in for Android's FrameLayout slot.
 * [bannerHeight] is the height reserved above the home indicator area, and [visible] false
 * collapses the whole strip like View.GONE. GameViewController owns [view] and applies both to its
 * constraints through [onLayoutChange]. A plain class around the view, so this manager never
 * touches main-actor members of a UIView subclass of its own.
 */
final class BannerSlot {
    let view: UIView
    var onLayoutChange: () -> Void = {}

    init(_ view: UIView) {
        self.view = view
    }

    var bannerHeight: CGFloat = 0 {
        didSet { if bannerHeight != oldValue { onLayoutChange() } }
    }

    var visible = true {
        didSet {
            view.isHidden = !visible
            if visible != oldValue { onLayoutChange() }
        }
    }
}

/** One preloaded full-screen ad: replaced before it goes stale, retried after a failed load. */
private final class AdSlot<T: AnyObject> {
    let label: String
    private let retryMs: Int
    private let allowed: () -> Bool
    private let request: (_ onLoaded: @escaping (T) -> Void, _ onFailed: @escaping (Error) -> Void) -> Void
    private weak var owner: AdsManager?

    private var ad: T? = nil
    private var loadedAt = 0
    private var loading = false

    /** Keeps the delegate of the ad on screen alive; the SDK only holds it weakly. */
    var callback: FullScreenCallback? = nil

    init(
        _ owner: AdsManager,
        _ label: String,
        _ retryMs: Int,
        _ allowed: @escaping () -> Bool,
        _ request: @escaping (_ onLoaded: @escaping (T) -> Void, _ onFailed: @escaping (Error) -> Void) -> Void
    ) {
        self.owner = owner
        self.label = label
        self.retryMs = retryMs
        self.allowed = allowed
        self.request = request
    }

    var ready: Bool {
        guard let owner = owner else { return false }
        return ad != nil && owner.fresh(loadedAt)
    }

    /** Hands over the ad if it is still usable; the slot is empty afterwards either way. */
    func take() -> T? {
        let fresh = owner?.fresh(loadedAt) ?? false
        let taken = fresh ? ad : nil
        ad = nil
        return taken
    }

    func clear() {
        ad = nil
    }

    func load() {
        guard let owner = owner else { return }
        if owner.released || !allowed() || !owner.isStarted || loading || ready { return }
        loading = true
        request({ [weak self] loaded in self?.onLoaded(loaded) }, { [weak self] error in self?.onFailed(error) })
    }

    private func onLoaded(_ loaded: T) {
        loading = false
        guard let owner = owner, !owner.released else { return }
        ad = loaded
        loadedAt = currentTimeMillis()
        owner.scheduleRefresh { [weak self] in self?.load() }
    }

    private func onFailed(_ error: Error) {
        loading = false
        let e = error as NSError
        Log.i(AdsManager.TAG, "\(label) not loaded: \(e.code) \(e.localizedDescription)")
        guard let owner = owner, !owner.released else { return }
        owner.postDelayed(retryMs) { [weak self] in self?.load() }
    }
}

/** The SDK's delegate for one shown full-screen ad, forwarding to closures like Android's callback object. */
private final class FullScreenCallback: NSObject, FullScreenContentDelegate {
    private let onShowed: () -> Void
    private let onDismissed: () -> Void
    private let onFailedToShow: (Error) -> Void

    init(onShowed: @escaping () -> Void, onDismissed: @escaping () -> Void, onFailedToShow: @escaping (Error) -> Void) {
        self.onShowed = onShowed
        self.onDismissed = onDismissed
        self.onFailedToShow = onFailedToShow
        super.init()
    }

    func adWillPresentFullScreenContent(_ ad: FullScreenPresentingAd) {
        onShowed()
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        onDismissed()
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        onFailedToShow(error)
    }
}
