import Foundation
import UIKit

final class Game {

    enum State { case MENU, THEMES, PLAYING, GAME_OVER, PROFILE, LEADERBOARD, FRIENDS, SETTINGS }

    let bridge: PlatformBridge
    private let online: OnlineApi

    let save = SaveData()
    private let sound = SoundManager()
    private let haptics = Haptics()
    private let neon = Neon(Game.loadFont())
    private let backdrop = Backdrop()

    /** The Hud needs this game, so it is made in init once every other property exists. */
    var hud: Hud { hudRef }
    private var hudRef: Hud!
    private let confetti = Particles()
    private var host: ModeHost!

    private(set) var modes: [GameMode] = []

    /** Always set by the end of init; stored implicitly unwrapped only because the modes need the Hud. */
    private(set) var mode: GameMode {
        get { modeRef }
        set { modeRef = newValue }
    }
    private var modeRef: GameMode!

    private(set) var state = State.MENU
    private(set) var stateTime: Float = 0
    private(set) var time: Float = 0

    /** The theme on screen. While previewing on the Themes screen it differs from the saved one. */
    private(set) var theme: Theme = Palette.byId(Palette.NEW_PLAYER_ID)
    var previewing: Bool { theme.id != save.selectedTheme }

    /** Today's free-to-use locked theme, refreshed when the Themes screen opens. */
    private(set) var freeToday: Theme? = nil
    private(set) var reduceMotion = false
    private(set) var account = AccountSnapshot.SIGNED_OUT

    /**
     * The account whose cloud save has been merged into this phone's save, so pushes may go to it.
     * Nil until then. Read by onPause, which also runs on the main thread on iOS.
     */
    private var cloudUid: String? = nil

    /** Public profile; nil until the player chooses a name. */
    private(set) var profile: ProfileSnapshot? = nil

    /** A name change is waiting for the server. */
    private(set) var nameBusy = false
    var onlineAvailable: Bool { online.available }

    /** The profile's avatar, or the one a guest picked, or a stable default from the uid. */
    var avatar: Int {
        profile?.avatar ?? (guestAvatar >= 0 ? guestAvatar : Avatars.defaultFor(account.uid))
    }
    private var guestAvatar = -1

    private(set) var gemsEarned = 0
    private(set) var newBest = false

    private let pacing = InterstitialPacing({ currentTimeMillis() })

    /** Owns the premium purchase: no banner, no interstitials, gold app icon. */
    private(set) var premium = false

    /** Localized price from the App Store, or nil until the store answers. */
    private(set) var premiumPrice: String? = nil
    private var adShowing = false
    private var adClosedAt: Float = -10
    private var earned: RewardPlacement? = nil
    private var pendingStart: GameMode? = nil
    private var reviveLeft: Float = -1
    private var reviveUsed = false
    private(set) var gemsDoubled = false

    /** e.g. "#12 this week", once the server has ranked the run that just ended. */
    private(set) var rankLine: String? = nil

    /** e.g. "You passed Ali (41)": at most one per run. */
    private(set) var passedLine: String? = nil
    private var lastRunId: String? = nil

    enum BoardTab { case WEEK, ALL_TIME, FRIENDS }

    /** Leaderboard screen selection, and the latest copy of every board seen this session. */
    private(set) var boardMode = "stack"
    private(set) var boardTab = BoardTab.WEEK
    private var boards: [String: BoardSnapshot] = [:]

    /** The leaderboard row the player tapped, and that player's profile once it loads. */
    private(set) var popover: BoardEntry? = nil
    private(set) var popoverProfile: ProfileSnapshot? = nil

    /** The friends list failed to load and there is no earlier copy to show. */
    private(set) var friendsFailed = false

    /** The popover's profile failed to load. */
    private(set) var popoverFailed = false

    private(set) var friends: FriendsSnapshot? = nil
    var hasFriendRequests: Bool { friends?.incoming.isEmpty == false }
    func isFriend(_ uid: String) -> Bool { friends?.friends.contains(where: { $0.uid == uid }) == true }

    /** Worked out when the board is requested, not per frame, since it needs a calendar. */
    private(set) var currentBoardId = ""
    var currentBoard: BoardSnapshot? { boards[currentBoardId] }

    private var width = 0
    private var height = 0
    private var fade: Float = 0
    private let fadePaint = Paint()
    private let touches = TouchQueue()
    private let drag = DragTracker()

    /** Android's ConcurrentLinkedQueue: an array guarded by a lock. */
    private var events: [GameEvent] = []
    private let eventsLock = NSLock()

    private var confettiColors = [Int](repeating: 0, count: 5)
    private var crossFade: Float = 0
    private var fadeFrame: Bitmap? = nil
    private var fadeCanvas: Canvas? = nil
    private let fadeDst = RectF()
    private let crossPaint = Paint(Paint.FILTER_BITMAP_FLAG)

    /** Plays once per launch over the menu; Reduce motion skips it. */
    private let splash = StudioSplash()

