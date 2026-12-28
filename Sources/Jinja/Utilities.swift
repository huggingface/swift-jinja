import Foundation

/// Resolves positional and keyword arguments, mimicking Python's argument handling.
///
/// This function takes the arguments passed to a filter and resolves them against a list of
/// parameter names and a dictionary of default values. It ensures that arguments are not
/// passed both positionally and by keyword, and that all required arguments are present.
///
/// Based on the argument passing conventions in Jinja's Python implementation.
/// See: https://github.com/pallets/jinja/blob/main/src/jinja2/filters.py
///
/// - Parameters:
///   - args: An array of positional arguments (`Value`).
///   - kwargs: A dictionary of keyword arguments (`[String: Value]`).
///   - parameters: An ordered list of parameter names for the filter.
///   - defaults: A dictionary of default values for optional parameters.
///   - aliases: Other names that a keyword argument can use for a parameter.
/// - Returns: A dictionary of resolved argument names and their `Value`.
/// - Throws: `JinjaError.runtime` if arguments are invalid (e.g., duplicate, unexpected, or too many).
internal func resolveCallArguments(
    args: [Value],
    kwargs: [String: Value],
    parameters: [String],
    defaults: [String: Value] = [:],
    aliases: [String: String] = [:]
) throws -> [String: Value] {
    var resolvedArgs: [String: Value] = [:]
    guard args.count <= parameters.count else {
        throw JinjaError.runtime("Expected at most \(parameters.count) arguments, got \(args.count).")
    }

    // Handle positional arguments
    for (i, arg) in args.enumerated() {
        let paramName = parameters[i]
        if kwargs.keys.contains(paramName) {
            throw JinjaError.runtime(
                "Argument '\(paramName)' passed both positionally and as keyword."
            )
        }
        resolvedArgs[paramName] = arg
    }

    // Handle keyword arguments
    for (keyword, value) in kwargs {
        let name = aliases[keyword] ?? keyword
        guard parameters.contains(name) else {
            throw JinjaError.runtime("Unexpected keyword argument '\(name)' for filter.")
        }
        // This check is technically redundant if the positional loop is correct,
        // but it's a good safeguard.
        if resolvedArgs[name] != nil {
            throw JinjaError.runtime("Argument '\(name)' passed both positionally and as keyword.")
        }
        resolvedArgs[name] = value
    }

    // Apply defaults and check for missing required arguments
    for paramName in parameters {
        if resolvedArgs[paramName] == nil {
            if let defaultValue = defaults[paramName] {
                resolvedArgs[paramName] = defaultValue
            } else {
                // This is a required argument that wasn't provided
                throw JinjaError.runtime("Missing required argument '\(paramName)' for filter.")
            }
        }
    }

    return resolvedArgs
}

/// Returns the value of an `Int` operation, or throws if the operation overflowed.
///
/// Python integers have arbitrary precision, so Jinja2 doesn't overflow.
/// swift-jinja has no arbitrary-precision integers,
/// so it throws instead of trapping.
///
/// - Parameters:
///   - result: The result of an operation such as `addingReportingOverflow(_:)`.
///   - expression: A description of the operation for the error message.
/// - Returns: The result of the operation.
/// - Throws: `JinjaError.runtime` if the operation overflowed.
internal func checkedInt(
    _ result: (partialValue: Int, overflow: Bool),
    _ expression: @autoclosure () -> String
) throws -> Int {
    guard !result.overflow else {
        throw JinjaError.runtime("Integer overflow in \(expression())")
    }
    return result.partialValue
}

