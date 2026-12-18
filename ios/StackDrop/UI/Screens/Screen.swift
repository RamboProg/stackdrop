import Foundation

/** One full-screen canvas page. All calls happen on the main thread. Port of `Screen.kt`. */
protocol Screen: AnyObject {
    /** List screens scroll on drag, so their taps fire on release instead of on press. */
    var tapsOnUp: Bool { get }

    func resize(_ w: Float, _ h: Float, _ u: Float)

    /** Called each time the game switches to this screen. */
    func onEnter()
    func update(_ dt: Float)
    func draw(_ canvas: Canvas)
    func onTap(_ x: Float, _ y: Float) -> Bool
    func onDrag(_ dy: Float)

    /** Returns true when the screen handled back itself. */
    func onBack() -> Bool
}

extension Screen {
    var tapsOnUp: Bool { false }
    func onEnter() {}
    func update(_ dt: Float) {}
    func onDrag(_ dy: Float) {}
}
