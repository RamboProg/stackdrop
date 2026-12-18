import AVFoundation
import Foundation

/**
 * Loads whichever sound files exist in the bundle (`<name>.wav`); missing ones are silently skipped.
 *
 * Android plays effects through a SoundPool with 8 streams. Here each effect gets a small pool of
 * AVAudioPlayer voices (rate enabled), so the same effect can overlap itself the way SoundPool
 * streams do; when every voice of an effect is busy, the one started longest ago is restarted,
 * which is how SoundPool steals a stream. Music and the ambient loops are looping AVAudioPlayers
 * with the same volumes and cross-fade as the Android MediaPlayers.
 *
 * The audio session uses the `.ambient` category: the game mixes with other apps' audio and
 * respects the silent switch. Everything here runs on the main thread.
 */
final class SoundManager {

    var muted = false

    /** Loudness of the chosen volume step, 0..1; applied to effects, music and ambience. */
    private(set) var gain: Float = SoundManager.LEVEL_GAIN[SoundManager.DEFAULT_LEVEL]

    /** Effects stay silent while a full-screen ad is up, whatever the sound setting. */
    var suppressed = false

    /** The voices of one effect, used round-robin. */
    private final class Voices {
        let players: [AVAudioPlayer]
        var next = 0

        init(_ players: [AVAudioPlayer]) {
            self.players = players
        }

        /** A free voice if there is one, otherwise the one started longest ago. */
        func take() -> AVAudioPlayer {
            for i in 0..<players.count {
                let index = (next + i) % players.count
                if !players[index].isPlaying {
                    next = (index + 1) % players.count
                    return players[index]
                }
            }
            let p = players[next]
            next = (next + 1) % players.count
            return p
        }
    }

    private var ids: [String: Voices] = [:]
    private var music: AVAudioPlayer?

    // Per-theme ambient loops cross-fade on theme change. On Android these calls are synchronized
    // because the UI thread and the game thread both touch the players; here both are the main thread.
    private var ambientId = ""
    private var ambient: AVAudioPlayer?
    private var ambientVolume: Float = 0
    private var fading: AVAudioPlayer?
    private var fadingVolume: Float = 0
    private var playing = false

    init() {
        configureSession()
        for name in SoundManager.EFFECTS {
            guard let url = rawUrl(name) else { continue }
            var players: [AVAudioPlayer] = []
            for _ in 0..<SoundManager.VOICES_PER_EFFECT {
                guard let p = makePlayer(url) else { break }
                p.enableRate = true
                p.prepareToPlay()
                players.append(p)
            }
            if !players.isEmpty { ids[name] = Voices(players) }
        }
        if let musicUrl = rawUrl(SoundManager.MUSIC), let p = makePlayer(musicUrl) {
            p.numberOfLoops = -1
            p.volume = SoundManager.MUSIC_VOLUME * gain
            p.prepareToPlay()
            music = p
        }
    }

    func play(_ name: String, rate: Float = 1, volume: Float = 1) {
        if muted || suppressed { return }
        guard let voices = ids[name] else { return }
        let v = volume * gain * SoundManager.EFFECT_CEILING
        let p = voices.take()
        p.volume = v
        p.rate = rate.coerceIn(0.5, 2)
        p.currentTime = 0
        // On a voice that is still playing, play() keeps going from the rewound position: a restart.
        if !p.isPlaying { p.play() }
    }

    /** Sets the volume step (0 = off, up to [MAX_LEVEL]); music and ambience follow at once. */
    func setLevel(_ level: Int) {
        gain = SoundManager.LEVEL_GAIN[level.coerceIn(0, SoundManager.MAX_LEVEL)]
        music?.volume = SoundManager.MUSIC_VOLUME * gain
        ambient?.volume = ambientVolume * gain
        fading?.volume = fadingVolume * gain
    }

    func resumeMusic() {
        if muted { return }
        playing = true
        if let m = music, !m.isPlaying { m.play() }
        if let a = ambient, !a.isPlaying { a.play() }
    }

