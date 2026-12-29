import Foundation
@_exported import OrderedCollections

/// Property member access handlers for different value types.
///
/// This provides dot-notation property access functionality for various value types,
/// such as string methods (`str.upper()`), object properties, and built-in methods.
enum PropertyMembers {
    /// Evaluates property member access on a value.
    ///
    /// - Parameters:
    ///   - object: The object to access the property on
    ///   - propertyName: The name of the property to access
    /// - Returns: The property value or `.undefined` if not found
    /// - Throws: `JinjaError.runtime` for invalid operations
    static func evaluate(_ object: Value, _ propertyName: String) throws -> Value {
        switch object {
        case let .string(str):
            return try evaluateStringProperty(str, propertyName)
        case let .object(obj):
            if let namespace = Namespace.get(obj) {
                return namespace.attributes[.string(propertyName)] ?? .undefined
            }
            return try evaluateObjectProperty(obj, propertyName)
        default:
            return .undefined
        }
    }

    // MARK: - String Properties

    private static func lowercaseMapping(_ scalars: [Unicode.Scalar], at index: Int) -> String {
        let scalar = scalars[index]
        guard scalar == "Σ" else { return scalar.properties.lowercaseMapping }

        // Final sigma requires a preceding cased scalar and no following cased scalar.
        // Ignore case-ignorable scalars in both directions, except private-use scalars.
        func isCaseIgnorable(_ scalar: Unicode.Scalar) -> Bool {
            scalar.properties.generalCategory != .privateUse && scalar.properties.isCaseIgnorable
        }
        let before = scalars[..<index].last { !isCaseIgnorable($0) }
        let after = scalars[(index + 1)...].first { !isCaseIgnorable($0) }
        return before?.properties.isCased == true && after?.properties.isCased != true ? "ς" : "σ"
    }

    /// Python's `str.capitalize`: title-cases the first scalar and lowercases the rest.
    static func capitalize(_ str: String) -> String {
        let scalars = Array(str.unicodeScalars)
        guard let first = scalars.first else { return "" }
        return first.properties.titlecaseMapping
            + scalars.indices.dropFirst().map { lowercaseMapping(scalars, at: $0) }.joined()
    }

    /// Python's `str.lower`, including final sigma.
    static func lower(_ str: String) -> String {
        let scalars = Array(str.unicodeScalars)
        return scalars.indices.map { lowercaseMapping(scalars, at: $0) }.joined()
    }