    init(_ bridge: PlatformBridge, _ online: OnlineApi) {
        self.bridge = bridge
        self.online = online
        // Kotlin builds these in its property initializers; here they need `self` to exist first.
        hudRef = Hud(self, neon)
        host = ModeHost(sound, haptics, backdrop, neon, hudRef)

        sound.muted = !save.soundOn
        sound.setLevel(save.soundLevel)
        haptics.enabled = save.vibrationOn
        bridge.setAdsMuted(!save.soundOn)
        applyComfort()
        if reduceMotion { splash.finish() }
        modes = [StackMode(host), TowerMode(host)]
        modeRef = modes.first { $0.id == save.lastMode } ?? modes[0]
        refreshFreeToday()
        applyTheme(usableSavedTheme())
        guestAvatar = save.avatar
        premium = save.premium
        pacing.enabled = !premium
    }

    /** Before the display link starts, or from it (via GameEvent.Resize) once it runs. */
    func resize(_ w: Int, _ h: Int) {
        width = w
        height = h
        drag.slop = Float(w) * Game.TAP_SLOP
        backdrop.resize(w, h)
        hud.resize(w, h)
        modes.forEach { $0.resize(w, h) }
    }

    /** Called by the view with a [TouchQueue] action. */
    func onTouch(_ action: Int, _ x: Float, _ y: Float) { touches.push(action, x, y) }

    /** Safe from any thread; applied at the start of the next update. */
    func post(_ event: GameEvent) {
        eventsLock.lock()
        events.append(event)
        eventsLock.unlock()
    }

    private func pollEvent() -> GameEvent? {
        eventsLock.lock()
        defer { eventsLock.unlock() }
        return events.isEmpty ? nil : events.removeFirst()
    }

    func onResume() { sound.resumeMusic() }

    /** Main thread. Reading the save here is safe; it is only written by the game itself. */
    func onPause() {
        sound.pauseMusic()
        // Back from a call or the home screen, the player lands on a pause screen, not a moving block.
        post(.AppPaused)
        guard let uid = cloudUid else { return }
        if save.dirty { online.pushNow(CloudPush(uid: uid, save: save.snapshot())) }
    }

    func release() { sound.release() }

    func update(_ dt: Float) {
        while let event = pollEvent() {
            handleEvent(event)
        }
        touches.drain { action, x, y in self.handleTouch(action, x, y) }
        let glide = drag.update(dt)
        if glide != 0 { hud.onDrag(glide) }

        time += dt
        stateTime += dt
        fade = max(0, fade - dt * 3)
        crossFade = max(0, crossFade - dt / Game.CROSS_FADE_TIME)

        if !paused { mode.update(dt) }
        // When a run is lost the game holds before game over, offering a second chance if one fits.
        if state == .PLAYING && mode.isFinished && !adShowing {
            if reviveOffered {
                reviveLeft -= dt
                if reviveLeft <= 0 { declineRevive() }
            } else if canOfferRevive() {
                reviveLeft = Game.REVIVE_SECONDS
            } else {
                endRun()
            }
        }

        confetti.update(dt, Float(width))
        hud.update(dt)
        sound.update(dt)
        splash.update(dt)
    }

    private func handleTouch(_ action: Int, _ x: Float, _ y: Float) {
        if splash.active {
            if action == TouchQueue.DOWN { splash.skip() }
            return
        }
        // A tap meant for the ad's close button must not drop a block.
        if adShowing || time - adClosedAt < Game.AD_TAP_GUARD { return }
        switch action {
        case TouchQueue.DOWN:
            drag.down(x, y)
            if !hud.tapsOnUp { hud.onTap(x, y) }
        case TouchQueue.MOVE:
            let dy = drag.move(x, y)
            if dy != 0 { hud.onDrag(dy) }
        case TouchQueue.UP:
            if drag.up() && hud.tapsOnUp { hud.onTap(x, y) }
        case TouchQueue.CANCEL:
            drag.cancel()
        // Quick two-finger play still drops a block; scrolling lists ignore the extra finger.
        case TouchQueue.EXTRA_DOWN:
            if !hud.tapsOnUp { hud.onTap(x, y) }
        default:
            break
        }
    }

