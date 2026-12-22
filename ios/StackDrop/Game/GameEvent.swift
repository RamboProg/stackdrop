import Foundation

/**
 * Results from the UI, network or ads, queued for the game to apply on its next update.
 * Port of `GameEvent.kt`: each Kotlin subclass is a case with the same name and labels, e.g.
 * `GameEvent.TextEntered(id, value)` is `GameEvent.TextEntered(id: id, value: value)` and
 * `is GameEvent.Back` is `case .Back`.
 */
enum GameEvent {
    case TextEntered(id: String, value: String)
    case TextCancelled(id: String)
    case Confirmed(id: String)

    /** Another player's public profile, for the leaderboard popover. */
    case PlayerLoaded(profile: ProfileSnapshot)
    case AuthChanged(account: AccountSnapshot)
    case AuthFailed(reason: String)

    /** [uid]'s cloud save was read; nil when that account has none yet. */
    case CloudLoaded(uid: String, remote: SaveSnapshot?)

    /** [uid]'s cloud save now holds [written], the merge of what was pushed and what was there. */
    case CloudPushed(uid: String, written: SaveSnapshot)

    /** The player left their account; the phone starts over as a guest. */
    case SignedOut

    /** The signed-in player's public profile; nil when they have not chosen a name yet. */
    case ProfileLoaded(profile: ProfileSnapshot?)

    /** A name change was refused; [message] is ready to show. */
    case NameRejected(message: String)

    /**
     * The Google (or Apple) account's [name], fitted to the name rules. Right after a sign-in it
     * [replace]s whatever name the player had; on a later launch it only fills in a missing one.
     */
    case GoogleName(name: String, replace: Bool)

    /** Taking the account name didn't work (taken, refused or offline); the current name stays. */
    case NameUnchanged

    /** The account and its cloud data are gone; the local save must be reset. */
    case AccountDeleted

    /** The server took the run; [weeklyRank] is the player's place on this week's board. */
    case RunSubmitted(runId: String, newAllTime: Bool, newWeekly: Bool, weeklyRank: Int?)

    /** The server refused the run for good; it leaves the queue. */
    case RunDropped(runId: String)
    case BoardLoaded(board: BoardSnapshot)
    case FriendsLoaded(friends: FriendsSnapshot)

    /** The friends list couldn't be loaded (offline, or not signed in yet). */
    case FriendsFailed

    /** Another player's profile couldn't be loaded for the leaderboard popover. */
    case PlayerFailed(uid: String)
    case Toast(message: String)
    case RewardEarned(placement: RewardPlacement)
    case AdClosed(placement: RewardPlacement?)

    /** A full-screen ad is on screen; [placement] is nil for an interstitial. */
    case AdShown(placement: RewardPlacement?)
    case RankPassed(friendName: String, friendScore: Int)

    /** The App Store says whether this player owns premium. */
    case PremiumChanged(owned: Bool)

    /** Localized premium price, or nil when the store cannot sell it right now. */
    case PremiumPrice(price: String?)
    case Back

    /** The app went to the background; a run in progress pauses. */
    case AppPaused

    /** Height in game px of the notch / Dynamic Island area; controls keep below it. */
    case TopInset(px: Int)

    /** The view changed size while the game was running. */
    case Resize(width: Int, height: Int)
}