    private static func evaluateStringProperty(_ str: String, _ propertyName: String) throws
        -> Value
    {
        switch propertyName {
        case "capitalize":
            return .function { args, kwargs, _ in
                _ = try resolveCallArguments(args: args, kwargs: kwargs, parameters: [])
                return .string(capitalize(str))
            }
        case "upper":
            return .function { args, kwargs, _ in
                _ = try resolveCallArguments(args: args, kwargs: kwargs, parameters: [])
                return .string(str.unicodeScalars.map { $0.properties.uppercaseMapping }.joined())
            }
        case "lower":
            return .function { args, kwargs, _ in
                _ = try resolveCallArguments(args: args, kwargs: kwargs, parameters: [])
                return .string(lower(str))
            }
        case "title":
            return .function { args, kwargs, _ in
                _ = try resolveCallArguments(args: args, kwargs: kwargs, parameters: [])
                var result = ""
                var previousIsCased = false
                let scalars = Array(str.unicodeScalars)
                for (index, scalar) in scalars.enumerated() {
                    result +=
                        previousIsCased
                        ? lowercaseMapping(scalars, at: index) : scalar.properties.titlecaseMapping
                    previousIsCased = scalar.properties.isCased
                }
                return .string(result)
            }
        case "strip":
            return .function { args, kwargs, _ in
                guard args.count <= 1 else {
                    throw JinjaError.runtime(
                        "strip() takes at most 1 argument (\(args.count) given)"
                    )
                }
                let arguments = try resolveCallArguments(
                    args: args,
                    kwargs: kwargs,
                    parameters: ["chars"],
                    defaults: ["chars": .null]
                )
                let characterSet: CharacterSet
                switch arguments["chars"] {
                case let .string(chars):
                    characterSet = CharacterSet(charactersIn: chars)
                case .null, .none:
                    characterSet = .whitespacesAndNewlines
                default:
                    throw JinjaError.runtime(
                        "strip() chars argument must be a string or null"
                    )
                }
                return .string(str.trimmingCharacters(in: characterSet))
            }
        case "lstrip":
            return .function { args, kwargs, _ in
                guard args.count <= 1 else {
                    throw JinjaError.runtime(
                        "lstrip() takes at most 1 argument (\(args.count) given)"
                    )
                }
                let arguments = try resolveCallArguments(
                    args: args,
                    kwargs: kwargs,
                    parameters: ["chars"],
                    defaults: ["chars": .null]
                )
                let characterSet: CharacterSet
                switch arguments["chars"] {
                case let .string(chars):
                    characterSet = CharacterSet(charactersIn: chars)
                case .null, .none:
                    characterSet = .whitespacesAndNewlines
                default:
                    throw JinjaError.runtime(
                        "lstrip() chars argument must be a string or null"
                    )
                }
                return .string(
                    String(
                        String.UnicodeScalarView(
                            str.unicodeScalars.drop(while: characterSet.contains)
                        )
                    )
                )
            }
        case "rstrip":
            return .function { args, kwargs, _ in
                guard args.count <= 1 else {
                    throw JinjaError.runtime(
                        "rstrip() takes at most 1 argument (\(args.count) given)"
                    )
                }
                let arguments = try resolveCallArguments(
                    args: args,
                    kwargs: kwargs,
                    parameters: ["chars"],
                    defaults: ["chars": .null]
                )
                let characterSet: CharacterSet
                switch arguments["chars"] {
                case let .string(chars):
                    characterSet = CharacterSet(charactersIn: chars)
                case .null, .none:
                    characterSet = .whitespacesAndNewlines
                default:
                    throw JinjaError.runtime(
                        "rstrip() chars argument must be a string or null"
                    )
                }
                return .string(
                    String(
                        String.UnicodeScalarView(
                            str.unicodeScalars.reversed().drop(while: characterSet.contains)
                                .reversed()
                        )
                    )
                )
            }
        case "split":
            return .function { args, kwargs, _ in
                let arguments = try resolveCallArguments(
                    args: args,
                    kwargs: kwargs,
                    parameters: ["sep", "maxsplit"],
                    defaults: ["sep": .null, "maxsplit": .int(-1)],
                    aliases: ["separator": "sep"]
                )

                let separator: String?
                switch arguments["sep"]! {
                case .null: separator = nil
                case let .string(sep) where !sep.isEmpty: separator = sep
                default: throw JinjaError.runtime("split() requires a nonempty string or none for sep")
                }

                guard case let .int(maxSplit) = arguments["maxsplit"]!.booleanAsInt else {
                    throw JinjaError.runtime("split() requires an integer for maxsplit")
                }
                let limit = maxSplit >= 0 ? maxSplit : nil

                let components = split(string: str, separator: separator, limit: limit)
                return .array(components.map(Value.string))
            }
        case "replace":
            return .function { args, kwargs, _ in
                let arguments = try resolveCallArguments(
                    args: args,
                    kwargs: kwargs,
                    parameters: ["old", "new", "count"],
                    defaults: ["count": .int(-1)]
                )

                guard case let .string(old) = arguments["old"],
                    case let .string(new) = arguments["new"]
                else {
                    throw JinjaError.runtime("replace() requires 'old' and 'new' string arguments")
                }

                let maxReplacements: Int? = {
                    guard case let .int(count) = arguments["count"], count >= 0 else { return nil }
                    return count
                }()

                let result = replace(
                    string: str,
                    old: old,
                    new: new,
                    maxReplacements: maxReplacements
                )
                return .string(result)
            }
        case "startswith":
            return .function { args, kwargs, _ in
                let (range, prefix) = try affixArguments(of: str, args: args, kwargs: kwargs, method: "startswith")
                return .boolean(range?.utf8.starts(with: prefix.utf8) ?? false)
            }
        case "endswith":
            return .function { args, kwargs, _ in
                let (range, suffix) = try affixArguments(of: str, args: args, kwargs: kwargs, method: "endswith")
                return .boolean(range?.utf8.reversed().starts(with: suffix.utf8.reversed()) ?? false)
            }
        case "format":
            return .function { args, kwargs, _ in
                let result = try pythonFormat(string: str, args: args, kwargs: kwargs)
                return .string(result)
            }
        case "join":
            return .function { args, kwargs, _ in
                guard kwargs.isEmpty else {
                    throw JinjaError.runtime("join() takes no keyword arguments")
                }
                guard args.count == 1 else {
                    throw JinjaError.runtime(
                        "join() takes exactly one argument (\(args.count) given)"
                    )
                }

                let items: [Value]
                switch args[0] {
                case let .array(array):
                    items = array
                case let .string(string):
                    items = string.unicodeScalars.map { .string(String($0)) }
                case let .object(object):
                    try Namespace.requireMapping(object)
                    items = object.keys.map(Value.init)
                case .undefined:
                    items = []
                default:
                    throw JinjaError.runtime("join() can only join an iterable")
                }

                let strings = try items.enumerated().map { index, item in
                    guard case let .string(string) = item else {
                        throw JinjaError.runtime(
                            "join() sequence item \(index): expected a string"
                        )
                    }
                    return string
                }
                return .string(strings.joined(separator: str))
            }
        default:
            return .undefined
        }
    }