    private func handleEvent(_ event: GameEvent) {
        switch event {
        case .Resize(let width, let height):
            resize(width, height)
        case .TopInset(let px):
            hud.setTopInset(Float(px))
        case .AppPaused:
            pauseRun()
        // While an ad is opening, Back would end a run the ad is about to revive.
        case .Back:
            if splash.active {
                splash.skip()
            } else if !adShowing && !hud.onBack() {
                backToMenu()
            }
        case .AdShown(let placement):
            pacing.onFullScreenShown(placement == nil)
        case .Toast(let message):
            hud.showBanner(message)
        case .AuthChanged(let newAccount):
            account = newAccount
            // A different account: nothing is saved until its cloud copy has been merged in.
            if newAccount.uid != cloudUid { cloudUid = nil }
        case .CloudLoaded(let uid, let remote):
            if uid == account.uid { applyCloud(uid, remote) }
        case .CloudPushed(let uid, let written):
            if uid == cloudUid { applyPushed(written) }
        case .SignedOut:
            resetLocal("Signed out. Your progress is saved in your Google account")
        case .AuthFailed(let reason):
            hud.showBanner(reason)
        case .ProfileLoaded(let loaded):
            profile = loaded
            nameBusy = false
            flushRuns()
        case .BoardLoaded(let board):
            boards[board.id] = board
        case .RunSubmitted(let runId, _, let newWeekly, let weeklyRank):
            dropPending(runId)
            if runId == lastRunId && newWeekly, let rank = weeklyRank { rankLine = "#\(rank) this week" }
            if state == .LEADERBOARD { requestBoard() }
        case .RunDropped(let runId):
            dropPending(runId)
        case .FriendsFailed:
            friendsFailed = friends == nil
        case .PlayerFailed(let uid):
            if uid == popover?.uid { popoverFailed = true }
        case .FriendsLoaded(let loaded):
            friendsFailed = false
            friends = loaded
            if state == .LEADERBOARD && boardTab == .FRIENDS { requestBoard() }
        case .PlayerLoaded(let loaded):
            if loaded.uid == popover?.uid { popoverProfile = loaded }
        case .Confirmed(let id):
            onConfirmed(id)
        case .RewardEarned(let placement):
            earned = placement
        case .AdClosed(let placement):
            onAdClosed(placement)
        case .PremiumChanged(let owned):
            onPremiumChanged(owned)
        case .PremiumPrice(let price):
            premiumPrice = price
        case .NameRejected(let message):
            nameBusy = false
            hud.showBanner(message)
        case .GoogleName(let name, let replace):
            adoptGoogleName(name, replace)
        case .NameUnchanged:
            nameBusy = false
        case .TextEntered(let id, let value):
            switch id {
            case Game.NAME_PROMPT: submitName(value)
            case Game.CODE_PROMPT: submitFriendCode(value)
            default: break
            }
        case .AccountDeleted:
            resetLocal("Your account was deleted")
        default:
            break
        }
    }

    /** Merges [uid]'s cloud save into the local one, then pushes the result if the cloud lacks it. */
    private func applyCloud(_ uid: String, _ remote: SaveSnapshot?) {
        cloudUid = uid
        let local = save.snapshot()
        guard let remote = remote else {
            online.pushNow(CloudPush(uid: uid, save: local))
            return
        }
        let merged = SaveMerge.merge(local, remote)
        let cloudHasIt = merged == remote
        if merged != local || cloudHasIt { save.restore(merged, !cloudHasIt) }
        if !cloudHasIt { online.pushNow(CloudPush(uid: uid, save: merged)) }
        refreshFromSave()
    }

    /**
     * The cloud now holds [written]. Changes made on this phone since the push was taken are merged
     * on top, so nothing is lost; they stay marked unsaved until the next push.
     */
    private func applyPushed(_ written: SaveSnapshot) {
        let merged = SaveMerge.merge(save.snapshot(), written)
        save.restore(merged, merged != written)
        refreshFromSave()
    }

    // MARK: - Leaderboards

    func openLeaderboard() {
        sound.play(SoundManager.BUTTON)
        boardMode = mode.id
        boardTab = .WEEK
        closePopover()
        requestBoard()
        setState(.LEADERBOARD)
        flushRuns()
    }

    func selectBoard(_ modeId: String, _ tab: BoardTab) {
        if modeId == boardMode && tab == boardTab { return }
        boardMode = modeId
        boardTab = tab
        closePopover()
        sound.play(SoundManager.BUTTON)
        requestBoard()
    }

    func requestBoard() {
        if boardTab == .FRIENDS {
            currentBoardId = FriendsRepo.friendsBoardId(boardMode)
            online.loadFriendsBoard(boardMode, friends?.friends.map { $0.uid } ?? [])
            return
        }
        currentBoardId = Boards.id(boardMode, boardTab == .WEEK, currentTimeMillis())
        online.loadBoard(currentBoardId)
    }

    /** Shows a small card for another player, with their bests and ADD FRIEND. */
    func openPlayer(_ entry: BoardEntry) {
        if entry.uid == account.uid { return }
        popover = entry
        popoverFailed = false
        popoverProfile = nil
        haptics.ui()
        online.loadPlayer(entry.uid)
    }

    func closePopover() {
        popover = nil
        popoverProfile = nil
    }

    func addFriendFromPopover() {
        guard let entry = popover else { return }
        online.sendFriendRequest(nil, entry.uid)
        closePopover()
    }

    /** Sends queued runs once the player has a name; the server only ranks named players. */
    private func flushRuns() {
        if !online.available || profile == nil { return }
        online.submitRuns(save.pendingRuns)
    }

    /** Identifies the current run to the server, from its start (startRun) to its score. */
    private var runId = ""

