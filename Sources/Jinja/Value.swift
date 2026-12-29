import Foundation
@_exported import OrderedCollections

/// Represents values in Jinja template expressions and variables.
///
/// Values are the runtime representation of data in Jinja templates,
/// supporting various types including primitives, collections, and callable objects.
public enum Value: Sendable {
    /// Null value representing absence of data.
    case null
    /// Undefined value for uninitialized variables.
    case undefined
    /// Boolean value (`true` or `false`).
    case boolean(Bool)
    /// Integer numeric value.
    case int(Int)
    /// Floating-point numeric value.
    case double(Double)
    /// String value containing text data.
    case string(String)
    /// Array containing ordered collection of values.
    case array([Value])
    /// Object containing key-value pairs with preserved insertion order.
    case object(OrderedDictionary<ObjectKey, Value>)
    /// Function value that can be called with arguments.
    case function(@Sendable ([Value], [String: Value], Environment) throws -> Value)
    /// Macro value that can be invoked with arguments.
    case macro(Macro)

    /// Creates a Value from any Swift value.
    ///
    /// This initializer attempts to convert common Swift types to their Jinja equivalents.
    /// Supported types include strings, numbers, booleans, arrays, dictionaries, and macros.
    ///
    /// - Parameter value: The Swift value to convert
    /// - Throws: `JinjaError.runtime` if the value type cannot be converted
    public init(any value: Any?) throws {
        switch value {
        case let value as Value:
            self = value
        case nil:
            self = .null
        case let str as String:
            self = .string(str)
        case let int as Int:
            self = .int(int)
        case let int as any BinaryInteger:
            // Bridge non-`Int` integer widths,
            // for example `Int64` from a JSON round-trip, `Int32`, or `UInt…`.
            // Fall back to `.double` when the value doesn't fit in `Int`.
            self = Int(exactly: int).map(Value.int) ?? .double(Double(int))
        case let double as Double:
            self = .double(double)
        case let float as Float:
            self = .double(Double(float))
        case let bool as Bool:
            self = .boolean(bool)
        case let array as [Any?]:
            let values = try array.map { try Value(any: $0) }
            self = .array(values)
        case let dict as [String: Any?]:
            var orderedDict = OrderedDictionary<ObjectKey, Value>()
            for (key, value) in dict.sorted(by: { $0.key < $1.key }) {
                orderedDict[.string(key)] = try Value(any: value)
            }
            self = .object(orderedDict)
        case let macro as Macro:
            self = .macro(macro)
        default:
            // `value` is guaranteed to be non-nil here because `case nil` is handled above.
            // If it's a non-nil `Optional` erased into `Any` —
            // for example, a missing template member that arrives as `Optional<Any>.some(.none)` —
            // unwrap it and retry so that it degrades to null.
            let unwrapped = value!
            let mirror = Mirror(reflecting: unwrapped)
            guard mirror.displayStyle == .optional else {
                throw JinjaError.runtime(
                    "Cannot convert value of type \(type(of: unwrapped)) to Jinja Value"
                )
            }
            self = try Value(any: mirror.children.first?.value)
        }
    }

    /// Creates an object value from a dictionary keyed by strings.
    ///
    /// This is a source-compatibility affordance for callers written against versions of the
    /// library where object values were keyed by `String` rather than ``ObjectKey``. Each key is
    /// wrapped as ``ObjectKey/string(_:)`` while preserving the dictionary's insertion order.
    ///
    /// - Parameter dictionary: The string-keyed key-value pairs to store, in order.
    /// - Returns: An object value with the equivalent ``ObjectKey``-keyed storage.
    @_disfavoredOverload
    public static func object(_ dictionary: OrderedDictionary<String, Value>) -> Value {
        var storage = OrderedDictionary<ObjectKey, Value>(minimumCapacity: dictionary.count)
        for (key, value) in dictionary {
            storage[.string(key)] = value
        }
        return .object(storage)
    }

    /// Creates an object value from a dictionary keyed by strings.
    ///
    /// This is a source-compatibility affordance for callers written against versions of the
    /// library where object values were keyed by `String` rather than ``ObjectKey``. Each key is
    /// wrapped as ``ObjectKey/string(_:)``, and keys are stored in sorted order for deterministic
    /// output, matching ``init(any:)``.
    ///
    /// - Parameter dictionary: The string-keyed key-value pairs to store.
    /// - Returns: An object value with the equivalent ``ObjectKey``-keyed storage.
    @_disfavoredOverload
    public static func object(_ dictionary: [String: Value]) -> Value {
        var storage = OrderedDictionary<ObjectKey, Value>(minimumCapacity: dictionary.count)
        for key in dictionary.keys.sorted() {
            storage[.string(key)] = dictionary[key]
        }
        return .object(storage)
    }

