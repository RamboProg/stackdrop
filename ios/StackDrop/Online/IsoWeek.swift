import Foundation

/** ISO-8601 week in UTC, matching backend/functions/src/week.ts so the app reads the board the server writes. */
enum IsoWeek {

    private static let DAY_MS = 86_400_000

    /** Monday-first weeks where week 1 holds at least 4 days, as GregorianCalendar is set up on Android. */
    private static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        c.locale = Locale(identifier: "en_US_POSIX")
        c.firstWeekday = 2
        c.minimumDaysInFirstWeek = 4
        return c
    }()

    /** e.g. "2026-W43". */
    static func id(_ epochMs: Int) -> String {
        let date = Date(timeIntervalSince1970: Double(epochMs) / 1000.0)
        let comps = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        let year = comps.yearForWeekOfYear ?? 0
        let week = comps.weekOfYear ?? 0
        return "\(year)-W\(week < 10 ? "0" : "")\(week)"
    }

    /** Time until the weekly boards reset, at Monday 00:00 UTC. */
    static func msUntilReset(_ epochMs: Int) -> Int {
        let day = floorDiv(epochMs, DAY_MS)
        let weekday = floorMod(day + 3, 7) // 1970-01-01 was a Thursday; Monday is 0.
        return (day - weekday + 7) * DAY_MS - epochMs
    }

    /** "3d 4h", "5h 12m" or "12m". */
    static func countdown(_ ms: Int) -> String {
        let minutes = ms / 60_000
        let days = minutes / (24 * 60)
        let hours = minutes / 60 % 24
        let mins = minutes % 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(mins)m" }
        return "\(max(mins, 1))m"
    }

    /** Java `Math.floorDiv`: rounds toward negative infinity. */
    private static func floorDiv(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        return (a % b != 0 && ((a < 0) != (b < 0))) ? q - 1 : q
    }

    /** Java `Math.floorMod`: the result has the sign of [b]. */
    private static func floorMod(_ a: Int, _ b: Int) -> Int {
        a - floorDiv(a, b) * b
    }
}