    private func queueRun() {
        if mode.score <= 0 { return }
        let run = PendingRun(modeId: mode.id, runId: runId, stats: mode.runStats)
        lastRunId = run.runId
        save.pendingRuns = PendingRuns.add(save.pendingRuns, run)
        flushRuns()
    }

    private func dropPending(_ runId: String) {
        save.pendingRuns = save.pendingRuns.filter { $0.runId != runId }
    }

    // MARK: - Friends

    func retryFriends() {
        sound.play(SoundManager.BUTTON)
        friendsFailed = false
        online.loadFriends()
    }

    func openFriends() {
        sound.play(SoundManager.BUTTON)
        friendsFailed = false
        online.loadFriends()
        setState(.FRIENDS)
    }

    func promptFriendCode() {
        bridge.promptText(
            TextPrompt(
                id: Game.CODE_PROMPT,
                title: "Add a friend",
                hint: "Their code, like K7Q2-M9XD",
                initial: "",
                maxLength: 9,
                allowed: FriendCodes.ALLOWED_CHAR
            )
        )
    }

    private func submitFriendCode(_ raw: String) {
        guard let code = FriendCodes.normalize(raw) else {
            hud.showBanner("Codes look like K7Q2-M9XD")
            return
        }
        hud.showBanner("Sending…")
        online.sendFriendRequest(code, nil)
    }

    /** Accepts at once; a decline is asked first, since it sits right next to accept and can't be undone. */
    func respondToRequest(_ request: FriendRequest, _ accept: Bool) {
        haptics.ui()
        if !accept {
            bridge.confirm(
                ConfirmPrompt(
                    id: Game.DECLINE_PREFIX + request.fromUid,
                    title: "Decline \(request.fromName)?",
                    message: "They won't be able to ask again for a week.",
                    confirmLabel: "Decline"
                )
            )
            return
        }
        answerRequest(request, true)
    }

    private func answerRequest(_ request: FriendRequest, _ accept: Bool) {
        online.respondFriendRequest(request.fromUid, accept)
        // Hide it right away; the reload that follows confirms the change.
        if let f = friends {
            // Kotlin's `list - element` removes the first equal element only.
            var incoming = f.incoming
            if let i = incoming.firstIndex(of: request) { incoming.remove(at: i) }
            friends = FriendsSnapshot(friends: f.friends, incoming: incoming)
        }
    }

    func confirmRemoveFriend(_ friend: Friend) {
        bridge.confirm(
            ConfirmPrompt(
                id: Game.REMOVE_PREFIX + friend.uid,
                title: "Remove \(friend.name)?",
                message: "You will stop seeing each other on the friends board.",
                confirmLabel: "Remove"
            )
        )
    }

    private func onConfirmed(_ id: String) {
        if id == Game.SIGN_OUT_PROMPT {
            guard let uid = cloudUid else { return }
            online.signOut(CloudPush(uid: uid, save: save.snapshot()))
            return
        }
        if id.hasPrefix(Game.DECLINE_PREFIX) {
            let uid = String(id.dropFirst(Game.DECLINE_PREFIX.count))
            if let request = friends?.incoming.first(where: { $0.fromUid == uid }) {
                answerRequest(request, false)
            }
            return
        }
        if !id.hasPrefix(Game.REMOVE_PREFIX) { return }
        let uid = String(id.dropFirst(Game.REMOVE_PREFIX.count))
        online.removeFriend(uid)
        if let f = friends {
            friends = FriendsSnapshot(friends: f.friends.filter { $0.uid != uid }, incoming: f.incoming)
        }
    }

    /** The friend this run overtook, if any: the highest best between the old best and the new score. */
    private func passedFriend(_ previousBest: Int, _ score: Int) -> String? {
        guard let list = friends?.friends else { return nil }
        let stack = mode.id == "stack"
        let best: (Friend) -> Int = { stack ? $0.bestStack : $0.bestTower }
        // Kotlin: filter { best(it) in previousBest until score }.maxByOrNull(best), which keeps
        // the first of equal maxima. Written as a loop because a Swift range traps when empty.
        var passed: Friend? = nil
        var passedBest = 0
        for f in list {
            let b = best(f)
            if b >= previousBest && b < score && (passed == nil || b > passedBest) {
                passed = f
                passedBest = b
            }
        }
        guard let p = passed else { return nil }
        return "You passed \(p.name) (\(best(p)))"
    }

    // MARK: - Profile and account

    func openProfile() {
        sound.play(SoundManager.BUTTON)
        setState(.PROFILE)
    }

    func editName() {
        if nameBusy { return }
        bridge.promptText(
            TextPrompt(
                id: Game.NAME_PROMPT,
                title: profile == nil ? "Choose your name" : "Change your name",
                hint: "\(NameRules.MIN)–\(NameRules.MAX) letters, numbers, spaces or _",
                initial: profile?.name ?? "",
                maxLength: NameRules.MAX,
                allowed: NameRules.ALLOWED_CHAR
            )
        )
    }

