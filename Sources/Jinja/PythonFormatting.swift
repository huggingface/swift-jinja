import Foundation
import OrderedCollections

// Python's `str.format` and `%` formatting.

/// Formats a string the way Python's `str.format` does.
///
/// Supports automatic (`{}`), positional (`{0}`), and keyword (`{name}`) fields,
/// conversions, format specs, and the `{{` and `}}` escapes.
/// Throws for attribute or item access in fields.
/// - Parameters:
///   - string: The format string
///   - args: The positional arguments
///   - kwargs: The keyword arguments
/// - Returns: The formatted string
func pythonFormat(string: String, args: [Value], kwargs: [String: Value]) throws -> String {
    var numbering = FieldNumbering()
    return try pythonFormat(string: string, args: args, kwargs: kwargs, numbering: &numbering, nesting: 2)
}

/// Whether the fields of a format string are numbered automatically or explicitly.
private struct FieldNumbering {
    var automaticIndex = 0
    var usesAutomaticNumbering = false
    var usesManualNumbering = false
}

private func pythonFormat(
    string: String,
    args: [Value],
    kwargs: [String: Value],
    numbering: inout FieldNumbering,
    nesting: Int
) throws -> String {
    guard nesting >= 0 else { throw JinjaError.runtime("Max string recursion exceeded") }
    let scalars = Array(string.unicodeScalars)
    var result = String.UnicodeScalarView()
    var index = 0

    while index < scalars.count {
        let scalar = scalars[index]
        let next = index + 1 < scalars.count ? scalars[index + 1] : nil

        if scalar == "}" {
            guard next == "}" else {
                throw JinjaError.runtime("Single '}' encountered in format string")
            }
            result.append("}")
            index += 2
            continue
        }
        guard scalar == "{" else {
            result.append(scalar)
            index += 1
            continue
        }
        if next == "{" {
            result.append("{")
            index += 2
            continue
        }

        // Find the closing brace, allowing for nested fields in a format spec.
        var end = index + 1
        var depth = 1
        while end < scalars.count {
            if scalars[end] == "{" {
                depth += 1
            } else if scalars[end] == "}" {
                depth -= 1
                if depth == 0 { break }
            }
            end += 1
        }
        guard end < scalars.count else {
            throw JinjaError.runtime("expected '}' before end of string")
        }
        let field = scalars[(index + 1) ..< end]
        index = end + 1

        // Split the field into its name, conversion, and format spec.
        let nameEnd = field.firstIndex { $0 == "!" || $0 == ":" } ?? field.endIndex
        let name = String(String.UnicodeScalarView(field[..<nameEnd]))
        guard !field[..<nameEnd].contains(where: { $0 == "." || $0 == "[" }) else {
            throw JinjaError.runtime(
                "format() doesn't support attribute or item access in field '{\(name)}'"
            )
        }
        var conversion: Unicode.Scalar?
        var rest = field[nameEnd...]
        if rest.first == "!" {
            rest = rest.dropFirst()
            guard let scalar = rest.first else {
                throw JinjaError.runtime("format() field '{\(name)!}' is missing a conversion")
            }
            conversion = scalar
            rest = rest.dropFirst()
            guard rest.isEmpty || rest.first == ":" else {
                throw JinjaError.runtime("expected ':' after conversion specifier")
            }
        }
        // Look up the value for the field.
        let value: Value
        if name.isEmpty {
            guard !numbering.usesManualNumbering else {
                throw JinjaError.runtime(
                    "cannot switch from manual field specification to automatic field numbering"
                )
            }
            numbering.usesAutomaticNumbering = true
            guard numbering.automaticIndex < args.count else {
                throw JinjaError.runtime(
                    "Replacement index \(numbering.automaticIndex) out of range for positional args tuple"
                )
            }
            value = args[numbering.automaticIndex]
            numbering.automaticIndex += 1
        } else if name.allSatisfy({ $0.isASCII && $0.isNumber }) {
            guard !numbering.usesAutomaticNumbering else {
                throw JinjaError.runtime(
                    "cannot switch from automatic field numbering to manual field specification"
                )
            }
            numbering.usesManualNumbering = true
            guard let position = Int(name), position < args.count else {
                throw JinjaError.runtime(
                    "Replacement index \(name) out of range for positional args tuple"
                )
            }
            value = args[position]
        } else {
            // A Swift dictionary also finds a canonically equivalent key.
            guard let position = kwargs.index(forKey: name), kwargs[position].key.isPythonEqual(to: name) else {
                throw JinjaError.runtime("format() is missing keyword argument '\(name)'")
            }
            value = kwargs[position].value
        }

        // Python would show a function's memory address, which can't match.
        if case .function = value {
            throw JinjaError.runtime("format() can't convert a function to a string")
        }

        // A format spec can contain fields, such as `{:>{width}}`.
        let spec = try pythonFormat(
            string: String(String.UnicodeScalarView(rest.dropFirst())),
            args: args,
            kwargs: kwargs,
            numbering: &numbering,
            nesting: nesting - 1
        )
        let converted: Value
        switch conversion {
        case nil: converted = value
        case "s": converted = .string(pythonStr(value))
        case "r": converted = .string(value.pythonRepr)
        case "a": converted = .string(pythonASCII(value))
        case let conversion?:
            throw JinjaError.runtime("Unknown conversion specifier '!\(conversion)'")
        }
        result.append(text: try pythonFormat(converted, spec: spec))
    }

    return String(result)
}