    /// Creates a value from an object key.
    ///
    /// - Parameter key: The object key to convert
    public init(_ key: ObjectKey) {
        switch key {
        case let .string(string):
            self = .string(string)
        case let .int(int):
            self = .int(int)
        }
    }

    // MARK: Convenience type checks

    /// Returns whether the value is `null`.
    public var isNull: Bool {
        return self == .null
    }

    /// Returns whether the value is `undefined`.
    public var isUndefined: Bool {
        return self == .undefined
    }

    /// Returns `true` if this value is a boolean.
    public var isBoolean: Bool {
        if case .boolean = self { return true }
        return false
    }

    /// This value with a Boolean replaced by 0 or 1,
    /// because Python's `bool` is a subclass of `int`.
    var booleanAsInt: Value {
        if case let .boolean(value) = self { return .int(value ? 1 : 0) }
        return self
    }

    /// Returns `true` if this value is an integer.
    public var isInt: Bool {
        if case .int = self { return true }
        return false
    }

    /// Returns `true` if this value is a floating-point number.
    public var isDouble: Bool {
        if case .double = self { return true }
        return false
    }

    /// Returns `true` if this value is a string.
    public var isString: Bool {
        if case .string = self { return true }
        return false
    }

    /// Returns `true` if this value is an array.
    public var isArray: Bool {
        if case .array = self { return true }
        return false
    }

    /// Returns `true` if this value is an object.
    public var isObject: Bool {
        if case .object = self { return true }
        return false
    }

    /// Returns `true` if this value is a function.
    public var isFunction: Bool {
        if case .function = self { return true }
        return false
    }

    /// Returns `true` if this value is a macro.
    public var isMacro: Bool {
        if case .macro = self { return true }
        return false
    }

    /// Returns `true` if this value can be iterated over (array, object, or string).
    public var isIterable: Bool {
        if namespace != nil { return false }
        switch self {
        case .array, .object, .string: return true
        default: return false
        }
    }

    /// Returns `true` if this value is truthy in boolean context.
    public var isTruthy: Bool {
        switch self {
        case .null, .undefined: false
        case .boolean(let b): b
        case .double(let n): n != 0.0
        case .int(let i): i != 0
        case .string(let s): !s.isEmpty
        case .array(let a): !a.isEmpty
        case .object(let o): !o.isEmpty
        case .function: true
        case .macro: true
        }
    }

    // MARK: Operations

    /// Adds two values together.
    /// - Parameters:
    ///   - other: The value to add to the current value
    /// - Throws: `JinjaError.runtime` if the values cannot be added
    public func add(with other: Value) throws -> Value {
        switch (self, other) {
        // Python's booleans are the integers 0 and 1.
        case (.boolean, .boolean), (.boolean, .int), (.boolean, .double), (.int, .boolean), (.double, .boolean):
            return try booleanAsInt.add(with: other.booleanAsInt)
        case let (.int(a), .int(b)):
            return .int(try checkedInt(a.addingReportingOverflow(b), "\(a) + \(b)"))
        case let (.double(a), .double(b)):
            return .double(a + b)
        case let (.int(a), .double(b)):
            return .double(Double(a) + b)
        case let (.double(a), .int(b)):
            return .double(a + Double(b))
        case let (.string(a), .string(b)):
            return .string(a + b)
        case let (.string(a), b):
            return .string(a + b.description)
        case let (a, .string(b)):
            return .string(a.description + b)
        case let (.array(a), .array(b)):
            return .array(a + b)
        default:
            throw JinjaError.runtime("Cannot add values of different types (\(self) and \(other))")
        }
    }

    /// Joins the strings of two values, as Jinja2's `~` operator does.
    /// - Parameters:
    ///   - other: The value to concatenate to the current value
    public func concatenate(with other: Value) throws -> Value {
        .string(description + other.description)
    }

    /// Subtracts another value from the current value.
    /// - Parameters:
    ///   - other: The value to subtract from the current value
    /// - Throws: `JinjaError.runtime` if the values cannot be subtracted
    public func subtract(by other: Value) throws -> Value {
        // Python's booleans are the integers 0 and 1.
        switch (booleanAsInt, other.booleanAsInt) {
        case let (.int(a), .int(b)):
            return .int(try checkedInt(a.subtractingReportingOverflow(b), "\(a) - \(b)"))
        case let (.double(a), .double(b)):
            return .double(a - b)
        case let (.int(a), .double(b)):
            return .double(Double(a) - b)
        case let (.double(a), .int(b)):
            return .double(a - Double(b))
        default:
            throw JinjaError.runtime("Cannot subtract non-numeric values (\(self) and \(other))")
        }
    }

