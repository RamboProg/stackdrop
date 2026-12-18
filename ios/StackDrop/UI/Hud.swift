import Foundation

/** Routes drawing and input to the active screen, and owns the feedback every screen shares. */
final class Hud {

    private let game: Game
    private let neon: Neon

    let widgets: Widgets
    private let avatars: Avatars

    private let menu: MenuScreen
    private let profile: ProfileScreen
    private let leaderboard: LeaderboardScreen
    private let friendsScreen: FriendsScreen
    private let themes: ThemesScreen

    /** Set right after the other screens: it needs this Hud, which Swift only hands out once the rest is initialized. */
    private var playing: PlayingScreen!
    private let gameOver: GameOverScreen
    private let settings: SettingsScreen
    private var screens: [Screen] = []

    private(set) var scorePop: Float = 0
    private(set) var comboLabel = ""
    private(set) var comboTime: Float = 0
    private var banner = ""
    private var bannerTime: Float = 0

    private var ready = false

    var tapsOnUp: Bool { screen()?.tapsOnUp == true }

    private var width = 0
    private var height = 0

    init(_ game: Game, _ neon: Neon) {
        self.game = game
        self.neon = neon
        let widgets = Widgets(neon)
        self.widgets = widgets
        let avatars = Avatars()
        self.avatars = avatars

        menu = MenuScreen(game, neon, widgets, avatars)
        profile = ProfileScreen(game, neon, widgets, avatars)
        leaderboard = LeaderboardScreen(game, neon, widgets, avatars)
        friendsScreen = FriendsScreen(game, neon, widgets, avatars)
        themes = ThemesScreen(game, neon, widgets)
        gameOver = GameOverScreen(game, neon, widgets)
        settings = SettingsScreen(game, neon, widgets)

        let playing = PlayingScreen(game, self, neon, widgets)
        self.playing = playing
        screens = [menu, themes, playing, gameOver, settings, profile, leaderboard, friendsScreen]
    }

    /** Lays the screens out again with the top controls below a camera cutout of [px]. */
    func setTopInset(_ px: Float) {
        if widgets.topInset == px { return }
        widgets.topInset = px
        if width > 0 { resize(width, height) }
    }

    func resize(_ width: Int, _ height: Int) {
        self.width = width
        self.height = height
        let w = Float(width)
        let h = Float(height)
        let u = w / 100
        neon.u = u
        widgets.resize(w, h, u)
        for s in screens { s.resize(w, h, u) }
        ready = w > 0
    }

    func press(_ r: RectF) { widgets.press(r) }

    func onScore() {
        scorePop = 1
    }

    func showCombo(_ label: String) {
        comboLabel = label
        comboTime = Hud.COMBO_TIME
    }

    func showBanner(_ message: String) {
        banner = message
        bannerTime = Hud.BANNER_TIME
    }

    /** The game just switched state. */
    func onEnter() {
        screen()?.onEnter()
    }

    func onTap(_ x: Float, _ y: Float) {
        _ = screen()?.onTap(x, y)
    }

    func onDrag(_ dy: Float) {
        screen()?.onDrag(dy)
    }

    /** Returns false when no screen handled back, so the game falls back to the menu. */
    func onBack() -> Bool { screen()?.onBack() ?? false }

    func update(_ dt: Float) {
        scorePop = max(0, scorePop - dt * 4)
        comboTime = max(0, comboTime - dt)
        bannerTime = max(0, bannerTime - dt)
        widgets.update(dt)
        screen()?.update(dt)
    }

    func draw(_ canvas: Canvas) {
        if !ready { return }
        screen()?.draw(canvas)
        if bannerTime > 0 { widgets.banner(canvas, banner, bannerTime / 0.4, Palette.accent(game.theme)) }
    }

    private func screen() -> Screen? {
        switch game.state {
        case .MENU: return menu
        case .THEMES: return themes
        case .PLAYING: return playing
        case .GAME_OVER: return gameOver
        case .SETTINGS: return settings
        case .PROFILE: return profile
        case .LEADERBOARD: return leaderboard
        case .FRIENDS: return friendsScreen
        }
    }

    static let COMBO_TIME: Float = 1
    private static let BANNER_TIME: Float = 2.5
}
