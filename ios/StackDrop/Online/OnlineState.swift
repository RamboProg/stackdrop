import Foundation

// Immutable snapshots, safe to hand from network callbacks to the game. Port of `OnlineState.kt`.

struct AccountSnapshot: Equatable {
    let uid: String?
    let anonymous: Bool
    let email: String?

    static let SIGNED_OUT = AccountSnapshot(uid: nil, anonymous: true, email: nil)
}

/** A public profile from `profiles/{uid}`. [friendCode] is stored without the dash. */
struct ProfileSnapshot: Equatable {
    let uid: String
    let name: String
    let avatar: Int
    let friendCode: String
    let bests: [String: Int]

    /** "K7Q2-M9XD". */
    var displayCode: String {
        friendCode.count == 8 ? "\(friendCode.prefix(4))-\(friendCode.dropFirst(4))" : friendCode
    }
}

/** One leaderboard row. Equal scores share a [rank]. */
struct BoardEntry: Equatable {
    let uid: String
    let name: String
    let avatar: Int
    let score: Int
    let rank: Int
}

/**
 * A leaderboard as last seen. [myRank] and [myScore] are nil when the player has no entry.
 * [fromCache] means it came from disk; [offline] means the latest refresh failed.
 */
struct BoardSnapshot: Equatable {
    let id: String
    let entries: [BoardEntry]
    let myRank: Int?
    let myScore: Int?
    let fetchedAtMs: Int
    let fromCache: Bool
    let offline: Bool

    static func offlineEmpty(_ id: String) -> BoardSnapshot {
        BoardSnapshot(id: id, entries: [], myRank: nil, myScore: nil, fetchedAtMs: 0, fromCache: true, offline: true)
    }
}

enum Boards {
    /** Board ids as written by submitScore: "tower_all" or "stack_2026-W43". */
    static func id(_ modeId: String, _ weekly: Bool, _ nowMs: Int) -> String {
        weekly ? "\(modeId)_\(IsoWeek.id(nowMs))" : "\(modeId)_all"
    }

    /** Ranks for scores sorted high to low; equal scores share a rank (1, 2, 2, 4). */
    static func ranks(_ sortedScores: [Int]) -> [Int] {
        var out: [Int] = []
        out.reserveCapacity(sortedScores.count)
        for i in sortedScores.indices {
            out.append(i > 0 && sortedScores[i] == sortedScores[i - 1] ? out[i - 1] : i + 1)
        }
        return out
    }
}

struct Friend: Equatable {
    let uid: String
    let name: String
    let avatar: Int
    let bestStack: Int
    let bestTower: Int
}

struct FriendRequest: Equatable {
    let fromUid: String
    let fromName: String
}

struct FriendsSnapshot: Equatable {
    let friends: [Friend]
    let incoming: [FriendRequest]
}