/// Returns an integer rounded as Python's `round(number, precision)` does.
///
/// A negative precision rounds to a multiple of a power of ten,
/// with a tie to the even multiple.
///
/// - Parameters:
///   - number: The integer to round.
///   - precision: The number of decimal digits to keep.
/// - Returns: The rounded integer.
/// - Throws: `JinjaError.runtime` if the result overflows.
internal func pythonRound(_ number: Int, precision: Int) throws -> Int {
    var unit: UInt = 1
    var exponent = precision
    while exponent < 0 {
        let (next, overflow) = unit.multipliedReportingOverflow(by: 10)
        // Every `Int` is less than half of a unit that doesn't fit in a `UInt`.
        guard !overflow else { return 0 }
        unit = next
        exponent += 1
    }

    let (quotient, remainder) = number.magnitude.quotientAndRemainder(dividingBy: unit)
    let distanceUp = unit - remainder
    let roundsUp = remainder > distanceUp || (remainder == distanceUp && !quotient.isMultiple(of: 2))
    let multiple = roundsUp ? quotient + 1 : quotient

    // Round down by subtraction, which can't overflow and keeps `Int.min`.
    guard roundsUp else { return number - number.signum() * Int(remainder) }
    let (magnitude, overflow) = multiple.multipliedReportingOverflow(by: unit)
    guard !overflow, let rounded = Int(exactly: magnitude) else {
        throw JinjaError.runtime("Integer overflow in round(\(number), \(precision))")
    }
    return number < 0 ? -rounded : rounded
}

/// Returns a floating-point number rounded as Python's `round(number, precision)` does.
///
/// The result is the closest number to the exact value of `number`,
/// with a tie to the even digit,
/// so `2.5` rounds to `2.0` and `2.675` rounds to `2.67` at two digits.
///
/// - Parameters:
///   - number: The number to round.
///   - precision: The number of decimal digits to keep.
/// - Returns: The rounded number.
/// - Throws: `JinjaError.runtime` if the result overflows.
internal func pythonRound(_ number: Double, precision: Int) throws -> Double {
    // Infinity and NaN have no digits to round.
    guard number.isFinite else { return number }

    if precision == 0 {
        return number.rounded(.toNearestOrEven)
    }

    // Multiplying or dividing by a power of ten can round,
    // so format the number instead, which rounds its exact value.
    if precision > 0 {
        // Like CPython, return the number unchanged when the precision
        // is past the last digit of any `Double`.
        // A number this large also has no fractional digits.
        guard precision <= 323, number.magnitude < 0x1p52 else { return number }
        return Double(String(format: "%.\(precision)f", number)) ?? number
    }

    // Like CPython, round to zero when the precision is past the first digit of any `Double`.
    guard precision >= -308 else {
        return Double(signOf: number, magnitudeOf: 0)
    }
    let integer = number.magnitude.rounded(.down)
    let integerDigits = String(format: "%.0f", integer)
    let keptDigits = integerDigits.count + precision
    if keptDigits > 0 {
        let rounded = Double(String(format: "%.\(keptDigits - 1)e", number)) ?? .infinity
        guard rounded.isFinite else {
            throw JinjaError.runtime("Rounded value is too large in round(\(number), \(precision))")
        }
        return rounded
    }
    // No digits are left, so the result is zero, or one unit for more than half of a unit.
    // Compare the exact digits, because half of a unit above 1e22 might not be exact as a `Double`.
    let halfDigits = "5" + String(repeating: "0", count: integerDigits.count - 1)
    let roundsUp =
        keptDigits == 0
        && (integerDigits > halfDigits || (integerDigits == halfDigits && number.magnitude > integer))
    let unit = Double("1e\(integerDigits.count)") ?? .infinity
    return Double(signOf: number, magnitudeOf: roundsUp ? unit : 0)
}

/// The most bytes that a template can allocate at once by repeating one value,
/// as in `'-' * 80`, the padding of `center` and `batch`,
/// the indentation of `indent` and `tojson`, or the list of slices that `slice` makes.
///
/// Jinja2 has no such limit:
/// Python raises `MemoryError` when an allocation fails,
/// but Swift stops the process.
/// So swift-jinja throws before it makes one of these allocations larger than this.
/// The limit applies to each allocation, not to the total memory that a template uses.
/// 256 MiB is far more than a chat template renders
/// (a prompt of one million tokens is about 4 MB of text)
/// and far less than the gigabytes that would exhaust the memory of a phone.
internal let maximumRepetitionSize = 1 << 28

/// Returns a string repeated `count` times, as Python's `str * int` does.
///
/// A count of zero or less gives an empty string.
///
/// - Parameters:
///   - string: The string to repeat.
///   - count: The number of times to repeat it.
/// - Returns: The repeated string.
/// - Throws: `JinjaError.runtime` if the result would be larger than
///   ``maximumRepetitionSize`` bytes of UTF-8.
internal func repeatedString(_ string: String, count: Int) throws -> String {
    guard count > 0, !string.isEmpty else { return "" }
    let (size, overflow) = string.utf8.count.multipliedReportingOverflow(by: count)
    guard !overflow, size <= maximumRepetitionSize else {
        throw JinjaError.runtime(
            "Repeating a string \(count) times exceeds the limit of \(maximumRepetitionSize) bytes"
        )
    }
    return String(repeating: string, count: count)
}

