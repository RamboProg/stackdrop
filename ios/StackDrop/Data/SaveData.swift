import Foundation

/**
 * Local save, and the source of truth; the cloud save is a best-effort copy. Every change to a value
 * that syncs bumps [rev] and marks the save [dirty] so CloudSave knows to push it.
 *
 * Backed by `UserDefaults.standard` with the same key names the Android SharedPreferences file
 * ("stackdrop") uses. Only touched on the main thread.
 */
final class SaveData {

    private let prefs = UserDefaults.standard

    init() {
        migrateTheme()
        migrateGems()
    }

    /** Increments on every synced change; the higher rev wins spendable values in a merge. */
    var rev: Int {
        getInt(SaveData.KEY_REV, 0)
    }

    /** True when there are changes the cloud has not confirmed yet. */
    var dirty: Bool {
        getBool(SaveData.KEY_DIRTY, false)
    }

    /** Earning and spending go into this device's entry of the [GemLedger], which merges safely. */
    var gems: Int {
        get { GemLedger.total(ledger()) }
        set(v) {
            let next = GemLedger.add(ledger(), deviceId(), v - gems)
            change { putLedger(next) }
        }
    }

    var gamesPlayed: Int {
        get { getInt(SaveData.KEY_GAMES, 0) }
        set(v) { change { prefs.set(v, forKey: SaveData.KEY_GAMES) } }
    }

    /** The theme in use. May be today's free theme, which the player does not own. */
    var selectedTheme: String {
        get { getString(SaveData.KEY_THEME) ?? Palette.NEW_PLAYER_ID }
        set(v) { change { prefs.set(v, forKey: SaveData.KEY_THEME) } }
    }

    /** The last owned theme the player picked, used when a free-today theme expires. Local only. */
    var ownedTheme: String {
        get { getString(SaveData.KEY_OWNED_THEME) ?? selectedTheme }
        set(v) { prefs.set(v, forKey: SaveData.KEY_OWNED_THEME) }
    }

    var lastMode: String {
        get { getString(SaveData.KEY_MODE) ?? "" }
        set(v) { prefs.set(v, forKey: SaveData.KEY_MODE) }
    }

    var soundOn: Bool {
        get { getBool(SaveData.KEY_SOUND, true) }
        set(v) { change { prefs.set(v, forKey: SaveData.KEY_SOUND) } }
    }

    /**
     * Volume step from 0 (off) to [SoundManager.MAX_LEVEL]. Only on/off is synced (as [soundOn]); the step
     * itself stays on this phone, and muting keeps it so unmuting returns to the same loudness.
     */
    var soundLevel: Int {
        get { !soundOn ? 0 : lastSoundLevel }
        set(v) {
            let level = v.coerceIn(0, SoundManager.MAX_LEVEL)
            if level > 0 { prefs.set(level, forKey: SaveData.KEY_SOUND_LEVEL) }
            if soundOn != (level > 0) { soundOn = level > 0 }
        }
    }

    /** The level unmuting returns to. */
    var lastSoundLevel: Int {
        getInt(SaveData.KEY_SOUND_LEVEL, SoundManager.DEFAULT_LEVEL).coerceIn(1, SoundManager.MAX_LEVEL)
    }

    var vibrationOn: Bool {
        get { getBool(SaveData.KEY_VIBRATION, true) }
        set(v) { change { prefs.set(v, forKey: SaveData.KEY_VIBRATION) } }
    }

    var reduceMotion: Bool {
        get { getBool(SaveData.KEY_REDUCE_MOTION, false) }
        set(v) { change { prefs.set(v, forKey: SaveData.KEY_REDUCE_MOTION) } }
    }

    var streak: Int {
        getInt(SaveData.KEY_STREAK, 0)
    }

    /** Avatar a guest picked before choosing a name, or -1 for the uid-based default. Local only. */
    var avatar: Int {
        get { getInt(SaveData.KEY_AVATAR, -1) }
        set(v) { prefs.set(v, forKey: SaveData.KEY_AVATAR) }
    }

    /** How many runs set a new personal best; drives the one-time Google sign-in nudge. Local only. */
    var newBestCount: Int {
        get { getInt(SaveData.KEY_NEW_BESTS, 0) }
        set(v) { prefs.set(v, forKey: SaveData.KEY_NEW_BESTS) }
    }

    /** Runs not yet accepted by the leaderboard server. Local only. */
    var pendingRuns: [PendingRun] {
        get { PendingRuns.decode(getString(SaveData.KEY_PENDING_RUNS) ?? "") }
        set(v) { prefs.set(PendingRuns.encode(v), forKey: SaveData.KEY_PENDING_RUNS) }
    }

