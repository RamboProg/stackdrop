import Foundation

/**
 * Android `DisplayMetrics` stand-in. The game draws in "game px": one UIKit point is
 * [density] game px. GameView sets it once from the screen scale before the game starts, so
 * Kotlin's `48f * Resources.getSystem().displayMetrics.density` becomes `48 * DisplayMetrics.density`.
 */
enum DisplayMetrics {
    static var density: Float = 2
}