    func pauseMusic() {
        playing = false
        if let m = music, m.isPlaying { m.pause() }
        if let a = ambient, a.isPlaying { a.pause() }
        fading?.stop()
        fading = nil
    }

    /** Switches to `ambient_<themeId>.wav` if it is in the bundle, cross-fading from the previous loop. */
    func setAmbient(_ themeId: String) {
        if themeId == ambientId { return }
        ambientId = themeId
        fading?.stop()
        fading = ambient
        fadingVolume = ambientVolume
        ambient = nil
        ambientVolume = 0
        guard let url = rawUrl("\(SoundManager.AMBIENT_PREFIX)\(themeId)") else { return }
        guard let p = makePlayer(url) else { return }
        p.numberOfLoops = -1
        p.volume = 0
        p.prepareToPlay()
        if playing { p.play() }
        ambient = p
    }

    /** Advances the ambient cross-fade. Called every game update. */
    func update(_ dt: Float) {
        let step = dt * SoundManager.AMBIENT_VOLUME / SoundManager.AMBIENT_FADE
        if let a = ambient {
            if ambientVolume < SoundManager.AMBIENT_VOLUME {
                ambientVolume = min(SoundManager.AMBIENT_VOLUME, ambientVolume + step)
                a.volume = ambientVolume * gain
            }
        }
        if let f = fading {
            fadingVolume = max(0, fadingVolume - step)
            if fadingVolume <= 0 {
                f.stop()
                fading = nil
            } else {
                f.volume = fadingVolume * gain
            }
        }
    }

    func release() {
        for voices in ids.values {
            for p in voices.players { p.stop() }
        }
        ids.removeAll()
        music?.stop()
        music = nil
        ambient?.stop()
        ambient = nil
        fading?.stop()
        fading = nil
    }

    /** The bundled `<name>.wav`, or nil when that sound does not ship (Android's `getIdentifier` == 0). */
    private func rawUrl(_ name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "wav")
            ?? Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "Sounds")
    }

    private func makePlayer(_ url: URL) -> AVAudioPlayer? {
        do {
            return try AVAudioPlayer(contentsOf: url)
        } catch {
            Log.w(SoundManager.TAG, "Could not load \(url.lastPathComponent)", error)
            return nil
        }
    }

    /** Ambient: mixes with other audio and goes quiet with the silent switch, like game sounds should. */
    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.ambient, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            Log.w(SoundManager.TAG, "Audio session setup failed", error)
        }
    }

    static let DROP = "drop"
    static let PERFECT = "perfect"
    static let SLICE = "slice"
    static let FAIL = "fail"
    static let BUTTON = "button"
    static let UNLOCK = "unlock"
    static let RELEASE = "release"
    static let WARN = "warn"
    /** Volume steps in Settings; 0 is off. */
    static let MAX_LEVEL = 5
    static let DEFAULT_LEVEL = 4
    /**
     * Gain per step, spaced by loudness rather than linearly (about 6 dB apart), so every step
     * sounds like an even change.
     */
    private static let LEVEL_GAIN: [Float] = [0, 0.12, 0.22, 0.4, 0.65, 1]
    /** Effects never play louder than this, even at the top step, to keep the game calm. */
    private static let EFFECT_CEILING: Float = 0.6
    private static let MUSIC = "music"
    private static let MUSIC_VOLUME: Float = 0.35
    private static let AMBIENT_PREFIX = "ambient_"
    private static let AMBIENT_VOLUME: Float = 0.25
    private static let AMBIENT_FADE: Float = 1
    private static let EFFECTS = [DROP, PERFECT, SLICE, FAIL, BUTTON, UNLOCK, RELEASE, WARN]
    /** Overlapping plays of one effect; with 8 effects this stays close to SoundPool's 8 streams in practice. */
    private static let VOICES_PER_EFFECT = 3
    private static let TAG = "SoundManager"
}