    /// Multiplies the current value by another value.
    /// - Parameters:
    ///   - other: The value to multiply the current value by
    /// - Throws: `JinjaError.runtime` if the values cannot be multiplied
    public func multiply(by other: Value) throws -> Value {
        // Python's booleans are the integers 0 and 1.
        switch (booleanAsInt, other.booleanAsInt) {
        case let (.int(a), .int(b)):
            return .int(try checkedInt(a.multipliedReportingOverflow(by: b), "\(a) * \(b)"))
        case let (.double(a), .double(b)):
            return .double(a * b)
        case let (.int(a), .double(b)):
            return .double(Double(a) * b)
        case let (.double(a), .int(b)):
            return .double(a * Double(b))
        // Python repeats a string zero times for a negative count.
        case let (.string(s), .int(n)):
            return .string(try repeatedString(s, count: n))
        case let (.int(n), .string(s)):
            return .string(try repeatedString(s, count: n))
        case let (.array(items), .int(n)), let (.int(n), .array(items)):
            return .array(try repeatedItems(items, count: n))
        default:
            throw JinjaError.runtime("Cannot multiply values of these types (\(self) and \(other))")
        }
    }

    /// Divides the current value by another value.
    /// - Parameters:
    ///   - other: The value to divide the current value by
    /// - Throws: `JinjaError.runtime` if the values cannot be divided
    public func divide(by other: Value) throws -> Value {
        // Python's booleans are the integers 0 and 1.
        switch (booleanAsInt, other.booleanAsInt) {
        case let (.int(a), .int(b)):
            guard b != 0 else { throw JinjaError.runtime("Division by zero") }
            return .double(quotient(a, b))
        case let (.double(a), .double(b)):
            guard b != 0 else { throw JinjaError.runtime("Division by zero") }
            return .double(a / b)
        case let (.int(a), .double(b)):
            guard b != 0 else { throw JinjaError.runtime("Division by zero") }
            return .double(Double(a) / b)
        case let (.double(a), .int(b)):
            guard b != 0 else { throw JinjaError.runtime("Division by zero") }
            return .double(a / Double(b))
        default:
            throw JinjaError.runtime("Cannot divide non-numeric values (\(self) and \(other))")
        }
    }

    /// Computes the modulo of the current value and another value.
    /// - Parameters:
    ///   - other: The value to compute the modulo of the current value by
    /// - Throws: `JinjaError.runtime` if the values cannot be moduloed
    public func modulo(by other: Value) throws -> Value {
        // Python's booleans are the integers 0 and 1.
        switch (booleanAsInt, other.booleanAsInt) {
        case let (.int(a), .int(b)):
            guard b != 0 else { throw JinjaError.runtime("Modulo by zero") }
            // `Int.min % -1` overflows in Swift; the remainder is 0.
            let remainder = a.remainderReportingOverflow(dividingBy: b).partialValue
            // Python's `%` takes the sign of the divisor; Swift's takes the sign of the dividend.
            return .int(remainder != 0 && (remainder < 0) != (b < 0) ? remainder + b : remainder)
        case let (.double(a), .double(b)):
            return .double(try floorDivision(a, b).remainder)
        case let (.int(a), .double(b)):
            return .double(try floorDivision(Double(a), b).remainder)
        case let (.double(a), .int(b)):
            return .double(try floorDivision(a, Double(b)).remainder)
        case (.string(let format), _):
            return .string(try pythonPercentFormat(string: format, args: [other], mapping: other))
        default:
            throw JinjaError.runtime("Modulo operation requires numbers (\(self) and \(other))")
        }
    }

    /// Computes the floor division of the current value and another value.
    /// - Parameters:
    ///   - other: The value to compute the floor division of the current value by
    /// - Throws: `JinjaError.runtime` if the values cannot be floor divided
    public func floorDivide(by other: Value) throws -> Value {
        // Python's booleans are the integers 0 and 1.
        switch (booleanAsInt, other.booleanAsInt) {
        case let (.int(a), .int(b)):
            guard b != 0 else { throw JinjaError.runtime("Division by zero") }
            // Swift's integer division truncates toward zero; Python's `//` floors.
            let quotient = try checkedInt(a.dividedReportingOverflow(by: b), "\(a) // \(b)")
            let flooring = a % b != 0 && (a < 0) != (b < 0)
            return .int(flooring ? quotient - 1 : quotient)
        case let (.double(a), .double(b)):
            return .double(try floorDivision(a, b).quotient)
        case let (.int(a), .double(b)):
            return .double(try floorDivision(Double(a), b).quotient)
        case let (.double(a), .int(b)):
            return .double(try floorDivision(a, Double(b)).quotient)
        default:
            throw JinjaError.runtime(
                "Cannot floor divide non-numeric values (\(self) and \(other))"
            )
        }
    }

