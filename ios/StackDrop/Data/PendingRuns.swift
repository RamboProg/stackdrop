import Foundation

/** A finished run waiting to be sent to the leaderboards. [runId] lets the server ignore repeats. */
struct PendingRun: Equatable {
    let modeId: String
    let runId: String
    let stats: RunStats

    /** Kotlin data class `copy`. */
    func copy(modeId: String? = nil, runId: String? = nil, stats: RunStats? = nil) -> PendingRun {
        PendingRun(modeId: modeId ?? self.modeId, runId: runId ?? self.runId, stats: stats ?? self.stats)
    }
}

/**
 * The offline leaderboard queue: at most [MAX] runs, keeping only the highest run per mode, since a
 * lower run could never change a board. Stored as a compact string so it fits in UserDefaults.
 */
enum PendingRuns {

    static let MAX = 5

    static func add(_ queue: [PendingRun], _ run: PendingRun) -> [PendingRun] {
        let all = queue + [run]
        // groupBy keeps the order in which each mode first appears.
        var order: [String] = []
        var groups: [String: [PendingRun]] = [:]
        for r in all {
            if groups[r.modeId] == nil { order.append(r.modeId) }
            groups[r.modeId, default: []].append(r)
        }
        // On a tie keep the newest run, so the run that just ended is the one reported back.
        let best: [PendingRun] = order.map { mode in
            let runs = Array((groups[mode] ?? []).reversed())
            // maxBy returns the first element with the largest value.
            var top = runs[0]
            for r in runs.dropFirst() where r.stats.score > top.stats.score { top = r }
            return top
        }
        // sortedByDescending is stable; Swift's sort is not guaranteed to be, so sort by index too.
        let sorted = best.enumerated().sorted { a, b in
            if a.element.stats.score != b.element.stats.score { return a.element.stats.score > b.element.stats.score }
            return a.offset < b.offset
        }.map { $0.element }
        return Array(sorted.prefix(MAX))
    }

    static func encode(_ queue: [PendingRun]) -> String {
        queue.map { r -> String in
            let s = r.stats
            return [r.modeId, r.runId, "\(s.score)", "\(s.durationMs)", "\(s.drops)", "\(s.perfects)",
                    "\(s.bestCombo)", "\(s.revived)"]
                .joined(separator: FIELD_SEP)
        }.joined(separator: RUN_SEP)
    }

    /** Unreadable entries are dropped rather than failing the whole queue. */
    static func decode(_ text: String) -> [PendingRun] {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return [] }
        var out: [PendingRun] = []
        for line in text.components(separatedBy: RUN_SEP) {
            let f = line.components(separatedBy: FIELD_SEP)
            if f.count != 8 { continue }
            guard let score = Int32(f[2]),
                  let durationMs = Int64(f[3]),
                  let drops = Int32(f[4]),
                  let perfects = Int32(f[5]),
                  let bestCombo = Int32(f[6]),
                  let revived = strictBoolean(f[7]) else { continue }
            let stats = RunStats(
                score: Int(score),
                durationMs: Int(durationMs),
                drops: Int(drops),
                perfects: Int(perfects),
                bestCombo: Int(bestCombo),
                revived: revived
            )
            out.append(PendingRun(modeId: f[0], runId: f[1], stats: stats))
        }
        return out
    }

    /** Kotlin `toBooleanStrictOrNull`: only the exact strings "true" and "false". */
    private static func strictBoolean(_ s: String) -> Bool? {
        switch s {
        case "true": return true
        case "false": return false
        default: return nil
        }
    }

    private static let RUN_SEP = ";"
    private static let FIELD_SEP = "|"
}
