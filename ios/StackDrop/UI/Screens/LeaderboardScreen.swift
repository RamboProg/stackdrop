import Foundation

/**
 * STACK | TOWER over WEEK | ALL TIME | FRIENDS, a scrolling top 50, and the player's own row pinned
 * below. Tapping someone opens a small card with their bests and ADD FRIEND. Port of
 * `LeaderboardScreen.kt`.
 */
final class LeaderboardScreen: Screen {

    private let game: Game
    private let neon: Neon
    private let widgets: Widgets
    private let avatars: Avatars

    let tapsOnUp = true

    private let modeTabs = [RectF(), RectF()]
    private let periodTabs = [RectF(), RectF(), RectF()]
    private let row = RectF()
    private let pinned = RectF()
    private let emptyPill = RectF()
    private let backButton = RectF()
    private let card = RectF()
    private let addButton = RectF()
    private let fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private let veil = Paint()

    private var scroll: Float = 0

    private var w: Float = 0
    private var h: Float = 0
    private var u: Float = 1
    private var rowH: Float = 0
    private var gap: Float = 0
    private var infoY: Float = 0
    private var listTop: Float = 0
    private var listBottom: Float = 0

    init(_ game: Game, _ neon: Neon, _ widgets: Widgets, _ avatars: Avatars) {
        self.game = game
        self.neon = neon
        self.widgets = widgets
        self.avatars = avatars
    }

    func resize(_ w: Float, _ h: Float, _ u: Float) {
        self.w = w
        self.h = h
        self.u = u
        let modeTop = h * 0.1
        // Taller than they look: the tabs sit close together, so their touch areas can't be widened.
        let tabH = u * 9
        modeTabs[0].set(u * 20, modeTop, u * 49, modeTop + tabH)
        modeTabs[1].set(u * 51, modeTop, u * 80, modeTop + tabH)
        let periodTop = modeTop + tabH + u * 2
        periodTabs[0].set(u * 8, periodTop, u * 33, periodTop + tabH)
        periodTabs[1].set(u * 35, periodTop, u * 65, periodTop + tabH)
        periodTabs[2].set(u * 67, periodTop, u * 92, periodTop + tabH)
        infoY = periodTop + tabH + u * 5
        listTop = infoY + u * 3
        listBottom = h * 0.79
        rowH = min(h * 0.065, u * 12)
        gap = u * 1.2
        pinned.set(u * 7, h * 0.8, u * 93, h * 0.8 + rowH)
        let mid = (listTop + listBottom) / 2
        emptyPill.set(u * 15, mid - u * 5, u * 85, mid + u * 5)
        let bottom = h * 0.88
        backButton.set(u * 30, bottom, u * 70, bottom + u * 11)
        card.set(u * 12, h * 0.32, u * 88, h * 0.32 + u * 52)
        addButton.set(card.left + u * 10, card.bottom - u * 14, card.right - u * 10, card.bottom - u * 4)
    }

    func onEnter() {
        scroll = 0
    }

    func onDrag(_ dy: Float) {
        if game.popover == nil { scroll = (scroll - dy).coerceIn(0, maxScroll()) }
    }

    func onTap(_ x: Float, _ y: Float) -> Bool {
        if game.popover != nil {
            if canAddFriend() && addButton.contains(x, y) {
                game.press(addButton)
                game.addFriendFromPopover()
            } else if !card.contains(x, y) {
                game.closePopover()
            }
            return true
        }
        if backButton.contains(x, y) {
            game.press(backButton)
            game.backToMenu()
        } else if modeTabs[0].contains(x, y) {
            selectMode("stack", modeTabs[0])
        } else if modeTabs[1].contains(x, y) {
            selectMode("tower", modeTabs[1])
        } else if periodTabs[0].contains(x, y) {
            selectTab(.WEEK)
        } else if periodTabs[1].contains(x, y) {
            selectTab(.ALL_TIME)
        } else if periodTabs[2].contains(x, y) {
            selectTab(.FRIENDS)
        } else if pinned.contains(x, y) && game.profile == nil && game.onlineAvailable {
            game.press(pinned)
            game.editName()
        } else if noFriends() && emptyPill.contains(x, y) {
            game.press(emptyPill)
            game.openFriends()
        } else if y >= listTop && y <= listBottom {
            tapRow(y)
        }
        return true
    }

    private func tapRow(_ y: Float) {
        guard let board = game.currentBoard else { return }
        let pos = y - listTop + scroll
        let index = (pos / (rowH + gap)).toInt()
        if index < 0 || index >= board.entries.count || pos - Float(index) * (rowH + gap) > rowH { return }
        game.openPlayer(board.entries[index])
    }

    private func selectMode(_ modeId: String, _ r: RectF) {
        if modeId == game.boardMode { return }
        game.press(r)
        scroll = 0
        game.selectBoard(modeId, game.boardTab)
    }

