import Foundation

final class Camera {

    var x: Float = 0
    var targetX: Float = 0
    var y: Float = 0
    var targetY: Float = 0
    var zoom: Float = 1
    var targetZoom: Float = 1

    private(set) var shakeX: Float = 0
    private(set) var shakeY: Float = 0

    private var shakeTime: Float = 0
    private var shakeDuration: Float = 1
    private var shakeMagnitude: Float = 0

    init() {}

    func update(_ dt: Float) {
        x += (targetX - x) * (1 - exp(-3 * dt))
        y += (targetY - y) * (1 - exp(-7 * dt))
        zoom += (targetZoom - zoom) * (1 - exp(-2.5 * dt))

        if shakeTime > 0 {
            shakeTime -= dt
            let m = shakeMagnitude * (shakeTime / shakeDuration).coerceAtLeast(0)
            shakeX = (KRandom.nextFloat() * 2 - 1) * m
            shakeY = (KRandom.nextFloat() * 2 - 1) * m
        } else {
            shakeX = 0
            shakeY = 0
        }
    }

    func shake(_ magnitude: Float, _ duration: Float) {
        let current: Float = shakeTime > 0 ? shakeMagnitude * shakeTime / shakeDuration : 0
        if magnitude < current { return }
        shakeMagnitude = magnitude
        shakeDuration = duration
        shakeTime = duration
    }

    func snap() {
        x = targetX
        y = targetY
        zoom = targetZoom
    }
}
