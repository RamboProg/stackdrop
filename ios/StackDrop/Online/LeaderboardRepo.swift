import Foundation
import FirebaseFirestore
import FirebaseFunctions

/** Reads boards (with a 60 s memory cache and a disk cache) and submits runs through submitScore. */
final class LeaderboardRepo {

    enum Submit {
        case Accepted(newAllTime: Bool, newWeekly: Bool, weeklyRank: Int?)

        /** The server will never accept this run; drop it from the queue. */
        case Rejected(reason: String)

        /** A temporary problem (offline, too soon, no profile yet); keep the run and try later. */
        case Retry
    }

    private let db: Firestore
    private let functions: Functions
    private let cacheDir: URL

    /** Guards [memory]: boards are read and written from several tasks at once. */
    private let lock = NSLock()
    private var memory: [String: BoardSnapshot] = [:]

    init(_ db: Firestore, _ functions: Functions, _ cacheDir: URL) {
        self.db = db
        self.functions = functions
        self.cacheDir = cacheDir
    }

    /** A board fetched less than a minute ago, if any. */
    func fresh(_ id: String, _ nowMs: Int) -> BoardSnapshot? {
        guard let b = remembered(id) else { return nil }
        return !b.fromCache && nowMs - b.fetchedAtMs < LeaderboardRepo.FRESH_MS ? b : nil
    }

    /** The last copy saved on this device, shown while a fresh one loads. */
    func cached(_ id: String) -> BoardSnapshot? {
        if let b = remembered(id) { return LeaderboardRepo.withFromCache(b) }
        return readDisk(id)
    }

    func invalidate(_ modeId: String) {
        lock.lock()
        defer { lock.unlock() }
        for key in Array(memory.keys) where key.hasPrefix("\(modeId)_") {
            memory.removeValue(forKey: key)
        }
    }

    func fetch(_ id: String, _ uid: String?, _ nowMs: Int) async throws -> BoardSnapshot {
        let entries = db.collection(LeaderboardRepo.BOARDS).document(id).collection(LeaderboardRepo.ENTRIES)
        let top = try await entries.order(by: "score", descending: true)
            .order(by: "updatedAt", descending: false)
            .limit(to: LeaderboardRepo.TOP)
            .getDocuments()
        let docs = top.documents
        let ranks = Boards.ranks(docs.map { LeaderboardRepo.int($0.get("score")) ?? 0 })
        var list: [BoardEntry] = []
        for (i, d) in docs.enumerated() {
            list.append(BoardEntry(
                uid: d.documentID,
                name: (d.get("name") as? String) ?? "",
                avatar: LeaderboardRepo.int(d.get("avatar")) ?? 0,
                score: LeaderboardRepo.int(d.get("score")) ?? 0,
                rank: ranks[i]
            ))
        }

        var myScore: Int? = nil
        var myRank: Int? = nil
        if let uid = uid {
            if let listed = list.first(where: { $0.uid == uid }) {
                myScore = listed.score
                myRank = listed.rank
            } else {
                let mine = try await entries.document(uid).getDocument()
                myScore = LeaderboardRepo.int(mine.get("score"))
                if let score = myScore {
                    let higher = try await entries.whereField("score", isGreaterThan: score).count
                        .getAggregation(source: .server)
                    myRank = higher.count.intValue + 1
                }
            }
        }
        let board = BoardSnapshot(id: id, entries: list, myRank: myRank, myScore: myScore, fetchedAtMs: nowMs,
                                  fromCache: false, offline: false)
        remember(board)
        writeDisk(board)
        return board
    }

    /** Tells the server a run began, on its clock; only runs started this way can be ranked. */
    func startRun(_ runId: String, _ modeId: String) async throws {
        _ = try await functions.httpsCallable("startRun").call(["runId": runId, "mode": modeId] as [String: Any])
    }

    func submit(_ run: PendingRun) async throws -> Submit {
        let s = run.stats
        let data: [String: Any] = [
            "mode": run.modeId, "runId": run.runId, "score": s.score, "durationMs": s.durationMs,
            "drops": s.drops, "perfects": s.perfects, "bestCombo": s.bestCombo, "revived": s.revived,
        ]
        do {
            let response = try await functions.httpsCallable("submitScore").call(data)
            guard let result = response.data as? [String: Any] else { return .Retry }
            invalidate(run.modeId)
            return .Accepted(
                newAllTime: (result["newAllTime"] as? Bool) == true,
                newWeekly: (result["newWeekly"] as? Bool) == true,
                weeklyRank: LeaderboardRepo.int(result["weeklyRank"])
            )
        } catch let e as CancellationError {
            throw e
        } catch {
            let ns = error as NSError
            if ns.domain == LeaderboardRepo.FUNCTIONS_ERROR_DOMAIN {
                if ns.code == FunctionsErrorCode.invalidArgument.rawValue {
                    Log.w(LeaderboardRepo.TAG, "Run \(run.runId) rejected: \(ns.localizedDescription)")
                    let message = ns.localizedDescription
                    return .Rejected(reason: message.isEmpty ? "invalid" : message)
                }
                Log.i(LeaderboardRepo.TAG, "Run \(run.runId) not sent yet (\(ns.code))")
                return .Retry
            }
            Log.i(LeaderboardRepo.TAG, "Run \(run.runId) not sent yet (\(error))")
            return .Retry
        }
    }

    private func remembered(_ id: String) -> BoardSnapshot? {
        lock.lock()
        defer { lock.unlock() }
        return memory[id]
    }

    private func remember(_ board: BoardSnapshot) {
        lock.lock()
        defer { lock.unlock() }
        memory[board.id] = board
    }

    private func file(_ id: String) -> URL {
        cacheDir.appendingPathComponent("\(id).txt")
    }

    private func readDisk(_ id: String) -> BoardSnapshot? {
        let url = file(id)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            return BoardCodec.decode(try String(contentsOf: url, encoding: .utf8))
        } catch {
            Log.w(LeaderboardRepo.TAG, "Could not read cached board \(id)", error)
            return nil
        }
    }

    private func writeDisk(_ board: BoardSnapshot) {
        do {
            try FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
            try BoardCodec.encode(board).write(to: file(board.id), atomically: true, encoding: .utf8)
        } catch {
            Log.w(LeaderboardRepo.TAG, "Could not cache board \(board.id)", error)
        }
    }

    /** Kotlin `board.copy(fromCache = true)`. */
    private static func withFromCache(_ b: BoardSnapshot) -> BoardSnapshot {
        BoardSnapshot(id: b.id, entries: b.entries, myRank: b.myRank, myScore: b.myScore,
                      fetchedAtMs: b.fetchedAtMs, fromCache: true, offline: b.offline)
    }

    /** Kotlin `getLong(field)?.toInt()` / `(x as? Number)?.toInt()`. */
    private static func int(_ value: Any?) -> Int? {
        guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
        return n.intValue
    }

    private static let TAG = "Leaderboards"
    private static let BOARDS = "leaderboards"
    private static let ENTRIES = "entries"
    private static let TOP = 50
    private static let FRESH_MS = 60_000

    /** FirebaseFunctions' FunctionsErrorDomain. */
    private static let FUNCTIONS_ERROR_DOMAIN = "com.firebase.functions"
}
