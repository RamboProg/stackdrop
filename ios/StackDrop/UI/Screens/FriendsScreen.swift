import Foundation

/** Friend count, ADD by code, MY CODE to share, incoming requests, and the friends list. Port of `FriendsScreen.kt`. */
final class FriendsScreen: Screen {

    private enum Item {
        case Header(title: String)
        case Request(request: FriendRequest)
        case Person(friend: Friend)
    }

    private let game: Game
    private let neon: Neon
    private let widgets: Widgets
    private let avatars: Avatars

    let tapsOnUp = true

    private let addButton = RectF()
    private let codeButton = RectF()
    private let namePill = RectF()
    private let backButton = RectF()
    private let row = RectF()
    private let veil = Paint()

    private var items: [Item] = []
    /**
     * The snapshot [items] was built from. Kotlin compares by identity; snapshots are structs here,
     * so an equal snapshot counts as the same one (rebuilding it would give the same list).
     */
    private var builtFor: FriendsSnapshot? = nil
    private var scroll: Float = 0

    private var w: Float = 0
    private var h: Float = 0
    private var u: Float = 1
    private var rowH: Float = 0
    private var gap: Float = 0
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
        let top = h * 0.12
        addButton.set(u * 8, top, u * 40, top + u * 9)
        codeButton.set(u * 43, top, u * 92, top + u * 9)
        let mid = h * 0.45
        namePill.set(u * 15, mid - u * 5, u * 85, mid + u * 5)
        listTop = top + u * 14
        listBottom = h * 0.85
        rowH = min(h * 0.065, u * 12)
        gap = u * 1.2
        let bottom = h * 0.88
        backButton.set(u * 30, bottom, u * 70, bottom + u * 11)
    }

    func onEnter() {
        scroll = 0
    }

    func onDrag(_ dy: Float) {
        scroll = (scroll - dy).coerceIn(0, maxScroll())
    }

    func onBack() -> Bool {
        game.backToMenu()
        return true
    }

    func onTap(_ x: Float, _ y: Float) -> Bool {
        let profile = game.profile
        let inList = y >= listTop && y <= listBottom
        if backButton.contains(x, y) {
            game.press(backButton)
            game.backToMenu()
        } else if !game.onlineAvailable {
            // Nothing to tap while offline.
        } else if profile == nil {
            if namePill.contains(x, y) {
                game.press(namePill)
                game.editName()
            }
        } else if widgets.hit(addButton, x, y) {
            game.press(addButton)
            game.promptFriendCode()
        } else if widgets.hit(codeButton, x, y) {
            game.press(codeButton)
            game.shareFriendCode()
        } else if game.friends == nil && game.friendsFailed {
            if inList { game.retryFriends() }
        } else if inList {
            tapItem(x, y)
        }
        return true
    }

    private func tapItem(_ x: Float, _ y: Float) {
        let pos = y - listTop + scroll
        let index = (pos / (rowH + gap)).toInt()
        if index < 0 || index >= items.count || pos - Float(index) * (rowH + gap) > rowH { return }
        switch items[index] {
        case .Request(let request):
            // The two round buttons sit at the right end of the row.
            if x > acceptX() - u * 5 && x < acceptX() + u * 5 {
                game.respondToRequest(request, true)
            } else if x > declineX() - u * 5 {
                game.respondToRequest(request, false)
            }
        case .Person(let friend):
            game.confirmRemoveFriend(friend)
        case .Header:
            break
        }
    }

    private func acceptX() -> Float { u * 93 - u * 17 }
    private func declineX() -> Float { u * 93 - u * 6.5 }

    func draw(_ canvas: Canvas) {
        let theme = game.theme
        let accent = Palette.accent(theme)
        let accent2 = Palette.accent2(theme)
        let text = neon.textColor
        let dim = theme.textDim

        veil.color = theme.panel
        veil.alpha = FriendsScreen.VEIL
        canvas.drawRect(0, 0, w, h, veil)

        let snapshot = game.friends
        let count = snapshot?.friends.count ?? 0
        neon.glowText(canvas, "FRIENDS  \(count)/\(FriendsScreen.MAX)", w / 2, h * 0.08, u * 7, text, glow: accent)
        widgets.pill(canvas, backButton, "BACK", accent)

        if !game.onlineAvailable {
            centered(canvas, "Friends need an internet connection", dim)
        } else if let profile = game.profile {
            widgets.pill(canvas, addButton, "ADD", accent2, highlight: true)
            widgets.pill(canvas, codeButton, "MY CODE  \(profile.displayCode)", accent)
            if let snapshot = snapshot {
                rebuild(snapshot)
                if items.isEmpty {
                    centered(canvas, "Add friends by code to compete with them", dim)
                } else {
                    drawItems(canvas, accent, accent2, text, dim)
                }
            } else if game.friendsFailed {
                centered(canvas, "Couldn't load your friends. Tap to try again", dim)
            } else {
                widgets.spinner(canvas, w / 2, (listTop + listBottom) / 2, u * 4, accent, game.time)
            }
        } else {
            neon.text(canvas, "Choose a name to add friends", w / 2, namePill.top - u * 5, u * 3.6, dim, alpha: 230)
            widgets.pill(canvas, namePill, "CHOOSE A NAME", accent2, highlight: true)
        }
    }

    private func rebuild(_ snapshot: FriendsSnapshot) {
        if snapshot == builtFor { return }
        builtFor = snapshot
        var list: [Item] = []
        if !snapshot.incoming.isEmpty {
            list.append(.Header(title: "REQUESTS"))
            list.append(contentsOf: snapshot.incoming.map { Item.Request(request: $0) })
        }
        if !snapshot.friends.isEmpty {
            list.append(.Header(title: "FRIENDS"))
            list.append(contentsOf: snapshot.friends.map { Item.Person(friend: $0) })
        }
        items = list
        scroll = scroll.coerceIn(0, maxScroll())
    }

    private func drawItems(_ canvas: Canvas, _ accent: Int, _ accent2: Int, _ text: Int, _ dim: Int) {
        canvas.save()
        canvas.clipRect(0, listTop - u, w, listBottom + u)
        for (i, item) in items.enumerated() {
            let top = listTop + Float(i) * (rowH + gap) - scroll
            if top + rowH < listTop - u || top > listBottom + u { continue }
            row.set(u * 7, top, u * 93, top + rowH)
            let baseline = row.centerY() + u * 1.4
            switch item {
            case .Header(let title):
                neon.text(canvas, title, row.left + u * 2, baseline, u * 3.4, dim, alpha: 230, align: .LEFT)
            case .Request(let request):
                neon.panel(canvas, row, u * 2.5, 140)
                neon.roundRect(canvas, row, u * 2.5, accent2, u * 0.3, alpha: 160)
                let nameSize = neon.fit(request.fromName, u * 3.8, acceptX() - u * 6 - (row.left + u * 5))
                neon.text(canvas, request.fromName, row.left + u * 5, baseline, nameSize, text, alpha: 240, align: .LEFT)
                check(canvas, acceptX(), row.centerY(), accent)
                cross(canvas, declineX(), row.centerY(), dim)
            case .Person(let f):
                neon.panel(canvas, row, u * 2.5, 140)
                avatars.draw(canvas, f.avatar, row.left + u * 6, row.centerY(), row.height() * 0.33)
                // Room up to the scores on the right.
                let nameSize = neon.fit(f.name, u * 3.8, row.width() - u * 46)
                neon.text(canvas, f.name, row.left + u * 12, baseline, nameSize, text, alpha: 240, align: .LEFT)
                neon.text(canvas, "S \(f.bestStack) · T \(f.bestTower)", row.right - u * 4, baseline, u * 3.4,
                          dim, alpha: 230, align: .RIGHT)
            }
        }
        canvas.restore()
    }

    private func check(_ canvas: Canvas, _ cx: Float, _ cy: Float, _ color: Int) {
        let r = u * 2.2
        neon.line(canvas, cx - r, cy, cx - r * 0.3, cy + r * 0.7, color, u * 0.5, alpha: 240)
        neon.line(canvas, cx - r * 0.3, cy + r * 0.7, cx + r, cy - r * 0.7, color, u * 0.5, alpha: 240)
    }

    private func cross(_ canvas: Canvas, _ cx: Float, _ cy: Float, _ color: Int) {
        let r = u * 1.8
        neon.line(canvas, cx - r, cy - r, cx + r, cy + r, color, u * 0.45, alpha: 230)
        neon.line(canvas, cx - r, cy + r, cx + r, cy - r, color, u * 0.45, alpha: 230)
    }

    private func centered(_ canvas: Canvas, _ s: String, _ color: Int) {
        neon.text(canvas, s, w / 2, (listTop + listBottom) / 2, u * 3.6, color, alpha: 230)
    }

    private func maxScroll() -> Float { max(0, Float(items.count) * (rowH + gap) - gap - (listBottom - listTop)) }

    private static let VEIL = 170
    private static let MAX = 100
}