    /// Raises the current value to the power of another value.
    /// - Parameters:
    ///   - other: The value to raise the current value to the power of
    /// - Throws: `JinjaError.runtime` if the values cannot be raised to a power
    public func power(by other: Value) throws -> Value {
        // Python's booleans are the integers 0 and 1.
        switch (booleanAsInt, other.booleanAsInt) {
        case let (.int(a), .int(b)):
            guard b >= 0 else {
                return .double(try floatPower(Double(a), Double(b)))
            }
            // Exponentiation by squaring, which is exact where `pow` on doubles is not.
            var result = 1
            var base = a
            var exponent = b
            while exponent > 0 {
                if exponent & 1 == 1 {
                    result = try checkedInt(result.multipliedReportingOverflow(by: base), "\(a) ** \(b)")
                }
                exponent >>= 1
                if exponent > 0 {
                    base = try checkedInt(base.multipliedReportingOverflow(by: base), "\(a) ** \(b)")
                }
            }
            return .int(result)
        case let (.double(a), .double(b)):
            return .double(try floatPower(a, b))
        case let (.int(a), .double(b)):
            return .double(try floatPower(Double(a), b))
        case let (.double(a), .int(b)):
            return .double(try floatPower(a, Double(b)))
        default:
            throw JinjaError.runtime(
                "Cannot raise non-numeric values to a power (\(self) and \(other))"
            )
        }
    }

    /// Compares the current value to another value, as Python's `<` does.
    ///
    /// Two `none` or two undefined values have no order, so comparing them throws,
    /// but they are equal as items of two lists.
    /// A NaN has no order either, and compares as equal here.
    /// - Parameters:
    ///   - other: The value to compare the current value to
    /// - Throws: `JinjaError.runtime` if the values cannot be compared
    public func compare(to other: Value) throws -> Int {
        try order(relativeTo: other) ?? 0
    }

    /// Whether the order of this value and another satisfies a condition on ``compare(to:)``,
    /// which is false if a NaN decides the order, as in Python.
    func isOrdered(with other: Value, _ condition: (Int) -> Bool) throws -> Bool {
        try order(relativeTo: other).map(condition) ?? false
    }

    /// The result of ``compare(to:)``, or `nil` if a NaN decides it.
    private func order(relativeTo other: Value) throws -> Int? {
        switch (self, other) {
        case let (.int(a), .int(b)):
            return a < b ? -1 : a > b ? 1 : 0
        case let (.double(a), .double(b)):
            return a < b ? -1 : a > b ? 1 : a == b ? 0 : nil
        case let (.int(a), .double(b)):
            return Self.compareExactly(a, b)
        case let (.double(a), .int(b)):
            return Self.compareExactly(b, a).map { -$0 }
        case let (.string(a), .string(b)):
            return a.isPythonLess(than: b) ? -1 : b.isPythonLess(than: a) ? 1 : 0
        case (.boolean, .boolean), (.boolean, .int), (.boolean, .double),
            (.int, .boolean), (.double, .boolean):
            // Python orders booleans as the integers 0 and 1.
            return try booleanAsInt.order(relativeTo: other.booleanAsInt)
        case let (.array(a), .array(b)):
            // Python compares lists by their first items that aren't equal, or else by length.
            for (left, right) in zip(a, b) where !left.isEquivalent(to: right) {
                return try left.order(relativeTo: right)
            }
            return a.count < b.count ? -1 : a.count > b.count ? 1 : 0
        default:
            throw JinjaError.runtime(
                "Cannot compare values of different types (\(self) and \(other))"
            )
        }
    }

    /// Compares an integer with a double without rounding the integer, as Python does.
    ///
    /// Converting a large integer to a double can round it to an adjacent value,
    /// so this compares the integer with the double's integral part instead,
    /// and then with its fractional part.
    /// The result is `nil` for NaN, which has no order.
    private static func compareExactly(_ a: Int, _ b: Double) -> Int? {
        if b.isNaN { return nil }
        // Double(Int.max) is 2^63, the first double above every Int.
        if b >= Double(Int.max) { return -1 }
        if b < Double(Int.min) { return 1 }
        let integral = b.rounded(.towardZero)
        let whole = Int(integral)
        if a != whole { return a < whole ? -1 : 1 }
        let fraction = b - integral
        return fraction > 0 ? -1 : fraction < 0 ? 1 : 0
    }