    /// The arguments of Python's `str.startswith` and `str.endswith`.
    ///
    /// - Returns: The part of the string from `start` to `end`, or `nil` if `start` is after its end,
    ///   and the string to find at an edge of that part.
    private static func affixArguments(
        of string: String,
        args: [Value],
        kwargs: [String: Value],
        method: String
    ) throws -> (range: String?, affix: String) {
        guard kwargs.isEmpty else {
            throw JinjaError.runtime("\(method)() takes no keyword arguments")
        }
        guard (1 ... 3).contains(args.count), case let .string(affix) = args[0] else {
            throw JinjaError.runtime("\(method)() requires a string, and accepts a start and an end")
        }
        guard args.count > 1 else { return (string, affix) }

        let scalars = string.unicodeScalars
        let count = scalars.count
        func index(at position: Int) throws -> Int? {
            guard args.indices.contains(position), args[position] != .null else { return nil }
            guard case let .int(index) = args[position].booleanAsInt else {
                throw JinjaError.runtime("slice indices must be integers or none")
            }
            // As in a slice, a negative index counts from the end.
            return index < 0 ? Swift.max(0, index + count) : index
        }
        let start = try index(at: 1) ?? 0
        let end = Swift.min(count, try index(at: 2) ?? count)
        guard start <= end else { return (nil, affix) }
        return (String(String.UnicodeScalarView(scalars.dropFirst(start).prefix(end - start))), affix)
    }

    // MARK: - Object Properties

    private static func evaluateObjectProperty(
        _ obj: OrderedDictionary<ObjectKey, Value>,
        _ propertyName: String
    ) throws -> Value {
        switch propertyName {
        case "items":
            let fn: @Sendable ([Value], [String: Value], Environment) throws -> Value = {
                args,
                kwargs,
                _ in
                _ = try resolveCallArguments(args: args, kwargs: kwargs, parameters: [])
                let pairs = obj.map { key, value in Value.array([Value(key), value]) }
                return .array(pairs)
            }
            return .function(fn)
        case "get":
            let fn: @Sendable ([Value], [String: Value], Environment) throws -> Value = {
                args,
                kwargs,
                _ in
                let arguments = try resolveCallArguments(
                    args: args,
                    kwargs: kwargs,
                    parameters: ["key", "default"],
                    defaults: ["default": .null]
                )

                guard let keyValue = arguments["key"] else {
                    throw JinjaError.runtime("get() requires a 'key' argument")
                }

                let defaultValue = arguments["default"] ?? .null
                guard let key = ObjectKey(equalTo: keyValue) else {
                    return defaultValue
                }
                return obj[key] ?? defaultValue
            }
            return .function(fn)
        case "keys":
            let fn: @Sendable ([Value], [String: Value], Environment) throws -> Value = {
                args,
                kwargs,
                _ in
                _ = try resolveCallArguments(args: args, kwargs: kwargs, parameters: [])
                let keys = obj.keys.map(Value.init)
                return .array(keys)
            }
            return .function(fn)
        case "values":
            let fn: @Sendable ([Value], [String: Value], Environment) throws -> Value = {
                args,
                kwargs,
                _ in
                _ = try resolveCallArguments(args: args, kwargs: kwargs, parameters: [])
                return .array(Array(obj.values))
            }
            return .function(fn)
        default:
            return obj[.string(propertyName)] ?? .undefined
        }
    }
}

