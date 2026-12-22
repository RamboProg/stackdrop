import Foundation

/** Client copy of backend/functions/src/codes.ts normalizeCode, for instant feedback on typos. */
enum FriendCodes {

    private static let ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
    private static let LENGTH = 8

    /** Characters the code prompt lets through; look-alikes (O, I, L) are fixed up below. */
    static let ALLOWED_CHAR = try! NSRegularExpression(pattern: "[A-Za-z0-9 -]")

    /** The stored form ("K7Q2M9XD"), or nil when the input cannot be a friend code. */
    static func normalize(_ input: String) -> String? {
        let s = String(input.uppercased().filter { $0 != " " && $0 != "-" })
            .replacingOccurrences(of: "O", with: "0")
            .replacingOccurrences(of: "I", with: "1")
            .replacingOccurrences(of: "L", with: "1")
        if s.count != LENGTH || s.contains(where: { !ALPHABET.contains($0) }) { return nil }
        return s
    }
}