    /// Checks if the current value is contained in another value.
    /// - Parameters:
    ///   - collection: The value to check if the current value is contained in
    /// - Throws: `JinjaError.runtime` if the values cannot be checked for containment
    public func isContained(in collection: Value) throws -> Bool {
        switch collection {
        case .undefined:
            return false
        case let .array(items):
            return items.contains { self.canBeSameObject(as: $0) || self.isEquivalent(to: $0) }
        case let .string(str):
            guard case let .string(substr) = self else { return false }
            return str.pythonContains(substr)
        case let .object(dict):
            try Namespace.requireMapping(dict)
            guard let key = ObjectKey(equalTo: self) else { return false }
            return dict.keys.contains(key)

        default:
            throw JinjaError.runtime(
                "'in' operator requires iterable on right side (\(collection))"
            )
        }
    }

    /// Whether two values can be the same object in Python.
    ///
    /// Values have no identity, so this is true for equal values of the same type.
    /// A NaN doesn't equal itself, but the same NaN can be in two places.
    func canBeSameObject(as other: Value) -> Bool {
        switch (self, other) {
        case let (.double(a), .double(b)) where a.isNaN: b.isNaN
        case (.object, .object): self == other && isEquivalent(to: other)
        default: self == other
        }
    }

    /// Checks if the current value is equivalent to another value.
    ///
    /// This is similar to `==`, but compares numbers as Python does:
    /// an `Int` and a `Double` are equivalent if they represent the same number,
    /// and `true` and `false` are equivalent to 1 and 0.
    /// The order of an object's keys doesn't matter,
    /// and strings are equivalent if they have the same code points.
    ///
    /// - Parameters:
    ///   - other: The value to compare for equivalence.
    /// - Returns: `true` if the values are equivalent, otherwise `false`.
    public func isEquivalent(to other: Value) -> Bool {
        switch (self, other) {
        case let (.int(a), .int(b)):
            return a == b
        case let (.double(a), .double(b)):
            return a == b
        case let (.int(a), .double(b)):
            return Int(exactly: b) == a
        case let (.double(a), .int(b)):
            return Int(exactly: a) == b
        case let (.string(a), .string(b)):
            return a.isPythonEqual(to: b)
        case let (.boolean(a), .boolean(b)):
            return a == b
        // Python's `bool` is a subclass of `int`, so `True == 1` and `False == 0.0`.
        case let (.boolean(a), .int(b)), let (.int(b), .boolean(a)):
            return (a ? 1 : 0) == b
        case let (.boolean(a), .double(b)), let (.double(b), .boolean(a)):
            return (a ? 1.0 : 0.0) == b
        case (.null, .null):
            return true
        case (.undefined, .undefined):
            return true
        case let (.array(a), .array(b)):
            guard a.count == b.count else { return false }
            return zip(a, b).allSatisfy { $0.isEquivalent(to: $1) }
        case let (.object(a), .object(b)):
            if let namespace = Namespace.get(a) { return namespace == Namespace.get(b) }
            if Namespace.get(b) != nil { return false }
            return a.count == b.count
                && a.allSatisfy { key, value in b[key].map(value.isEquivalent) ?? false }
        case let (.macro(a), .macro(b)):
            return a == b
        default:
            // .function and mixed types
            return false
        }
    }
}

// MARK: - CustomStringConvertible

extension Value: CustomStringConvertible {
    /// String representation of the value for template output.
    public var description: String {
        switch self {
        case .string(let s): return s
        case .int(let i): return String(i)
        case .double, .boolean, .null, .array, .object, .macro: return pythonRepr
        case .undefined: return ""
        case .function: return "[Function]"
        }
    }

    /// The value as Python's `repr()` writes it.
    ///
    /// Python prints each element of a list or dict with `repr()`,
    /// so strings are quoted and escaped,
    /// booleans, none, and undefined print as `True`, `False`, `None`, and `Undefined`,
    /// and floats use Python's shortest round-trip form.
    /// A function keeps its ``description``,
    /// because Python's representation of a function shows its memory address.
    var pythonRepr: String { pythonRepr(inside: []) }

