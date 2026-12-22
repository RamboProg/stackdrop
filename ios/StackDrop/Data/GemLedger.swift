import Foundation

/** Lifetime gems one device has earned and spent for an account. Both only ever grow. */
struct GemCount: Equatable {
    let earned: Int
    let spent: Int
}

/**
 * Gems as a per-device tally (a counter that merges without a server): the balance is everything
 * earned minus everything spent, across devices. Merging keeps the larger count for each device,
 * so the same save can be merged any number of times, in any order, without adding or losing gems.
 */
enum GemLedger {

    /** Holds a balance from before the ledger existed, so old saves keep their gems. */
    static let LEGACY = "legacy"

    /** Kotlin sums in a Long and clamps to Int.MAX_VALUE (32-bit); the same clamp applies here. */
    static func total(_ ledger: [String: GemCount]) -> Int {
        var sum = 0
        for c in ledger.values { sum += c.earned - c.spent }
        return max(0, sum.coerceAtMost(Int(Int32.max)))
    }

    static func merge(_ a: [String: GemCount], _ b: [String: GemCount]) -> [String: GemCount] {
        var out: [String: GemCount] = [:]
        for id in Set(a.keys).union(b.keys) {
            let x = a[id] ?? GemCount(earned: 0, spent: 0)
            let y = b[id] ?? GemCount(earned: 0, spent: 0)
            out[id] = GemCount(earned: max(x.earned, y.earned), spent: max(x.spent, y.spent))
        }
        return out
    }

    /** Records a change of [delta] gems (positive earned, negative spent) on [device]. */
    static func add(_ ledger: [String: GemCount], _ device: String, _ delta: Int) -> [String: GemCount] {
        if delta == 0 { return ledger }
        let c = ledger[device] ?? GemCount(earned: 0, spent: 0)
        let next = delta > 0
            ? GemCount(earned: c.earned + delta, spent: c.spent)
            : GemCount(earned: c.earned, spent: c.spent - delta)
        var out = ledger
        out[device] = next
        return out
    }

    /** "id:earned:spent" entries joined by ";", for UserDefaults. */
    static func encode(_ ledger: [String: GemCount]) -> String {
        ledger.sorted { $0.key < $1.key }
            .map { "\($0.key):\($0.value.earned):\($0.value.spent)" }
            .joined(separator: ";")
    }

    static func decode(_ text: String) -> [String: GemCount] {
        var out: [String: GemCount] = [:]
        // omittingEmptySubsequences: false keeps Kotlin's split semantics (empty parts stay).
        for entry in text.split(separator: ";", omittingEmptySubsequences: false) {
            let parts = entry.split(separator: ":", omittingEmptySubsequences: false)
            if parts.count != 3 || parts[0].isEmpty { continue }
            guard let earned = Int32(parts[1]), let spent = Int32(parts[2]) else { continue }
            out[String(parts[0])] = GemCount(earned: Int(earned), spent: Int(spent))
        }
        return out
    }
}