/// Repeats the items of an array, as Python's `list * int` does,
/// with the limit of ``repeatedArray(_:count:)``.
internal func repeatedItems(_ items: [Value], count: Int) throws -> [Value] {
    guard count > 0, !items.isEmpty else { return [] }
    let (total, overflow) = items.count.multipliedReportingOverflow(by: count)
    // Check the size of the result before allocating any of it.
    var result = try repeatedArray(Value.null, count: overflow ? .max : total)
    for index in result.indices {
        result[index] = items[index % items.count]
    }
    return result
}

/// Returns an array of an element repeated `count` times, as Python's `list * int` does.
///
/// A count of zero or less gives an empty array.
///
/// - Parameters:
///   - element: The element to repeat.
///   - count: The number of times to repeat it.
/// - Returns: The array of repeated elements.
/// - Throws: `JinjaError.runtime` if the array's storage would be larger than
///   ``maximumRepetitionSize`` bytes.
internal func repeatedArray<Element>(_ element: Element, count: Int) throws -> [Element] {
    guard count > 0 else { return [] }
    let (size, overflow) = MemoryLayout<Element>.stride.multipliedReportingOverflow(by: count)
    guard !overflow, size <= maximumRepetitionSize else {
        throw JinjaError.runtime(
            "Repeating a value \(count) times exceeds the limit of \(maximumRepetitionSize) bytes"
        )
    }
    return Array(repeating: element, count: count)
}

/// Divides two integers and rounds once, as Python's `/` does.
///
/// Converting the operands to `Double` first rounds those above 2^53,
/// which can change the result.
/// - Precondition: The divisor isn't zero.
internal func quotient(_ dividend: Int, _ divisor: Int) -> Double {
    let exact = 1 << 53
    // Zero over a negative integer is -0.0.
    if dividend == 0 || (-exact ... exact).contains(dividend) && (-exact ... exact).contains(divisor) {
        return Double(dividend) / Double(divisor)
    }
    // Shift both magnitudes until their top bit is set, so that their quotient is above 1/2 and below 2,
    // and compute 64 bits of its fraction.
    let (a, b) = (dividend.magnitude, divisor.magnitude)
    let (shiftA, shiftB) = (a.leadingZeroBitCount, b.leadingZeroBitCount)
    let (whole, rest) = (a << shiftA).quotientAndRemainder(dividingBy: b << shiftB)
    let (fraction, remainder) = (b << shiftB).dividingFullWidth((high: rest, low: 0))
    // Keep the top 64 bits, and set the last one if any later bit is set,
    // so that converting to `Double` rounds correctly.
    var bits = fraction
    var exponent = -64
    if whole == 1 {
        bits = 1 << 63 | fraction >> 1 | fraction & 1
        exponent = -63
    }
    if remainder != 0 { bits |= 1 }
    let magnitude = Double(sign: .plus, exponent: exponent + shiftB - shiftA, significand: Double(bits))
    return (dividend < 0) != (divisor < 0) ? -magnitude : magnitude
}

/// Raises a double to a power, as Python's `**` does for floats.
///
/// - Throws: `JinjaError.runtime` for zero to a negative power,
///   or if the result of two finite numbers is too large.
internal func floatPower(_ base: Double, _ exponent: Double) throws -> Double {
    let result = pow(base, exponent)
    if result.isInfinite, base.isFinite, exponent.isFinite {
        throw JinjaError.runtime(
            base == 0
                ? "Zero can't be raised to a negative power"
                : "The result of \(base) ** \(exponent) is too large"
        )
    }
    return result
}

