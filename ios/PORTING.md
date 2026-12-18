# Porting Stack Drop to iOS

The iOS app is a file-by-file Swift port of the Android app in `app/src/main/java/com/stackdrop/game/`.
Every frame and every screen is drawn with the Android Canvas API on Android. On iOS the same code
runs on a small copy of that API (`StackDrop/Graphics/`) built on Core Graphics, so drawing code
translates line for line.

**The Android app is the source of truth.** Port behaviour exactly: same constants, same math, same
order of operations, same comments (adapted where a platform detail changed). Don't redesign, don't
"improve", don't drop features.

## Layout

| Kotlin (`app/src/main/java/com/stackdrop/game/`) | Swift (`ios/StackDrop/`) |
|---|---|
| `MainActivity.kt` | `App/AppDelegate.swift`, `App/SceneDelegate.swift`, `App/GameViewController.swift` |
| `game/*.kt` | `Game/*.swift` |
| `game/tower/*.kt` | `Game/Tower/*.swift` |
| `game/scenery/*.kt` | `Game/Scenery/*.swift` |
| `ui/*.kt` | `UI/*.swift` |
| `ui/screens/*.kt` | `UI/Screens/*.swift` |
| `data/*.kt` | `Data/*.swift` |
| `audio/*.kt` | `Audio/*.swift` |
| `online/*.kt` | `Online/*.swift` |
| `platform/*.kt` | `Platform/*.swift` (`ActivityBridge.kt` becomes `IOSBridge.swift`) |
| `ads/*.kt` | `Ads/*.swift` |
| `billing/BillingManager.kt` | `Billing/BillingManager.swift` (StoreKit 2) |
| `app/src/test/.../XTest.kt` | `ios/StackDropTests/XTests.swift` (XCTest) |

One Swift file per Kotlin file, same base name. Resources: `Resources/Sounds/*.wav` (from
`res/raw`), `Resources/Fonts/Fredoka.ttf`, `Resources/Assets.xcassets` (icons).

Already written (Phase 0), don't rewrite: `Compat/Kotlin.swift`, everything in `Graphics/`,
`Game/GameEvent.swift`, `Game/GameMode.swift` (with `RunStats`, `ModeHost`, `perfectPitch`),
`Game/Block.swift`, `UI/Screens/Screen.swift`, `Platform/PlatformBridge.swift`,
`Online/OnlineApi.swift`, `Online/OnlineState.swift`, `App/BuildConfig.swift`.

## Naming: keep every name

Workers port different files at the same time without seeing each other's output. Code fits
together only because **every type, property, method, constant and enum case keeps its exact
Kotlin name**, including capitalisation (`GameEvent.TextEntered`, `RewardPlacement.DOUBLE_GEMS`,
`Scenery.SYNTH_GRID`, `SoundManager.PERFECT`, `Neon.GEM`). Swift style rules lose to this.

- A Kotlin property stays a property (stored or computed `var`/`let`); a Kotlin function stays a
  function, even with no arguments. `game.save.premium` and `game.canRevive()` read the same in Swift.
- `companion object` members become `static` members of the same type: `Game.RESTART_DELAY`.
  `const val`/`val` becomes `static let`.
- `object Foo` becomes `enum Foo` with `static` members (`ColorMath.mix(...)`, `Palette.hsv(...)`).
- File-level `private val`/`private fun` become file-level `private let`/`private func`.
- `enum class` becomes a Swift `enum` with the same case names. Add `: Int` raw values in
  declaration order when Kotlin uses `.ordinal` (then `.ordinal` is `.rawValue`), and
  `CaseIterable` when Kotlin uses `values()`/`entries` (then `allCases`). Kotlin `.name` becomes
  `"\(x)"` or a `String` raw value.
- `sealed class` becomes an `enum` with associated values.
- `data class` becomes a `struct` with the same field names and Swift's memberwise init (all
  labels), plus `Equatable`. **Exception:** when Kotlin compares instances with `===`/`!==`, keeps
  them as shared mutable state, or mutates a field (`var`) of an instance held elsewhere, use a
  `final class` with an explicit memberwise init (all labels). `Theme` is a `final class`.
