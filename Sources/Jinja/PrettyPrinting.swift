import OrderedCollections

/// Formats a value as Python's `pprint.pformat` does,
/// with one item to a line if the value doesn't fit on a line of 80 characters.
internal func pythonPrettyPrint(_ value: Value) -> String {
    var printer = PrettyPrinter()
    printer.write(value, indent: 0, allowance: 0, level: 0)
    return printer.output
}

private struct PrettyPrinter {
    let width = 80
    var output = ""

    /// - Parameters:
    ///   - indent: The column where the value starts.
    ///   - allowance: The number of characters that must fit after the value.
    ///   - level: The number of lists and dictionaries around the value.
    mutating func write(_ value: Value, indent: Int, allowance: Int, level: Int) {
        let repr = Self.sortingKeys(value).pythonRepr
        guard repr.pythonCount > width - indent - allowance else {
            output += repr
            return
        }
        switch value {
        case let .array(items):
            output += "["
            for (index, item) in items.enumerated() {
                if index > 0 { newline(indent + 1) }
                let isLast = index == items.count - 1
                write(item, indent: indent + 1, allowance: isLast ? allowance + 1 : 1, level: level + 1)
            }
            output += "]"
        case let .object(object) where Namespace.get(object) == nil:
            output += "{"
            let keys = object.keys.sorted(by: Self.isBefore)
            for (index, key) in keys.enumerated() {
                if index > 0 { newline(indent + 1) }
                let isLast = index == keys.count - 1
                let key = (value: object[key]!, repr: Value(key).pythonRepr)
                output += "\(key.repr): "
                write(
                    key.value,
                    indent: indent + 1 + key.repr.pythonCount + 2,
                    allowance: isLast ? allowance + 1 : 1,
                    level: level + 1
                )
            }
            output += "}"
        case let .string(string):
            write(string, indent: indent, allowance: allowance, isOutermost: level == 0)
        default:
            output += repr
        }
    }

    /// Writes a long string as several literals, split after line breaks and whitespace.
    private mutating func write(_ string: String, indent: Int, allowance: Int, isOutermost: Bool) {
        // Python puts parentheses around the literals of a string that isn't in a list or dictionary.
        let indent = isOutermost ? indent + 1 : indent
        let allowance = isOutermost ? allowance + 1 : allowance

        var literals: [String] = []
        let lines = pythonSplitLines(string, keepingEnds: true)
        for (lineIndex, line) in lines.enumerated() {
            let isLastLine = lineIndex == lines.count - 1
            let repr = line.pythonRepr
            if repr.pythonCount <= width - indent - (isLastLine ? allowance : 0) {
                literals.append(repr)
                continue
            }
            let parts = Self.partsWithWhitespace(line)
            var current = ""
            for (partIndex, part) in parts.enumerated() {
                let isLastPart = isLastLine && partIndex == parts.count - 1
                let candidate = current + part
                if candidate.pythonRepr.pythonCount > width - indent - (isLastPart ? allowance : 0) {
                    if !current.isEmpty { literals.append(current.pythonRepr) }
                    current = part
                } else {
                    current = candidate
                }
            }
            if !current.isEmpty { literals.append(current.pythonRepr) }
        }

        guard literals.count > 1 else {
            output += string.pythonRepr
            return
        }
        if isOutermost { output += "(" }
        output += literals.joined(separator: "\n" + String(repeating: " ", count: indent))
        if isOutermost { output += ")" }
    }

    private mutating func newline(_ indent: Int) {
        output += ",\n" + String(repeating: " ", count: indent)
    }

    private static func isBefore(_ lhs: ObjectKey, _ rhs: ObjectKey) -> Bool {
        if case let .string(lhs) = lhs, case let .string(rhs) = rhs { return lhs.isPythonLess(than: rhs) }
        return lhs < rhs
    }

    /// The matches of `\S*\s*` in a line.
    private static func partsWithWhitespace(_ line: String) -> [String] {
        var parts: [String] = []
        var part = String.UnicodeScalarView()
        for scalar in line.unicodeScalars {
            if !scalar.isPythonWhitespace, part.last?.isPythonWhitespace == true {
                parts.append(String(part))
                part = String.UnicodeScalarView()
            }
            part.append(scalar)
        }
        if !part.isEmpty { parts.append(String(part)) }
        return parts
    }

    /// The value with the keys of its dictionaries in order, as `pprint` prints them.
    private static func sortingKeys(_ value: Value) -> Value {
        switch value {
        case let .array(items):
            return .array(items.map(sortingKeys))
        case let .object(object) where Namespace.get(object) == nil:
            var sorted = object.mapValues(sortingKeys)
            sorted.sort { isBefore($0.key, $1.key) }
            return .object(sorted)
        default:
            return value
        }
    }
}