/// Returns the string form of a value as Python's `str()` gives it.
///
/// An undefined value is an empty string, as in Jinja2.
/// - Parameter value: The value to convert
/// - Returns: The string form of the value
private func pythonStr(_ value: Value) -> String {
    switch value {
    case let .string(string):
        return string
    case .undefined:
        return ""
    default:
        return value.pythonRepr
    }
}

/// Returns the string form of a value as Python's `ascii()` gives it.
private func pythonASCII(_ value: Value) -> String {
    var result = ""
    for scalar in value.pythonRepr.unicodeScalars {
        let hex = String(scalar.value, radix: 16)
        switch scalar.value {
        case ..<0x80: result.unicodeScalars.append(scalar)
        case ..<0x100: result += "\\x" + hex
        case ..<0x10000: result += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
        default: result += "\\U" + String(repeating: "0", count: 8 - hex.count) + hex
        }
    }
    return result
}

// MARK: - Numbers

/// The options that `str.format` and `%` share for a number.
private struct NumberFormat {
    enum Sign { case negative, always, space }

    var sign = Sign.negative
    /// The `#` flag: a prefix for binary, octal, and hexadecimal integers,
    /// and a decimal point that is always present for a float.
    var isAlternate = false
    var precision: Int?

    /// The largest width or precision, which limits the memory that a template can use.
    static let maxSize = 1_000_000

    func prefix(isNegative: Bool) -> String {
        if isNegative { return "-" }
        switch sign {
        case .negative: return ""
        case .always: return "+"
        case .space: return " "
        }
    }