// MARK: - Private Helper Functions

/// Splits a string using a separator and optional limit.
/// - Parameters:
///   - string: The string to split
///   - separator: The separator to split on (nil for whitespace)
///   - limit: Maximum number of splits to perform (nil for unlimited)
/// - Returns: Array of string components
private func split(string: String, separator: String?, limit: Int?) -> [String] {
    if let separator = separator {
        if let limit = limit {
            // Split with limit: split at most 'limit' times
            var components: [String] = []
            var remaining = string
            var splits = 0

            while splits < limit, let range = remaining.range(of: separator) {
                components.append(String(remaining[..<range.lowerBound]))
                remaining = String(remaining[range.upperBound...])
                splits += 1
            }
            // Add the remainder
            components.append(remaining)
            return components
        } else {
            return string.components(separatedBy: separator)
        }
    } else {
        return splitOnWhitespace(string: string, limit: limit)
    }
}

/// Splits a string on runs of whitespace the way Python's `str.split()` does.
///
/// Whitespace is every scalar for which Python's `str.isspace()` is true.
/// Leading and trailing whitespace produce no empty components.
/// After `limit` splits, the remainder keeps its trailing whitespace.
private func splitOnWhitespace(string: String, limit: Int?) -> [String] {
    let scalars = string.unicodeScalars
    var components: [String] = []
    var index = scalars.startIndex
    while true {
        while index < scalars.endIndex, scalars[index].isPythonWhitespace {
            index = scalars.index(after: index)
        }
        guard index < scalars.endIndex else { break }
        if let limit, components.count == limit {
            components.append(String(String.UnicodeScalarView(scalars[index...])))
            break
        }
        let start = index
        while index < scalars.endIndex, !scalars[index].isPythonWhitespace {
            index = scalars.index(after: index)
        }
        components.append(String(String.UnicodeScalarView(scalars[start ..< index])))
    }
    return components
}

/// Replaces occurrences of old string with new string, optionally limiting replacements.
/// - Parameters:
///   - string: The string to perform replacements on
///   - old: The substring to replace
///   - new: The replacement string
///   - maxReplacements: Maximum number of replacements (nil for unlimited)
/// - Returns: The string with replacements made
private func replace(string: String, old: String, new: String, maxReplacements: Int?)
    -> String
{
    // Special case: replacing empty string inserts at character boundaries
    if old.isEmpty {
        var result = ""
        var replacements = 0
        for char in string {
            if let count = maxReplacements, replacements >= count {
                result += String(char)
            } else {
                result += new + String(char)
                replacements += 1
            }
        }
        // Add final replacement if we haven't hit the count limit
        if maxReplacements == nil || replacements < maxReplacements! {
            result += new
        }
        return result
    }

    if let count = maxReplacements {
        // Replace only the first 'count' occurrences,
        // searching after each replacement so that `new` isn't searched again.
        var result = ""
        var searchStart = string.startIndex
        var replacements = 0
        while replacements < count,
            let range = string.range(of: old, range: searchStart ..< string.endIndex)
        {
            result += string[searchStart ..< range.lowerBound]
            result += new
            searchStart = range.upperBound
            replacements += 1
        }
        result += string[searchStart...]
        return result
    } else {
        return string.replacingOccurrences(of: old, with: new)
    }
}
