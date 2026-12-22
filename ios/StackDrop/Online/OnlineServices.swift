import Foundation
import FirebaseAppCheck
import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import FirebaseFunctions
import GoogleSignIn

/**
 * Owns the Firebase singletons and the task scope for all network work. Results go back to the game
 * only as [GameEvent]s, always on the main thread. With no `GoogleService-Info.plist` in the build,
 * or no network, the game keeps working offline and this layer quietly retries on the next resume.
 */
final class OnlineServices: OnlineApi {

    /** Set by the app once the game exists. Only ever called on the main thread. */
    var events: (GameEvent) -> Void = { _ in }

    private let scope = OnlineScope()
    let available: Bool

    private let auth: AuthRepo?
    private let profiles: ProfileRepo?
    private let boards: LeaderboardRepo?
    private let friends: FriendsRepo?

    /** Built last, because its push callback holds on to this object. */
    private var cloud: CloudSave? = nil

    /** Guards [syncedFlag] and the jobs below (Kotlin's @Volatile and synchronized(this)). */
    private let lock = NSLock()
    private var syncedFlag = false
    private var syncJob: OnlineJob? = nil
    private var avatarJob: OnlineJob? = nil
    private var submitJob: OnlineJob? = nil

    private var synced: Bool {
        get { locked { syncedFlag } }
        set { locked { syncedFlag = newValue } }
    }

    /** The OAuth client ID GoogleSignIn needs; nil when Firebase is off in this build. */
    var googleClientID: String? {
        available ? FirebaseApp.app()?.options.clientID : nil
    }

    init() {
        var authRepo: AuthRepo? = nil
        var db: Firestore? = nil
        if BuildConfig.HAS_FIREBASE_CONFIG {
            // Android's google-services plugin initialises Firebase on its own; iOS does it here.
            // App Check's provider factory only takes effect when installed before configure().
            if FirebaseApp.app() == nil {
                AppCheck.setAppCheckProviderFactory(appCheckProviderFactory())
                FirebaseApp.configure()
            }
        }
        let isAvailable = BuildConfig.HAS_FIREBASE_CONFIG && FirebaseApp.app() != nil
        available = isAvailable
        if isAvailable {
            let firebaseAuth = Auth.auth()
            let firestore = Firestore.firestore()
            let functions = Functions.functions(region: OnlineServices.REGION)
            // The SDKs allow this once per process.
            if BuildConfig.USE_EMULATORS && OnlineServices.wireEmulatorsOnce() {
                firebaseAuth.useEmulator(withHost: BuildConfig.EMULATOR_HOST, port: OnlineServices.AUTH_PORT)
                firestore.useEmulator(withHost: BuildConfig.EMULATOR_HOST, port: OnlineServices.FIRESTORE_PORT)
                functions.useEmulator(withHost: BuildConfig.EMULATOR_HOST, port: OnlineServices.FUNCTIONS_PORT)
            }
            authRepo = AuthRepo(firebaseAuth)
            db = firestore
            profiles = ProfileRepo(firestore, functions)
            boards = LeaderboardRepo(firestore, functions, OnlineServices.boardCacheDir())
            friends = FriendsRepo(firestore, functions)
        } else {
            Log.i(OnlineServices.TAG, "No Firebase config in this build; playing offline")
            profiles = nil
            boards = nil
            friends = nil
        }
        auth = authRepo
        if let db = db, let authRepo = authRepo {
            cloud = CloudSave(db, authRepo, scope) { [weak self] uid, written in
                await self?.post(.CloudPushed(uid: uid, written: written))
            }
        }
    }

    /**
     * Signs in silently and pulls the cloud save once per process, retried on every resume until it
     * works. Later resumes refresh friends so the menu badge shows new requests.
     */
    func onResume() {
        if !available { return }
        if synced {
            loadFriends()
            return
        }
        locked {
            if syncJob?.isActive == true { return }
            syncJob = scope.launch { [weak self] in
                guard let self = self else { return }
                try await self.runLogged("Sign-in or cloud pull") {
                    try await self.syncAccount(try await self.signedInAccount())
                }
            }
        }
    }