    /// The digits of a finite float's magnitude in one of C's `e`, `f`, and `g` formats,
    /// or `inf` or `nan`.
    func digits(of magnitude: Double, type: Character) -> String {
        guard magnitude.isFinite else {
            let text = magnitude.isNaN ? "nan" : "inf"
            return type.isUppercase ? text.uppercased() : text
        }
        return String(format: "%\(isAlternate ? "#" : "").\(precision ?? 6)\(type)", magnitude)
    }

    /// The digits of an integer's magnitude, with the prefix that `#` adds.
    func digits(of magnitude: UInt, type: Character) -> (prefix: String, digits: String) {
        switch type {
        case "b": return (isAlternate ? "0b" : "", String(magnitude, radix: 2))
        case "o": return (isAlternate ? "0o" : "", String(magnitude, radix: 8))
        case "x": return (isAlternate ? "0x" : "", String(magnitude, radix: 16))
        case "X": return (isAlternate ? "0X" : "", String(magnitude, radix: 16, uppercase: true))
        default: return ("", String(magnitude))
        }
    }
}

private func isNegative(_ double: Double) -> Bool {
    double.sign == .minus && !double.isNaN
}

/// Pads text to a width.
///
/// - Parameter alignment: `<`, `>`, or `^`.
private func padded(_ text: String, width: Int, fill: Unicode.Scalar = " ", alignment: Unicode.Scalar) -> String {
    let padding = width - text.pythonCount
    guard padding > 0 else { return text }
    let left = alignment == "<" ? 0 : alignment == ">" ? padding : padding / 2
    let fill = String(Character(fill))
    return String(repeating: fill, count: left) + text + String(repeating: fill, count: padding - left)
}

// MARK: - Format specs

/// A format spec: `[[fill]align][sign][z][#][0][width][grouping][.precision][type]`.
private struct FormatSpec {
    var fill: Unicode.Scalar = " "
    var alignment: Unicode.Scalar?
    var hasSign = false
    var avoidsNegativeZero = false
    var width = 0
    var grouping: Character?
    var type: Character?
    var number = NumberFormat()

    init(_ spec: String) throws {
        var scalars = Array(spec.unicodeScalars)[...]
        let alignments: Set<Unicode.Scalar> = ["<", ">", "=", "^"]
        func next(_ scalar: Unicode.Scalar) -> Bool {
            guard scalars.first == scalar else { return false }
            scalars.removeFirst()
            return true
        }
        func integer() throws -> Int? {
            let digits = scalars.prefix { ("0" ... "9").contains($0) }
            guard !digits.isEmpty else { return nil }
            scalars.removeFirst(digits.count)
            guard let value = Int(String(String.UnicodeScalarView(digits))), value <= NumberFormat.maxSize else {
                throw JinjaError.runtime("Too many decimal digits in format string")
            }
            return value
        }

        var hasFill = false
        if scalars.count > 1, alignments.contains(scalars[scalars.startIndex + 1]) {
            fill = scalars.removeFirst()
            alignment = scalars.removeFirst()
            hasFill = true
        } else if let first = scalars.first, alignments.contains(first) {
            alignment = scalars.removeFirst()
        }
        if next("+") {
            (hasSign, number.sign) = (true, .always)
        } else if next(" ") {
            (hasSign, number.sign) = (true, .space)
        } else if next("-") {
            hasSign = true
        }
        avoidsNegativeZero = next("z")
        number.isAlternate = next("#")
        if !hasFill, next("0") {
            fill = "0"
            if alignment == nil { alignment = "0" }
        }
        width = try integer() ?? 0
        if next(",") { grouping = "," }
        if next("_") {
            guard grouping == nil else { throw JinjaError.runtime("Cannot specify both ',' and '_'.") }
            grouping = "_"
        }
        if next(".") {
            guard let precision = try integer() else {
                throw JinjaError.runtime("Format specifier missing precision")
            }
            number.precision = precision
        }
        if let scalar = scalars.popFirst() { type = Character(scalar) }
        guard scalars.isEmpty else { throw JinjaError.runtime("Invalid format specifier '\(spec)'") }
    }

    func error(_ message: String) -> JinjaError { .runtime(message) }

    func format(_ string: String) throws -> String {
        guard type == nil || type == "s" else {
            throw error("Unknown format code '\(type!)' for object of type 'str'")
        }
        guard !hasSign, !avoidsNegativeZero, !number.isAlternate, grouping == nil, alignment != "=" else {
            throw error("Format specifier isn't allowed for a string")
        }
        let text = number.precision.map(string.pythonPrefix) ?? string
        // The `0` flag only sets the fill of a string.
        let alignment = alignment == "0" ? "<" : alignment ?? "<"
        return padded(text, width: width, fill: fill, alignment: alignment)
    }

