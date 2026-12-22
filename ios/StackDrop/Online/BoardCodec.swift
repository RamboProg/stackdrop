import Foundation

/**
 * Plain-text form of a board for the disk cache. Names can only contain letters, digits, spaces and
 * underscores, and uids are alphanumeric, so the separators below can never appear inside a field.
 */
enum BoardCodec {

    private static let LINE = "\n"
    private static let FIELD = "|"

    static func encode(_ b: BoardSnapshot) -> String {
        var out = [b.id, b.myRank.map { String($0) } ?? "", b.myScore.map { String($0) } ?? "", String(b.fetchedAtMs)]
            .joined(separator: FIELD)
        for e in b.entries {
            out += LINE
            out += [e.uid, e.name, String(e.avatar), String(e.score), String(e.rank)].joined(separator: FIELD)
        }
        return out
    }

    /** Returns nil for anything unreadable; the board is then simply fetched again. */
    static func decode(_ text: String) -> BoardSnapshot? {
        let lines = text.components(separatedBy: LINE)
        guard let first = lines.first else { return nil }
        let head = first.components(separatedBy: FIELD)
        if head.count != 4 { return nil }
        var entries: [BoardEntry] = []
        for line in lines.dropFirst() {
            let f = line.components(separatedBy: FIELD)
            if f.count != 5 { return nil }
            guard let avatar = intOrNull(f[2]), let score = intOrNull(f[3]), let rank = intOrNull(f[4]) else {
                return nil
            }
            entries.append(BoardEntry(uid: f[0], name: f[1], avatar: avatar, score: score, rank: rank))
        }
        guard let fetchedAtMs = Int64(head[3]) else { return nil }
        return BoardSnapshot(
            id: head[0],
            entries: entries,
            myRank: intOrNull(head[1]),
            myScore: intOrNull(head[2]),
            fetchedAtMs: Int(fetchedAtMs),
            fromCache: true,
            offline: false
        )
    }

    /** Kotlin `String.toIntOrNull()`: 32-bit, so out-of-range numbers are unreadable as on Android. */
    private static func intOrNull(_ s: String) -> Int? {
        Int32(s).map { Int($0) }
    }
}