    /** Rewarded "+25 gems" ads left today. Local only. None when the clock was turned back. */
    func freeGemsLeft() -> Int {
        let day = getInt(SaveData.KEY_FREE_GEMS_DAY, -1)
        let today = self.today()
        if day == today { return SaveData.FREE_GEMS_PER_DAY - getInt(SaveData.KEY_FREE_GEMS_USED, 0) }
        if day > today { return 0 }
        return SaveData.FREE_GEMS_PER_DAY
    }

    func useFreeGems() {
        let used = SaveData.FREE_GEMS_PER_DAY - freeGemsLeft() + 1
        prefs.set(today(), forKey: SaveData.KEY_FREE_GEMS_DAY)
        prefs.set(used, forKey: SaveData.KEY_FREE_GEMS_USED)
    }

    /** Last answer from the App Store about the premium purchase. Local only; StoreKit stays the source of truth. */
    var premium: Bool {
        get { getBool(SaveData.KEY_PREMIUM, false) }
        set(v) { prefs.set(v, forKey: SaveData.KEY_PREMIUM) }
    }

    var googleNudgeShown: Bool {
        get { getBool(SaveData.KEY_NUDGED, false) }
        set(v) { prefs.set(v, forKey: SaveData.KEY_NUDGED) }
    }

    func best(_ modeId: String) -> Int { getInt(bestKey(modeId), 0) }

    /** Returns true when [score] is a new personal best for that mode. */
    @discardableResult
    func submitScore(_ modeId: String, _ score: Int) -> Bool {
        if score <= best(modeId) { return false }
        change { prefs.set(score, forKey: bestKey(modeId)) }
        return true
    }

    /** Free themes, bought themes, and themes whose milestone the player has reached. */
    func isUnlocked(_ id: String) -> Bool {
        guard let theme = Palette.find(id) else { return false }
        let milestoneBest = theme.milestone.map { best($0.modeId) } ?? 0
        return ThemeRules.isUnlocked(theme, unlocked().contains(id), milestoneBest, premium)
    }

    func unlock(_ id: String) {
        change { putStringSet(SaveData.KEY_UNLOCKED, unlocked().union([id])) }
    }

    private func unlocked() -> Set<String> { Set(prefs.stringArray(forKey: SaveData.KEY_UNLOCKED) ?? []) }

    // Only a later day counts, so turning the clock back can't claim the gift again.
    func canClaimDaily() -> Bool { getInt(SaveData.KEY_LAST_DAILY, -1) < today() }

    /** Grants the daily gift and returns the gem reward, or 0 if already claimed today. */
    @discardableResult
    func claimDaily() -> Int {
        let today = self.today()
        let last = getInt(SaveData.KEY_LAST_DAILY, -1)
        if last >= today { return 0 }
        let newStreak = last == today - 1 ? streak + 1 : 1
        let reward = SaveData.DAILY_BASE * min(newStreak, SaveData.DAILY_MAX_STREAK)
        let next = GemLedger.add(ledger(), deviceId(), reward)
        change {
            prefs.set(today, forKey: SaveData.KEY_LAST_DAILY)
            prefs.set(newStreak, forKey: SaveData.KEY_STREAK)
            putLedger(next)
        }
        return reward
    }

    /** Local day number, the same one the daily gift uses. */
    func today() -> Int {
        let now = currentTimeMillis()
        // Java's TimeZone.getOffset(now) is the zone's offset from UTC at that instant, DST included.
        let date = Date(timeIntervalSince1970: Double(now) / 1000.0)
        let offsetMs = TimeZone.current.secondsFromGMT(for: date) * 1000
        // Kotlin Long division truncates toward zero; Swift Int division does the same.
        return (now + offsetMs) / SaveData.DAY_MS
    }

    func snapshot() -> SaveSnapshot {
        // Rev first: if a write lands mid-read, the snapshot carries newer values under an older rev,
        // which only means one extra push later.
        let rev = self.rev
        var bests: [String: Int] = [:]
        for mode in SaveData.MODES { bests[mode] = best(mode) }
        return SaveSnapshot(
            rev: rev,
            ledger: ledger(),
            unlockedThemes: unlocked(),
            selectedTheme: selectedTheme,
            bests: bests,
            streak: streak,
            lastDaily: getInt(SaveData.KEY_LAST_DAILY, -1),
            gamesPlayed: gamesPlayed,
            settings: SaveSnapshot.Settings(sound: soundOn, vibration: vibrationOn, reduceMotion: reduceMotion)
        )
    }