    func format(_ int: Int) throws -> String {
        switch type {
        case nil, "d", "n", "b", "o", "x", "X", "c":
            guard number.precision == nil else {
                throw error("Precision not allowed in integer format specifier")
            }
            guard !avoidsNegativeZero else {
                throw error("Negative zero coercion (z) not allowed in integer format specifier")
            }
            if type == "c" {
                guard !hasSign, !number.isAlternate, grouping == nil,
                    let scalar = UInt32(exactly: int).flatMap(Unicode.Scalar.init)
                else {
                    throw error("Integer can't be formatted as a character")
                }
                return number(prefix: "", digits: String(Character(scalar)), rest: "")
            }
            guard type != "n" || grouping == nil else { throw error("Cannot specify '\(grouping!)' with 'n'.") }
            guard grouping != "," || type == nil || type == "d" else {
                throw error("Cannot specify ',' with '\(type!)'.")
            }
            let (prefix, digits) = number.digits(of: int.magnitude, type: type ?? "d")
            let groupSize = type == nil || type == "d" ? 3 : 4
            return number(
                prefix: number.prefix(isNegative: int < 0) + prefix,
                digits: digits,
                rest: "",
                groupSize: groupSize
            )
        case "e", "E", "f", "F", "g", "G", "%":
            return try format(Double(int))
        case let type?:
            throw error("Unknown format code '\(type)' for object of type 'int'")
        }
    }

    func format(_ double: Double) throws -> String {
        let magnitude = double.magnitude
        var text: String
        switch type {
        case "e", "E", "f", "F", "g", "G":
            text = number.digits(of: magnitude, type: type!)
        case "n":
            guard grouping == nil else { throw error("Cannot specify '\(grouping!)' with 'n'.") }
            text = number.digits(of: magnitude, type: "g")
        case "%":
            text = number.digits(of: magnitude * 100, type: "f") + "%"
        case nil:
            text = number.precision == nil ? shortestDigits(of: magnitude) : generalDigits(of: magnitude)
        case let type?:
            throw error("Unknown format code '\(type)' for object of type 'float'")
        }
        var isNegative = isNegative(double)
        if avoidsNegativeZero, magnitude.isFinite, !text.contains(where: { ("1" ... "9").contains($0) }) {
            isNegative = false
        }
        let digits = text.prefix { ("0" ... "9").contains($0) }
        return number(
            prefix: number.prefix(isNegative: isNegative),
            digits: String(digits),
            rest: String(text.dropFirst(digits.count))
        )
    }

    /// The digits of a float with neither a precision nor a type, as `repr` gives them.
    private func shortestDigits(of magnitude: Double) -> String {
        let text = Value.double(magnitude).pythonRepr
        guard number.isAlternate, magnitude.isFinite, !text.contains("."), let marker = text.firstIndex(of: "e") else {
            return text
        }
        return text[..<marker] + "." + text[marker...]
    }

    /// The digits of a float with a precision and no type.
    ///
    /// This is like the type `g`, but keeps a digit after the decimal point,
    /// and uses an exponent one power of ten earlier.
    private func generalDigits(of magnitude: Double) -> String {
        guard magnitude.isFinite else { return number.digits(of: magnitude, type: "g") }
        let precision = Swift.max(number.precision ?? 0, 1)
        let scientific = String(format: "%.\(precision - 1)e", magnitude)
        let marker = scientific.firstIndex(of: "e")!
        let exponent = Int(scientific[scientific.index(after: marker)...])!
        func withPoint(_ digits: String) -> String {
            number.isAlternate && !digits.contains(".") ? digits + "." : digits
        }
        func trimmed(_ text: String) -> String {
            guard text.contains("."), !number.isAlternate else { return text }
            return text.pythonStripped("0", start: false).pythonStripped(".", start: false)
        }
        if exponent < -4 || exponent >= precision - 1 {
            return withPoint(trimmed(String(scientific[..<marker]))) + scientific[marker...]
        }
        let text = trimmed(String(format: "%.\(Swift.max(precision - 1 - exponent, 0))f", magnitude))
        return text.contains(".") ? text : text + ".0"
    }