- Other `class`es become `final class`. `interface` becomes `protocol` (`: AnyObject`).

## Function and constructor labels

One strict rule, so call sites written by different workers match:

- **Parameters without a default value have no label** (`_ name: Type`).
- **Parameters with a default value in Kotlin keep their Kotlin name as the label** and the same
  default: `fun text(canvas, s, x, y, size, color, alpha: Int = 255, align: Paint.Align = CENTER)`
  becomes `func text(_ canvas: Canvas, _ s: String, _ x: Float, _ y: Float, _ size: Float,
  _ color: Int, alpha: Int = 255, align: Paint.Align = .CENTER)`. Call sites that passed a
  defaulted argument positionally in Kotlin must name it in Swift: `text(c, s, x, y, size, CYAN, alpha: 150)`.
- Class constructors (`init`) follow the same rule. Structs from data classes use memberwise
  labels (all labelled).
- Android `Context`, `AssetManager` and `Activity` constructor parameters are dropped:
  `SaveData(context)` is `SaveData()`, `Game(context, bridge, online)` is `Game(bridge, online)`,
  `SoundManager(context)` is `SoundManager()`, `Haptics(context)` is `Haptics()`,
  `StudioSplash(assets)` is `StudioSplash()`, `OnlineServices(context)` is `OnlineServices()`,
  `GameView(context, bridge, online)` is `GameView(bridge, online)`.
- `vararg x: T` becomes `_ x: T...`.

## Types