    func queuePush(_ p: CloudPush) {
        cloud?.queuePush(p)
    }

    func pushNow(_ p: CloudPush) {
        cloud?.pushNow(p)
    }

    func claimName(_ name: String, _ avatar: Int) {
        guard let repo = profiles else { return }
        scope.launch { [weak self] in
            guard let self = self else { return }
            guard let uid = self.auth?.uid else {
                await self.post(.NameRejected(message: OnlineServices.OFFLINE))
                return
            }
            do {
                switch try await repo.claimName(name, avatar) {
                case .Ok:
                    let profile = try await repo.load(uid)
                    await self.post(.ProfileLoaded(profile: profile))
                case .Refused(let reason, let suggestions):
                    await self.post(.NameRejected(message: NameRules.message(reason, suggestions)))
                }
            } catch let e as CancellationError {
                throw e
            } catch {
                Log.w(OnlineServices.TAG, "claimName failed", error)
                await self.post(.NameRejected(message: NameRules.message("error", [])))
            }
        }
    }

    /** Debounced, so tapping through the avatars sends only the one the player settles on. */
    func setAvatar(_ avatar: Int) {
        guard let repo = profiles else { return }
        locked {
            avatarJob?.cancel()
            avatarJob = scope.launch { [weak self] in
                try await OnlineScope.delay(OnlineServices.AVATAR_DEBOUNCE_MS)
                do {
                    try await repo.setAvatar(avatar)
                } catch let e as CancellationError {
                    throw e
                } catch {
                    Log.w(OnlineServices.TAG, "setAvatar failed", error)
                    await self?.post(.Toast(message: "Couldn't save your avatar"))
                }
            }
        }
    }

    func loadBoard(_ id: String) {
        guard let repo = boards else { return }
        scope.launch { [weak self] in
            guard let self = self else { return }
            let now = currentTimeMillis()
            if let fresh = repo.fresh(id, now) {
                await self.post(.BoardLoaded(board: fresh))
                return
            }
            let cached = repo.cached(id)
            if let cached = cached { await self.post(.BoardLoaded(board: cached)) }
            do {
                let board = try await repo.fetch(id, self.auth?.uid, now)
                await self.post(.BoardLoaded(board: board))
            } catch let e as CancellationError {
                throw e
            } catch {
                Log.i(OnlineServices.TAG, "Board \(id) unavailable; showing saved copy (\(error))")
                let shown = cached.map { OnlineServices.offlineCopy($0) } ?? BoardSnapshot.offlineEmpty(id)
                await self.post(.BoardLoaded(board: shown))
            }
        }
    }

    func startRun(_ runId: String, _ modeId: String) {
        guard let repo = boards else { return }
        if auth?.uid == nil { return }
        scope.launch { [weak self] in
            try await self?.runLogged("Run start") { try await repo.startRun(runId, modeId) }
        }
    }

    func submitRuns(_ runs: [PendingRun]) {
        guard let repo = boards else { return }
        if runs.isEmpty || auth?.uid == nil { return }
        locked {
            if submitJob?.isActive == true { return }
            submitJob = scope.launch { [weak self] in
                for (i, run) in runs.enumerated() {
                    // submitScore allows one run every 5 seconds per player.
                    if i > 0 { try await OnlineScope.delay(OnlineServices.SUBMIT_GAP_MS) }
                    switch try await repo.submit(run) {
                    case .Accepted(let newAllTime, let newWeekly, let weeklyRank):
                        await self?.post(.RunSubmitted(runId: run.runId, newAllTime: newAllTime,
                                                       newWeekly: newWeekly, weeklyRank: weeklyRank))
                    case .Rejected:
                        await self?.post(.RunDropped(runId: run.runId))
                    case .Retry:
                        return
                    }
                }
            }
        }
    }

    func loadFriends() {
        guard let repo = friends else { return }
        guard let uid = auth?.uid else {
            postNow(.FriendsFailed)
            return
        }
        scope.launch { [weak self] in
            guard let self = self else { return }
            do {
                let snapshot = try await repo.load(uid)
                await self.post(.FriendsLoaded(friends: snapshot))
            } catch let e as CancellationError {
                throw e
            } catch {
                Log.i(OnlineServices.TAG, "Friends load failed (\(error))")
                await self.post(.FriendsFailed)
            }
        }
    }