/// Divides as Python's `//` and `%` do for floats:
/// the quotient is rounded down, and the remainder has the sign of the divisor.
internal func floorDivision(_ dividend: Double, _ divisor: Double) throws -> (quotient: Double, remainder: Double) {
    guard divisor != 0 else { throw JinjaError.runtime("Division by zero") }
    var remainder = fmod(dividend, divisor)
    var quotient = (dividend - remainder) / divisor
    if remainder == 0 {
        remainder = Double(signOf: divisor, magnitudeOf: 0)
    } else if (divisor < 0) != (remainder < 0) {
        remainder += divisor
        quotient -= 1
    }
    guard quotient != 0 else {
        return (Double(signOf: dividend / divisor, magnitudeOf: 0), remainder)
    }
    let floored = floor(quotient)
    return (quotient - floored > 0.5 ? floored + 1 : floored, remainder)
}

/// Converts a double to an integer, rounding toward zero as Python's `int()` does.
///
/// - Parameter value: The double to convert.
/// - Returns: The integer part of the double.
/// - Throws: `JinjaError.runtime` if the double is infinite, NaN,
///   or outside the range of `Int`.
internal func truncatedInt(_ value: Double) throws -> Int {
    guard let int = Int(exactly: value.rounded(.towardZero)) else {
        throw JinjaError.runtime("Cannot convert \(value) to an integer")
    }
    return int
}

extension Unicode.Scalar {
    /// Whether Python's `str.isspace()` is true for this scalar:
    /// Unicode's `White_Space` property and the separators U+001C through U+001F.
    var isPythonWhitespace: Bool {
        properties.isWhitespace || (0x1C ... 0x1F).contains(value)
    }
}

/// Splits a string into lines as Python's `str.splitlines()` does.
///
/// The line boundaries are `\n`, `\r`, `\r\n`, `\v`, `\f`, U+001C through U+001E,
/// U+0085, U+2028, and U+2029.
/// The result has no empty last line for a string that ends with a boundary.
internal func pythonSplitLines(_ string: String, keepingEnds: Bool = false) -> [String] {
    var lines: [String] = []
    var line = String.UnicodeScalarView()
    var scalars = string.unicodeScalars.makeIterator()
    var pending = scalars.next()
    while let scalar = pending {
        pending = scalars.next()
        switch scalar.value {
        case 0x0A, 0x0B, 0x0C, 0x0D, 0x1C, 0x1D, 0x1E, 0x85, 0x2028, 0x2029:
            if keepingEnds { line.append(scalar) }
            if scalar == "\r", let next = pending, next == "\n" {
                if keepingEnds { line.append(next) }
                pending = scalars.next()
            }
            lines.append(String(line))
            line = String.UnicodeScalarView()
        default:
            line.append(scalar)
        }
    }
    if !line.isEmpty { lines.append(String(line)) }
    return lines
}

extension String {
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
}

/// Decodes HTML character references as Python's `html.unescape()` does.
///
/// It decodes named references from the HTML5 table, with or without a semicolon,
/// and decimal and hexadecimal references,
/// replacing the code points that HTML5 forbids as Python does.
internal func htmlUnescape(_ string: String) -> String {
    guard string.contains("&") else { return string }
    let scalars = Array(string.unicodeScalars)
    var result = String.UnicodeScalarView()
    var index = 0

    func isDigit(_ scalar: Unicode.Scalar, radix: Int) -> Bool {
        Int(String(scalar), radix: radix) != nil
    }

    while index < scalars.count {
        guard scalars[index] == "&", index + 1 < scalars.count else {
            result.append(scalars[index])
            index += 1
            continue
        }
        var end = index + 1
        if scalars[end] == "#" {
            // `#[0-9]+;?` or `#[xX][0-9a-fA-F]+;?`
            var radix = 10
            var digitsStart = end + 1
            if digitsStart < scalars.count, scalars[digitsStart] == "x" || scalars[digitsStart] == "X" {
                radix = 16
                digitsStart += 1
            }
            end = digitsStart
            while end < scalars.count, isDigit(scalars[end], radix: radix) { end += 1 }
            guard end > digitsStart else {
                result.append(scalars[index])
                index += 1
                continue
            }
            let digits = String(String.UnicodeScalarView(scalars[digitsStart ..< end]))
            if end < scalars.count, scalars[end] == ";" { end += 1 }
            result.append(contentsOf: decodedCharacterReference(Int(digits, radix: radix)).unicodeScalars)
            index = end
            continue
        }
        // HTML entity names are ASCII. Swift string keys would also match
        // canonically equivalent scalars, such as the Kelvin sign for K.
        while end < scalars.count, end - index - 1 < 32, scalars[end].isASCII,
            !"\t\n\u{0C} <&#;".unicodeScalars.contains(scalars[end])
        {
            end += 1
        }
        guard end > index + 1 else {
            result.append(scalars[index])
            index += 1
            continue
        }
        if end < scalars.count, scalars[end] == ";" { end += 1 }
        let name = Array(scalars[(index + 1) ..< end])
        result.append(contentsOf: decodedNamedReference(name).unicodeScalars)
        index = end
    }
    return String(result)
}

