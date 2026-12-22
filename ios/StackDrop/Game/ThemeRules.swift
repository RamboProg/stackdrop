import Foundation

/** Theme unlock rules that do not depend on storage, kept apart so they can be unit tested. */
enum ThemeRules {

    /**
     * Premium-only themes follow the premium purchase alone. Every other theme is free, bought with
     * gems, or earned by reaching its milestone ([milestoneBest] is the best in that mode).
     */
    static func isUnlocked(_ theme: Theme, _ bought: Bool, _ milestoneBest: Int, _ premium: Bool) -> Bool {
        if theme.premiumOnly { return premium }
        if theme.cost == 0 || bought { return true }
        guard let m = theme.milestone else { return false }
        return milestoneBest >= m.score
    }

    /** One locked theme anyone may use today; it rotates with the local day number. Never a premium theme. */
    static func freeToday(_ themes: [Theme], _ day: Int, _ owned: (Theme) -> Bool) -> Theme? {
        let locked = themes.filter { $0.cost > 0 && !$0.premiumOnly && !owned($0) }
        if locked.isEmpty { return nil }
        // Kotlin's Long.mod: the result takes the sign of the divisor, so it is never negative here.
        let n = locked.count
        return locked[((day % n) + n) % n]
    }

    /** Themes whose milestone was crossed by this run in [modeId]. */
    static func newlyReached(_ themes: [Theme], _ modeId: String, _ previousBest: Int, _ score: Int) -> [Theme] {
        themes.filter {
            guard let m = $0.milestone else { return false }
            return m.modeId == modeId && previousBest < m.score && score >= m.score
        }
    }

    /** Short hint for a theme's milestone, e.g. "or reach 25 in Tower". */
    static func milestoneHint(_ m: Milestone) -> String {
        let mode = m.modeId.prefix(1).uppercased() + String(m.modeId.dropFirst())
        return "or reach \(m.score) in \(mode)"
    }
}
