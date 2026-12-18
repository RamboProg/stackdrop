import CoreHaptics
import Foundation
import UIKit

/**
 * Short, soft haptics. Uses crisp Core Haptics patterns where the device has a haptics engine
 * (the Android build uses composed primitives on Android 11+), otherwise brief impact taps from
 * UIImpactFeedbackGenerator (the Android build's low-amplitude pulses).
 *
 * Each Android primitive becomes a Core Haptics event: CLICK and TICK are transient taps (TICK
 * lighter and sharper), QUICK_FALL is a short continuous buzz whose intensity falls to zero. The
 * primitive's scale is the event intensity, and a primitive's delay counts from the end of the
 * previous one, exactly as in VibrationEffect.Composition. Main thread only.
 */
final class Haptics {

    var enabled = true

    private let engine: CHHapticEngine?

    /** Set when the system stopped or reset the engine; the next effect starts it again. */
    private var engineNeedsStart = false

    /** Fallback for devices without a haptics engine. */
    private let impact = UIImpactFeedbackGenerator(style: .light)

    private var primitives: Bool { engine != nil }

    init() {
        if CHHapticEngine.capabilitiesForHardware().supportsHaptics {
            var made: CHHapticEngine?
            do {
                made = try CHHapticEngine()
            } catch {
                Log.w(Haptics.TAG, "Haptic engine unavailable", error)
            }
            engine = made
        } else {
            engine = nil
        }
        guard let engine = engine else {
            impact.prepare()
            return
        }
        engine.playsHapticsOnly = true
        // Both handlers can run on any queue; the flag is only read on the main thread.
        engine.stoppedHandler = { [weak self] _ in
            DispatchQueue.main.async { self?.engineNeedsStart = true }
        }
        engine.resetHandler = { [weak self] in
            DispatchQueue.main.async { self?.engineNeedsStart = true }
        }
        do {
            try engine.start()
        } catch {
            Log.w(Haptics.TAG, "Haptic engine did not start", error)
            engineNeedsStart = true
        }
    }

    /** Menu buttons. */
    func ui() { play([Haptics.TICK], [0.35], [0], 8, 45) }

    /** Any block that lands without being perfect. */
    func land() { play([Haptics.CLICK], [0.45], [0], 12, 70) }

    /** Perfect drop; gets a little crisper as the combo grows. */
    func perfect(_ combo: Int) {
        let c = min(combo, 6)
        let strength: Float = 0.6 + Float(c) * 0.06
        if combo >= 3 {
            play([Haptics.CLICK, Haptics.TICK], [strength, 0.4], [0, 45], 16, 105 + c * 15)
        } else {
            play([Haptics.CLICK], [strength], [0], 16, 105 + c * 15)
        }
    }

    /** A miss or a module slipping off: a gentle falling cue, never a long buzz. */
    func soft() { play([Haptics.QUICK_FALL], [0.5], [0], 30, 80) }

    /** Tower is close to tipping. */
    func warn() { play([Haptics.TICK, Haptics.TICK], [0.45, 0.45], [0, 70], 10, 60) }

    /** New best, unlocks and gifts: three rising taps. */
    func celebrate() {
        pattern(
            [Haptics.CLICK, Haptics.CLICK, Haptics.CLICK], [0.4, 0.6, 0.85], [0, 70, 70],
            [0, 14, 70, 14, 70, 18], [0, 80, 0, 120, 0, 160]
        )
    }

    /** A free streak piece landing; each one a little firmer, like a ratchet winding up. */
    func streakPiece(_ index: Int) {
        let i = min(index, 4)
        play([Haptics.TICK], [0.45 + Float(i) * 0.12], [0], 10, 70 + i * 30)
    }

    /** The last streak piece: one firm hit with a short, fading echo. */
    func streakDone() {
        pattern(
            [Haptics.CLICK, Haptics.TICK, Haptics.TICK], [1, 0.6, 0.35], [0, 80, 60],
            [0, 26, 70, 12, 50, 8], [0, 230, 0, 120, 0, 60]
        )
    }

    /** Android checks `hasVibrator()`; every iPhone has either the engine or the impact fallback. */
    private func ready() -> Bool { enabled }