/// Decodes a numeric character reference; `nil` is a number too large for `Int`.
private func decodedCharacterReference(_ number: Int?) -> String {
    let replacements: [Int: String] = [
        0x00: "\u{FFFD}", 0x0D: "\r", 0x80: "\u{20AC}", 0x81: "\u{81}", 0x82: "\u{201A}",
        0x83: "\u{192}", 0x84: "\u{201E}", 0x85: "\u{2026}", 0x86: "\u{2020}", 0x87: "\u{2021}",
        0x88: "\u{2C6}", 0x89: "\u{2030}", 0x8A: "\u{160}", 0x8B: "\u{2039}", 0x8C: "\u{152}",
        0x8D: "\u{8D}", 0x8E: "\u{17D}", 0x8F: "\u{8F}", 0x90: "\u{90}", 0x91: "\u{2018}",
        0x92: "\u{2019}", 0x93: "\u{201C}", 0x94: "\u{201D}", 0x95: "\u{2022}", 0x96: "\u{2013}",
        0x97: "\u{2014}", 0x98: "\u{2DC}", 0x99: "\u{2122}", 0x9A: "\u{161}", 0x9B: "\u{203A}",
        0x9C: "\u{153}", 0x9D: "\u{9D}", 0x9E: "\u{17E}", 0x9F: "\u{178}",
    ]
    guard let number, number <= 0x10FFFF else { return "\u{FFFD}" }
    if let replacement = replacements[number] { return replacement }
    guard let scalar = Unicode.Scalar(number) else { return "\u{FFFD}" }  // surrogates
    let value = scalar.value
    let isInvalid =
        (0x01 ... 0x08).contains(value) || (0x0E ... 0x1F).contains(value)
        || (0x7F ... 0x9F).contains(value) || (0xFDD0 ... 0xFDEF).contains(value)
        || value == 0x0B || value & 0xFFFE == 0xFFFE
    return isInvalid ? "" : String(scalar)
}

/// Decodes a named character reference, or the longest name that begins it.
private func decodedNamedReference(_ name: [Unicode.Scalar]) -> String {
    let text = String(String.UnicodeScalarView(name))
    if let value = htmlEntities[text] { return value }
    // Python tries each shorter prefix, down to two characters.
    var length = name.count - 1
    while length > 1 {
        let prefix = String(String.UnicodeScalarView(name[..<length]))
        if let value = htmlEntities[prefix] {
            return value + String(String.UnicodeScalarView(name[length...]))
        }
        length -= 1
    }
    return "&" + text
}

/// Prepares a string for numeric parsing as CPython does for `int()` and `float()`.
///
/// CPython replaces each non-ASCII whitespace character with a space,
/// and then ignores leading and trailing ASCII whitespace.
/// So U+3000 IDEOGRAPHIC SPACE is stripped,
/// but U+200B ZERO WIDTH SPACE and the ASCII separators U+001C through U+001F aren't.
///
/// CPython also accepts non-ASCII decimal digits, using its own Unicode tables.
/// This function doesn't, because Swift's tables can differ from CPython's,
/// so it replaces every other non-ASCII character with `?`, which no parser accepts.
///
/// - Parameter string: The string to prepare.
/// - Returns: An ASCII string to pass to ``pythonInt(_:base:)`` or ``pythonFloat(_:)``.
internal func pythonNumericText(_ string: String) -> String {
    var scalars = String.UnicodeScalarView()
    for scalar in string.unicodeScalars {
        if scalar.isASCII {
            scalars.append(scalar)
        } else if scalar.properties.isWhitespace {
            scalars.append(" ")
        } else {
            scalars.append("?")
        }
    }
    let isSpace: (Unicode.Scalar) -> Bool = { " \t\n\u{0B}\u{0C}\r".unicodeScalars.contains($0) }
    guard let first = scalars.firstIndex(where: { !isSpace($0) }),
        let last = scalars.lastIndex(where: { !isSpace($0) })
    else { return "" }
    return String(scalars[first ... last])
}