    /// - Parameter namespaces: The identities of the namespaces that contain this value.
    ///   Python prints a namespace inside itself as `<Namespace {...}>`.
    private func pythonRepr(inside namespaces: Set<UUID>) -> String {
        switch self {
        case .string(let s): return s.pythonRepr
        case .double(let n):
            if n.isNaN { return "nan" }
            if n.isInfinite { return n < 0 ? "-inf" : "inf" }
            return JSON.pythonRepr(n)
        case .int(let i): return String(i)
        case .boolean(let b): return b ? "True" : "False"
        case .null: return "None"
        case .undefined: return "Undefined"
        case .array(let a):
            return "[\(a.map { $0.pythonRepr(inside: namespaces) }.joined(separator: ", "))]"
        case .object(let o):
            if let namespace = Namespace.get(o) {
                guard !namespaces.contains(namespace.identity) else { return "<Namespace {...}>" }
                let attributes = Value.object(namespace.attributes)
                return "<Namespace \(attributes.pythonRepr(inside: namespaces.union([namespace.identity])))>"
            }
            let items = o.map { "\(Value($0.key).pythonRepr): \($0.value.pythonRepr(inside: namespaces))" }
            return "{\(items.joined(separator: ", "))}"
        case .function: return description
        case .macro(let m): return "<Macro \(m.name.pythonRepr)>"
        }
    }
}

extension String {
    /// The string as Python's `repr()` writes it.
    ///
    /// The string is in single quotes,
    /// or in double quotes if it contains a single quote and no double quote.
    /// Backslashes, the enclosing quote, and nonprintable characters are escaped.
    ///
    /// See: https://github.com/python/cpython/blob/main/Objects/unicodeobject.c (`unicode_repr`)
    var pythonRepr: String {
        let quote: Unicode.Scalar =
            unicodeScalars.contains("'") && !unicodeScalars.contains("\"") ? "\"" : "'"
        var result = String.UnicodeScalarView()
        result.append(quote)
        for scalar in unicodeScalars {
            switch scalar {
            case quote, "\\":
                result.append("\\")
                result.append(scalar)
            case "\t": result.append(text: "\\t")
            case "\n": result.append(text: "\\n")
            case "\r": result.append(text: "\\r")
            case " " ... "~":
                result.append(scalar)
            default:
                if !scalar.isASCII && scalar.isPythonPrintable {
                    result.append(scalar)
                } else {
                    let (prefix, width) =
                        switch scalar.value {
                        case ..<0x100: ("\\x", 2)
                        case ..<0x10000: ("\\u", 4)
                        default: ("\\U", 8)
                        }
                    let hex = String(scalar.value, radix: 16)
                    result.append(text: prefix)
                    result.append(text: String(repeating: "0", count: width - hex.count))
                    result.append(text: hex)
                }
            }
        }
        result.append(quote)
        return String(result)
    }
}

extension Unicode.Scalar {
    /// Whether Python's `str.isprintable()` treats the character as printable.
    ///
    /// Python treats characters in the Other and Separator categories as nonprintable,
    /// except for the ASCII space.
    fileprivate var isPythonPrintable: Bool {
        switch properties.generalCategory {
        case .control, .format, .surrogate, .privateUse, .unassigned,
            .lineSeparator, .paragraphSeparator, .spaceSeparator:
            return self == " "
        default:
            return true
        }
    }
}

// MARK: - Equatable

extension Value: Equatable {
    /// Compares two values for equality.
    ///
    /// Strings are equal if they have the same code points,
    /// so a precomposed character doesn't equal its decomposed form.
    public static func == (lhs: Value, rhs: Value) -> Bool {
        switch (lhs, rhs) {
        case let (.string(lhs), .string(rhs)): return lhs.isPythonEqual(to: rhs)
        case let (.double(lhs), .double(rhs)): return lhs == rhs
        case let (.int(lhs), .int(rhs)): return lhs == rhs
        case let (.boolean(lhs), .boolean(rhs)): return lhs == rhs
        case (.null, .null): return true
        case (.undefined, .undefined): return true
        case let (.array(lhs), .array(rhs)): return lhs == rhs
        case let (.object(lhs), .object(rhs)):
            if let namespace = Namespace.get(lhs) { return namespace == Namespace.get(rhs) }
            if Namespace.get(rhs) != nil { return false }
            return lhs == rhs
        case (.function, .function): return false
        case let (.macro(lhs), .macro(rhs)): return lhs == rhs
        default: return false
        }
    }
}

// MARK: - Hashable

extension Value: Hashable {
    /// Hashes the value into the given hasher.
    public func hash(into hasher: inout Hasher) {
        switch self {
        case let .string(value): hasher.combine(value)
        case let .double(value): hasher.combine(value)
        case let .int(value): hasher.combine(value)
        case let .boolean(value): hasher.combine(value)
        case .null: hasher.combine(0)
        case .undefined: hasher.combine(0)
        case let .array(value): hasher.combine(value)
        case let .object(value):
            if let namespace = Namespace.get(value) {
                hasher.combine(namespace)
            } else {
                hasher.combine(value)
            }
        case .function: hasher.combine(0)
        case .macro(let m): hasher.combine(m)
        }
    }
}

// MARK: - Encodable

