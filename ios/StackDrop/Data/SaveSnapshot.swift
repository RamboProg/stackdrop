import Foundation

/** Everything that syncs to the cloud save, as one immutable value that is safe to pass between threads. */
struct SaveSnapshot: Equatable {
    let rev: Int
    let ledger: [String: GemCount]
    let unlockedThemes: Set<String>
    let selectedTheme: String
    let bests: [String: Int]
    let streak: Int
    let lastDaily: Int
    let gamesPlayed: Int
    let settings: Settings

    struct Settings: Equatable {
        let sound: Bool
        let vibration: Bool
        let reduceMotion: Bool

        /** Kotlin data class `copy`. */
        func copy(sound: Bool? = nil, vibration: Bool? = nil, reduceMotion: Bool? = nil) -> Settings {
            Settings(
                sound: sound ?? self.sound,
                vibration: vibration ?? self.vibration,
                reduceMotion: reduceMotion ?? self.reduceMotion
            )
        }
    }

    var gems: Int { GemLedger.total(ledger) }

    /** Kotlin data class `copy`: every field defaults to this snapshot's value. */
    func copy(
        rev: Int? = nil,
        ledger: [String: GemCount]? = nil,
        unlockedThemes: Set<String>? = nil,
        selectedTheme: String? = nil,
        bests: [String: Int]? = nil,
        streak: Int? = nil,
        lastDaily: Int? = nil,
        gamesPlayed: Int? = nil,
        settings: Settings? = nil
    ) -> SaveSnapshot {
        SaveSnapshot(
            rev: rev ?? self.rev,
            ledger: ledger ?? self.ledger,
            unlockedThemes: unlockedThemes ?? self.unlockedThemes,
            selectedTheme: selectedTheme ?? self.selectedTheme,
            bests: bests ?? self.bests,
            streak: streak ?? self.streak,
            lastDaily: lastDaily ?? self.lastDaily,
            gamesPlayed: gamesPlayed ?? self.gamesPlayed,
            settings: settings ?? self.settings
        )
    }
}

/**
 * Deterministic, prompt-free merge of the local save and the cloud save. Safe to repeat: merging a
 * result again with either side changes nothing.
 *
 * Progress that can only grow (bests, unlocked themes, games played, the gem ledger) is combined.
 * The daily gift day and its streak come from whichever side claimed most recently. Selected theme
 * and settings come from the side with the higher [SaveSnapshot.rev], local on a tie.
 */
enum SaveMerge {

    static func merge(_ local: SaveSnapshot, _ remote: SaveSnapshot) -> SaveSnapshot {
        let newer = remote.rev > local.rev ? remote : local
        let daily: SaveSnapshot
        if remote.lastDaily > local.lastDaily {
            daily = remote
        } else if remote.lastDaily < local.lastDaily {
            daily = local
        } else {
            daily = remote.streak > local.streak ? remote : local
        }
        var bests: [String: Int] = [:]
        for key in Set(local.bests.keys).union(remote.bests.keys) {
            bests[key] = max(local.bests[key] ?? 0, remote.bests[key] ?? 0)
        }
        let merged = newer.copy(
            rev: max(local.rev, remote.rev),
            ledger: GemLedger.merge(local.ledger, remote.ledger),
            unlockedThemes: local.unlockedThemes.union(remote.unlockedThemes),
            bests: bests,
            streak: daily.streak,
            lastDaily: daily.lastDaily,
            gamesPlayed: max(local.gamesPlayed, remote.gamesPlayed)
        )
        // A result the cloud has not seen yet gets a fresh rev, so every device converges on it.
        return merged.copy(rev: remote.rev) == remote ? merged : merged.copy(rev: merged.rev + 1)
    }
}