    private func submitName(_ raw: String) {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if name == profile?.name { return }
        if let problem = NameRules.problem(name) {
            hud.showBanner(problem)
            return
        }
        nameBusy = true
        online.claimName(name, avatar)
    }

    /** A Google (or Apple) player is known by their account name; they can still change it afterwards. */
    private func adoptGoogleName(_ name: String, _ replace: Bool) {
        let current = profile
        if nameBusy || current?.name == name || (current != nil && !replace) { return }
        nameBusy = true
        online.adoptName(name, avatar)
    }

    func cycleAvatar() {
        let next = (avatar + 1) % Avatars.COUNT
        if let p = profile, online.available {
            profile = ProfileSnapshot(uid: p.uid, name: p.name, avatar: next, friendCode: p.friendCode, bests: p.bests)
            online.setAvatar(next)
        } else {
            guestAvatar = next
            save.avatar = next
        }
        haptics.ui()
    }

    func copyFriendCode() {
        if let p = profile { bridge.copyToClipboard(p.displayCode) }
    }

    func shareFriendCode() {
        if let p = profile { bridge.share("Add me on Stack Drop! My code: \(p.displayCode)") }
    }

    func signInWithGoogle() { bridge.signInWithGoogle() }

    /** iOS only: Sign in with Apple, offered next to Google as App Store rule 4.8 requires. */
    func signInWithApple() { bridge.signInWithApple() }

    /** iOS only: asks the App Store to restore premium; the result arrives as PremiumChanged. */
    func restorePurchases() { bridge.restorePurchases() }

    /**
     * Progress lives in the online account, so signing out leaves the phone with a fresh guest save.
     * That needs the account's cloud copy to be current, hence online only.
     */
    func signOut() {
        if cloudUid == nil || cloudUid != account.uid {
            hud.showBanner("Connect to the internet to sign out")
            return
        }
        bridge.confirm(
            ConfirmPrompt(
                id: Game.SIGN_OUT_PROMPT,
                title: "Sign out?",
                message: "Your progress is saved to your Google account. This phone starts over as a guest " +
                    "until you sign in again.",
                confirmLabel: "Sign out"
            )
        )
    }

    /** Permanent; the bridge asks twice before anything is deleted. */
    func deleteAccount() { bridge.deleteAccount() }

    /** After account deletion or sign-out: a fresh guest save, keeping only settings. */
    private func resetLocal(_ message: String) {
        cloudUid = nil
        save.resetKeepingSettings()
        profile = nil
        guestAvatar = -1
        refreshFreeToday()
        applyTheme(usableSavedTheme())
        if state != .MENU { setState(.MENU, withFade: true) }
        hud.showBanner(message)
    }

    /** Re-applies settings and theme after the save changed underneath the game. */
    private func refreshFromSave() {
        let wasMuted = sound.muted
        sound.muted = !save.soundOn
        sound.setLevel(save.soundLevel)
        if wasMuted && !sound.muted { sound.resumeMusic() }
        if !wasMuted && sound.muted { sound.pauseMusic() }
        haptics.enabled = save.vibrationOn
        bridge.setAdsMuted(!save.soundOn)
        applyComfort()
        // Switching theme resets the modes, so it waits until the player is back on a menu.
        if state == .MENU || state == .SETTINGS { expireFreeTheme() }
    }

    private func syncSoon() {
        guard let uid = cloudUid else { return }
        online.queuePush(CloudPush(uid: uid, save: save.snapshot()))
    }

    /** Button press feedback: the shared scale bounce plus a light tick. */
    func press(_ r: RectF) {
        hud.press(r)
        haptics.ui()
    }

    func click() { sound.play(SoundManager.BUTTON) }

    private func setState(_ s: State, withFade: Bool = false) {
        state = s
        stateTime = 0
        paused = false
        if withFade { fade = 1 }
        // A press that changed screens must not also count as a tap or drag on the new one.
        drag.cancel()
        hud.onEnter()
    }

    func openThemes() {
        sound.play(SoundManager.BUTTON)
        refreshFreeToday()
        setState(.THEMES)
    }

    /** Leaves the Themes screen, dropping any theme that was only being previewed. */
    func closeThemes() {
        if previewing { applyTheme(Palette.byId(save.selectedTheme)) }
        backToMenu()
    }

    func openSettings() {
        sound.play(SoundManager.BUTTON)
        setState(.SETTINGS)
    }

    func backToMenu() {
        sound.play(SoundManager.BUTTON)
        expireFreeTheme()
        setState(.MENU)
    }

    func leaveGameOver() {
        sound.play(SoundManager.BUTTON)
        expireFreeTheme()
        mode.reset(theme)
        setState(.MENU, withFade: true)
    }