extension Value: Encodable {
    public func encode(to encoder: Encoder) throws {
        switch self {
        case let .object(value):
            try Namespace.requireMapping(value)
            var keyedContainer = encoder.container(keyedBy: ObjectKey.self)
            var seenStringValues: Set<String> = []
            for key in value.keys.sorted() {
                guard let encodedValue = value[key] else { continue }
                let stringKey = key.stringValue
                guard seenStringValues.insert(stringKey).inserted else {
                    throw EncodingError.invalidValue(
                        self,
                        EncodingError.Context(
                            codingPath: encoder.codingPath,
                            debugDescription:
                                "Cannot encode object with colliding keys that both serialize to \"\(stringKey)\""
                        )
                    )
                }
                try keyedContainer.encode(encodedValue, forKey: key)
            }
        case let .string(value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case let .double(value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case let .int(value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case let .boolean(value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .null:
            var container = encoder.singleValueContainer()
            try container.encodeNil()
        case .undefined:
            var container = encoder.singleValueContainer()
            try container.encodeNil()
        case let .array(value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .function:
            throw EncodingError.invalidValue(
                self,
                EncodingError.Context(
                    codingPath: encoder.codingPath,
                    debugDescription: "Cannot encode function values"
                )
            )
        case .macro(let m):
            var container = encoder.singleValueContainer()
            try container.encode(m)
        }
    }
}

// MARK: - Decodable

extension Value: Decodable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let string = try? container.decode(String.self) {
            self = .string(string)
        } else if let integer = try? container.decode(Int.self) {
            self = .int(integer)
        } else if let number = try? container.decode(Double.self) {
            self = .double(number)
        } else if let boolean = try? container.decode(Bool.self) {
            self = .boolean(boolean)
        } else if let value = try? container.decode([Value].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: Value].self) {
            var orderedDictionary: OrderedDictionary<ObjectKey, Value> = [:]
            for key in value.keys.sorted() {
                orderedDictionary[.string(key)] = value[key]
            }
            self = .object(orderedDictionary)
        } else if let macro = try? container.decode(Macro.self) {
            self = .macro(macro)
        } else {
            throw DecodingError.typeMismatch(
                Value.self,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Cannot decode Value from any supported container type"
                )
            )

        }
    }
}

// MARK: - ExpressibleByNilLiteral

extension Value: ExpressibleByNilLiteral {
    public init(nilLiteral: ()) {
        self = .null
    }
}

// MARK: - ExpressibleByBooleanLiteral

extension Value: ExpressibleByBooleanLiteral {
    public init(booleanLiteral value: Bool) {
        self = .boolean(value)
    }
}

// MARK: - ExpressibleByIntegerLiteral

extension Value: ExpressibleByIntegerLiteral {
    public init(integerLiteral value: Int) {
        self = .int(value)
    }
}

// MARK: - ExpressibleByFloatLiteral

extension Value: ExpressibleByFloatLiteral {
    public init(floatLiteral value: Double) {
        self = .double(value)
    }
}

// MARK: - ExpressibleByStringLiteral

extension Value: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        self = .string(value)
    }
}

// MARK: - ExpressibleByArrayLiteral

extension Value: ExpressibleByArrayLiteral {
    public init(arrayLiteral elements: Value...) {
        self = .array(elements)
    }
}

// MARK: - ExpressibleByDictionaryLiteral

extension Value: ExpressibleByDictionaryLiteral {
    /// Creates an object value from a dictionary literal.
    ///
    /// Keys use `String` (rather than ``ObjectKey``) so that dictionary literals with dynamic
    /// string keys, such as `[someString: value]`, remain source compatible. Each key is stored
    /// as ``ObjectKey/string(_:)``. To create an object with integer keys, use ``object(_:)-swift.type.method``
    /// with an explicitly ``ObjectKey``-keyed dictionary.
    public init(dictionaryLiteral elements: (String, Value)...) {
        var dict = OrderedDictionary<ObjectKey, Value>(minimumCapacity: elements.count)
        for (key, value) in elements {
            dict[.string(key)] = value
        }
        self = .object(dict)
    }
}

// MARK: - ObjectKey

/// A key in a Jinja object (dictionary) value.
///
/// Jinja object literals accept string keys (quoted or bare identifiers) and integer keys.
/// Integer keys are distinct from their string representations:
/// `{512: "b"}[512]` succeeds while `{512: "b"}["512"]` does not.
public enum ObjectKey: Hashable, Sendable {
    /// A string key, from a quoted literal or bare identifier.
    case string(String)
    /// An integer key, from a numeric literal.
    case int(Int)

