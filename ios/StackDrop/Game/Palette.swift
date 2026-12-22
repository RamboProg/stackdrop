import Foundation

enum Family: Int, CaseIterable { case CALM, NEON }

enum Scenery: Int, CaseIterable { case SYNTH_GRID, HILLS, FOREST_MIST, LAGOON, AURORA_PEAKS, PETALS_GARDEN, DUNES, SLATE }

enum Ambient: Int, CaseIterable { case STARS, NONE, FOG, BUBBLES, AURORA, PETALS, MOTES }

/** A free way to unlock a theme: reach [score] in the mode [modeId]. */
struct Milestone: Equatable {
    let modeId: String
    let score: Int
}

/**
 * A Kotlin data class on Android. It is a final class here because the game compares themes by
 * identity (`===` / `!==`) to know when cached sky, sun and scenery bitmaps must be rebuilt. Every
 * theme is a single shared constant from [Palette], so equality is identity.
 */
final class Theme: Hashable, CustomStringConvertible {
    let id: String
    let name: String
    let cost: Int
    let family: Family
    /** One word shown on the Themes screen. */
    let mood: String
    let baseHue: Float
    /** Degrees per level when [hueRange] is 0, otherwise radians per level of the oscillation. */
    let hueStep: Float
    let hueRange: Float
    let sat: Float
    let value: Float
    /** Neon: depth of the slow brightness wave. Calm: how much darker every other layer is. */
    let valueWave: Float
    let skyTop: Int
    let skyMid: Int
    let skyBottom: Int
    let ground: Int
    let scenery: Scenery
    let ambient: Ambient
    /** Grid, crane and UI glow color. */
    let accent: Int
    /** Sun top and secondary highlights. */
    let accent2: Int
    let text: Int
    let textDim: Int
    let panel: Int
    let danger: Int
    /** 1 is full neon; calm themes use 0.15–0.25. */
    let glow: Float
    let scanlines: Bool
    let vignette: Float
    let shake: Float
    let particles: Float
    /** Light sky: dark text and softer shadows. */
    let light: Bool
    let milestone: Milestone?
    /** Only available to players who bought premium; it cannot be bought with gems. */
    let premiumOnly: Bool
    /** Neon only: the synthwave sky, skyline and street derive from these and drift with the tower hue. */
    let bgHue: Float
    let bgSat: Float

    init(
        id: String,
        name: String,
        cost: Int,
        family: Family,
        mood: String,
        baseHue: Float,
        hueStep: Float,
        hueRange: Float,
        sat: Float,
        value: Float,
        valueWave: Float,
        skyTop: Int,
        skyMid: Int,
        skyBottom: Int,
        ground: Int,
        scenery: Scenery,
        ambient: Ambient,
        accent: Int,
        accent2: Int,
        text: Int,
        textDim: Int,
        panel: Int,
        danger: Int,
        glow: Float,
        scanlines: Bool,
        vignette: Float,
        shake: Float,
        particles: Float,
        light: Bool,
        milestone: Milestone? = nil,
        premiumOnly: Bool = false,
        bgHue: Float = 0,
        bgSat: Float = 0
    ) {
        self.id = id
        self.name = name
        self.cost = cost
        self.family = family
        self.mood = mood
        self.baseHue = baseHue
        self.hueStep = hueStep
        self.hueRange = hueRange
        self.sat = sat
        self.value = value
        self.valueWave = valueWave
        self.skyTop = skyTop
        self.skyMid = skyMid
        self.skyBottom = skyBottom
        self.ground = ground
        self.scenery = scenery
        self.ambient = ambient
        self.accent = accent
        self.accent2 = accent2
        self.text = text
        self.textDim = textDim
        self.panel = panel
        self.danger = danger
        self.glow = glow
        self.scanlines = scanlines
        self.vignette = vignette
        self.shake = shake
        self.particles = particles
        self.light = light
        self.milestone = milestone
        self.premiumOnly = premiumOnly
        self.bgHue = bgHue
        self.bgSat = bgSat
    }

    var calm: Bool { family == .CALM }

    /** Themes are shared constants, so equality is identity (Kotlin compared the same instances). */
    static func == (lhs: Theme, rhs: Theme) -> Bool { lhs === rhs }

    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }

    var description: String { "Theme(\(id))" }
}

enum Palette {

    static let DEFAULT_ID = "classic"
    static let NEW_PLAYER_ID = "dusk"

