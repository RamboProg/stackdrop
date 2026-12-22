import Foundation

/** The text of a number drawn every frame, rebuilt only when the number changes. */
final class NumberText {
    private var value = Int.min
    private var text = ""

    func of(_ v: Int) -> String {
        if v != value {
            value = v
            text = String(v)
        }
        return text
    }
}
