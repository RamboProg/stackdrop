import Foundation

// Small helpers so Kotlin code from the Android app translates line for line.
// See ios/PORTING.md for the full conventions.

// MARK: - Ranges and clamping

extension Comparable {
    /** Kotlin `coerceIn(min, max)`. */
    @inlinable func coerceIn(_ lo: Self, _ hi: Self) -> Self { self < lo ? lo : (self > hi ? hi : self) }

    /** Kotlin `coerceAtLeast(min)`. */
    @inlinable func coerceAtLeast(_ lo: Self) -> Self { self < lo ? lo : self }

    /** Kotlin `coerceAtMost(max)`. */
    @inlinable func coerceAtMost(_ hi: Self) -> Self { self > hi ? hi : self }
}

// MARK: - Number conversions with Kotlin semantics

extension Float {
    /** Kotlin `Float.toInt()`: truncates toward zero, NaN becomes 0, infinities clamp. Never traps. */
    @inlinable func toInt() -> Int {
        if isNaN { return 0 }
        if self >= Float(Int.max) { return Int.max }
        if self <= Float(Int.min) { return Int.min }
        return Int(self)
    }

    /** Kotlin `roundToInt()`: rounds half up (toward positive infinity). */
    @inlinable func roundToInt() -> Int { (self + 0.5).rounded(.down).toInt() }

    @inlinable func toDouble() -> Double { Double(self) }
    @inlinable func toFloat() -> Float { self }

    /** Kotlin `x.pow(n)`. */
    @inlinable func pow(_ n: Float) -> Float { Foundation.pow(self, n) }
    @inlinable func pow(_ n: Int) -> Float { Foundation.pow(self, Float(n)) }

    /** Kotlin `sign`. */
    @inlinable var signF: Float { self > 0 ? 1 : (self < 0 ? -1 : 0) }
}

extension Double {
    /** Kotlin `Double.toInt()`: truncates, NaN becomes 0, never traps. */
    @inlinable func toInt() -> Int {
        if isNaN { return 0 }
        if self >= Double(Int.max) { return Int.max }
        if self <= Double(Int.min) { return Int.min }
        return Int(self)
    }

    @inlinable func roundToInt() -> Int { (self + 0.5).rounded(.down).toInt() }
    @inlinable func toFloat() -> Float { Float(self) }
    @inlinable func toLong() -> Int { toInt() }
    @inlinable func pow(_ n: Double) -> Double { Foundation.pow(self, n) }
}

extension Int {
    @inlinable func toFloat() -> Float { Float(self) }
    @inlinable func toDouble() -> Double { Double(self) }
    @inlinable func toInt() -> Int { self }
    @inlinable func toLong() -> Int { self }
}

/** Kotlin `%` on floats (sign follows the dividend, like Kotlin and Java). */
@inlinable func % (lhs: Float, rhs: Float) -> Float { lhs.truncatingRemainder(dividingBy: rhs) }
@inlinable func % (lhs: Double, rhs: Double) -> Double { lhs.truncatingRemainder(dividingBy: rhs) }
@inlinable func %= (lhs: inout Float, rhs: Float) { lhs = lhs % rhs }

/** Kotlin `Math.toDegrees` / `Math.toRadians`. */
@inlinable func toDegrees(_ radians: Double) -> Double { radians * 180.0 / Double.pi }
@inlinable func toRadians(_ degrees: Double) -> Double { degrees * Double.pi / 180.0 }

/** Kotlin `PI` as a Double (`kotlin.math.PI`). */
let PI: Double = Double.pi

// MARK: - Collections

extension Array {
    /** Kotlin `lastIndex`. */
    @inlinable var lastIndex: Int { count - 1 }

    /** Kotlin `getOrNull(i)`. */
    @inlinable func getOrNull(_ i: Int) -> Element? { i >= 0 && i < count ? self[i] : nil }
}

// MARK: - Time

/** Kotlin `System.currentTimeMillis()`. */
@inlinable func currentTimeMillis() -> Int { Int((Date().timeIntervalSince1970 * 1000.0).rounded(.down)) }

/** Kotlin `System.nanoTime()`: monotonic. */
@inlinable func nanoTime() -> Int { Int(DispatchTime.now().uptimeNanoseconds) }

// MARK: - Random

/**
 * Kotlin's `kotlin.random.Random`. Seeded instances use the same XorWow generator as Kotlin, so
 * seeded scenery (stars, ridges, skylines) comes out exactly as on Android. `KRandom.nextFloat()`
 * and friends on the type itself use an unseeded shared instance, like Kotlin's `Random.Default`.
 */
