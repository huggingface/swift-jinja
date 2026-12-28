import Foundation

// Python's strings are sequences of code points.
// Swift's `String` counts characters, which can have several code points,
// and compares and searches them by canonical equivalence.
// These operations work on code points instead.
//
// Searches read UTF-8, because the bytes of one valid string
// can only match another at the start of a code point.

extension String.UnicodeScalarView {
    /// Appends the code points of a string.
    ///
    /// `append(contentsOf:)` copies the whole view each time,
    /// so a loop that calls it takes time that grows with the square of the result.
    mutating func append(text: String) {
        for scalar in text.unicodeScalars { append(scalar) }
    }
}

extension String {
    /// The code points of the string, each as a string value, as Python iterates a string.
    var pythonItems: [Value] {
        unicodeScalars.map { .string(String(Character($0))) }
    }

    /// The length that Python's `len` gives.
    var pythonCount: Int {
        // Each code point has one byte that isn't a continuation byte.
        func count(_ bytes: UnsafeBufferPointer<UInt8>) -> Int {
            bytes.reduce(into: 0) { $0 += $1 & 0xC0 == 0x80 ? 0 : 1 }
        }
        return utf8.withContiguousStorageIfAvailable(count) ?? unicodeScalars.count
    }

    /// Whether two strings have the same code points.
    func isPythonEqual(to other: String) -> Bool {
        // `==` is fast, and false for most strings that differ.
        self == other && utf8.elementsEqual(other.utf8)
    }

    /// Whether the string sorts before another by code points, as in Python.
    func isPythonLess(than other: String) -> Bool {
        utf8.lexicographicallyPrecedes(other.utf8)
    }

    /// The first `count` code points.
    func pythonPrefix(_ count: Int) -> String {
        String(unicodeScalars.prefix(Swift.max(0, count)))
    }

    /// Whether the string contains another, as Python's `in` does.
    func pythonContains(_ other: String) -> Bool {
        other.isEmpty || !utf8Offsets(of: other, limit: 1).isEmpty
    }

    /// Splits the string at a separator, which can't be empty.
    func pythonSplit(separator: String, limit: Int? = nil) -> [String] {
        let bytes = Array(utf8)
        let length = separator.utf8.count
        var parts: [String] = []
        var start = 0
        for offset in utf8Offsets(of: separator, limit: limit) {
            parts.append(String(decoding: bytes[start ..< offset], as: UTF8.self))
            start = offset + length
        }
        parts.append(String(decoding: bytes[start...], as: UTF8.self))
        return parts
    }

    /// Replaces a string as Python's `str.replace` does.
    ///
    /// An empty string is found before each code point and at the end.
    func pythonReplacing(_ old: String, with new: String, limit: Int?) -> String {
        guard old.isEmpty else {
            return pythonSplit(separator: old, limit: limit).joined(separator: new)
        }
        var result = String.UnicodeScalarView()
        var remaining = limit ?? .max
        for scalar in unicodeScalars {
            if remaining > 0 {
                result.append(contentsOf: new.unicodeScalars)
                remaining -= 1
            }
            result.append(scalar)
        }
        if remaining > 0 { result.append(contentsOf: new.unicodeScalars) }
        return String(result)
    }

    /// Replaces ASCII code points.
    ///
    /// Foundation's `replacingOccurrences(of:with:)` skips a code point
    /// that a combining mark follows, so it isn't safe for escaping.
    func replacingCodePoints(_ replacement: (Unicode.Scalar) -> StaticString?) -> String {
        func text(for byte: UInt8) -> StaticString? {
            byte < 0x80 ? replacement(Unicode.Scalar(byte)) : nil
        }
        guard utf8.contains(where: { text(for: $0) != nil }) else { return self }
        var result = [UInt8]()
        result.reserveCapacity(utf8.count + utf8.count / 8)
        for byte in utf8 {
            if let text = text(for: byte) {
                text.withUTF8Buffer { result.append(contentsOf: $0) }
            } else {
                result.append(byte)
            }
        }
        return String(decoding: result, as: UTF8.self)
    }

    /// Removes code points from the ends of the string, as Python's `str.strip` does.
    ///
    /// - Parameter characters: The code points to remove, or `nil` for whitespace.
    func pythonStripped(_ characters: String?, start: Bool = true, end: Bool = true) -> String {
        let set = characters.map { Set($0.unicodeScalars) }
        func isRemoved(_ scalar: Unicode.Scalar) -> Bool {
            set?.contains(scalar) ?? scalar.isPythonWhitespace
        }
        var scalars = unicodeScalars[...]
        if start { scalars = scalars.drop(while: isRemoved) }
        if end {
            while let last = scalars.last, isRemoved(last) { scalars.removeLast() }
        }
        return String(scalars)
    }

    /// The UTF-8 offsets where a string that isn't empty occurs, without overlaps.
    private func utf8Offsets(of other: String, limit: Int?) -> [Int] {
        let limit = limit ?? .max
        let needle = Array(other.utf8)
        guard let first = needle.first, limit > 0 else { return [] }
        func search(_ bytes: UnsafeBufferPointer<UInt8>) -> [Int] {
            var offsets: [Int] = []
            var index = 0
            while index <= bytes.count - needle.count {
                if bytes[index] == first,
                    UnsafeBufferPointer(rebasing: bytes[index ..< index + needle.count]).elementsEqual(needle)
                {
                    offsets.append(index)
                    if offsets.count == limit { break }
                    index += needle.count
                } else {
                    index += 1
                }
            }
            return offsets
        }
        return utf8.withContiguousStorageIfAvailable(search)
            ?? Array(utf8).withUnsafeBufferPointer(search)
    }
}
