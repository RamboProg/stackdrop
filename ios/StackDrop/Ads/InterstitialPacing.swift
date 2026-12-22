import Foundation

/** The interstitial to show in front of the next run, if any. */
enum BetweenRunsAd {
    case NONE, NORMAL, HIGH_VALUE
}

/**
 * Which between-runs interstitial the player owes, and whether it may appear yet. A run below
 * [SUCCESS_SCORE] owes one, and so does every [SUCCESSES_BETWEEN]th run in a row at or above it,
 * counted per mode. Skipping the second chance on a fresh new best owes a high value one and then
 * spares the next [GRACE_RUNS] runs below [SUCCESS_SCORE].
 *
 * An owed ad shows when the player starts a run, once there are [MIN_TOTAL_RUNS] runs ever, [GAP_MS]
 * since the last interstitial, no rewarded ad since the last run started, and an ad already loaded.
 * Port of `InterstitialPacing.kt`.
 */
final class InterstitialPacing {

    private let clock: () -> Int

    init(_ clock: @escaping () -> Int) {
        self.clock = clock
    }

    /** Off for players who bought Remove Ads. */
    var enabled = true

    private var successStreaks: [String: Int] = [:]
    private var adOwed = false
    private var highValueOwed = false
    private var graceLeft = 0
    private var rewardedSinceRunStart = false
    private var lastInterstitialAt: Int? = nil

    func onRunStarted() {
        rewardedSinceRunStart = false
    }

    func onRunEnded(_ modeId: String, _ score: Int, _ skippedBestRevive: Bool) {
        if score >= InterstitialPacing.SUCCESS_SCORE {
            let streak = (successStreaks[modeId] ?? 0) + 1
            if streak >= InterstitialPacing.SUCCESSES_BETWEEN { adOwed = true }
            successStreaks[modeId] = streak % InterstitialPacing.SUCCESSES_BETWEEN
        } else {
            successStreaks[modeId] = 0
            if graceLeft > 0 { graceLeft -= 1 } else { adOwed = true }
        }
        if skippedBestRevive { highValueOwed = true }
    }

    func onFullScreenShown(_ interstitial: Bool) {
        if interstitial {
            lastInterstitialAt = clock()
            adOwed = false
        } else {
            rewardedSinceRunStart = true
        }
    }

    /** Called as a run is about to start. A high value ad is offered once; grace begins either way. */
    func pick(_ totalRuns: Int, _ normalLoaded: Bool, _ highLoaded: Bool) -> BetweenRunsAd {
        let highValue = highValueOwed
        let owed = adOwed || highValue
        if highValue {
            highValueOwed = false
            adOwed = false
            graceLeft = InterstitialPacing.GRACE_RUNS
        }
        let last = lastInterstitialAt
        let allowed = enabled &&
            owed &&
            !rewardedSinceRunStart &&
            totalRuns >= InterstitialPacing.MIN_TOTAL_RUNS &&
            (last == nil || clock() - last! >= InterstitialPacing.GAP_MS)
        if !allowed { return .NONE }
        if highValue && highLoaded { return .HIGH_VALUE }
        if normalLoaded { return .NORMAL }
        return .NONE
    }

    // Candidates for Remote Config later.
    static let SUCCESS_SCORE = 10
    static let SUCCESSES_BETWEEN = 5
    static let GRACE_RUNS = 3
    static let GAP_MS = 60_000
    static let MIN_TOTAL_RUNS = 8
}
