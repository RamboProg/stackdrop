import Foundation
import FirebaseFirestore

/** A save to write to [uid]'s cloud copy. The uid is fixed when the save is taken, never at write time. */
struct CloudPush: Equatable {
    let uid: String
    let save: SaveSnapshot
}

/**
 * Best-effort copy of the save in `users/{uid}`. Every write merges with the cloud copy inside a
 * transaction (see [SaveMerge]), so a device that is behind can never overwrite newer progress.
 */
final class CloudSave {

    /** Thrown by [write] when the save no longer belongs to the signed-in account (Kotlin's `check`). */
    struct NotSignedIn: LocalizedError {
        var errorDescription: String? { "Save belongs to an account that is no longer signed in" }
    }

    /** The transaction finished without producing a merged save; should never happen. */
    struct NoResult: LocalizedError {
        var errorDescription: String? { "The cloud save transaction returned nothing" }
    }

    private let db: Firestore
    private let auth: AuthRepo
    private let scope: OnlineScope
    private let onPushed: (String, SaveSnapshot) async -> Void

    /** Guards [pending], [debounce] and [forgotten], which tasks on any thread touch. */
    private let lock = NSLock()
    private var pending: CloudPush? = nil
    private var debounce: OnlineJob? = nil
    private let writing = AsyncMutex()

    /** Accounts being deleted or left behind; nothing more is written for them. */
    private var forgotten = Set<String>()

    init(_ db: Firestore, _ auth: AuthRepo, _ scope: OnlineScope, _ onPushed: @escaping (String, SaveSnapshot) async -> Void) {
        self.db = db
        self.auth = auth
        self.scope = scope
        self.onPushed = onPushed
    }

    /** The cloud copy, or nil when the player has none yet. Throws when the server can't be reached. */
    func pull(_ uid: String) async throws -> SaveSnapshot? {
        // From the server only: a cached copy would look like a successful sync while offline.
        let doc = try await db.collection(CloudSave.USERS).document(uid).getDocument(source: .server)
        return doc.exists ? CloudSave.fromDoc(doc) : nil
    }

    /** Pushes [p] after a short quiet period, so a burst of changes becomes one write. */
    func queuePush(_ p: CloudPush) {
        locked {
            pending = p
            debounce?.cancel()
            debounce = scope.launch { [weak self] in
                try await OnlineScope.delay(CloudSave.DEBOUNCE_MS)
                try await self?.flush()
            }
        }
    }

    func pushNow(_ p: CloudPush) {
        locked {
            pending = p
            debounce?.cancel()
            debounce = scope.launch { [weak self] in
                try await self?.flush()
            }
        }
    }

    /** Writes [p] right away and returns the merged result. Throws when it can't be written. */
    @discardableResult
    func write(_ p: CloudPush) async throws -> SaveSnapshot {
        await writing.lock()
        do {
            let written = try await writeLocked(p)
            await writing.unlock()
            return written
        } catch {
            await writing.unlock()
            throw error
        }
    }

