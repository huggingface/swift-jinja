// Python's strings are sequences of code points.
// Swift's `String` counts characters, which can have several code points,
// and compares them by canonical equivalence.

extension String {
    /// Whether two strings have the same code points.
    func isPythonEqual(to other: String) -> Bool {
        // `==` is fast, and false for most strings that differ.
        self == other && utf8.elementsEqual(other.utf8)
    }
}