    private func selectTab(_ t: Game.BoardTab) {
        if t == game.boardTab { return }
        game.press(periodTabs[LeaderboardScreen.ordinal(t)])
        scroll = 0
        game.selectBoard(game.boardMode, t)
    }

    /** Kotlin `BoardTab.ordinal`, spelled out so it does not depend on how the enum is declared. */
    private static func ordinal(_ t: Game.BoardTab) -> Int {
        switch t {
        case .WEEK: return 0
        case .ALL_TIME: return 1
        case .FRIENDS: return 2
        }
    }

    func onBack() -> Bool {
        if game.popover != nil { game.closePopover() } else { game.backToMenu() }
        return true
    }

    private func noFriends() -> Bool {
        game.boardTab == .FRIENDS && game.profile != nil && game.friends?.friends.isEmpty == true
    }

    private func canAddFriend() -> Bool {
        guard let p = game.popover else { return false }
        return game.profile != nil && !game.isFriend(p.uid)
    }

    func draw(_ canvas: Canvas) {
        let theme = game.theme
        let accent = Palette.accent(theme)
        let accent2 = Palette.accent2(theme)
        let text = neon.textColor
        let dim = theme.textDim

        veil.color = theme.panel
        veil.alpha = LeaderboardScreen.VEIL
        canvas.drawRect(0, 0, w, h, veil)

        neon.glowText(canvas, "RANKS", w / 2, h * 0.075, u * 8, text, glow: accent)
        widgets.gems(canvas, game.save.gems)
        widgets.tabs(canvas, modeTabs, LeaderboardScreen.MODE_LABELS, game.boardMode == "stack" ? 0 : 1, accent)
        widgets.tabs(canvas, periodTabs, LeaderboardScreen.PERIOD_LABELS, LeaderboardScreen.ordinal(game.boardTab), accent2)

        if !game.onlineAvailable {
            message(canvas, "Rankings need an internet connection", dim)
            drawBack(canvas, accent)
            return
        }

        let board = game.currentBoard
        neon.text(canvas, info(board), w / 2, infoY, u * 3, dim, alpha: 230)

        if noFriends() {
            widgets.pill(canvas, emptyPill, "ADD FRIENDS TO COMPETE", accent2, highlight: true)
        } else if let board = board {
            if board.entries.isEmpty {
                message(canvas, board.offline ? "You're offline" : "No scores yet. Be the first!", dim)
            } else {
                drawList(canvas, board, accent)
            }
        } else {
            widgets.spinner(canvas, w / 2, (listTop + listBottom) / 2, u * 4, accent, game.time)
        }
        drawPinned(canvas, board, accent, accent2, text, dim)
        drawBack(canvas, accent)
        if let popover = game.popover { drawPopover(canvas, popover, accent, accent2, text, dim) }
    }

    private func info(_ board: BoardSnapshot?) -> String {
        let now = currentTimeMillis()
        let lead: String
        switch game.boardTab {
        case .WEEK: lead = "Resets in \(IsoWeek.countdown(IsoWeek.msUntilReset(now)))"
        case .FRIENDS: lead = "Best scores of all time"
        case .ALL_TIME: lead = ""
        }
        let status: String
        if let board = board {
            if board.offline {
                status = "You're offline, showing saved ranks"
            } else if board.fromCache && board.fetchedAtMs > 0 {
                status = "Updated \(max(1, (now - board.fetchedAtMs) / 60_000)) min ago"
            } else {
                status = ""
            }
        } else {
            status = ""
        }
        if lead.isEmpty { return status }
        if status.isEmpty { return lead }
        return "\(lead) · \(status)"
    }

    private func drawList(_ canvas: Canvas, _ board: BoardSnapshot, _ accent: Int) {
        let me = game.account.uid
        canvas.save()
        canvas.clipRect(0, listTop - u, w, listBottom + u)
        for (i, e) in board.entries.enumerated() {
            let top = listTop + Float(i) * (rowH + gap) - scroll
            if top + rowH < listTop - u || top > listBottom + u { continue }
            row.set(u * 7, top, u * 93, top + rowH)
            drawRow(canvas, e, e.uid == me, accent)
        }
        canvas.restore()
    }