    func sendFriendRequest(_ code: String?, _ uid: String?) {
        friendAction("Friend request") { [weak self] repo in
            let message = try await repo.sendRequest(code, uid)
            await self?.post(.Toast(message: message))
        }
    }

    func respondFriendRequest(_ fromUid: String, _ accept: Bool) {
        friendAction("Friend response") { [weak self] repo in
            if let message = try await repo.respond(fromUid, accept) {
                await self?.post(.Toast(message: message))
            }
        }
    }

    func removeFriend(_ uid: String) {
        friendAction("Remove friend") { repo in try await repo.remove(uid) }
    }

    func loadFriendsBoard(_ modeId: String, _ friendIds: [String]) {
        guard let repo = friends else { return }
        let id = FriendsRepo.friendsBoardId(modeId)
        guard let uid = auth?.uid else {
            postNow(.BoardLoaded(board: BoardSnapshot.offlineEmpty(id)))
            return
        }
        scope.launch { [weak self] in
            guard let self = self else { return }
            do {
                let board = try await repo.board(modeId, uid, friendIds, currentTimeMillis())
                await self.post(.BoardLoaded(board: board))
            } catch let e as CancellationError {
                throw e
            } catch {
                Log.i(OnlineServices.TAG, "Friends board unavailable (\(error))")
                await self.post(.BoardLoaded(board: BoardSnapshot.offlineEmpty(id)))
            }
        }
    }

    func loadPlayer(_ uid: String) {
        guard let repo = profiles else { return }
        scope.launch { [weak self] in
            guard let self = self else { return }
            do {
                if let profile = try await repo.load(uid) {
                    await self.post(.PlayerLoaded(profile: profile))
                } else {
                    await self.post(.PlayerFailed(uid: uid))
                }
            } catch let e as CancellationError {
                throw e
            } catch {
                Log.i(OnlineServices.TAG, "Player load failed (\(error))")
                await self.post(.PlayerFailed(uid: uid))
            }
        }
    }

    /** Runs a friends change, reports failures gently, then reloads the list either way. */
    private func friendAction(_ what: String, _ block: @escaping (FriendsRepo) async throws -> Void) {
        guard let repo = friends else { return }
        guard let uid = auth?.uid else { return }
        scope.launch { [weak self] in
            guard let self = self else { return }
            do {
                try await block(repo)
            } catch let e as CancellationError {
                throw e
            } catch {
                Log.w(OnlineServices.TAG, "\(what) failed", error)
                await self.post(.Toast(message: "You're offline. Try again in a moment"))
            }
            try await self.runLogged("Friends reload") {
                let snapshot = try await repo.load(uid)
                await self.post(.FriendsLoaded(friends: snapshot))
            }
        }
    }

    func adoptName(_ name: String, _ avatar: Int) {
        guard let repo = profiles else { return }
        scope.launch { [weak self] in
            guard let self = self else { return }
            guard let uid = self.auth?.uid else {
                await self.post(.NameUnchanged)
                return
            }
            do {
                var claim = try await repo.claimName(name, avatar)
                if case .Refused(let reason, let suggestions) = claim, reason == "taken", let first = suggestions.first {
                    claim = try await repo.claimName(first, avatar)
                }
                switch claim {
                case .Ok:
                    let profile = try await repo.load(uid)
                    await self.post(.ProfileLoaded(profile: profile))
                case .Refused(let reason, _):
                    // Not worth a banner: the player didn't type this name and can still choose one.
                    Log.i(OnlineServices.TAG, "Account name not taken: \(reason)")
                    await self.post(.NameUnchanged)
                }
            } catch let e as CancellationError {
                throw e
            } catch {
                Log.w(OnlineServices.TAG, "Taking the account name failed", error)
                await self.post(.NameUnchanged)
            }
        }
    }