    /// Groups the leading digits of a number, and pads it to the width.
    private func number(prefix: String, digits: String, rest: String, groupSize: Int = 3) -> String {
        // `0` before the width pads after the sign, unless the spec has an alignment.
        let alignment = alignment == "0" ? "=" : alignment ?? ">"
        func grouped(_ digits: String) -> String {
            guard let grouping else { return digits }
            var result = ""
            for (offset, digit) in digits.enumerated() {
                if offset > 0, (digits.count - offset) % groupSize == 0 { result.append(grouping) }
                result.append(digit)
            }
            return result
        }
        guard alignment == "=" else {
            return padded(prefix + grouped(digits) + rest, width: width, fill: fill, alignment: alignment)
        }
        let digitsWidth = width - prefix.count - rest.count
        guard fill == "0", grouping != nil, !digits.isEmpty else {
            return prefix + padded(grouped(digits) + rest, width: width - prefix.count, fill: fill, alignment: ">")
        }
        // The zeros that fill the width are grouped too.
        // A separator can't come first, so the result can be one wider than the width.
        let separators = Swift.max(0, digitsWidth - 1) / (groupSize + 1)
        let zeros = Swift.max(0, digitsWidth - separators - digits.count)
        return prefix + grouped(String(repeating: "0", count: zeros) + digits) + rest
    }
}

/// Formats a value as Python's `format(value, spec)` does.
private func pythonFormat(_ value: Value, spec: String) throws -> String {
    guard !spec.isEmpty else { return pythonStr(value) }
    let format = try FormatSpec(spec)
    switch value {
    case let .string(string): return try format.format(string)
    case let .int(int): return try format.format(int)
    case let .boolean(bool): return try format.format(bool ? 1 : 0)
    case let .double(double): return try format.format(double)
    default: throw JinjaError.runtime("Unsupported format string for a value that isn't a string or number")
    }
}

// MARK: - Percent formatting

/// Formats a string as Python's `%` operator does.
///
/// - Parameters:
///   - string: The format string.
///   - args: The values for the conversions, in order.
///   - mapping: The value to the right of the operator, unless it is a tuple.
///     A conversion with a key, such as `%(name)s`, looks up the key in this value.
func pythonPercentFormat(string: String, args: [Value], mapping: Value? = nil) throws -> String {
    var scalars = Array(string.unicodeScalars)[...]
    var result = String.UnicodeScalarView()
    var remaining = args[...]

    func nextValue() throws -> Value {
        guard let value = remaining.popFirst() else {
            throw JinjaError.runtime("not enough arguments for format string")
        }
        return value
    }
    /// Reads a number, or `*`, which takes the number from the values.
    func size() throws -> Int? {
        if scalars.first == "*" {
            scalars.removeFirst()
            guard case let .int(value) = try nextValue().booleanAsInt else { throw JinjaError.runtime("* wants int") }
            guard (-NumberFormat.maxSize ... NumberFormat.maxSize).contains(value) else {
                throw JinjaError.runtime("width too big")
            }
            return value
        }
        let digits = scalars.prefix { ("0" ... "9").contains($0) }
        guard !digits.isEmpty else { return nil }
        scalars.removeFirst(digits.count)
        guard let value = Int(String(String.UnicodeScalarView(digits))), value <= NumberFormat.maxSize else {
            throw JinjaError.runtime("width too big")
        }
        return value
    }

    while let scalar = scalars.popFirst() {
        guard scalar == "%" else {
            result.append(scalar)
            continue
        }
        // `%5%` isn't a percent sign, but a conversion that Python doesn't have.
        if scalars.first == "%" {
            result.append(scalars.removeFirst())
            continue
        }

        var key: String?
        if scalars.first == "(" {
            scalars.removeFirst()
            var depth = 1
            var name = String.UnicodeScalarView()
            while let scalar = scalars.popFirst() {
                depth += scalar == "(" ? 1 : scalar == ")" ? -1 : 0
                if depth == 0 { break }
                name.append(scalar)
            }
            guard depth == 0 else { throw JinjaError.runtime("incomplete format key") }
            guard mapping != nil else { throw JinjaError.runtime("format requires a mapping") }
            key = String(name)
        }

        var number = NumberFormat()
        var isLeftAligned = false
        var isZeroPadded = false
        flags: while let flag = scalars.first {
            switch flag {
            case "-": isLeftAligned = true
            case "+": number.sign = .always
            case " ": if number.sign == .negative { number.sign = .space }
            case "#": number.isAlternate = true
            case "0": isZeroPadded = true
            default: break flags
            }
            scalars.removeFirst()
        }
        var width = try size() ?? 0
        if width < 0 {
            isLeftAligned = true
            width = -width
        }
        if scalars.first == "." {
            scalars.removeFirst()
            number.precision = Swift.max(0, try size() ?? 0)
        }
        // Python ignores C's length modifiers.
        if let modifier = scalars.first, ["h", "l", "L"].contains(modifier) { scalars.removeFirst() }
        guard let conversion = scalars.popFirst() else { throw JinjaError.runtime("incomplete format") }
        let value: Value
        if let key {
            guard case let .object(items) = mapping, let named = items[.string(key)] else {
                throw JinjaError.runtime("format is missing the key '\(key)'")
            }
            value = named
            // A conversion with a key uses the dictionary.
            remaining = []
        } else {
            value = try nextValue()
        }

        let type = Character(conversion)
        var prefix = ""
        let text: String
        switch type {
        case "s", "r", "a":
            let string = type == "s" ? pythonStr(value) : type == "r" ? value.pythonRepr : pythonASCII(value)
            text = number.precision.map(string.pythonPrefix) ?? string
            isZeroPadded = false
        case "c":
            switch value.booleanAsInt {
            case let .string(string) where string.pythonCount == 1:
                text = string
            case let .int(int):
                guard let scalar = UInt32(exactly: int).flatMap(Unicode.Scalar.init) else {
                    throw JinjaError.runtime("%c arg not in range(0x110000)")
                }
                text = String(Character(scalar))
            default:
                throw JinjaError.runtime("%c requires int or char")
            }
            isZeroPadded = false
        case "d", "i", "u", "o", "x", "X":
            var digits: String
            switch value.booleanAsInt {
            case let .int(int):
                let magnitude = number.digits(of: int.magnitude, type: type)
                prefix = number.prefix(isNegative: int < 0) + magnitude.prefix
                digits = magnitude.digits
            case let .double(double) where double.isFinite && ["d", "i", "u"].contains(type):
                let truncated = double.rounded(.towardZero)
                prefix = number.prefix(isNegative: truncated < 0)
                digits = String(format: "%.0f", truncated.magnitude)
            default:
                throw JinjaError.runtime("%\(type) format: a number is required, not \(value.pythonRepr)")
            }
            if let precision = number.precision, digits.count < precision {
                digits = String(repeating: "0", count: precision - digits.count) + digits
            }
            text = digits
        case "e", "E", "f", "F", "g", "G":
            let double: Double
            switch value.booleanAsInt {
            case let .int(int): double = Double(int)
            case let .double(value): double = value
            default: throw JinjaError.runtime("%\(type) format: a number is required, not \(value.pythonRepr)")
            }
            prefix = number.prefix(isNegative: isNegative(double))
            text = number.digits(of: double.magnitude, type: type)
        default:
            throw JinjaError.runtime("unsupported format character '\(type)'")
        }

        let piece: String
        if isZeroPadded, !isLeftAligned {
            piece = prefix + padded(text, width: width - prefix.count, fill: "0", alignment: ">")
        } else {
            piece = padded(prefix + text, width: width, alignment: isLeftAligned ? "<" : ">")
        }
        result.append(text: piece)
    }

    guard remaining.isEmpty || ignoresUnused(mapping) else {
        throw JinjaError.runtime("not all arguments converted during string formatting")
    }
    return String(result)
}

/// Whether Python ignores a value that no conversion uses,
/// which it does for a value that has items and isn't a string or tuple.
private func ignoresUnused(_ value: Value?) -> Bool {
    switch value {
    case .array, .undefined: return true
    case let .object(object): return Namespace.get(object) == nil
    default: return false
    }
}
