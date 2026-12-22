import QuartzCore
import UIKit

/**
 * The single full-screen view the whole game draws into. Port of `GameView.kt` (a SurfaceView with
 * a render thread on Android).
 *
 * Coordinates are "game px": one UIKit point is `DisplayMetrics.density` game px, and the view's
 * backing store uses the same scale, so one game px is one backing pixel. A CADisplayLink ticks
 * [GameLoop] at 60 Hz on the main thread and asks for a redraw; `draw(_:)` renders the frame.
 */
final class GameView: UIView {

    private let game: Game
    private var loop: GameLoop?
    private var displayLink: CADisplayLink?

    /** Size last given to the game, in game px, so repeated layouts don't resend the same size. */
    private var gameWidth = 0
    private var gameHeight = 0

    /** The finger that started the gesture; drags follow it alone, so a second finger can't make lists jump. */
    private var activeTouch: UITouch?

    /** Every finger currently down on the view, to tell the first finger from extra ones. */
    private var downTouches = Set<UITouch>()

    init(_ bridge: PlatformBridge, _ online: OnlineApi) {
        // Capped at 2x: a 3x backing store triples the pixels to fill on the CPU for little gain.
        DisplayMetrics.density = Float(min(UIScreen.main.scale, 2))
        game = Game(bridge, online)
        super.init(frame: .zero)
        contentScaleFactor = CGFloat(DisplayMetrics.density)
        isOpaque = true
        isMultipleTouchEnabled = true
        backgroundColor = .black

        // iOS has no Back button; a swipe in from the left edge stands in for it.
        let edge = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(onEdgeSwipe(_:)))
        edge.edges = .left
        addGestureRecognizer(edge)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("GameView is created in code only")
    }

    deinit {
        displayLink?.invalidate()
    }

    private var density: Float { DisplayMetrics.density }

    // MARK: - Size and insets

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // UIKit may reset the scale when the view joins a window; keep the backing store in game px.
        contentScaleFactor = CGFloat(DisplayMetrics.density)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = (Float(bounds.width) * density).toInt()
        let h = (Float(bounds.height) * density).toInt()
        if w <= 0 || h <= 0 { return }
        if loop == nil {
            // Nothing is ticking yet, so the game can be sized directly before it starts.
            gameWidth = w
            gameHeight = h
            game.resize(w, h)
            postTopInset()
            startLoop()
        } else if w != gameWidth || h != gameHeight {
            // The game applies the new size before its next update.
            gameWidth = w
            gameHeight = h
            game.post(.Resize(width: w, height: h))
        }
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        postTopInset()
    }

    /** Android used the display cutout; iOS uses the top safe area (notch, Dynamic Island, status bar). */
    private func postTopInset() {
        game.post(.TopInset(px: (Float(safeAreaInsets.top) * density).toInt()))
    }

    // MARK: - Frames

    private func startLoop() {
        let l = GameLoop(game)
        l.start()
        loop = l
        let link = CADisplayLink(target: DisplayLinkTarget(self), selector: #selector(DisplayLinkTarget.onFrame(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    /** One display refresh: run the owed fixed updates, then redraw. */
    fileprivate func onDisplayFrame() {
        loop?.tick()
        runScreenshotDemo()
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let scale = contentScaleFactor
        // The context is in points; undo the point scale so one unit is one backing pixel (one game px).
        ctx.scaleBy(x: 1 / scale, y: 1 / scale)
        let w = (Float(bounds.width) * density).toInt()
        let h = (Float(bounds.height) * density).toInt()
        let canvas = Canvas(ctx, width: w, height: h, baseScale: scale, baseYDown: true)
        game.render(canvas)
    }

    // MARK: - Touches

    // UITouch phases map onto the Android MotionEvent actions GameView.kt handled:
    // first finger down = ACTION_DOWN, more fingers = ACTION_POINTER_DOWN, the active finger
    // lifting while others stay = ACTION_POINTER_UP, the last finger lifting = ACTION_UP.

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = point(t)
            if downTouches.isEmpty {
                activeTouch = t
                game.onTouch(TouchQueue.DOWN, p.x, p.y)
            } else {
                game.onTouch(TouchQueue.EXTRA_DOWN, p.x, p.y)
            }
            downTouches.insert(t)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let a = activeTouch, touches.contains(a) else { return }
        let p = point(a)
        game.onTouch(TouchQueue.MOVE, p.x, p.y)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        downTouches.subtract(touches)
        guard let a = activeTouch, touches.contains(a) else {
            if downTouches.isEmpty { activeTouch = nil }
            return
        }
        let p = point(a)
        if downTouches.isEmpty {
            game.onTouch(TouchQueue.UP, p.x, p.y)
        } else {
            // The dragging finger lifted while another stays down: end the drag there.
            game.onTouch(TouchQueue.CANCEL, p.x, p.y)
        }
        activeTouch = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        downTouches.subtract(touches)
        if let t = activeTouch ?? touches.first {
            let p = point(t)
            game.onTouch(TouchQueue.CANCEL, p.x, p.y)
        }
        activeTouch = nil
    }

    private func point(_ t: UITouch) -> (x: Float, y: Float) {
        let loc = t.location(in: self)
        return (Float(loc.x) * density, Float(loc.y) * density)
    }

    @objc private func onEdgeSwipe(_ g: UIScreenEdgePanGestureRecognizer) {
        // `.ended` is `.recognized` for continuous gestures: the swipe was completed.
        if g.state == .ended { game.post(.Back) }
    }

    // MARK: - Lifecycle

    func post(_ event: GameEvent) { game.post(event) }

    func onResumeGame() { game.onResume() }

    func onPauseGame() { game.onPause() }

    /** Stops the frame clock before releasing sound, so nothing plays on released players. */
    func release() {
        displayLink?.invalidate()
        displayLink = nil
        loop?.stopLoop()
        loop = nil
        game.release()
    }

    // MARK: - CI screenshot demo

    // For CI only: with the launch argument `-SDScreenshotDemo YES`, the app plays itself so the
    // simulator screenshots show gameplay. After the splash and about 4 s on the menu it starts a
    // Stack run and taps the middle of the screen about every 0.9 s. Without that argument (every
    // real launch) `screenshotDemo` is false and nothing here runs.
    private let screenshotDemo = UserDefaults.standard.bool(forKey: "SDScreenshotDemo")
    private var demoStarted = false
    private var demoMenuTime: Float = 0
    private var demoTapIn: Float = 0
    private var demoClock: Float = 0
    private var demoOverTime: Float = 0

    private func runScreenshotDemo() {
        if !screenshotDemo { return }
        let dt = game.time - demoClock
        demoClock = game.time
        if !demoStarted {
            if game.state != .MENU || game.splashActive { return }
            demoMenuTime += dt
            if demoMenuTime < 4 { return }
            demoStarted = true
            if let stack = game.modes.first(where: { $0.id == "stack" }) { game.startMode(stack) }
            demoTapIn = 0.9
            return
        }
        if game.state == .GAME_OVER {
            // Start over after a short look at the results, so later screenshots show play too.
            demoOverTime += dt
            if demoOverTime < 2.5 { return }
            demoOverTime = 0
            if let stack = game.modes.first(where: { $0.id == "stack" }) { game.startMode(stack) }
            demoTapIn = 0.9
            return
        }
        if game.state != .PLAYING { return }
        demoTapIn -= dt
        if demoTapIn > 0 { return }
        demoTapIn = 0.9
        let x = Float(gameWidth) / 2
        let y = Float(gameHeight) / 2
        game.onTouch(TouchQueue.DOWN, x, y)
        game.onTouch(TouchQueue.UP, x, y)
    }
}

/**
 * CADisplayLink retains its target, so it points at this small object, which holds the view
 * weakly. The view's deinit or release() invalidates the link.
 */
private final class DisplayLinkTarget: NSObject {
    weak var view: GameView?

    init(_ view: GameView) {
        self.view = view
    }

    @objc func onFrame(_ link: CADisplayLink) {
        view?.onDisplayFrame()
    }
}