    /** Asks the game to take the Google (or Apple) account's name, when it has one that fits the name rules. */
    private func offerGoogleName(_ repo: AuthRepo, _ replace: Bool) async {
        if let name = NameRules.fromDisplayName(repo.googleName()) {
            await post(.GoogleName(name: name, replace: replace))
        }
    }

    /** Called by the platform bridge once GoogleSignIn returned the account's tokens. */
    func completeGoogleSignIn(_ idToken: String, _ accessToken: String) {
        completeSignIn("Google", nil) { repo in try await repo.signInWithGoogle(idToken, accessToken) }
    }

    /**
     * Called by the platform bridge once Sign in with Apple returned an identity token. [rawNonce]
     * is the unhashed nonce of the request. Apple sends [fullName] only on the first authorisation,
     * so when it is there it becomes the offered name right away.
     */
    func completeAppleSignIn(_ idToken: String, _ rawNonce: String, _ fullName: PersonNameComponents?) {
        let appleName = AuthRepo.displayName(fullName)
        completeSignIn("Apple", appleName) { repo in try await repo.signInWithApple(idToken, rawNonce, fullName) }
    }

    /**
     * The flow Kotlin's completeGoogleSignIn runs, shared by both providers. [givenName] is a name
     * the provider handed over with this sign-in (Apple's first authorisation); without one, the
     * name stored on the account is offered.
     */
    private func completeSignIn(
        _ provider: String,
        _ givenName: String?,
        _ signIn: @escaping (AuthRepo) async throws -> AuthRepo.GoogleOutcome
    ) {
        guard let repo = auth else { return }
        scope.launch { [weak self] in
            guard let self = self else { return }
            let guestUid = repo.uid
            let outcome: AuthRepo.GoogleOutcome
            do {
                outcome = try await signIn(repo)
            } catch let e as CancellationError {
                throw e
            } catch {
                Log.w(OnlineServices.TAG, "\(provider) sign-in failed", error)
                await self.post(.AuthFailed(reason: "Couldn't sign in. Try again"))
                return
            }
            await self.post(.Toast(message: "Signed in with \(provider)"))
            switch outcome {
            case .Linked:
                await self.post(.AuthChanged(account: repo.current()))
            case .Switched(let guestToken):
                // Nothing may be saved until this account's cloud copy has been merged in.
                self.synced = false
                if let guestUid = guestUid { self.cloud?.forget(guestUid) }
                try await self.runLogged("Cloud pull after switching accounts") {
                    try await self.syncAccount(repo.current())
                }
                if let guestToken = guestToken { try await self.deleteGuest(guestToken) }
            }
            // After syncAccount, so the game already holds this account's profile when it decides.
            if let givenName = givenName {
                if let name = NameRules.fromDisplayName(givenName) {
                    await self.post(.GoogleName(name: name, replace: true))
                }
            } else {
                await self.offerGoogleName(repo, true)
            }
        }
    }

    /**
     * Data deletion: the guest account a sign-in switched away from. Its progress was merged into
     * the signed-in account on this phone; left alone, its name, friends and ranks would stay in an
     * account nobody can reach or delete.
     */
    private func deleteGuest(_ guestToken: String) async throws {
        try await runLogged("Deleting the guest account left behind") {
            try await self.profiles?.deleteGuest(guestToken)
        }
    }

    func signOut(_ finalPush: CloudPush?) {
        guard let repo = auth else { return }
        guard let save = cloud else { return }
        scope.launch { [weak self] in
            guard let self = self else { return }
            if let finalPush = finalPush {
                do {
                    try await save.write(finalPush)
                } catch let e as CancellationError {
                    throw e
                } catch {
                    Log.w(OnlineServices.TAG, "Final save before sign-out failed", error)
                    await self.post(.Toast(message: "Couldn't save to your account. Try again when you're online"))
                    return
                }
                save.forget(finalPush.uid)
            }
            repo.signOut()
            try await self.clearCredentials()
            self.synced = false
            await self.post(.SignedOut)
            await self.post(.ProfileLoaded(profile: nil))
            await self.post(.AuthChanged(account: AccountSnapshot.SIGNED_OUT))
            try await self.runLogged("Guest sign-in after sign-out") {
                try await self.syncAccount(try await self.signedInAccount())
            }
        }
    }