    /** Starts a run, first showing an interstitial when the pacing rules allow one. */
    func startMode(_ m: GameMode) {
        sound.play(SoundManager.BUTTON)
        let ad = adShowing
            ? BetweenRunsAd.NONE
            : pacing.pick(save.gamesPlayed, bridge.interstitialReady(), bridge.highInterstitialReady())
        if ad != .NONE {
            pendingStart = m
            beginAd()
            bridge.maybeShowInterstitial(highValue: ad == .HIGH_VALUE)
            return
        }
        beginMode(m)
    }

    private func beginMode(_ m: GameMode) {
        pacing.onRunStarted()
        mode = m
        save.lastMode = m.id
        runId = UUID().uuidString.lowercased()
        if online.available { online.startRun(runId, m.id) }
        m.reset(theme)
        confetti.clear()
        reviveUsed = false
        reviveLeft = -1
        gemsDoubled = false
        setState(.PLAYING, withFade: true)
    }

    // MARK: - Ads

    var reviveOffered: Bool { reviveLeft >= 0 }

    /** Fraction of the second-chance countdown still left, 1 to 0. */
    var reviveProgress: Float { (reviveLeft / Game.REVIVE_SECONDS).coerceIn(0, 1) }

    var canDoubleGems: Bool {
        !gemsDoubled && !adShowing && gemsEarned >= Game.DOUBLE_MIN_GEMS && bridge.rewardedReady()
    }

    var canGetFreeGems: Bool { !adShowing && save.freeGemsLeft() > 0 && bridge.rewardedReady() }

    var privacyOptionsRequired: Bool { bridge.privacyOptionsRequired() }

    /** The run in progress beats the mode's best; [endRun] is what makes it the new best. */
    private var freshBest: Bool { mode.score > save.best(mode.id) }

    private var highValueRevive: Bool { freshBest && bridge.highRewardedReady() }

    private func canOfferRevive() -> Bool {
        !reviveUsed && mode.score >= Game.REVIVE_MIN_SCORE && mode.canRevive() &&
            (highValueRevive || bridge.rewardedReady())
    }

    func acceptRevive() {
        if !reviveOffered || adShowing { return }
        reviveUsed = true
        showRewarded(.SECOND_CHANCE, highValue: highValueRevive)
    }

    func declineRevive() {
        reviveLeft = -1
        reviveUsed = true
        endRun(skippedRevive: true)
    }

    func watchForDoubleGems() {
        if canDoubleGems { showRewarded(.DOUBLE_GEMS) }
    }

    func watchForFreeGems() {
        if canGetFreeGems { showRewarded(.FREE_GEMS) }
    }

    func showPrivacyOptions() { bridge.showPrivacyOptions() }

    func buyPremium() {
        if !premium { bridge.buyPremium() }
    }

    private func onPremiumChanged(_ owned: Bool) {
        if owned == premium { return }
        premium = owned
        save.premium = owned
        pacing.enabled = !owned
        if owned {
            hud.showBanner("Premium unlocked. Thank you!")
            sound.play(SoundManager.UNLOCK)
            haptics.celebrate()
            celebrate(80)
            // Bought while previewing Gilded: keep it on.
            if previewing && theme.premiumOnly { commitTheme(theme) }
        } else if state == .MENU || state == .SETTINGS {
            // Refunded: a premium theme in use falls back to the last owned one.
            expireFreeTheme()
        }
    }

    private func showRewarded(_ placement: RewardPlacement, highValue: Bool = false) {
        earned = nil
        beginAd()
        bridge.showRewarded(placement, highValue: highValue)
    }

    private func beginAd() {
        adShowing = true
        sound.suppressed = true
    }

    /** Rewards are applied here, after the ad is gone, so play resumes smoothly. */
    private func onAdClosed(_ placement: RewardPlacement?) {
        adShowing = false
        sound.suppressed = false
        adClosedAt = time
        let rewarded = placement != nil && earned == placement
        earned = nil
        switch placement {
        case .SECOND_CHANCE?:
            reviveLeft = -1
            if rewarded {
                mode.revive()
                rewardFeedback()
            } else {
                endRun(skippedRevive: true)
            }
        case .DOUBLE_GEMS?:
            if rewarded {
                save.gems += gemsEarned
                gemsEarned *= 2
                gemsDoubled = true
                rewardFeedback()
                syncSoon()
            }
        case .FREE_GEMS?:
            if rewarded {
                save.gems += Game.FREE_GEMS
                save.useFreeGems()
                hud.showBanner("+\(Game.FREE_GEMS) gems")
                rewardFeedback()
                syncSoon()
            }
        case nil:
            if let it = pendingStart {
                pendingStart = nil
                beginMode(it)
            }
        }
    }

    private func rewardFeedback() {
        sound.play(SoundManager.UNLOCK)
        haptics.celebrate()
    }

    // MARK: - Runs

    /** A run on hold: the mode stops updating until the player resumes or quits. */
    private(set) var paused = false

    /** Pauses a run in progress; a lost run, a second-chance offer or an open ad has nothing to pause. */
    func pauseRun() {
        if state != .PLAYING || mode.isOver || reviveOffered || adShowing { return }
        paused = true
    }