    /** Overwrites the synced values with a merge result. [dirty] says whether the cloud still needs it. */
    func restore(_ s: SaveSnapshot, _ dirty: Bool) {
        prefs.set(s.rev, forKey: SaveData.KEY_REV)
        prefs.set(dirty, forKey: SaveData.KEY_DIRTY)
        putLedger(s.ledger)
        putStringSet(SaveData.KEY_UNLOCKED, s.unlockedThemes)
        prefs.set(s.selectedTheme, forKey: SaveData.KEY_THEME)
        for (mode, score) in s.bests { prefs.set(score, forKey: bestKey(mode)) }
        prefs.set(s.streak, forKey: SaveData.KEY_STREAK)
        prefs.set(s.lastDaily, forKey: SaveData.KEY_LAST_DAILY)
        prefs.set(s.gamesPlayed, forKey: SaveData.KEY_GAMES)
        prefs.set(s.settings.sound, forKey: SaveData.KEY_SOUND)
        prefs.set(s.settings.vibration, forKey: SaveData.KEY_VIBRATION)
        prefs.set(s.settings.reduceMotion, forKey: SaveData.KEY_REDUCE_MOTION)
    }

    /**
     * After account deletion or sign-out: a fresh install's save, keeping only the player's settings.
     * The device ID goes too, so the next account gets a new ledger entry.
     */
    func resetKeepingSettings() {
        let sound = soundOn
        let level = lastSoundLevel
        let vibration = vibrationOn
        let reduce = reduceMotion
        // Premium was bought through the App Store, not the game account, so it survives too.
        let owned = premium
        ledgerCache = nil
        clear()
        prefs.set(owned, forKey: SaveData.KEY_PREMIUM)
        prefs.set(sound, forKey: SaveData.KEY_SOUND)
        prefs.set(level, forKey: SaveData.KEY_SOUND_LEVEL)
        prefs.set(vibration, forKey: SaveData.KEY_VIBRATION)
        prefs.set(reduce, forKey: SaveData.KEY_REDUCE_MOTION)
        prefs.set(Palette.NEW_PLAYER_ID, forKey: SaveData.KEY_THEME)
        prefs.set(0, forKey: SaveData.KEY_REV)
        prefs.set(true, forKey: SaveData.KEY_DIRTY)
    }

    /**
     * SharedPreferences.Editor.clear() for this save only. UserDefaults.standard is shared with the
     * SDKs (consent strings, Firebase), so instead of wiping the whole domain this removes the save's
     * own keys: every fixed key plus each per-mode best score.
     */
    private func clear() {
        for key in SaveData.ALL_KEYS { prefs.removeObject(forKey: key) }
        let domain = Bundle.main.bundleIdentifier.flatMap { prefs.persistentDomain(forName: $0) } ?? [:]
        for key in domain.keys where key.hasPrefix("\(SaveData.KEY_BEST)_") {
            prefs.removeObject(forKey: key)
        }
    }

    private func change(_ block: () -> Void) {
        let next = rev + 1
        block()
        prefs.set(next, forKey: SaveData.KEY_REV)
        prefs.set(true, forKey: SaveData.KEY_DIRTY)
    }

    // Decoded once and kept, since the gem count is drawn every frame. Every write goes through
    // putLedger or clears it.
    private var ledgerCache: [String: GemCount]?

    private func ledger() -> [String: GemCount] {
        if let cached = ledgerCache { return cached }
        let decoded = GemLedger.decode(getString(SaveData.KEY_LEDGER) ?? "")
        ledgerCache = decoded
        return decoded
    }

    private func putLedger(_ ledger: [String: GemCount]) {
        ledgerCache = ledger
        prefs.set(GemLedger.encode(ledger), forKey: SaveData.KEY_LEDGER)
    }

    /** SharedPreferences string sets become plain string arrays; sorted so the stored value is stable. */
    private func putStringSet(_ key: String, _ value: Set<String>) {
        prefs.set(value.sorted(), forKey: key)
    }