    /** A multi-tap effect; [timings] and [amplitudes] are the waveform for devices without an engine. */
    private func pattern(_ ids: [Int], _ scales: [Float], _ delays: [Int], _ timings: [Int], _ amplitudes: [Int]) {
        if !ready() { return }
        if primitives {
            composition(ids, scales, delays)
            return
        }
        // Waveform fallback: one impact at the start of each segment with a non-zero amplitude.
        var at = 0
        for i in 0..<min(timings.count, amplitudes.count) {
            let amplitude = amplitudes[i]
            if amplitude > 0 { impactAfter(at, amplitude) }
            at += timings[i]
        }
    }

    private func play(_ ids: [Int], _ scales: [Float], _ delays: [Int], _ ms: Int, _ amplitude: Int) {
        if !ready() { return }
        if primitives {
            composition(ids, scales, delays)
        } else {
            impactAfter(0, amplitude)
        }
    }

    /** Builds and plays the Core Haptics version of a VibrationEffect composition. */
    private func composition(_ ids: [Int], _ scales: [Float], _ delays: [Int]) {
        guard let engine = engine else { return }
        var events: [CHHapticEvent] = []
        var curves: [CHHapticParameterCurve] = []
        var t: TimeInterval = 0
        for i in 0..<ids.count {
            t += Double(delays[i]) / 1000.0
            let scale = scales[i].coerceIn(0, 1)
            switch ids[i] {
            case Haptics.QUICK_FALL:
                let duration = Double(Haptics.QUICK_FALL_MS) / 1000.0
                events.append(CHHapticEvent(
                    eventType: .hapticContinuous,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: scale),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.3),
                    ],
                    relativeTime: t,
                    duration: duration
                ))
                curves.append(CHHapticParameterCurve(
                    parameterID: .hapticIntensityControl,
                    controlPoints: [
                        CHHapticParameterCurve.ControlPoint(relativeTime: 0, value: 1),
                        CHHapticParameterCurve.ControlPoint(relativeTime: duration, value: 0),
                    ],
                    relativeTime: t
                ))
                t += duration
            case Haptics.TICK:
                events.append(transient(scale * Haptics.TICK_INTENSITY, Haptics.TICK_SHARPNESS, t))
                t += Double(Haptics.TICK_MS) / 1000.0
            default:
                events.append(transient(scale, Haptics.CLICK_SHARPNESS, t))
                t += Double(Haptics.CLICK_MS) / 1000.0
            }
        }
        do {
            if engineNeedsStart {
                try engine.start()
                engineNeedsStart = false
            }
            let pattern = try CHHapticPattern(events: events, parameterCurves: curves)
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            // A haptic that fails to play is not worth more than a log line; the game goes on.
            Log.w(Haptics.TAG, "Haptic pattern failed", error)
            engineNeedsStart = true
        }
    }

    private func transient(_ intensity: Float, _ sharpness: Float, _ t: TimeInterval) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ],
            relativeTime: t
        )
    }

    /** One impact tap [delayMs] from now, with Android's 1..255 [amplitude] as its intensity. */
    private func impactAfter(_ delayMs: Int, _ amplitude: Int) {
        let intensity = CGFloat(Float(amplitude.coerceIn(1, 255)) / 255)
        if delayMs <= 0 {
            impact.impactOccurred(intensity: intensity)
            impact.prepare()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(delayMs)) { [weak self] in
            guard let self = self, self.enabled else { return }
            self.impact.impactOccurred(intensity: intensity)
            self.impact.prepare()
        }
    }

    // Stand-ins for VibrationEffect.Composition.PRIMITIVE_CLICK / _TICK / _QUICK_FALL.
    private static let CLICK = 1
    private static let TICK = 7
    private static let QUICK_FALL = 6

    /** Rough lengths of the Android primitives, so delays count from the end of the previous one. */
    private static let CLICK_MS = 12
    private static let TICK_MS = 5
    private static let QUICK_FALL_MS = 80

    /** A TICK is lighter and crisper than a CLICK at the same scale. */
    private static let TICK_INTENSITY: Float = 0.7
    private static let TICK_SHARPNESS: Float = 0.9
    private static let CLICK_SHARPNESS: Float = 0.6

    private static let TAG = "Haptics"
}
