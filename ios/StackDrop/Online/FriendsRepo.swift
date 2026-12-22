import Foundation
import FirebaseFirestore
import FirebaseFunctions

/** Friends, requests and the friends leaderboard. Every change goes through a Cloud Function. */
final class FriendsRepo {

    private let db: Firestore
    private let functions: Functions

    init(_ db: Firestore, _ functions: Functions) {
        self.db = db
        self.functions = functions
    }

    func load(_ uid: String) async throws -> FriendsSnapshot {
        let ids = try await db.collection("users").document(uid).collection("friends").getDocuments()
            .documents.map { $0.documentID }
        let unsorted = try await profiles(ids).map { p in
            Friend(uid: p.uid, name: p.name, avatar: p.avatar, bestStack: p.bests["stack"] ?? 0,
                   bestTower: p.bests["tower"] ?? 0)
        }
        // Kotlin's sortedByDescending is stable; the index keeps equal towers in their original order.
        let friends = unsorted.enumerated().sorted { a, b in
            a.element.bestTower != b.element.bestTower ? a.element.bestTower > b.element.bestTower : a.offset < b.offset
        }.map { $0.element }
        let incoming = try await db.collection("friendRequests").whereField("to", isEqualTo: uid).getDocuments()
            .documents.map { d in
                FriendRequest(fromUid: (d.get("from") as? String) ?? "", fromName: (d.get("fromName") as? String) ?? "")
            }.filter { !$0.fromUid.isEmpty }
        return FriendsSnapshot(friends: friends, incoming: incoming)
    }

    /** One of [code] or [uid]; returns a message ready to show. */
    func sendRequest(_ code: String?, _ uid: String?) async throws -> String {
        let data: [String: Any] = uid != nil ? ["uid": uid!] : ["code": code ?? ""]
        let response = try await functions.httpsCallable("sendFriendRequest").call(data)
        guard let r = response.data as? [String: Any] else { return FriendsRepo.GENERIC }
        let name = (r["name"] as? String) ?? "them"
        let key = ((r["ok"] as? Bool) == true ? r["status"] : r["reason"]) as? String
        switch key ?? "" {
        case "sent": return "Request sent to \(name)"
        case "already-sent": return "Already asked \(name)"
        case "friends": return "You and \(name) are now friends"
        case "not-found": return "No player with that code"
        case "self": return "That's your own code"
        case "already-friends": return "You're already friends"
        case "too-many-friends": return "Friends list is full (100)"
        case "too-many-requests": return "Too many requests waiting"
        default: return FriendsRepo.GENERIC
        }
    }

    /** Returns a message when the answer didn't go through, or nil when it did. */
    func respond(_ fromUid: String, _ accept: Bool) async throws -> String? {
        let response = try await functions.httpsCallable("respondFriendRequest")
            .call(["fromUid": fromUid, "accept": accept] as [String: Any])
        let r = response.data as? [String: Any]
        if (r?["ok"] as? Bool) == true { return nil }
        switch (r?["reason"] as? String) ?? "" {
        case "too-many-friends": return "One of you already has the most friends allowed"
        case "not-found": return "That request is no longer there"
        default: return FriendsRepo.GENERIC_RESPONSE
        }
    }

    func remove(_ uid: String) async throws {
        _ = try await functions.httpsCallable("removeFriend").call(["uid": uid] as [String: Any])
    }

    /** The all-time board of [modeId] for the player and their friends, ranked on the device. */
    func board(_ modeId: String, _ uid: String, _ friendIds: [String], _ nowMs: Int) async throws -> BoardSnapshot {
        let entries = db.collection("leaderboards").document("\(modeId)_all").collection("entries")
        var seen = Set<String>()
        let ids = (friendIds + [uid]).filter { seen.insert($0).inserted }
        var found: [BoardEntry] = []
        var start = 0
        while start < ids.count {
            let chunk = Array(ids[start..<min(start + FriendsRepo.WHERE_IN_LIMIT, ids.count)])
            start += FriendsRepo.WHERE_IN_LIMIT
            let docs = try await entries.whereField(FieldPath.documentID(), in: chunk).getDocuments().documents
            for d in docs {
                found.append(BoardEntry(uid: d.documentID, name: (d.get("name") as? String) ?? "",
                                        avatar: FriendsRepo.int(d.get("avatar")) ?? 0,
                                        score: FriendsRepo.int(d.get("score")) ?? 0, rank: 0))
            }
        }
        // Score high to low, then name; stable like Kotlin's sortedWith.
        let unranked = found.enumerated().sorted { a, b in
            if a.element.score != b.element.score { return a.element.score > b.element.score }
            if a.element.name != b.element.name { return a.element.name < b.element.name }
            return a.offset < b.offset
        }.map { $0.element }
        let ranks = Boards.ranks(unranked.map { $0.score })
        var list: [BoardEntry] = []
        for (i, e) in unranked.enumerated() {
            list.append(BoardEntry(uid: e.uid, name: e.name, avatar: e.avatar, score: e.score, rank: ranks[i]))
        }
        let mine = list.first(where: { $0.uid == uid })
        return BoardSnapshot(id: FriendsRepo.friendsBoardId(modeId), entries: list, myRank: mine?.rank,
                             myScore: mine?.score, fetchedAtMs: nowMs, fromCache: false, offline: false)
    }

    // One read per friend: the rules allow reading a profile by ID but not querying the collection,
    // so nobody can download every player's profile.
    private func profiles(_ ids: [String]) async throws -> [ProfileSnapshot] {
        let db = self.db
        // Read in parallel, kept in the order of [ids] like Kotlin's awaitAll.
        return try await withThrowingTaskGroup(of: (Int, ProfileSnapshot?).self) { group in
            for (i, id) in ids.enumerated() {
                group.addTask {
                    let d = try await db.collection("profiles").document(id).getDocument()
                    return (i, d.exists ? FriendsRepo.profileOf(d) : nil)
                }
            }
            var out = [ProfileSnapshot?](repeating: nil, count: ids.count)
            for try await (i, p) in group {
                out[i] = p
            }
            return out.compactMap { $0 }
        }
    }

    private static func profileOf(_ d: DocumentSnapshot) -> ProfileSnapshot {
        ProfileSnapshot(uid: d.documentID, name: (d.get("name") as? String) ?? "",
                        avatar: int(d.get("avatar")) ?? 0, friendCode: (d.get("friendCode") as? String) ?? "",
                        bests: ProfileRepo.bestsOf(d.get("bests")))
    }

    /** Kotlin `getLong(field)?.toInt()`. */
    private static func int(_ value: Any?) -> Int? {
        guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
        return n.intValue
    }

    /** Firestore allows at most 30 values in a whereIn. */
    private static let WHERE_IN_LIMIT = 30
    private static let GENERIC = "Couldn't send the request. Try again"
    private static let GENERIC_RESPONSE = "Couldn't answer the request. Try again"

    static func friendsBoardId(_ modeId: String) -> String { "friends_\(modeId)" }
}