    /**
     * Names this install's entry in the gem ledger. Local only, and new after every reset, so a fresh
     * guest never shares an entry with the account it left (the larger count would hide its gems).
     */
    private func deviceId() -> String {
        if let id = getString(SaveData.KEY_DEVICE) { return id }
        let id = String(UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "").prefix(SaveData.DEVICE_ID_LENGTH))
        prefs.set(id, forKey: SaveData.KEY_DEVICE)
        return id
    }

    // Saves from before the ledger kept a plain balance; it becomes the shared legacy entry, so a
    // cloud copy of the same old balance merges with it instead of adding to it.
    private func migrateGems() {
        if contains(SaveData.KEY_LEDGER) || !contains(SaveData.KEY_GEMS) { return }
        let old = getInt(SaveData.KEY_GEMS, 0)
        prefs.set(GemLedger.encode([GemLedger.LEGACY: GemCount(earned: old, spent: 0)]), forKey: SaveData.KEY_LEDGER)
        prefs.removeObject(forKey: SaveData.KEY_GEMS)
    }

    // The stack mode keeps the original key so earlier best scores carry over.
    private func bestKey(_ modeId: String) -> String {
        modeId == "stack" ? SaveData.KEY_BEST : "\(SaveData.KEY_BEST)_\(modeId)"
    }

    // Players from before the calm themes have no saved theme if they never changed it; they keep
    // the original neon look. Only brand-new installs start on the calm default.
    private func migrateTheme() {
        if contains(SaveData.KEY_THEME) { return }
        let returning = contains(SaveData.KEY_GAMES) || contains(SaveData.KEY_GEMS) || contains(SaveData.KEY_LEDGER) ||
            contains(SaveData.KEY_BEST)
        let id = returning ? Palette.DEFAULT_ID : Palette.NEW_PLAYER_ID
        prefs.set(id, forKey: SaveData.KEY_THEME)
    }

    // MARK: - SharedPreferences-style reads

    private func contains(_ key: String) -> Bool { prefs.object(forKey: key) != nil }

    private func getInt(_ key: String, _ def: Int) -> Int {
        (prefs.object(forKey: key) as? NSNumber)?.intValue ?? def
    }

    private func getBool(_ key: String, _ def: Bool) -> Bool {
        (prefs.object(forKey: key) as? NSNumber)?.boolValue ?? def
    }

    private func getString(_ key: String) -> String? {
        prefs.object(forKey: key) as? String
    }

    // MARK: - Keys (Kotlin private companion object)

    private static let KEY_BEST = "best"
    /** Plain balance from before the gem ledger; only read once, by [migrateGems]. */
    private static let KEY_GEMS = "gems"
    private static let KEY_LEDGER = "gem_ledger"
    private static let KEY_DEVICE = "device_id"
    private static let DEVICE_ID_LENGTH = 12
    private static let KEY_GAMES = "games"
    private static let KEY_THEME = "theme"
    private static let KEY_MODE = "mode"
    private static let KEY_SOUND = "sound"
    /** Local only, like the avatar: the cloud keeps just [KEY_SOUND]. */
    private static let KEY_SOUND_LEVEL = "sound_level"
    private static let KEY_VIBRATION = "vibration"
    private static let KEY_STREAK = "streak"
    private static let KEY_UNLOCKED = "unlocked"
    private static let KEY_LAST_DAILY = "last_daily"
    private static let KEY_OWNED_THEME = "theme_owned"
    private static let KEY_REDUCE_MOTION = "reduce_motion"
    private static let KEY_REV = "rev"
    private static let KEY_DIRTY = "dirty"
    private static let KEY_AVATAR = "avatar"
    private static let KEY_NEW_BESTS = "new_bests"
    private static let KEY_NUDGED = "google_nudged"
    private static let KEY_PENDING_RUNS = "pending_runs"
    private static let KEY_PREMIUM = "premium"
    private static let KEY_FREE_GEMS_DAY = "free_gems_day"
    private static let KEY_FREE_GEMS_USED = "free_gems_used"
    private static let FREE_GEMS_PER_DAY = 5
    private static let DAILY_BASE = 10
    private static let DAILY_MAX_STREAK = 7
    private static let DAY_MS = 86_400_000
    private static let MODES = ["stack", "tower"]

    /** Every fixed key this save writes; [clear] removes these (and the per-mode bests). */
    private static let ALL_KEYS = [
        KEY_BEST, KEY_GEMS, KEY_LEDGER, KEY_DEVICE, KEY_GAMES, KEY_THEME, KEY_MODE, KEY_SOUND,
        KEY_SOUND_LEVEL, KEY_VIBRATION, KEY_STREAK, KEY_UNLOCKED, KEY_LAST_DAILY, KEY_OWNED_THEME,
        KEY_REDUCE_MOTION, KEY_REV, KEY_DIRTY, KEY_AVATAR, KEY_NEW_BESTS, KEY_NUDGED, KEY_PENDING_RUNS,
        KEY_PREMIUM, KEY_FREE_GEMS_DAY, KEY_FREE_GEMS_USED,
    ]
}