    /// Whether two keys are the same dictionary key in Python.
    ///
    /// String keys are the same if they have the same code points,
    /// so a precomposed character and its decomposed form are different keys.
    public static func == (lhs: ObjectKey, rhs: ObjectKey) -> Bool {
        switch (lhs, rhs) {
        case let (.string(a), .string(b)): return a.isPythonEqual(to: b)
        case let (.int(a), .int(b)): return a == b
        default: return false
        }
    }

    /// Creates an object key from a runtime value.
    ///
    /// A Boolean becomes the integer key 0 or 1,
    /// because Python's `True` and `1` are the same dictionary key.
    ///
    /// - Parameter value: A string, integer, or Boolean value to use as a key.
    /// - Returns: The corresponding key, or `nil` if the value is not a valid key type.
    public init?(_ value: Value) {
        switch value {
        case let .string(string):
            self = .string(string)
        case let .int(int):
            self = .int(int)
        case let .boolean(boolean):
            self = .int(boolean ? 1 : 0)
        default:
            return nil
        }
    }

    /// Creates the key that equals a value, to find it in a dictionary.
    ///
    /// In Python, `1.0` finds the key `1`, because the two are equal.
    init?(equalTo value: Value) {
        if case let .double(double) = value {
            guard let int = Int(exactly: double) else { return nil }
            self = .int(int)
        } else {
            self.init(value)
        }
    }

    /// Compares this key to another key.
    ///
    /// Integer keys compare numerically and sort before string keys.
    /// String keys compare by code points, or as Foundation compares them if there are options.
    ///
    /// - Parameters:
    ///   - other: The key to compare against.
    ///   - options: Options for string comparisons, such as `.caseInsensitive`.
    /// - Returns: The ordering of this key relative to `other`.
    public func compare(
        _ other: ObjectKey,
        options: String.CompareOptions = []
    ) -> ComparisonResult {
        switch (self, other) {
        case let (.int(a), .int(b)):
            if a < b { return .orderedAscending }
            if a > b { return .orderedDescending }
            return .orderedSame
        case let (.string(a), .string(b)):
            guard options.isEmpty else { return a.compare(b, options: options) }
            if a.isPythonLess(than: b) { return .orderedAscending }
            return b.isPythonLess(than: a) ? .orderedDescending : .orderedSame
        case (.int, .string):
            return .orderedAscending
        case (.string, .int):
            return .orderedDescending
        }
    }
}

// MARK: Comparable

extension ObjectKey: Comparable {
    public static func < (lhs: ObjectKey, rhs: ObjectKey) -> Bool {
        lhs.compare(rhs) == .orderedAscending
    }
}

// MARK: CustomStringConvertible

extension ObjectKey: CustomStringConvertible {
    public var description: String {
        switch self {
        case let .string(string):
            return string.pythonRepr
        case let .int(int):
            return String(int)
        }
    }
}

// MARK: CodingKey

extension ObjectKey: CodingKey {
    /// The string representation of the key.
    public var stringValue: String {
        switch self {
        case let .string(string):
            return string
        case let .int(int):
            return String(int)
        }
    }

    /// The integer value of the key, or `nil` for string keys.
    public var intValue: Int? {
        guard case let .int(int) = self else { return nil }
        return int
    }

    public init?(stringValue: String) {
        self = .string(stringValue)
    }

    public init?(intValue: Int) {
        self = .int(intValue)
    }
}

// MARK: ExpressibleByStringLiteral

extension ObjectKey: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        self = .string(value)
    }
}

// MARK: ExpressibleByIntegerLiteral

extension ObjectKey: ExpressibleByIntegerLiteral {
    public init(integerLiteral value: Int) {
        self = .int(value)
    }
}

// MARK: - Object storage affordances

extension OrderedDictionary where Key == ObjectKey, Value == Jinja.Value {
    /// Accesses the value associated with a string key.
    ///
    /// This is a source-compatibility affordance for callers written against versions of the
    /// library where object values were keyed by `String`. It is equivalent to subscripting with
    /// ``ObjectKey/string(_:)``, so it only matches string keys and never integer keys.
    ///
    /// - Parameter key: The string key to look up, wrapped as ``ObjectKey/string(_:)``.
    @_disfavoredOverload
    public subscript(key: String) -> Jinja.Value? {
        get { self[.string(key)] }
        set { self[.string(key)] = newValue }
    }
}

// MARK: Codable

extension ObjectKey: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let int = try? container.decode(Int.self) {
            self = .int(int)
        } else if let string = try? container.decode(String.self) {
            self = .string(string)
        } else {
            throw DecodingError.typeMismatch(
                ObjectKey.self,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "ObjectKey must be a string or integer"
                )
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .string(string):
            try container.encode(string)
        case let .int(int):
            try container.encode(int)
        }
    }
}
