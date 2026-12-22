import Foundation

/**
 * The same shape rules as backend/functions/src/names.ts, checked before calling the server so
 * players get instant feedback. The server stays the authority and also filters offensive words.
 */
enum NameRules {

    static let MIN = 3
    static let MAX = 16

    /** Characters the name prompt lets through. */
    static let ALLOWED_CHAR = try! NSRegularExpression(pattern: "[A-Za-z0-9_ ]")

    // Kotlin's Regex.matches() needs the whole input to match, so these are anchored at both ends.
    private static let NAME = try! NSRegularExpression(pattern: "^(?:[A-Za-z0-9_ ]+)\\z")

    /** Reserved by Firestore for document IDs; the server refuses these too. */
    private static let RESERVED = try! NSRegularExpression(pattern: "^(?:__.*__)\\z")

    /** Returns a message for the player, or nil when the name looks fine. */
    static func problem(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let length = name.utf16.count
        if length < MIN || length > MAX { return "Names are \(MIN) to \(MAX) characters" }
        if !matchesWhole(NAME, name) || matchesWhole(RESERVED, name) { return "Use letters, numbers, spaces or _" }
        if name.contains("  ") { return "No double spaces, please" }
        return nil
    }

    /**
     * An account's display name made to fit the name rules: accents dropped ("José" -> "Jose"),
     * other characters removed, spaces collapsed, and cut at a word break to [MAX] when it can be.
     * Nil when too little is left, e.g. a name written only in non-Latin script.
     */
    static func fromDisplayName(_ raw: String?) -> String? {
        guard let raw = raw else { return nil }
        let plain = replaceAll(MARKS, raw.decomposedStringWithCanonicalMapping, "")
        // One code point at a time, like Kotlin's Char filter (a grapheme cluster could hide a letter).
        let kept = plain.unicodeScalars.filter { matchesWhole(ALLOWED_CHAR, String($0)) }
        let filtered = String(String.UnicodeScalarView(kept))
        let cleaned = replaceAll(SPACES, filtered, " ").trimmingCharacters(in: .whitespacesAndNewlines)
        let fitted: String
        if cleaned.count <= MAX {
            fitted = cleaned
        } else {
            let head = String(cleaned.prefix(MAX + 1))
            let cut = head.lastIndex(of: " ").map { head.distance(from: head.startIndex, to: $0) } ?? -1
            if cut >= MIN {
                fitted = String(cleaned.prefix(cut))
            } else {
                fitted = trimEnd(String(cleaned.prefix(MAX)))
            }
        }
        return problem(fitted) == nil ? fitted : nil
    }

    private static let MARKS = try! NSRegularExpression(pattern: "\\p{Mn}+")
    private static let SPACES = try! NSRegularExpression(pattern: " {2,}")

    /** Server refusal reasons from claimName, as friendly text. */
    static func message(_ reason: String, _ suggestions: [String]) -> String {
        switch reason {
        case "taken":
            return suggestions.isEmpty ? "That name is taken" : "Taken. Try \(suggestions.joined(separator: " or "))"
        case "banned": return "Please pick a different name"
        case "rate-limited": return "You can change your name 3 times a day"
        case "length": return "Names are \(MIN) to \(MAX) characters"
        case "characters": return "Use letters, numbers, spaces or _"
        case "spaces": return "No double spaces, please"
        default: return "Couldn't save your name. Try again"
        }
    }

    /** Kotlin `Regex.matches(input)`: true only when the whole of [s] matches. */
    private static func matchesWhole(_ re: NSRegularExpression, _ s: String) -> Bool {
        let range = NSRange(s.startIndex..<s.endIndex, in: s)
        guard let m = re.firstMatch(in: s, options: [.anchored], range: range) else { return false }
        return m.range.location == range.location && m.range.length == range.length
    }

    private static func replaceAll(_ re: NSRegularExpression, _ s: String, _ with: String) -> String {
        let range = NSRange(s.startIndex..<s.endIndex, in: s)
        return re.stringByReplacingMatches(in: s, options: [], range: range, withTemplate: with)
    }

    /** Kotlin `trimEnd()`. */
    private static func trimEnd(_ s: String) -> String {
        var out = s
        while let last = out.last, last.isWhitespace { out.removeLast() }
        return out
    }
}
