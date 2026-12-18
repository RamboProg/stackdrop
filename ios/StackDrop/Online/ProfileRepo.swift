import Foundation
import FirebaseFirestore
import FirebaseFunctions

/** Public profiles. Reads come straight from Firestore; every write goes through a Cloud Function. */
final class ProfileRepo {

    enum Claim {
        case Ok
        case Refused(reason: String, suggestions: [String])
    }

    private let db: Firestore
    private let functions: Functions

    init(_ db: Firestore, _ functions: Functions) {
        self.db = db
        self.functions = functions
    }

    func load(_ uid: String) async throws -> ProfileSnapshot? {
        let doc = try await db.collection(ProfileRepo.PROFILES).document(uid).getDocument()
        return doc.exists ? ProfileRepo.fromDoc(uid, doc) : nil
    }

    func claimName(_ name: String, _ avatar: Int) async throws -> Claim {
        let result = try await functions.httpsCallable("claimName")
            .call(["name": name, "avatar": avatar] as [String: Any])
        guard let data = result.data as? [String: Any] else { return .Refused(reason: "unknown", suggestions: []) }
        if (data["ok"] as? Bool) == true { return .Ok }
        let suggestions = ((data["suggestions"] as? [Any]) ?? []).compactMap { $0 as? String }
        return .Refused(reason: (data["reason"] as? String) ?? "unknown", suggestions: suggestions)
    }

    func setAvatar(_ avatar: Int) async throws {
        _ = try await functions.httpsCallable("setAvatar").call(["avatar": avatar] as [String: Any])
    }

    func deleteAccount() async throws {
        _ = try await functions.httpsCallable("deleteAccount").call([String: Any]())
    }

    /** Deletes the guest account a sign-in switched away from; [guestToken] proves it was ours. */
    func deleteGuest(_ guestToken: String) async throws {
        _ = try await functions.httpsCallable("deleteGuest").call(["token": guestToken] as [String: Any])
    }

    private static func fromDoc(_ uid: String, _ doc: DocumentSnapshot) -> ProfileSnapshot {
        return ProfileSnapshot(
            uid: uid,
            name: (doc.get("name") as? String) ?? "",
            avatar: (doc.get("avatar") as? NSNumber)?.intValue ?? 0,
            friendCode: (doc.get("friendCode") as? String) ?? "",
            bests: bestsOf(doc.get("bests"))
        )
    }

    /** A `bests` map as Firestore returns it; entries that aren't a string key with a number are skipped. */
    static func bestsOf(_ raw: Any?) -> [String: Int] {
        var bests: [String: Int] = [:]
        guard let map = raw as? [String: Any] else { return bests }
        for (key, value) in map {
            // Booleans also arrive as NSNumber; Kotlin's `as? Number` skips them, so this does too.
            if let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { bests[key] = n.intValue }
        }
        return bests
    }

    private static let PROFILES = "profiles"
}