    // Ids are kept from the first release so existing unlocks still apply.
    static let neon: [Theme] = [
        neonTheme(DEFAULT_ID, "Synthwave", 0, 300, 9, 0, 0.75, 1, 0, 265, 0.75, 315, 40, 0.85, "electric"),
        neonTheme("pastel", "Vapor", 50, 175, 8, 0, 0.5, 1, 0, 280, 0.55, 180, 300, 0.6, "dreamy"),
        neonTheme("neon", "Toxic", 120, 105, 0.13, 30, 0.9, 1, 0, 160, 0.8, 95, 55, 0.9, "acid"),
        neonTheme("sunset", "Inferno", 200, 18, 0.15, 22, 0.9, 1, 0, 350, 0.85, 15, 50, 0.95, "fiery"),
        neonTheme("ocean", "Ice", 300, 195, 0.1, 25, 0.65, 1, 0, 225, 0.8, 190, 235, 0.7, "icy"),
        neonTheme("mono", "Chrome", 500, 0, 0, 0, 0, 0.95, 0.4, 230, 0.15, 210, 0, 0.05, "sleek"),
    ]

    static let calm: [Theme] = CalmThemes.all

    static let themes: [Theme] = calm + neon

    static func find(_ id: String) -> Theme? { themes.first { $0.id == id } }

    static func byId(_ id: String) -> Theme { find(id) ?? neon[0] }

    static func of(_ family: Family) -> [Theme] { family == .CALM ? calm : neon }

    static func hueAt(_ t: Theme, _ level: Int) -> Float {
        if t.hueRange > 0 {
            return t.baseHue + sin(Float(level) * t.hueStep) * t.hueRange
        }
        return t.baseHue + Float(level) * t.hueStep
    }

    static func blockColor(_ t: Theme, _ level: Int) -> Int {
        if t.calm { return CalmThemes.blockColor(t, level) }
        let v = t.value - t.valueWave * (0.5 + 0.5 * sin(Float(level) * 0.45))
        return hsv(hueAt(t, level), t.sat, v)
    }

    static func bgTop(_ t: Theme, _ drift: Float) -> Int { hsv(t.bgHue + drift, t.bgSat, 0.17) }

    static func bgBottom(_ t: Theme, _ drift: Float) -> Int { hsv(t.bgHue + drift + 30, t.bgSat, 0.05) }

    static func accent(_ t: Theme) -> Int { t.accent }

    static func accent2(_ t: Theme) -> Int { t.accent2 }

    /**
     * Android kept a shared scratch FloatArray here and had to initialise it before the neon
     * themes. Swift statics are initialised lazily on first use, so a local array is used instead.
     */
    static func hsv(_ h: Float, _ s: Float, _ v: Float) -> Int {
        var hsvTmp: [Float] = [0, 0, 0]
        hsvTmp[0] = ((h % 360) + 360) % 360
        hsvTmp[1] = s.coerceIn(0, 1)
        hsvTmp[2] = v.coerceIn(0, 1)
        return Color.HSVToColor(hsvTmp)
    }

    static func shade(_ color: Int, _ f: Float) -> Int {
        Color.rgb(
            (Float(Color.red(color)) * f).toInt().coerceIn(0, 255),
            (Float(Color.green(color)) * f).toInt().coerceIn(0, 255),
            (Float(Color.blue(color)) * f).toInt().coerceIn(0, 255)
        )
    }

    static func lighten(_ color: Int, _ amount: Float) -> Int {
        let r = Color.red(color)
        let g = Color.green(color)
        let b = Color.blue(color)
        return Color.rgb(
            (Float(r) + Float(255 - r) * amount).toInt(),
            (Float(g) + Float(255 - g) * amount).toInt(),
            (Float(b) + Float(255 - b) * amount).toInt()
        )
    }

    static func withAlpha(_ color: Int, _ alpha: Int) -> Int {
        Color.argb(alpha.coerceIn(0, 255), Color.red(color), Color.green(color), Color.blue(color))
    }

    /** Kotlin's private `neon(...)` builder; renamed so it does not share a name with the [neon] list. */
    private static func neonTheme(
        _ id: String, _ name: String, _ cost: Int,
        _ baseHue: Float, _ hueStep: Float, _ hueRange: Float, _ sat: Float, _ value: Float, _ valueWave: Float,
        _ bgHue: Float, _ bgSat: Float, _ accentHue: Float, _ accent2Hue: Float, _ accentSat: Float, _ mood: String
    ) -> Theme {
        Theme(
            id: id, name: name, cost: cost, family: .NEON, mood: mood,
            baseHue: baseHue, hueStep: hueStep, hueRange: hueRange, sat: sat, value: value, valueWave: valueWave,
            skyTop: hsv(bgHue, bgSat, 0.17), skyMid: hsv(bgHue + 15, bgSat, 0.11),
            skyBottom: hsv(bgHue + 30, bgSat, 0.05), ground: hsv(bgHue, bgSat, 0.035),
            scenery: .SYNTH_GRID, ambient: .STARS,
            accent: hsv(accentHue, accentSat, 1), accent2: hsv(accent2Hue, accentSat, 1),
            text: Color.WHITE, textDim: NEON_DIM, panel: Color.BLACK, danger: Neon.RED,
            glow: 1, scanlines: true, vignette: 1, shake: 1, particles: 1, light: false,
            bgHue: bgHue, bgSat: bgSat
        )
    }

    private static let NEON_DIM = 0xFFB8B4CC
}
