import Foundation

/**
 * The calm family: matte blocks, soft skies, slow scenery. Every token here is tuned for the comfort
 * rules (no pure black or white, ≥ 4.5:1 text contrast, 6–9% lightness between layers); the unit
 * tests check them.
 */
enum CalmThemes {

    static let all: [Theme] = [
        calm(
            "dusk", "Dusk", 0, "warm", baseHue: 0, hueRange: 15, sat: 0.32, value: 0.88,
            skyTop: 0xFF2E2F4F, skyMid: 0xFF6B5B7B, skyBottom: 0xFFD9A3A0, ground: 0xFF3A2E44,
            scenery: .HILLS, ambient: .STARS,
            accent: 0xFFF2C9A6, accent2: 0xFFE8A0A8, text: 0xFFF6EFE8, textDim: 0xFFC9BFC8,
            panel: 0xFF24253D, danger: 0xFFE58C8A, light: false
        ),
        calm(
            "mist", "Mist", 60, "quiet", baseHue: 157, hueRange: 17, sat: 0.25, value: 0.81,
            skyTop: 0xFFE4ECE8, skyMid: 0xFFC9D8D2, skyBottom: 0xFFA9BFB8, ground: 0xFF6F8C83,
            scenery: .FOREST_MIST, ambient: .FOG,
            accent: 0xFF6E8F86, accent2: 0xFF8FB3A0, text: 0xFF2F3B38, textDim: 0xFF4F625D,
            panel: 0xFFF1F5F3, danger: 0xFFC0605A, light: true
        ),
        calm(
            "lagoon", "Lagoon", 120, "deep", baseHue: 185, hueRange: 15, sat: 0.38, value: 0.82,
            skyTop: 0xFF0F2A3A, skyMid: 0xFF174456, skyBottom: 0xFF1F5C66, ground: 0xFF12313C,
            scenery: .LAGOON, ambient: .BUBBLES,
            accent: 0xFF8FD3C8, accent2: 0xFFF0C987, text: 0xFFE8F4F2, textDim: 0xFFA8C9C4,
            panel: 0xFF0B2230, danger: 0xFFF09A8A, light: false,
            milestone: Milestone(modeId: "stack", score: 40)
        ),
        calm(
            "aurora", "Aurora", 200, "arctic", baseHue: 220, hueRange: 25, sat: 0.30, value: 0.86,
            skyTop: 0xFF0B1026, skyMid: 0xFF16224A, skyBottom: 0xFF24365E, ground: 0xFF1A2440,
            scenery: .AURORA_PEAKS, ambient: .AURORA,
            accent: 0xFF9FE3C9, accent2: 0xFFB9A8F0, text: 0xFFEEF2FA, textDim: 0xFFB4BED4,
            panel: 0xFF0A0E22, danger: 0xFFF29AAE, light: false,
            milestone: Milestone(modeId: "tower", score: 25)
        ),
        calm(
            "sakura", "Sakura", 300, "gentle", baseHue: 2, hueRange: 17, sat: 0.26, value: 0.92,
            skyTop: 0xFFFBEDEA, skyMid: 0xFFF7DCDD, skyBottom: 0xFFEEC7CC, ground: 0xFFC99AA3,
            scenery: .PETALS_GARDEN, ambient: .PETALS,
            accent: 0xFFD98C9C, accent2: 0xFFE7A9B5, text: 0xFF4A3A40, textDim: 0xFF7A5F68,
            panel: 0xFFFDF5F3, danger: 0xFFC9606F, light: true
        ),
        calm(
            "dune", "Dune", 450, "sunny", baseHue: 27, hueRange: 12, sat: 0.40, value: 0.86,
            skyTop: 0xFFF6E7CF, skyMid: 0xFFEED3AE, skyBottom: 0xFFE2B98F, ground: 0xFFC8925F,
            scenery: .DUNES, ambient: .NONE,
            accent: 0xFFC7774F, accent2: 0xFFE3A765, text: 0xFF4A3528, textDim: 0xFF725545,
            panel: 0xFFFBF2E4, danger: 0xFFB9553A, light: true
        ),
        calm(
            "slate", "Slate", 600, "minimal", baseHue: 220, hueRange: 10, sat: 0.22, value: 0.81,
            skyTop: 0xFF15171B, skyMid: 0xFF1A1D23, skyBottom: 0xFF1F232A, ground: 0xFF1B1E24,
            scenery: .SLATE, ambient: .MOTES,
            accent: 0xFFA9B8CC, accent2: 0xFFC9D2DE, text: 0xFFE6E9EE, textDim: 0xFFA3ABB8,
            panel: 0xFF101216, danger: 0xFFE0868A, light: false
        ),
        // Premium only, matching the gold app icon.
        calm(
            "gilded", "Gilded", 0, "regal", baseHue: 42, hueRange: 10, sat: 0.40, value: 0.86,
            skyTop: 0xFF1C1530, skyMid: 0xFF2E2244, skyBottom: 0xFF4A3555, ground: 0xFF241A33,
            scenery: .HILLS, ambient: .MOTES,
            accent: 0xFFE9C46A, accent2: 0xFFF4D58D, text: 0xFFF7F0E1, textDim: 0xFFCFC3A8,
            panel: 0xFF17112A, danger: 0xFFE8897F, light: false, premiumOnly: true
        ),
    ]

    /** Hue swings gently within the theme's band; every other layer is a little darker. */
    static func blockColor(_ t: Theme, _ level: Int) -> Int {
        ColorMath.hsv(
            t.baseHue + sin(Float(level) * t.hueStep) * t.hueRange,
            t.sat,
            t.value - t.valueWave * Float(level & 1)
        )
    }

    /** Colors are plain non-negative Ints here, so Kotlin's Long parameters and `.toInt()` calls are gone. */
    private static func calm(
        _ id: String, _ name: String, _ cost: Int, _ mood: String,
        baseHue: Float, hueRange: Float, sat: Float, value: Float,
        skyTop: Int, skyMid: Int, skyBottom: Int, ground: Int,
        scenery: Scenery, ambient: Ambient,
        accent: Int, accent2: Int, text: Int, textDim: Int, panel: Int, danger: Int,
        light: Bool, milestone: Milestone? = nil, premiumOnly: Bool = false
    ) -> Theme {
        Theme(
            id: id, name: name, cost: cost, family: .CALM, mood: mood,
            baseHue: baseHue, hueStep: HUE_STEP, hueRange: hueRange, sat: sat, value: value, valueWave: LAYER_STEP,
            skyTop: skyTop, skyMid: skyMid, skyBottom: skyBottom, ground: ground,
            scenery: scenery, ambient: ambient,
            accent: accent, accent2: accent2, text: text, textDim: textDim,
            panel: panel, danger: danger,
            glow: GLOW, scanlines: false, vignette: VIGNETTE, shake: SHAKE, particles: PARTICLES,
            light: light, milestone: milestone, premiumOnly: premiumOnly
        )
    }

    /** Radians per level: the hue swings through its band over about 28 floors. */
    private static let HUE_STEP: Float = 0.22
    /** Every other layer is this much darker in HSV value, about 6–8% in lightness. */
    private static let LAYER_STEP: Float = 0.085
    private static let GLOW: Float = 0.2
    private static let VIGNETTE: Float = 0.35
    private static let SHAKE: Float = 0.5
    private static let PARTICLES: Float = 0.6
}