    private func writeLocked(_ p: CloudPush) async throws -> SaveSnapshot {
        if auth.uid != p.uid || isForgotten(p.uid) { throw NotSignedIn() }
        let ref = db.collection(CloudSave.USERS).document(p.uid)
        let result = MergeResult()
        // The block returns nothing; the merged save comes out through [result] instead of an Any?.
        _ = try await db.runTransaction { tx, errorPointer in
            let doc: DocumentSnapshot
            do {
                doc = try tx.getDocument(ref)
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
            let remote = doc.exists ? CloudSave.fromDoc(doc) : nil
            let merged = remote.map { SaveMerge.merge(p.save, $0) } ?? p.save
            if merged != remote { tx.setData(CloudSave.toMap(merged), forDocument: ref) }
            result.set(merged)
            return nil
        }
        guard let written = result.get() else { throw NoResult() }
        await onPushed(p.uid, written)
        return written
    }

    /** Stops all writes for [uid], including any queued one. */
    func forget(_ uid: String) {
        locked {
            forgotten.insert(uid)
            debounce?.cancel()
            if pending?.uid == uid { pending = nil }
        }
    }

    /** Undoes [forget] when deleting the account failed and it stays in use. */
    func remember(_ uid: String) {
        locked { _ = forgotten.remove(uid) }
    }

    private func flush() async throws {
        guard let p = takePending() else { return }
        // Signed in as someone else by now: that save is not theirs. The merge after sign-in
        // pushes whatever the new account needs.
        if auth.uid != p.uid || isForgotten(p.uid) { return }
        do {
            try await write(p)
        } catch let e as CancellationError {
            throw e
        } catch {
            // Keep it (unless something newer arrived) so the next push retries it.
            Log.w(CloudSave.TAG, "Cloud save push failed", error)
            locked { if pending == nil { pending = p } }
        }
    }

    // Synchronous so they can be called from async code (NSLock must not be held across an await).
    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private func takePending() -> CloudPush? {
        locked {
            let p = pending
            pending = nil
            return p
        }
    }

    private func isForgotten(_ uid: String) -> Bool {
        locked { forgotten.contains(uid) }
    }

    private static func toMap(_ s: SaveSnapshot) -> [String: Any] {
        [
            "rev": s.rev,
            "gems": s.gems,
            "ledger": s.ledger.mapValues { c in ["e": c.earned, "s": c.spent] },
            "unlockedThemes": s.unlockedThemes.sorted(),
            "selectedTheme": s.selectedTheme,
            "bests": s.bests,
            "streak": s.streak,
            "lastDaily": s.lastDaily,
            "gamesPlayed": s.gamesPlayed,
            "settings": [
                "sound": s.settings.sound,
                "vibration": s.settings.vibration,
                "reduceMotion": s.settings.reduceMotion,
            ],
            "updatedAt": FieldValue.serverTimestamp(),
        ]
    }

    private static func fromDoc(_ doc: DocumentSnapshot) -> SaveSnapshot {
        var bests: [String: Int] = [:]
        if let raw = doc.get("bests") as? [String: Any] {
            for (key, value) in raw {
                if let n = number(value) { bests[key] = n }
            }
        }
        let themes = Set(((doc.get("unlockedThemes") as? [Any]) ?? []).compactMap { $0 as? String })
        return SaveSnapshot(
            rev: int(doc, "rev"),
            ledger: ledgerOf(doc),
            unlockedThemes: themes,
            selectedTheme: (doc.get("selectedTheme") as? String) ?? "",
            bests: bests,
            streak: int(doc, "streak"),
            lastDaily: number(doc.get("lastDaily")) ?? -1,
            gamesPlayed: int(doc, "gamesPlayed"),
            settings: SaveSnapshot.Settings(
                sound: (doc.get("settings.sound") as? Bool) ?? true,
                vibration: (doc.get("settings.vibration") as? Bool) ?? true,
                reduceMotion: (doc.get("settings.reduceMotion") as? Bool) ?? false
            )
        )
    }

    // Saves written before the ledger only have a balance; it becomes the shared legacy entry.
    private static func ledgerOf(_ doc: DocumentSnapshot) -> [String: GemCount] {
        guard let raw = doc.get("ledger") as? [String: Any] else {
            return [GemLedger.LEGACY: GemCount(earned: int(doc, "gems"), spent: 0)]
        }
        var out: [String: GemCount] = [:]
        for (id, v) in raw {
            guard let c = v as? [String: Any] else { continue }
            out[id] = GemCount(earned: number(c["e"]) ?? 0, spent: number(c["s"]) ?? 0)
        }
        return out
    }

    /** Kotlin `DocumentSnapshot.getLong(field)?.toInt() ?: 0`. */
    private static func int(_ doc: DocumentSnapshot, _ field: String) -> Int {
        number(doc.get(field)) ?? 0
    }

    /** Kotlin `(x as? Number)?.toInt()`; booleans, which also arrive as NSNumber, are not numbers. */
    private static func number(_ value: Any?) -> Int? {
        guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
        return n.intValue
    }

    private static let TAG = "CloudSave"
    private static let USERS = "users"
    private static let DEBOUNCE_MS = 3_000
}

/** Carries the merged save out of the transaction block, which may run on another thread and more than once. */
private final class MergeResult {
    private let lock = NSLock()
    private var value: SaveSnapshot? = nil

    func set(_ v: SaveSnapshot) {
        lock.lock()
        value = v
        lock.unlock()
    }

    func get() -> SaveSnapshot? {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

/** Kotlin's coroutine `Mutex`: one write at a time, waiting callers resume in order. */
private actor AsyncMutex {
    private var busy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func lock() async {
        if !busy {
            busy = true
            return
        }
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            waiters.append(c)
        }
    }

    func unlock() {
        if waiters.isEmpty {
            busy = false
        } else {
            // Ownership passes straight to the next waiter, so busy stays true.
            waiters.removeFirst().resume()
        }
    }
}