| Kotlin | Swift |
|---|---|
| `Int`, `Long` | `Int` (64-bit). Timestamps in ms are `Int`. |
| `Float` | `Float` (keep floats; don't switch to `CGFloat`/`Double`) |
| `Double` | `Double` |
| color `Int` (`0xFFRRGGBB.toInt()`) | `Int` holding `0xAARRGGBB`, never negative: write `0xFF4FE3FF` |
| `IntArray(n)` / `FloatArray(n)` | `[Int](repeating: 0, count: n)` / `[Float](repeating: 0, count: n)` |
| `List`/`MutableList`/`ArrayList` | `[T]` (value type: if Kotlin mutates a list through a second reference, use `inout` or a class) |
| `Map`/`Set` | `[K: V]` / `Set<T>` |
| `String?` etc. | Optionals |
| `lateinit var` | `var x: T!` |
| `by lazy` | `lazy var` |
| `(A) -> Unit` | `(A) -> Void` |
| `Regex` | `NSRegularExpression` |
| `UUID.randomUUID().toString()` | `UUID().uuidString.lowercased()` |
| `System.currentTimeMillis()` | `currentTimeMillis()` (Compat) |
| `System.nanoTime()` | `nanoTime()` (Compat) |
| `kotlin.random.Random` | `KRandom` (Compat): `Random(seed)` is `KRandom(seed)`, `Random.nextFloat()` is `KRandom.nextFloat()`. Same generator as Kotlin, so seeded scenery matches Android. |
| `java.util.concurrent.ConcurrentLinkedQueue` | array guarded by `NSLock` |
| `android.util.Log` | `Log.w(tag, msg, error)` (Compat) |
| `BuildConfig.X` | `BuildConfig.X` (`App/BuildConfig.swift`) |
| `Resources.getSystem().displayMetrics.density` | `DisplayMetrics.density` |

Numbers and math, all in `Compat/Kotlin.swift`:

- `x.toInt()` on Float/Double uses the Compat version, which never traps on NaN or infinity.
  **Never write `Int(someFloat)`.**
- `toFloat()`, `roundToInt()`, `coerceIn(a, b)`, `coerceAtLeast`, `coerceAtMost`, `x.pow(n)`,
  `%` on `Float`, `lastIndex`, `getOrNull`, `PI`, `toDegrees`/`toRadians` all exist.
- Swift doesn't mix `Int` and `Float` silently. Convert explicitly, exactly where Kotlin did.
- `kotlin.math.round(x)` rounds half to even, so it becomes `x.rounded(.toNearestOrEven)`.
- `ln` becomes `log`. `sin`, `cos`, `sqrt`, `hypot`, `atan2`, `floor`, `ceil`, `abs`, `min`,
  `max` and `exp` work on `Float` as is.
- Kotlin `Int` is 32-bit. Where code relies on 32-bit wrap-around (hashes, seeds, bit packing),
  use `Int32` with `&+`, `&*` and `truncatingIfNeeded`.
- `shl`/`shr`/`ushr`/`and`/`or`/`xor`/`inv()` become `<<`/`>>`/`>>`/`&`/`|`/`^`/`~`. Colours are
  non-negative, so `ushr` is the same as `>>`.

## Graphics (`Graphics/`)

Same API as Android, positional arguments:

- `Canvas`: `save()`, `restore()`, `restoreToCount()`, `saveLayerAlpha(rect|l,t,r,b, alpha)`,
  `translate`, `scale(sx, sy[, px, py])`, `rotate(deg[, px, py])`, `clipRect(rect|l,t,r,b)`,
  `clipPath`, `drawRect(rect|l,t,r,b, paint)`, `drawRoundRect(rect, rx, ry, paint)`,
  `drawCircle`, `drawOval`, `drawArc(oval, start, sweep, useCenter, paint)`, `drawLine`,
  `drawPath`, `drawText(s, x, baselineY, paint)`, `drawBitmap(bmp, left, top, paint?)`,
  `drawBitmap(bmp, srcRect?, dstRect, paint?)`, `drawColor(color[, mode])`, `drawPaint`.
  Offscreen drawing: `Canvas(bitmap)`.
- `Paint(Paint.ANTI_ALIAS_FLAG)`. Properties: `color`, `alpha`, `style` (`.FILL`, `.STROKE`,
  `.FILL_AND_STROKE`), `strokeWidth`, `strokeCap`, `strokeJoin`, `shader`, `xfermode`, `textSize`,
  `textAlign`, `typeface`, `letterSpacing`, `isAntiAlias`, `isFilterBitmap`.
  Methods: `setShadowLayer(r, dx, dy, color)`, `clearShadowLayer()`, `measureText(s)`,
  `getFontMetrics(m)` with `Paint.FontMetrics()`, `ascent()`, `descent()`.
- `Path`: `reset`, `moveTo`, `lineTo`, `quadTo`, `cubicTo`, `close`, `addCircle(cx, cy, r, .CW)`,
  `addArc(oval, start, sweep)`, `arcTo`, `addRect`, `addRoundRect`, `addOval`, `offset`, `fillType`.
- `RectF` is a class (reference type, as on Android): `set`, `left`/`top`/`right`/`bottom`,
  `width()`, `height()`, `centerX()`, `centerY()`, `contains(x, y)`, `offset`, `inset`, `union`.
- `LinearGradient(x0, y0, x1, y1, c0, c1, .CLAMP)` or `(…, colors: [Int], positions: [Float]?, .CLAMP)`,
  and `RadialGradient(cx, cy, r, …)` the same way. `BitmapShader(bmp, .REPEAT, .REPEAT)`.
  `PorterDuffXfermode(PorterDuff.Mode.CLEAR)`.
- `Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)`, `setPixel`, `getPixel`, `eraseColor`,
  `recycle()`, `width`, `height`.
- `Typeface.DEFAULT`, `Typeface.DEFAULT_BOLD`, `Typeface.create(Typeface.DEFAULT, Typeface.BOLD)`,
  `Typeface.createFromAsset("Fredoka.ttf", weight: 500)` (returns optional; fall back to
  `DEFAULT_BOLD`).
- `Color.argb`, `Color.rgb`, `Color.alpha/red/green/blue`, `Color.HSVToColor`,
  `Color.colorToHSV(c, &hsv)`, and `Color.BLACK`/`WHITE`/`TRANSPARENT`/`GRAY`.

`Paint.Align.CENTER` can be written `.CENTER` where the type is known.

## Threading

Everything in the game (Game, modes, screens, HUD, SaveData, sound) runs on the **main thread**.
GameView drives `game.update(STEP)` and `game.render(canvas)` from a `CADisplayLink`, keeping
GameLoop's fixed 1/60 s step and 0.25 s cap.

Network, ads, StoreKit and sign-in work run in `Task { }`/callbacks and hand results back only
through `events(GameEvent)` on the main thread: `await MainActor.run { events(e) }` or
`DispatchQueue.main.async { events(e) }`. `Game.post` keeps its queue (guarded by a lock) and
applies events in `update`, so ordering matches Android.

Kotlin coroutines (`scope.launch`, `suspend fun`, `await()`) become Swift `async`/`await`.
`@Volatile`/`AtomicBoolean` become plain properties when only touched on the main thread;
otherwise use `NSLock`.

## Platform swaps

| Android | iOS |
|---|---|
| SharedPreferences | `UserDefaults.standard`, same key names. `StringSet` becomes `[String]`. |
| SoundPool / MediaPlayer | AVAudioPlayer pool, plus looping music/ambient players with the same fades. Sound files are in the bundle as `name.wav`. |
| Vibrator compositions | Core Haptics (`CHHapticEngine`) with the same timings and intensities; `UIImpactFeedbackGenerator` fallback |
| Launcher icon swap | `UIApplication.shared.setAlternateIconName("AppIconPremium")` / `nil` |
| Credential Manager + Google ID | GoogleSignIn SDK, then Firebase `GoogleAuthProvider.credential` |
| (new) | Sign in with Apple: `ASAuthorizationAppleIDProvider` with a SHA-256 nonce, then `OAuthProvider.appleCredential`. Apple gives the name only on the first sign-in, so pass it on immediately as `GameEvent.GoogleName(name:, replace: true)`. |
| Play Integrity App Check | `AppAttestProvider` (iOS 14+) with a `DeviceCheckProvider` fallback; `AppCheckDebugProvider` in DEBUG |
| Play Billing | StoreKit 2: product id `premium` (non-consumable), `Transaction.currentEntitlements`, `Transaction.updates`, `AppStore.sync()` for restore |
| AlertDialog with EditText | `UIAlertController` with a text field; filter typed characters with the same rule and `maxLength` |
| Share / clipboard / browser | `UIActivityViewController`, `UIPasteboard.general.string`, `UIApplication.shared.open` |
| `moveTaskToBack` (exit) | Nothing: iOS apps must not quit. `exitToHome()` does nothing. |
| System Back | No back button on iOS. Screens keep their on-screen back controls; `GameEvent.Back` is still posted by a left-edge swipe (`UIScreenEdgePanGestureRecognizer`) |
| Display cutout inset | `view.safeAreaInsets.top` × density, as `GameEvent.TopInset` |
| `Settings.Global.ANIMATOR_DURATION_SCALE == 0` | `UIAccessibility.isReduceMotionEnabled` |
| `FLAG_KEEP_SCREEN_ON` | `UIApplication.shared.isIdleTimerDisabled = true` |

## Tests

Port each Kotlin unit test to XCTest in `ios/StackDropTests/<Name>Tests.swift` (`@testable import
StackDrop`), with the same cases and the same expected values. `assertEquals(a, b)` becomes
`XCTAssertEqual(b, a)`, and float comparisons use `accuracy:`.

## Building

There is no Mac in the loop. `.github/workflows/ios.yml` runs `xcodegen generate` and `xcodebuild
test` on a macOS runner, then captures simulator screenshots. Locally on a Mac:
`brew install xcodegen && cd ios && xcodegen generate && open StackDrop.xcodeproj`.