/// Parses an integer as Python's `int(text, base)` does.
///
/// The base is 0 or 2 through 36.
/// With base 0, a `0x`, `0o`, or `0b` prefix selects the base, and the default is 10,
/// where a nonzero number can't start with `0`.
/// With base 16, 8, or 2, the matching prefix is allowed.
/// A single underscore may separate two digits or follow a prefix.
///
/// - Parameters:
///   - text: A string from ``pythonNumericText(_:)``.
///   - base: The base.
/// - Returns: The integer, or `nil` if Python raises `ValueError`
///   or the integer is outside the range of `Int`.
internal func pythonInt(_ text: String, base: Int) -> Int? {
    guard base == 0 || (2 ... 36).contains(base) else { return nil }
    let scalars = Array(text.unicodeScalars)
    var index = 0
    var isNegative = false
    if index < scalars.count, scalars[index] == "+" || scalars[index] == "-" {
        isNegative = scalars[index] == "-"
        index += 1
    }

    var base = base
    var hasPrefix = false
    if index + 1 < scalars.count, scalars[index] == "0" {
        let prefixBase: Int? =
            switch scalars[index + 1] {
            case "x", "X": 16
            case "o", "O": 8
            case "b", "B": 2
            default: nil
            }
        if let prefixBase, base == 0 || base == prefixBase {
            base = prefixBase
            hasPrefix = true
            index += 2
            if index < scalars.count, scalars[index] == "_" { index += 1 }
        }
    }
    let rejectsLeadingZero = base == 0
    if base == 0 { base = 10 }

    var value = 0
    var digitCount = 0
    var startsWithZero = false
    var followsUnderscore = hasPrefix
    while index < scalars.count {
        let scalar = scalars[index]
        index += 1
        if scalar == "_" {
            guard digitCount > 0, !followsUnderscore else { return nil }
            followsUnderscore = true
            continue
        }
        guard let digit = Int(String(scalar), radix: 36), digit < base else { return nil }
        if digitCount == 0 { startsWithZero = digit == 0 }
        digitCount += 1
        followsUnderscore = false
        // Accumulate toward the sign so that `Int.min` fits.
        let (product, productOverflow) = value.multipliedReportingOverflow(by: base)
        let (sum, sumOverflow) =
            isNegative ? product.subtractingReportingOverflow(digit) : product.addingReportingOverflow(digit)
        guard !productOverflow, !sumOverflow else { return nil }
        value = sum
    }
    guard digitCount > 0, !followsUnderscore else { return nil }
    if rejectsLeadingZero, startsWithZero, value != 0 { return nil }
    return value
}

/// Parses a number with Python's `float()` syntax.
///
/// The syntax is an optional sign, ASCII digits with an optional decimal point,
/// and an optional exponent, where a single underscore may separate two digits,
/// or `inf`, `infinity`, or `nan` in any case after an optional sign.
/// Swift's `Double(_:)` also accepts hexadecimal floats such as `0x1p2`,
/// which Python rejects.
///
/// - Parameter text: A string from ``pythonNumericText(_:)``.
/// - Returns: The number, or `nil` if Python raises `ValueError`.
internal func pythonFloat(_ text: String) -> Double? {
    let digits = #"[0-9](?:_?[0-9])*"#
    let decimal = #"[+-]?(?:\#(digits)(?:\.(?:\#(digits))?)?|\.\#(digits))(?:[eE][+-]?\#(digits))?"#
    if let regex = try? Regex(decimal), (try? regex.wholeMatch(in: text)) != nil {
        return Double(text.replacingOccurrences(of: "_", with: ""))
    }
    let isNegative = text.hasPrefix("-")
    let name = (text.hasPrefix("+") || isNegative ? String(text.dropFirst()) : text).lowercased()
    switch name {
    case "inf", "infinity": return isNegative ? -.infinity : .infinity
    case "nan": return .nan
    default: return nil
    }
}