    /** Deletes the account and all of its cloud data, then starts over as a fresh guest. */
    /** True when the player signed in with Apple; deleting then needs an Apple authorisation code. */
    var signedInWithApple: Bool { auth?.usesApple ?? false }

    func deleteAccount(appleAuthorizationCode: String? = nil) {
        guard let repo = profiles else { return }
        guard let authRepo = auth else { return }
        scope.launch { [weak self] in
            guard let self = self else { return }
            // Stop saving first, so no write can recreate the cloud save after it is deleted.
            let uid = authRepo.uid
            if let uid = uid { self.cloud?.forget(uid) }
            // iOS only: revoke the Apple token while still signed in (App Store rule 5.1.1(v)).
            // A failed revoke doesn't stop the deletion; the player asked for their data gone.
            if let code = appleAuthorizationCode {
                do {
                    try await authRepo.revokeApple(code)
                } catch {
                    Log.w(OnlineServices.TAG, "Revoking the Apple token failed", error)
                }
            }
            do {
                try await repo.deleteAccount()
            } catch let e as CancellationError {
                throw e
            } catch {
                Log.w(OnlineServices.TAG, "deleteAccount failed", error)
                if let uid = uid { self.cloud?.remember(uid) }
                await self.post(.Toast(message: "Couldn't delete. Check your connection"))
                return
            }
            authRepo.signOut()
            try await self.clearCredentials()
            self.synced = false
            await self.post(.AccountDeleted)
            await self.post(.ProfileLoaded(profile: nil))
            await self.post(.AuthChanged(account: AccountSnapshot.SIGNED_OUT))
            try await self.runLogged("Guest sign-in after deletion") {
                try await self.syncAccount(try await self.signedInAccount())
            }
        }
    }

    func close() {
        scope.cancel()
    }

    private func signedInAccount() async throws -> AccountSnapshot {
        guard let repo = auth else { return AccountSnapshot.SIGNED_OUT }
        return try await repo.ensureSignedIn()
    }

    /** Announces [account], merges its cloud save and loads its profile. */
    private func syncAccount(_ account: AccountSnapshot) async throws {
        await post(.AuthChanged(account: account))
        guard let uid = account.uid else { return }
        guard let save = cloud else { return }
        let remote = try await save.pull(uid)
        // Signed back in to an account this session signed out of: it may be saved again.
        save.remember(uid)
        synced = true
        await post(.CloudLoaded(uid: uid, remote: remote))
        try await runLogged("Profile load") {
            let profile = try await self.profiles?.load(uid)
            await self.post(.ProfileLoaded(profile: profile))
        }
        try await runLogged("Friends load") {
            if let repo = self.friends {
                let snapshot = try await repo.load(uid)
                await self.post(.FriendsLoaded(friends: snapshot))
            }
        }
        // A Google or Apple player who never chose a name gets the account's one.
        if !account.anonymous, let repo = auth { await offerGoogleName(repo, false) }
    }

    /** iOS: forgets the GoogleSignIn session, so the next sign-in can pick another Google account. */
    private func clearCredentials() async throws {
        try await runLogged("Clearing credential state") {
            await MainActor.run { GIDSignIn.sharedInstance.signOut() }
        }
    }

    /** Runs [block]; failures are logged and left for the next resume to retry. */
    private func runLogged(_ what: String, _ block: () async throws -> Void) async throws {
        do {
            try await block()
        } catch let e as CancellationError {
            throw e
        } catch {
            Log.i(OnlineServices.TAG, "\(what) failed; will retry later (\(error))")
        }
    }

    /** Hands [e] to the game on the main thread, in the order the events were produced. */
    private func post(_ e: GameEvent) async {
        await MainActor.run { self.events(e) }
    }

    /** For the few events Kotlin posts straight from the calling (game) thread. */
    private func postNow(_ e: GameEvent) {
        if Thread.isMainThread {
            events(e)
        } else {
            DispatchQueue.main.async { [weak self] in self?.events(e) }
        }
    }