    private func drawRow(_ canvas: Canvas, _ e: BoardEntry, _ mine: Bool, _ accent: Int) {
        let radius = u * 2.5
        neon.panel(canvas, row, radius, 140)
        let medal: Int
        switch e.rank {
        case 1: medal = LeaderboardScreen.GOLD
        case 2: medal = LeaderboardScreen.SILVER
        case 3: medal = LeaderboardScreen.BRONZE
        default: medal = 0
        }
        // The top three get a soft medal behind their rank and a matching hairline; no glow.
        if mine {
            neon.roundRect(canvas, row, radius, accent, u * 0.3, alpha: 220)
        } else if medal != 0 {
            neon.roundRect(canvas, row, radius, medal, u * 0.25, alpha: LeaderboardScreen.MEDAL_EDGE)
        }

        let text = neon.textColor
        let baseline = row.centerY() + u * 1.4
        let rankX = row.left + u * 6
        if medal != 0 {
            fill.color = medal
            fill.alpha = LeaderboardScreen.MEDAL_FILL
            canvas.drawCircle(rankX, row.centerY(), row.height() * 0.3, fill)
            neon.text(canvas, "\(e.rank)", rankX, baseline, u * 3.8, LeaderboardScreen.MEDAL_TEXT, alpha: 255)
        } else {
            neon.text(canvas, "\(e.rank)", rankX, baseline, u * 3.8, text, alpha: 230)
        }
        avatars.draw(canvas, e.avatar, row.left + u * 14, row.centerY(), row.height() * 0.33)
        // Room up to the score column.
        let nameSize = neon.fit(e.name, u * 3.8, row.width() - u * 38)
        neon.text(canvas, e.name, row.left + u * 20, baseline, nameSize, text, alpha: 235, align: .LEFT)
        neon.text(canvas, "\(e.score)", row.right - u * 4, baseline, u * 4.2, text, alpha: 255, align: .RIGHT)
    }

    /** The player's own place, kept visible when their row is not on screen. */
    private func drawPinned(_ canvas: Canvas, _ board: BoardSnapshot?, _ accent: Int, _ accent2: Int, _ text: Int, _ dim: Int) {
        if game.profile == nil {
            widgets.pill(canvas, pinned, "CHOOSE A NAME TO JOIN", accent2, highlight: true)
            return
        }
        guard let board = board, !noFriends() else { return }
        guard let rank = board.myRank, let score = board.myScore else {
            neon.text(canvas, "Play a run to get ranked", w / 2, pinned.centerY() + u * 1.2, u * 3.4, dim, alpha: 230)
            return
        }
        let me = game.account.uid
        let index = board.entries.firstIndex { $0.uid == me } ?? -1
        if index >= 0 {
            let top = listTop + Float(index) * (rowH + gap) - scroll
            if top >= listTop && top + rowH <= listBottom { return }
        }
        neon.panel(canvas, pinned, u * 2.5, 200)
        neon.roundRect(canvas, pinned, u * 2.5, accent, u * 0.3, alpha: 220)
        neon.text(canvas, "You · #\(rank) · \(score)", w / 2, pinned.centerY() + u * 1.4, u * 3.8, text, alpha: 255)
    }

    private func drawPopover(_ canvas: Canvas, _ entry: BoardEntry, _ accent: Int, _ accent2: Int, _ text: Int, _ dim: Int) {
        fill.color = game.theme.panel
        fill.alpha = 150
        canvas.drawRect(0, 0, w, h, fill)
        neon.panel(canvas, card, u * 4, 240)
        neon.roundRect(canvas, card, u * 4, accent, u * 0.35, alpha: 230)

        let cx = card.centerX()
        avatars.draw(canvas, entry.avatar, cx, card.top + u * 11, u * 7)
        neon.glowText(canvas, entry.name, cx, card.top + u * 25, neon.fit(entry.name, u * 5.5, card.width() - u * 10),
                      text, glow: accent)
        let profile = game.popoverProfile
        if profile == nil && game.popoverFailed {
            neon.text(canvas, "Couldn't load their scores", cx, card.top + u * 34, u * 3.6, dim, alpha: 230)
        } else if let profile = profile {
            let stack = profile.bests["stack"] ?? 0
            let tower = profile.bests["tower"] ?? 0
            neon.text(canvas, "STACK  \(stack)     TOWER  \(tower)", cx, card.top + u * 34, u * 3.8, text, alpha: 240)
        } else {
            widgets.spinner(canvas, cx, card.top + u * 33, u * 2.5, accent, game.time)
        }
        if game.isFriend(entry.uid) {
            neon.text(canvas, "Friends", cx, addButton.centerY() + u * 1.2, u * 3.6, dim, alpha: 230)
        } else if canAddFriend() {
            widgets.pill(canvas, addButton, "ADD FRIEND", accent2, highlight: true)
        }
    }

    private func message(_ canvas: Canvas, _ s: String, _ color: Int) {
        neon.text(canvas, s, w / 2, (listTop + listBottom) / 2, u * 3.8, color, alpha: 230)
    }

    private func drawBack(_ canvas: Canvas, _ accent: Int) { widgets.pill(canvas, backButton, "BACK", accent) }

    private func maxScroll() -> Float {
        let n = game.currentBoard?.entries.count ?? 0
        return max(0, Float(n) * (rowH + gap) - gap - (listBottom - listTop))
    }

    private static let VEIL = 170
    private static let MEDAL_FILL = 220
    private static let MEDAL_EDGE = 120
    private static let MEDAL_TEXT = 0xFF2A2420
    private static let GOLD = 0xFFE8C872
    private static let SILVER = 0xFFC8CDD6
    private static let BRONZE = 0xFFD4A07A
    private static let MODE_LABELS = ["STACK", "TOWER"]
    private static let PERIOD_LABELS = ["WEEK", "ALL TIME", "FRIENDS"]
}