final class KRandom {
    private var x: Int32
    private var y: Int32
    private var z: Int32
    private var w: Int32
    private var v: Int32
    private var addend: Int32

    /** Kotlin `Random(seed: Int)`. */
    convenience init(_ seed: Int) {
        let s = Int32(truncatingIfNeeded: seed)
        self.init(seed1: s, seed2: s >> 31)
    }

    /** Kotlin `Random(seed: Long)`. */
    convenience init(long seed: Int) {
        self.init(seed1: Int32(truncatingIfNeeded: seed), seed2: Int32(truncatingIfNeeded: seed >> 32))
    }

    private init(seed1: Int32, seed2: Int32) {
        x = seed1
        y = seed2
        z = 0
        w = 0
        v = ~seed1
        addend = (seed1 << 10) ^ Int32(bitPattern: UInt32(bitPattern: seed2) >> 4)
        for _ in 0..<64 { _ = nextInt() }
    }

    func nextInt() -> Int {
        Int(next32())
    }

    private func next32() -> Int32 {
        var t = x
        t = t ^ Int32(bitPattern: UInt32(bitPattern: t) >> 2)
        x = y
        y = z
        z = w
        let v0 = v
        w = v0
        t = (t ^ (t << 1)) ^ v0 ^ (v0 << 4)
        v = t
        addend = addend &+ 362437
        return t &+ addend
    }

    private func nextBits(_ bitCount: Int) -> Int32 {
        let r = next32()
        // takeUpperBits: (this ushr (32 - bitCount)) and (-bitCount shr 31)
        let shifted = Int32(bitPattern: UInt32(bitPattern: r) >> UInt32(32 - bitCount))
        let mask = Int32(truncatingIfNeeded: -bitCount) >> 31
        return shifted & mask
    }

    func nextFloat() -> Float { Float(nextBits(24)) / Float(1 << 24) }

    func nextDouble() -> Double {
        let hi = Int64(nextBits(26))
        let lo = Int64(nextBits(27))
        return Double((hi << 27) + lo) / Double(Int64(1) << 53)
    }

    func nextBoolean() -> Bool { nextBits(1) != 0 }

    /** Kotlin `nextInt(until)`: 0 ..< until. */
    func nextInt(_ until: Int) -> Int { nextInt(0, until) }

    /** Kotlin `nextInt(from, until)`. */
    func nextInt(_ from: Int, _ until: Int) -> Int {
        precondition(until > from, "Random range is empty: [\(from), \(until))")
        let n = Int32(truncatingIfNeeded: until - from)
        if n > 0 || n == Int32.min {
            let rnd: Int32
            if n & -n == n {
                let bitCount = 31 - n.leadingZeroBitCount
                rnd = nextBits(bitCount)
            } else {
                var bits: Int32
                var value: Int32
                repeat {
                    bits = Int32(bitPattern: UInt32(bitPattern: next32()) >> 1)
                    value = bits % n
                } while bits &- value &+ (n &- 1) < 0
                rnd = value
            }
            return from + Int(rnd)
        }
        while true {
            let r = nextInt()
            if r >= from && r < until { return r }
        }
    }

    /** Kotlin `nextFloat(until)` is not used; the shared default mirrors `Random.Default`. */
    static let shared = KRandom(long: Int(truncatingIfNeeded: UInt64.random(in: 0...UInt64.max)))

    static func nextFloat() -> Float { shared.nextFloat() }
    static func nextDouble() -> Double { shared.nextDouble() }
    static func nextInt(_ until: Int) -> Int { shared.nextInt(until) }
    static func nextInt(_ from: Int, _ until: Int) -> Int { shared.nextInt(from, until) }
    static func nextBoolean() -> Bool { shared.nextBoolean() }
}

// MARK: - Logging

/** Android `Log.w`/`Log.d` stand-in. */
enum Log {
    static func d(_ tag: String, _ msg: String) {
        #if DEBUG
        print("D/\(tag): \(msg)")
        #endif
    }

    static func i(_ tag: String, _ msg: String) { print("I/\(tag): \(msg)") }

    static func w(_ tag: String, _ msg: String, _ error: Error? = nil) {
        print("W/\(tag): \(msg)\(error.map { " (\($0))" } ?? "")")
    }

    static func e(_ tag: String, _ msg: String, _ error: Error? = nil) {
        print("E/\(tag): \(msg)\(error.map { " (\($0))" } ?? "")")
    }
}