    // Synchronous, so it can also be used from async code (an NSLock must not be held across an await).
    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    /** Kotlin `cached.copy(offline = true)`. */
    private static func offlineCopy(_ b: BoardSnapshot) -> BoardSnapshot {
        BoardSnapshot(id: b.id, entries: b.entries, myRank: b.myRank, myScore: b.myScore,
                      fetchedAtMs: b.fetchedAtMs, fromCache: b.fromCache, offline: true)
    }

    /** Where cached boards live: Library/Caches/boards, the iOS counterpart of filesDir/boards. */
    private static func boardCacheDir() -> URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return caches.appendingPathComponent(BOARD_CACHE_DIR, isDirectory: true)
    }

    /** True for the first caller only (Kotlin's emulatorsWired.compareAndSet(false, true)). */
    private static func wireEmulatorsOnce() -> Bool {
        emulatorsLock.lock()
        defer { emulatorsLock.unlock() }
        if emulatorsWired { return false }
        emulatorsWired = true
        return true
    }

    /** Must match the region the Cloud Functions are deployed to (backend/functions/src/config.ts). */
    static let REGION = "us-central1"
    private static let TAG = "Online"
    private static let OFFLINE = "You're offline. Try again in a moment"
    private static let AUTH_PORT = 9099
    private static let FIRESTORE_PORT = 8080
    private static let FUNCTIONS_PORT = 5001
    private static let AVATAR_DEBOUNCE_MS = 1_200
    private static let SUBMIT_GAP_MS = 5_500
    private static let BOARD_CACHE_DIR = "boards"
    private static let emulatorsLock = NSLock()
    private static var emulatorsWired = false
}

/**
 * Kotlin's coroutine `Job` for a task started by [OnlineScope]: [isActive] until it finishes or is
 * cancelled. Cancelling makes the next `OnlineScope.delay` throw, ending the task like a cancelled
 * coroutine.
 */
final class OnlineJob {
    private let lock = NSLock()
    private var task: Task<Void, Never>? = nil
    private var done = false
    private var cancelled = false

    var isActive: Bool {
        lock.lock()
        defer { lock.unlock() }
        return !done && !cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let t = task
        lock.unlock()
        t?.cancel()
    }

    fileprivate func attach(_ t: Task<Void, Never>) {
        lock.lock()
        task = t
        let alreadyCancelled = cancelled
        lock.unlock()
        if alreadyCancelled { t.cancel() }
    }

    fileprivate func finish() {
        lock.lock()
        done = true
        task = nil
        lock.unlock()
    }
}

/**
 * Stand-in for the Kotlin `CoroutineScope(SupervisorJob() + Dispatchers.IO)`: launches background
 * tasks, each failing on its own, and cancels them all on [cancel].
 */
final class OnlineScope {
    private let lock = NSLock()
    private var jobs: [ObjectIdentifier: OnlineJob] = [:]
    private var cancelled = false

    @discardableResult
    func launch(_ block: @escaping () async throws -> Void) -> OnlineJob {
        let job = OnlineJob()
        lock.lock()
        let dead = cancelled
        if !dead { jobs[ObjectIdentifier(job)] = job }
        lock.unlock()
        if dead {
            // Like launching in a cancelled coroutine scope: nothing runs.
            job.cancel()
            job.finish()
            return job
        }
        let task = Task.detached { [weak self] in
            do {
                try await block()
            } catch is CancellationError {
                // Cancelled, like a coroutine; nothing to report.
            } catch {
                Log.w(OnlineScope.TAG, "Background work failed", error)
            }
            job.finish()
            self?.remove(job)
        }
        job.attach(task)
        return job
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let all = Array(jobs.values)
        jobs.removeAll()
        lock.unlock()
        for job in all { job.cancel() }
    }

    private func remove(_ job: OnlineJob) {
        lock.lock()
        jobs.removeValue(forKey: ObjectIdentifier(job))
        lock.unlock()
    }

    /** Kotlin `delay(ms)`: throws CancellationError when the task was cancelled. */
    static func delay(_ ms: Int) async throws {
        try await Task.sleep(nanoseconds: UInt64(max(ms, 0)) * 1_000_000)
    }

    private static let TAG = "Online"
}