    func resumeRun() {
        sound.play(SoundManager.BUTTON)
        paused = false
    }

    /** Ends the run where it stands; its score and gems count as if it had been lost. */
    func quitRun() {
        sound.play(SoundManager.BUTTON)
        paused = false
        endRun()
    }

    private func endRun(skippedRevive: Bool = false) {
        pacing.onRunEnded(mode.id, mode.score, skippedRevive && freshBest)
        setState(.GAME_OVER)
        gemsEarned = mode.gemsEarned * (premium ? Game.PREMIUM_GEM_MULTIPLIER : 1)
        save.gems += gemsEarned
        save.gamesPlayed += 1
        let previousBest = save.best(mode.id)
        newBest = mode.score > 0 && save.submitScore(mode.id, mode.score)
        if newBest {
            celebrate(110)
            sound.play(SoundManager.UNLOCK)
            haptics.celebrate()
        }
        let reached = ThemeRules.newlyReached(Palette.themes, mode.id, previousBest, mode.score)
        for t in reached { save.unlock(t.id) }
        let first = reached.first
        if let first = first { hud.showBanner("\(first.name) theme unlocked!") }
        if newBest {
            save.newBestCount += 1
            if first == nil { maybeNudgeGoogle() }
        }
        rankLine = nil
        // Passing a friend always comes with a new best, whose celebration already played.
        passedLine = passedFriend(previousBest, mode.score)
        queueRun()
        syncSoon()
    }

    /** Once, after the third new best: a gentle hint that a guest's progress lives only on this phone. */
    private func maybeNudgeGoogle() {
        if !online.available || !account.anonymous || account.uid == nil { return }
        if save.googleNudgeShown || save.newBestCount < Game.NUDGE_AFTER_BESTS { return }
        save.googleNudgeShown = true
        hud.showBanner("Keep your progress safe: sign in")
    }

    // MARK: - Settings

    func toggleVibration() {
        save.vibrationOn = !save.vibrationOn
        haptics.enabled = save.vibrationOn
        sound.play(SoundManager.BUTTON)
        if save.vibrationOn { haptics.perfect(1) }
        syncSoon()
    }

    /** Picks a volume step from the Settings bar; 0 is off. Plays a tick at the new loudness. */
    func setSoundLevel(_ level: Int) {
        let wasOn = save.soundOn
        save.soundLevel = level
        sound.setLevel(save.soundLevel)
        sound.muted = !save.soundOn
        if save.soundOn && !wasOn {
            sound.resumeMusic()
        } else if !save.soundOn && wasOn {
            sound.pauseMusic()
        }
        bridge.setAdsMuted(!save.soundOn)
        sound.play(SoundManager.BUTTON)
        if save.soundOn != wasOn { syncSoon() }
    }

    /** Mutes, or unmutes back to the step the player had before. */
    func toggleSound() { setSoundLevel(save.soundOn ? 0 : save.lastSoundLevel) }

    func toggleReduceMotion() {
        save.reduceMotion = !save.reduceMotion
        applyComfort()
        sound.play(SoundManager.BUTTON)
        syncSoon()
    }

    func claimDaily() {
        if !save.canClaimDaily() {
            hud.showBanner("Next gift tomorrow")
            sound.play(SoundManager.BUTTON, rate: 0.8)
            return
        }
        let reward = save.claimDaily()
        hud.showBanner("+\(reward) gems   Day \(save.streak) streak")
        sound.play(SoundManager.UNLOCK)
        haptics.celebrate()
        celebrate(60)
        syncSoon()
    }

    // MARK: - Themes

    /**
     * A usable theme is put in use. A locked one is previewed on the first tap and bought on the
     * second, if the player has the gems.
     */
    func selectTheme(_ t: Theme) {
        if canUse(t) {
            if t.id == save.selectedTheme && !previewing { return }
            commitTheme(t)
            sound.play(SoundManager.BUTTON)
            haptics.ui()
            if !save.isUnlocked(t.id) { hud.showBanner("\(t.name) is free today") }
        } else if t.premiumOnly {
            // Premium themes preview like any other; the second tap offers premium instead of gems.
            if t.id != theme.id {
                applyTheme(t)
                sound.play(SoundManager.BUTTON)
                haptics.ui()
                hud.showBanner("Premium theme. Tap again to get it")
            } else {
                buyPremium()
            }
        } else if t.id != theme.id {
            applyTheme(t)
            sound.play(SoundManager.BUTTON)
            haptics.ui()
            hud.showBanner(save.gems >= t.cost ? "Tap again to unlock" : gemsNeeded(t))
        } else if save.gems < t.cost {
            hud.showBanner(gemsNeeded(t))
            sound.play(SoundManager.BUTTON, rate: 0.8)
        } else {
            save.gems -= t.cost
            save.unlock(t.id)
            commitTheme(t)
            refreshFreeToday()
            sound.play(SoundManager.UNLOCK)
            haptics.celebrate()
            celebrate(70)
            hud.showBanner("\(t.name) unlocked!")
        }
    }

