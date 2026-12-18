import Foundation

/**
 * What the game may ask of the online layer. Calls never block and never throw.
 * Port of the `OnlineApi` interface at the top of `OnlineServices.kt`.
 */
protocol OnlineApi: AnyObject {
    /** False when this build has no Firebase config; everything online is then hidden. */
    var available: Bool { get }

    func queuePush(_ p: CloudPush)
    func pushNow(_ p: CloudPush)

    /**
     * Saves [final] to the cloud, then signs out; the game resets the phone on SignedOut. When the
     * save can't be written the player stays signed in, so no progress is stranded on the phone.
     */
    func signOut(_ final: CloudPush?)
    func claimName(_ name: String, _ avatar: Int)

    /**
     * Takes the account's [name] without asking; when it is taken, the server's first free
     * suggestion. Posts ProfileLoaded, or NameUnchanged when no name could be taken.
     */
    func adoptName(_ name: String, _ avatar: Int)
    func setAvatar(_ avatar: Int)

    /** Posts the cached board right away when there is one, then a fresh copy unless it is under a minute old. */
    func loadBoard(_ id: String)

    /** Marks the start of a run on the server. Offline, the run can't be ranked later. */
    func startRun(_ runId: String, _ modeId: String)

    /** Sends queued runs one at a time; each result comes back as RunSubmitted or RunDropped. */
    func submitRuns(_ runs: [PendingRun])

    /** Friends and incoming requests, posted as FriendsLoaded. */
    func loadFriends()

    /** By typed code or by uid (from a leaderboard row); the outcome is posted as a Toast. */
    func sendFriendRequest(_ code: String?, _ uid: String?)
    func respondFriendRequest(_ fromUid: String, _ accept: Bool)
    func removeFriend(_ uid: String)

    /** The all-time board for [modeId] limited to friends and the player. */
    func loadFriendsBoard(_ modeId: String, _ friendIds: [String])

    /** Another player's profile, posted as PlayerLoaded. */
    func loadPlayer(_ uid: String)
}