    private func gemsNeeded(_ t: Theme) -> String { "\(t.cost - save.gems) more gems to unlock" }

    private func canUse(_ t: Theme) -> Bool { save.isUnlocked(t.id) || t.id == freeToday?.id }

    private func commitTheme(_ t: Theme) {
        save.selectedTheme = t.id
        if save.isUnlocked(t.id) { save.ownedTheme = t.id }
        if theme.id != t.id { applyTheme(t) }
        syncSoon()
    }

    private func applyTheme(_ t: Theme) {
        snapshotScene()
        theme = t
        neon.applyTheme(t)
        modes.forEach { $0.reset(t) }
        sound.setAmbient(t.id)
        for k in confettiColors.indices { confettiColors[k] = Palette.blockColor(t, k * 3) }
    }

    private func refreshFreeToday() {
        let save = self.save
        freeToday = ThemeRules.freeToday(Palette.themes, save.today()) { save.isUnlocked($0.id) }
    }

    /** The saved theme, unless it was yesterday's free theme; then the last owned one. */
    private func usableSavedTheme() -> Theme {
        let saved = Palette.byId(save.selectedTheme)
        if canUse(saved) { return saved }
        let owned = Palette.byId(save.ownedTheme)
        let fallback = save.isUnlocked(owned.id) ? owned : Palette.byId(Palette.NEW_PLAYER_ID)
        save.selectedTheme = fallback.id
        return fallback
    }

    private func expireFreeTheme() {
        refreshFreeToday()
        let usable = usableSavedTheme()
        if usable.id != theme.id { applyTheme(usable) }
    }

    private func applyComfort() {
        // The in-game setting, or the system's own Reduce Motion.
        reduceMotion = save.reduceMotion || systemAnimationsOff()
        host.reduceMotion = reduceMotion
        backdrop.reduceMotion = reduceMotion
    }

    /** Android read "Remove animations" (animator scale 0); iOS has the Reduce Motion setting. */
    private func systemAnimationsOff() -> Bool { UIAccessibility.isReduceMotionEnabled }

    private func celebrate(_ count: Int) {
        confetti.confetti(Float(width), host.particles(theme, count), colors: theme.calm ? confettiColors : nil)
    }

    /** Keeps a half-size copy of the current scene so a theme change can cross-fade from it. */
    private func snapshotScene() {
        if width == 0 || height == 0 { return }
        let bw = max(1, width / 2)
        let bh = max(1, height / 2)
        let old = fadeFrame
        if old == nil || old?.width != bw || old?.height != bh {
            old?.recycle()
            let bmp = Bitmap.createBitmap(bw, bh, Bitmap.Config.ARGB_8888)
            fadeFrame = bmp
            fadeCanvas = Canvas(bmp)
        }
        guard let c = fadeCanvas else { return }
        c.save()
        c.scale(Float(bw) / Float(width), Float(bh) / Float(height))
        mode.render(c, time)
        c.restore()
        crossFade = 1
    }

    func render(_ canvas: Canvas) {
        if width == 0 { return }
        mode.render(canvas, time)
        if crossFade > 0, let frame = fadeFrame {
            crossPaint.alpha = (255 * crossFade).toInt()
            fadeDst.set(0, 0, Float(width), Float(height))
            canvas.drawBitmap(frame, nil, fadeDst, crossPaint)
        }
        confetti.drawScreen(canvas)
        hud.draw(canvas)
        backdrop.drawOverlay(canvas, theme)
        if fade > 0 {
            fadePaint.color = Color.BLACK
            fadePaint.alpha = (255 * fade * fade).toInt()
            canvas.drawRect(0, 0, Float(width), Float(height), fadePaint)
        }
        splash.render(canvas, Float(width), Float(height))
    }

    /** iOS only: lets GameView's CI screenshot demo wait until the studio splash is gone. */
    var splashActive: Bool { splash.active }

    private static func loadFont() -> Typeface { Typeface.create(Typeface.DEFAULT, Typeface.BOLD) }

    static let RESTART_DELAY: Float = 0.5
    /** A press that travels less than this share of the screen width is a tap, not a drag. */
    private static let TAP_SLOP: Float = 0.02
    private static let CROSS_FADE_TIME: Float = 0.5
    private static let NAME_PROMPT = "name"
    private static let CODE_PROMPT = "friend_code"
    private static let REMOVE_PREFIX = "remove_friend:"
    private static let SIGN_OUT_PROMPT = "sign_out"
    private static let DECLINE_PREFIX = "decline_friend:"
    private static let REVIVE_SECONDS: Float = 5
    private static let REVIVE_MIN_SCORE = 10
    private static let DOUBLE_MIN_GEMS = 3
    private static let FREE_GEMS = 25
    private static let PREMIUM_GEM_MULTIPLIER = 2
    private static let AD_TAP_GUARD: Float = 0.3
    private static let NUDGE_AFTER_BESTS = 3
}
