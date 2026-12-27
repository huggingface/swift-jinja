import Foundation

/// Built-in filters for Jinja template rendering.
///
/// Filters transform values in template expressions using the pipe syntax (`|`).
/// Each filter accepts an array of values (with the filtered value first),
/// optional keyword arguments,
/// and an environment.
public enum Filters {
    // MARK: - Basic String Filters

    /// Converts a string to uppercase.
    @Sendable public static func upper(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        return .string(softString(args.first).uppercased())
    }

    /// Converts a string to lowercase.
    @Sendable public static func lower(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        return .string(PropertyMembers.lower(softString(args.first)))
    }

    /// Returns the length of a string, array, or object.
    @Sendable public static func length(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        switch args.first {
        case let .string(str):
            return .int(str.count)
        case let .array(arr):
            return .int(arr.count)
        case let .object(obj):
            try Namespace.requireMapping(obj)
            return .int(obj.count)
        case .undefined:
            return .int(0)
        default:
            throw JinjaError.runtime("length filter requires string, array, or object")
        }
    }

    /// Joins an array of values with a separator.
    @Sendable public static func join(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first, let array = try iterableItems(value) else {
            throw JinjaError.runtime("join filter requires array")
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["separator", "attribute"],
            defaults: ["separator": .string(""), "attribute": .null]
        )

        let separator = softString(arguments["separator"])

        let strings: [String]
        if let attribute = arguments["attribute"], attribute != .null {
            strings = try array.map {
                let value = try resolveAttributeValue($0, attribute: attribute)
                return value.description
            }
        } else {
            strings = array.map { $0.description }
        }
        return .string(strings.joined(separator: separator))
    }

    /// Returns a default value if the input is undefined,
    /// or if the input is falsy and the second / `boolean` argument is `true`.
    @Sendable public static func `default`(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        let input = args.first ?? .undefined

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["default_value", "boolean"],
            defaults: ["default_value": .string(""), "boolean": .boolean(false)]
        )

        let defaultValue = arguments["default_value"]!
        let boolean = arguments["boolean"]!.isTruthy

        // If input is undefined, return default value
        if input == .undefined {
            return defaultValue
        }

        // If boolean is true and input is falsy, return default value
        if boolean, !input.isTruthy {
            return defaultValue
        }

        // Otherwise return the input value
        return input
    }

    // MARK: - Array Filters

    /// Returns the first item from an array.
    @Sendable public static func first(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first else {
            return .undefined
        }

        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        switch value {
        case let .array(arr):
            return arr.first ?? .undefined
        case let .string(str):
            return str.first.map { .string(String($0)) } ?? .undefined
        case .object:
            return try iterableItems(value)?.first ?? .undefined
        default:
            throw JinjaError.runtime("first filter requires array or string")
        }
    }

    /// Returns the last item from an array.
    @Sendable public static func last(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first else {
            return .undefined
        }

        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        switch value {
        case let .array(arr):
            return arr.last ?? .undefined
        case let .string(str):
            return str.last.map { .string(String($0)) } ?? .undefined
        case .object:
            return try iterableItems(value)?.last ?? .undefined
        default:
            throw JinjaError.runtime("last filter requires array or string")
        }
    }

    /// The items Jinja2 iterates over: an array's elements, a string's characters,
    /// or a mapping's keys. Other values have none.
    private static func iterableItems(_ value: Value) throws -> [Value]? {
        switch value {
        case let .array(items):
            return items
        case let .string(str):
            return str.map { .string(String($0)) }
        case let .object(dict):
            try Namespace.requireMapping(dict)
            return dict.keys.map(Value.init)
        default:
            return nil
        }
    }

    /// Returns a random item from an array.
    @Sendable public static func random(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first else {
            return .undefined
        }

        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        switch value {
        case let .array(arr):
            return arr.randomElement() ?? .undefined
        case let .string(str):
            return str.randomElement().map { .string(String($0)) } ?? .undefined
        case let .object(dict):
            try Namespace.requireMapping(dict)
            if dict.isEmpty { return .undefined }
            let randomIndex = dict.keys.indices.randomElement()!
            let randomKey = dict.keys[randomIndex]
            return Value(randomKey)
        default:
            return .undefined
        }
    }

    /// Reverses an array or string.
    @Sendable public static func reverse(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first else {
            return .undefined
        }

        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        switch value {
        case let .array(arr):
            return .array(arr.reversed())
        case let .string(str):
            return .string(String(str.reversed()))
        default:
            throw JinjaError.runtime("reverse filter requires array or string")
        }
    }

    /// Sorts an array.
    @Sendable public static func sort(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first, let items = try iterableItems(value) else {
            return .array([])
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["reverse", "case_sensitive", "attribute"],
            defaults: [
                "reverse": .boolean(false),
                "case_sensitive": .boolean(false),
                "attribute": .null,
            ]
        )

        let reverse = arguments["reverse"]!.isTruthy
        let caseSensitive = arguments["case_sensitive"]!.isTruthy
        let key = try multiAttributeGetter(arguments["attribute"]!, caseSensitive: caseSensitive)

        // Sorts as Python's `sorted(items, key=key, reverse=reverse)` does,
        // which keeps equal items in their original order in both directions.
        let keyed = try items.map { (item: $0, key: try key($0)) }
        let ordered = try keyed.enumerated().sorted { a, b in
            let comparison = try pythonOrder(.array(a.element.key), .array(b.element.key))
            if comparison == 0 { return a.offset < b.offset }
            return reverse ? comparison > 0 : comparison < 0
        }
        return .array(ordered.map(\.element.item))
    }

    /// Groups items by a given attribute.
    @Sendable public static func groupby(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first, let items = try iterableItems(value) else {
            return .array([])
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["attribute", "default", "case_sensitive"],
            defaults: ["default": .null, "case_sensitive": .boolean(false)]
        )

        guard case let .string(attribute) = arguments["attribute"] else {
            throw JinjaError.runtime("groupby filter requires attribute parameter")
        }

        let defaultValue = arguments["default"] ?? .null
        let caseSensitive = arguments["case_sensitive"]!.isTruthy

        func normalizedKey(_ key: Value) -> Value {
            if !caseSensitive, case let .string(str) = key {
                return .string(str.lowercased())
            }
            return key
        }

        func compare(_ lhs: Value, _ rhs: Value) -> Int {
            (try? compareValues(
                lhs,
                rhs,
                caseSensitive: caseSensitive,
                useStringComparisonWhenCaseSensitive: true,
                fallbackToDescription: true
            )) ?? 0
        }

        let keyedItems: [(item: Value, displayKey: Value, normalized: Value)] = try items.map {
            let rawKey = try resolveAttributeValue($0, attribute: .string(attribute))
            let displayKey = rawKey == .undefined && defaultValue != .null ? defaultValue : rawKey
            return (item: $0, displayKey: displayKey, normalized: normalizedKey(displayKey))
        }

        let sortedKeyedItems = keyedItems.enumerated().sorted { lhs, rhs in
            let comparison = compare(lhs.element.normalized, rhs.element.normalized)
            if comparison == 0 { return lhs.offset < rhs.offset }
            return comparison < 0
        }.map(\.element)

        var grouped: [(displayKey: Value, normalized: Value, items: [Value])] = []
        for item in sortedKeyedItems {
            if let last = grouped.last, last.normalized.isEquivalent(to: item.normalized) {
                grouped[grouped.count - 1].items.append(item.item)
            } else {
                grouped.append((displayKey: item.displayKey, normalized: item.normalized, items: [item.item]))
            }
        }

        let result = grouped.map { group in
            Value.object([
                "grouper": group.displayKey,
                "list": .array(group.items),
            ])
        }
        return .array(result)
    }

    /// Slices an array into multiple slices.
    @Sendable public static func slice(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first, let items = try iterableItems(value) else {
            return .array([])
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["numSlices", "fillWith"],
            defaults: ["fillWith": .null]
        )

        guard case let .int(numSlices) = arguments["numSlices"], numSlices != 0 else {
            throw JinjaError.runtime("slice filter requires nonzero integer numSlices parameter")
        }

        // Like Jinja2, a negative number of slices gives no slices.
        guard numSlices > 0 else {
            return .array([])
        }

        let fillWith = arguments["fillWith"]!
        var result = try repeatedArray([Value](), count: numSlices)

        // Like Jinja2, put consecutive items in each slice,
        // give the first `items.count % numSlices` slices one more item than the others,
        // and add `fill_with` to each of the others when it isn't none.
        let (itemsPerSlice, slicesWithExtra) = items.count.quotientAndRemainder(dividingBy: numSlices)
        var start = 0
        for i in 0 ..< numSlices {
            let end = start + itemsPerSlice + (i < slicesWithExtra ? 1 : 0)
            result[i] = Array(items[start ..< end])
            if i >= slicesWithExtra, fillWith != .null {
                result[i].append(fillWith)
            }
            start = end
        }

        return .array(result.map { .array($0) })
    }

    /// Maps items through a filter or extracts attribute values.
    @Sendable public static func map(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first, let items = try iterableItems(value) else {
            return .array([])
        }

        // As in Jinja2, a positional filter name passes the rest of the arguments,
        // positional and keyword, on to that filter: `map('round', 1)`.
        if args.count > 1, case let .string(filterName) = args[1] {
            let filterArgs = Array(args.dropFirst(2))
            return try .array(
                items.map {
                    try Interpreter.evaluateFilter(filterName, [$0] + filterArgs, kwargs: kwargs, env: env)
                }
            )
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["filterName", "attribute", "default"],
            defaults: ["filterName": .null, "attribute": .null, "default": .null]
        )

        if case let .string(filterName) = arguments["filterName"] {
            return try .array(
                items.map {
                    try Interpreter.evaluateFilter(filterName, [$0], kwargs: [:], env: env)
                }
            )
        } else if let attribute = arguments["attribute"], attribute != .null {
            let defaultValue = arguments["default"] ?? .null

            return try .array(
                items.map {
                    let value = try resolveAttributeValue($0, attribute: attribute)
                    return value == .undefined && defaultValue != .null ? defaultValue : value
                }
            )
        }

        return .array([])
    }

    /// Selects items that pass a test.
    @Sendable public static func select(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first, let items = try iterableItems(value) else {
            return .array([])
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["testname"],
            defaults: ["testname": .null]
        )

        if case let .string(testName) = arguments["testname"] {
            let testArgs = Array(args.dropFirst(2))
            return try .array(
                items.filter {
                    try Interpreter.evaluateTest(testName, [$0] + testArgs, env: env)
                }
            )
        } else {
            // No test name provided, filter by truthiness
            return .array(
                items.filter { $0.isTruthy }
            )
        }
    }

    /// Rejects items that pass a test.
    @Sendable public static func reject(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first, let items = try iterableItems(value) else {
            return .array([])
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["testname"],
            defaults: ["testname": .null]
        )

        if case let .string(testName) = arguments["testname"] {
            let testArgs = Array(args.dropFirst(2))
            return try .array(
                items.filter {
                    try !Interpreter.evaluateTest(testName, [$0] + testArgs, env: env)
                }
            )
        } else {
            // No test name provided, filter by falsy values
            return .array(
                items.filter { !$0.isTruthy }
            )
        }
    }

    /// Selects items with an attribute that passes a test.
    /// If no test is specified,
    /// the attribute's value will be evaluated as a Boolean.
    @Sendable public static func selectattr(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first, let items = try iterableItems(value) else {
            return .array([])
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["attribute", "testname"],
            defaults: ["testname": .null]
        )

        guard case let .string(attribute) = arguments["attribute"] else {
            throw JinjaError.runtime("selectattr filter requires attribute parameter")
        }

        let testArgs = Array(args.dropFirst(2))
        return try .array(
            items.filter {
                let attrValue = try resolveAttributeValue($0, attribute: .string(attribute))
                guard case let .string(testName) = arguments["testname"] else {
                    return attrValue.isTruthy
                }

                return try Interpreter.evaluateTest(
                    testName,
                    [attrValue] + testArgs.dropFirst(1),
                    env: env
                )
            }
        )
    }

    /// Rejects items with an attribute that passes a test.
    /// If no test is specified,
    /// the attribute's value will be evaluated as a Boolean.
    @Sendable public static func rejectattr(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first, let items = try iterableItems(value) else {
            return .array([])
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["attribute", "testname"],
            defaults: ["testname": .null]
        )

        guard case let .string(attribute) = arguments["attribute"] else {
            throw JinjaError.runtime("rejectattr filter requires attribute parameter")
        }

        let testArgs = Array(args.dropFirst(2))
        return try .array(
            items.filter {
                let attrValue = try resolveAttributeValue($0, attribute: .string(attribute))
                guard case let .string(testName) = arguments["testname"] else {
                    return !attrValue.isTruthy
                }

                return try !Interpreter.evaluateTest(
                    testName,
                    [attrValue] + testArgs.dropFirst(1),
                    env: env
                )
            }
        )
    }

    // MARK: - Object Filters

    /// Gets an attribute from an object.
    @Sendable public static func attr(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let obj = args.first else {
            return .undefined
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["attribute"],
            defaults: [:]
        )

        guard case let .string(attribute) = arguments["attribute"] else {
            throw JinjaError.runtime("attr filter requires attribute parameter")
        }

        return try PropertyMembers.evaluate(obj, attribute)
    }

    /// Sorts a dictionary by keys and returns key-value pairs.
    @Sendable public static func dictsort(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard case let .object(dict) = args.first else {
            return .array([])
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["case_sensitive", "by", "reverse"],
            defaults: [
                "case_sensitive": .boolean(false),
                "by": .string("key"),
                "reverse": .boolean(false),
            ]
        )

        let caseSensitive = arguments["case_sensitive"]!.isTruthy
        let reverse = arguments["reverse"]!.isTruthy
        // Jinja2 raises FilterArgumentError for any other `by`, including non-strings.
        guard case let .string(by) = arguments["by"], by == "key" || by == "value" else {
            throw JinjaError.runtime("dictsort requires by to be key or value")
        }

        // Python's sort key: the entry's component, lowercased if it's a string
        // and the sort is case-insensitive.
        func sortKey(_ component: Value) throws -> Value {
            if !caseSensitive, case .string = component,
                case let .function(lower) = try PropertyMembers.evaluate(component, "lower")
            {
                return try lower([], [:], env)
            }
            return component
        }

        // Sorts as Python's `sorted(entries, key=..., reverse=reverse)` does,
        // which keeps equal entries in their original order in both directions.
        // Lists compare element by element; two scalar keys use `<` directly,
        // so two `none` keys throw, as they do in Python.
        func sorted(_ keyed: [(entry: Value, key: Value)]) throws -> Value {
            let ordered = try keyed.enumerated().sorted { a, b in
                let (left, right) = (a.element.key, b.element.key)
                let comparison =
                    if case .array = left, case .array = right {
                        try pythonOrder(left, right)
                    } else {
                        try left.compare(to: right)
                    }
                if comparison == 0 { return a.offset < b.offset }
                return reverse ? comparison > 0 : comparison < 0
            }
            return .array(ordered.map(\.element.entry))
        }

        if let namespace = Namespace.get(dict) {
            let position = by == "key" ? 0 : 1
            let entries = try namespaceItems(namespace, env: env)
            return try sorted(
                entries.map { entry in
                    (entry: entry, key: try sortKey(namespaceSortComponent(entry, at: position)))
                }
            )
        }

        if by == "value" {
            return try sorted(
                dict.map { key, value in
                    (entry: Value.array([Value(key), value]), key: try sortKey(value))
                }
            )
        }

        let sortedPairs = Array(dict).sorted { a, b in
            let comparison = a.key.compare(b.key, options: caseSensitive ? [] : [.caseInsensitive])
            return reverse ? comparison == .orderedDescending : comparison == .orderedAscending
        }
        return .array(sortedPairs.map { key, value in Value.array([Value(key), value]) })
    }

    // MARK: - String Processing Filters

    /// Escapes HTML characters.
    @Sendable public static func forceescape(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        // Like Jinja2, convert the value to a string first,
        // so a list is escaped as its repr.
        return .string(htmlEscape(softString(args.first)))
    }

    /// Marks a string as safe (no-op for basic implementation).
    @Sendable public static func safe(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        return args.first ?? .string("")
    }

    /// Strips HTML tags from a string.
    @Sendable public static func striptags(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first else { return .string("") }

        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        // Like Jinja2, convert the value to a string first,
        // so `0|striptags` is "0" and a list's tags are stripped from its repr.
        let str = value.description

        // MarkupSafe's `Markup.striptags`: remove comments and tags,
        // stopping at the first one that isn't closed,
        // then collapse whitespace and decode character references.
        // Search code points, as Python does, rather than characters.
        let scalars = Array(str.unicodeScalars)
        func find(_ pattern: String, from start: Int) -> Int? {
            let pattern = Array(pattern.unicodeScalars)
            guard start <= scalars.count - pattern.count else { return nil }
            return (start ... scalars.count - pattern.count).first {
                scalars[$0 ..< $0 + pattern.count].elementsEqual(pattern)
            }
        }
        var text: [Unicode.Scalar] = []
        var position = 0
        while let start = find("<", from: position) {
            let isComment = scalars[start...].starts(with: "<!--".unicodeScalars)
            let terminator = isComment ? "-->" : ">"
            guard let end = find(terminator, from: start + (isComment ? 4 : 1)) else { break }
            text += scalars[position ..< start]
            position = end + terminator.unicodeScalars.count
        }
        text += scalars[position...]
        let words = text.split(whereSeparator: \.isPythonWhitespace)
        let collapsed = words.map { String(String.UnicodeScalarView($0)) }.joined(separator: " ")
        return .string(htmlUnescape(collapsed))
    }

    /// Basic string formatting.
    @Sendable public static func format(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        let formatString = softString(args.first)
        let formatArgs = Array(args.dropFirst())
        guard !formatArgs.isEmpty else {
            return .string(formatString)
        }

        var result = ""
        var formatIdx = formatString.startIndex
        var argIdx = 0
        while formatIdx < formatString.endIndex {
            let char = formatString[formatIdx]
            if char == "%", argIdx < formatArgs.count {
                let nextIdx = formatString.index(after: formatIdx)
                if nextIdx < formatString.endIndex {
                    let specifier = formatString[nextIdx]
                    if specifier == "s" {
                        result += formatArgs[argIdx].description
                        argIdx += 1
                    } else {
                        result.append("%")
                        result.append(specifier)
                    }
                    formatIdx = formatString.index(after: nextIdx)
                } else {
                    result.append("%")
                    formatIdx = nextIdx
                }
            } else {
                result.append(char)
                formatIdx = formatString.index(after: formatIdx)
            }
        }
        return .string(result)
    }

    /// Wraps text to a specified width.
    @Sendable public static func wordwrap(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first, case let .string(str) = value else {
            return .string("")
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["width", "break_long_words", "wrapstring", "break_on_hyphens"],
            defaults: [
                "width": .int(79),
                "break_long_words": .boolean(true),
                "wrapstring": .null,
                "break_on_hyphens": .boolean(true),
            ]
        )

        let width: Int
        if case let .int(w) = arguments["width"] {
            width = w
        } else {
            width = 79
        }
        // Python's `textwrap` raises for a width below 1 when there is a line to wrap.
        if width <= 0, !str.isEmpty {
            throw JinjaError.runtime("invalid width \(width) (must be > 0)")
        }
        let breakLongWords = arguments["break_long_words"]!.isTruthy
        let breakOnHyphens = arguments["break_on_hyphens"]!.isTruthy

        let wrapstring: String
        if case let .string(value) = arguments["wrapstring"] {
            wrapstring = value
        } else {
            wrapstring = "\n"
        }

        var lines = [String]()
        let paragraphs = str.components(separatedBy: .newlines)
        for paragraph in paragraphs {
            var line = ""
            let words = paragraph.components(separatedBy: .whitespaces).filter { !$0.isEmpty }

            func flushLine() {
                if !line.isEmpty {
                    lines.append(line)
                    line = ""
                }
            }

            func splitToken(_ token: String) -> [String] {
                if !breakLongWords || token.count <= width {
                    return [token]
                }

                var parts = [String]()
                let segments: [String]
                if breakOnHyphens, token.contains("-") {
                    let raw = token.split(separator: "-", omittingEmptySubsequences: false)
                    segments = raw.enumerated().map { index, segment in
                        if index < raw.count - 1 {
                            return "\(segment)-"
                        }
                        return String(segment)
                    }
                } else {
                    segments = [token]
                }

                for segment in segments {
                    if segment.count <= width {
                        parts.append(segment)
                    } else {
                        var startIndex = segment.startIndex
                        while startIndex < segment.endIndex {
                            let endIndex =
                                segment.index(
                                    startIndex,
                                    offsetBy: width,
                                    limitedBy: segment.endIndex
                                ) ?? segment.endIndex
                            parts.append(String(segment[startIndex ..< endIndex]))
                            startIndex = endIndex
                        }
                    }
                }
                return parts
            }

            for word in words {
                for token in splitToken(word) {
                    if line.isEmpty {
                        line = token
                    } else if line.count + token.count + 1 <= width {
                        line += " \(token)"
                    } else {
                        flushLine()
                        line = token
                    }
                }
            }

            flushLine()
        }
        return .string(lines.joined(separator: wrapstring))
    }

    /// Formats file size in human readable format.
    @Sendable public static func filesizeformat(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first else {
            return .string("")
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["binary"],
            defaults: ["binary": .boolean(false)]
        )

        let bytes: Double
        switch value.booleanAsInt {
        case let .double(num):
            bytes = num
        case let .int(num):
            bytes = Double(num)
        default:
            return .string("")
        }

        let binary = arguments["binary"]!.isTruthy
        let unit: Double = binary ? 1024 : 1000
        if bytes == 1 {
            return .string("1 Byte")
        }
        if bytes < unit {
            return .string("\(try truncatedInt(bytes)) Bytes")
        }
        let exp = log(bytes) / log(unit)
        let pre = (binary ? "KMGTPEZY" : "kMGTPEZY")
        // Compare before converting, because `exp` is infinite or NaN when `bytes` is.
        let clampedExp = exp < Double(pre.count) ? Swift.max(Int(exp), 1) : pre.count
        let preIndex = pre.index(pre.startIndex, offsetBy: clampedExp - 1)
        let preChar = pre[preIndex]
        let suffix = binary ? "iB" : "B"
        return .string(
            String(
                format: "%.1f %@\(suffix)",
                bytes / pow(unit, Double(clampedExp)),
                String(preChar)
            )
        )
    }

    /// Formats object attributes as XML attributes.
    @Sendable public static func xmlattr(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first, case let .object(dict) = value else {
            return .string("")
        }
        let namespace = Namespace.get(dict)

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["autospace"],
            defaults: ["autospace": .boolean(true)]
        )

        let pairs: [(key: String, value: Value)]
        if let namespace {
            pairs = try namespaceItems(namespace, env: env).compactMap { entry in
                let values = try namespaceIterable(entry)
                guard values.count == 2 else {
                    throw JinjaError.runtime("xmlattr items must unpack into two values")
                }
                let value = values[1]
                if value == .null || value == .undefined { return nil }
                guard case let .string(key) = values[0] else {
                    throw JinjaError.runtime("xmlattr keys must be strings")
                }
                guard !key.unicodeScalars.contains(where: { " \t\n\r\u{b}\u{c}/>=".unicodeScalars.contains($0) })
                else {
                    throw JinjaError.runtime("Invalid character in XML attribute key: '\(key)'")
                }
                return (key: key, value: value)
            }
        } else {
            pairs = dict.map { (key: $0.key.stringValue, value: $0.value) }
        }
        let autospace = arguments["autospace"]!.isTruthy
        var result = ""
        var needsSpace = false
        for (key, value) in pairs {
            if value == .null || value == .undefined { continue }
            let keyString = key
            // Validate key doesn't contain invalid characters
            if keyString.contains(" ") || keyString.contains("/") || keyString.contains(">")
                || keyString.contains("=")
            {
                throw JinjaError.runtime("Invalid character in XML attribute key: '\(keyString)'")
            }
            let escapedValue =
                namespace != nil
                ? htmlEscape(value.description)
                : value.description
                    .replacingOccurrences(of: "&", with: "&amp;")
                    .replacingOccurrences(of: "<", with: "&lt;")
                    .replacingOccurrences(of: ">", with: "&gt;")
                    .replacingOccurrences(of: "\"", with: "&quot;")
            if needsSpace { result += " " }
            let escapedKey = namespace != nil ? htmlEscape(keyString) : keyString
            result += "\(escapedKey)=\"\(escapedValue)\""
            needsSpace = true
        }
        if autospace && !result.isEmpty {
            result = " " + result
        }
        return .string(result)
    }

    /// Converts a value to a string.
    @Sendable public static func string(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first else { return .string("") }

        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        return .string(value.description)
    }

    // MARK: - Additional Filters

    /// Trims whitespace from a string.
    @Sendable public static func trim(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["chars"],
            defaults: ["chars": .null]
        )

        let str = softString(args.first)

        let characterSet: CharacterSet
        if case let .string(chars) = arguments["chars"], !chars.isEmpty {
            characterSet = CharacterSet(charactersIn: chars)
        } else {
            characterSet = .whitespacesAndNewlines
        }

        return .string(str.trimmingCharacters(in: characterSet))
    }

    /// Escapes HTML characters (alias for forceescape).
    @Sendable public static func escape(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        return try forceescape(args, kwargs: kwargs, env: env)
    }

    /// Converts value to a JSON string.
    ///
    /// The output follows the environment's typed JSON policies
    /// (see ``Environment/policies``).
    /// By default that is Python's `json.dumps` with `ensure_ascii=False`,
    /// which is what transformers uses to render chat templates.
    ///
    /// The policies also set the order of positional arguments.
    /// By default it is transformers' order:
    /// `ensure_ascii`, `indent`, `separators`, `sort_keys`.
    /// With ``Environment/Policies/jinja2``, `indent` comes first, as in Jinja2.
    ///
    /// - Parameters:
    ///   - indent: Number of spaces to indent nested values by.
    ///             Overrides the policy's indentation.
    ///   - ensure_ascii: Whether to escape non-ASCII characters as `\uXXXX`.
    ///                   Overrides the policy's non-ASCII escaping.
    ///   - separators: A tuple or list of the item and key separators,
    ///                 such as `(',', ':')`.
    ///                 Overrides the policy's separators.
    ///   - sort_keys: Whether to write object keys in sorted order.
    ///                Overrides the policy's key order.
    @Sendable public static func tojson(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first else { return .string("null") }

        let policies = env.policies
        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: policies.tojsonParameters,
            defaults: ["indent": .null, "ensure_ascii": .null, "separators": .null, "sort_keys": .null]
        )

        var options = policies.jsonDumpsOptions
        switch arguments["indent"] {
        case .int(let count):
            options.indent = count
        case .null, .undefined, nil:
            break
        default:
            throw JinjaError.runtime("tojson indent must be an integer or none")
        }
        if let ensureASCII = arguments["ensure_ascii"], ensureASCII != .null {
            options.ensureASCII = ensureASCII.isTruthy
        }
        if let separators = arguments["separators"], separators != .null {
            guard case .array(let items) = separators, items.count == 2,
                case .string(let item) = items[0], case .string(let key) = items[1]
            else {
                throw JinjaError.runtime("tojson separators must be a pair of strings or none")
            }
            options.separators = (item: item, key: key)
        }
        if let sortKeys = arguments["sort_keys"], sortKeys != .null {
            options.sortKeys = sortKeys.isTruthy
        }

        return .string(try policies.jsonSerializer.dumps(value, options: options))
    }

    /// Returns absolute value of a number.
    @Sendable public static func abs(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first else {
            return .int(0)
        }

        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        switch value.booleanAsInt {
        case let .int(i):
            guard i != .min else {
                throw JinjaError.runtime("Integer overflow in abs(\(i))")
            }
            return .int(Swift.abs(i))
        case let .double(n):
            return .double(Swift.abs(n))
        default:
            throw JinjaError.runtime("abs filter requires number or integer")
        }
    }

    /// Capitalizes the first letter and lowercases the rest.
    @Sendable public static func capitalize(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        return .string(PropertyMembers.capitalize(softString(args.first)))
    }

    /// Centers a string within a specified width.
    @Sendable public static func center(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["width"],
            defaults: [:]
        )

        guard case let .int(width) = arguments["width"] else {
            throw JinjaError.runtime("center filter requires width parameter")
        }

        let str = softString(args.first)
        // Compare before subtracting, which overflows for the most negative width.
        if width <= str.count {
            return .string(str)
        }
        let padCount = width - str.count
        let padding = try repeatedString(" ", count: padCount)
        return .string(String(padding.prefix(padCount / 2)) + str + padding.dropFirst(padCount / 2))
    }

    /// Converts a value to float.
    ///
    /// Like Jinja2, it parses a string as Python's `float()` does, or returns the default.
    @Sendable public static func float(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first else { return .double(0.0) }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["default"],
            defaults: ["default": .double(0.0)]
        )

        let defaultValue = arguments["default"]!

        switch value.booleanAsInt {
        case let .int(i):
            return .double(Double(i))
        case let .double(n):
            return .double(n)
        case let .string(s):
            return pythonFloat(pythonNumericText(s)).map(Value.double) ?? defaultValue
        default:
            return defaultValue
        }
    }

    /// Converts a value to integer.
    ///
    /// Like Jinja2, it parses a string as Python's `int(value, base)` does,
    /// so a `0x`, `0o`, or `0b` prefix needs base 16, 8, or 2, or base 0.
    /// If that fails, it truncates the string's `float()` value, and otherwise returns the default.
    @Sendable public static func int(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first else { return .int(0) }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["default", "base"],
            defaults: ["default": .int(0), "base": .int(10)]
        )

        let defaultValue = arguments["default"]!

        switch value {
        case let .int(i):
            return .int(i)
        case let .boolean(value):
            return .int(value ? 1 : 0)
        case let .double(n):
            // Python's `int()` raises `ValueError` for NaN, and Jinja2 returns the default.
            if n.isNaN { return defaultValue }
            return .int(try truncatedInt(n))
        case let .string(s):
            // Jinja2 returns `int(value, base)`, or `int(float(value))` if that fails,
            // so "0x10" gives the default with base 10 and "3.5" gives 3.
            // A base that isn't an integer also falls back.
            let text = pythonNumericText(s)
            if case let .int(base) = arguments["base"]!.booleanAsInt, let converted = pythonInt(text, base: base) {
                return .int(converted)
            }
            // NaN, infinity, and values outside the range of `Int` give the default.
            if let converted = pythonFloat(text), let truncated = Int(exactly: converted.rounded(.towardZero)) {
                return .int(truncated)
            }
            return defaultValue
        default:
            return defaultValue
        }
    }

    /// Converts a value to list.
    /// If it was a string the returned list will be a list of characters.
    @Sendable public static func list(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first else { return .array([]) }

        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        switch value {
        case let .array(arr):
            return .array(arr)
        case let .string(str):
            return .array(str.map { .string(String($0)) })
        case let .object(dict):
            try Namespace.requireMapping(dict)
            return .array(dict.keys.map(Value.init))
        default:
            return .array([])
        }
    }

    /// Returns the maximum value from an array.
    @Sendable public static func max(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first, let items = try iterableItems(value) else { return .undefined }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["case_sensitive", "attribute"],
            defaults: ["case_sensitive": .boolean(false), "attribute": .null]
        )

        let caseSensitive = arguments["case_sensitive"]!.isTruthy

        if case let .string(attribute) = arguments["attribute"] {
            return try items.max(by: { a, b in
                let aValue = try resolveAttributeValue(a, attribute: .string(attribute))
                let bValue = try resolveAttributeValue(b, attribute: .string(attribute))
                return try compareValues(aValue, bValue, caseSensitive: caseSensitive) < 0
            }) ?? .undefined
        } else {
            return items.max(by: { a, b in
                do {
                    return try compareValues(a, b, caseSensitive: caseSensitive) < 0
                } catch {
                    return false
                }
            }) ?? .undefined
        }
    }

    /// Returns the minimum value from an array.
    @Sendable public static func min(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first, let items = try iterableItems(value) else { return .undefined }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["case_sensitive", "attribute"],
            defaults: ["case_sensitive": .boolean(false), "attribute": .null]
        )

        let caseSensitive = arguments["case_sensitive"]!.isTruthy

        if case let .string(attribute) = arguments["attribute"] {
            return try items.min(by: { a, b in
                let aValue = try resolveAttributeValue(a, attribute: .string(attribute))
                let bValue = try resolveAttributeValue(b, attribute: .string(attribute))
                return try compareValues(aValue, bValue, caseSensitive: caseSensitive) < 0
            }) ?? .undefined
        } else {
            return items.min(by: { a, b in
                do {
                    return try compareValues(a, b, caseSensitive: caseSensitive) < 0
                } catch {
                    return false
                }
            }) ?? .undefined
        }
    }

    /// Rounds a number to specified precision.
    @Sendable public static func round(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first else { return .double(0.0) }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["precision", "method"],
            defaults: ["precision": .int(0), "method": .string("common")]
        )

        let precision: Int
        if case let .int(p) = arguments["precision"]! {
            precision = p
        } else {
            precision = 0
        }

        let method: String
        if case let .string(m) = arguments["method"]! {
            method = m
        } else {
            method = "common"
        }

        let number: Double
        switch value.booleanAsInt {
        case let .int(intValue):
            // Like Python's `round`, rounding an integer gives an integer.
            if method == "common" {
                return .int(try pythonRound(intValue, precision: precision))
            }
            number = Double(intValue)
        case let .double(doubleValue):
            if method == "common" {
                return .double(try pythonRound(doubleValue, precision: precision))
            }
            number = doubleValue
        default:
            return value  // Or throw error
        }

        // Python's `ceil` and `floor` return an integer, which has no negative zero,
        // so add positive zero to clear the sign.
        if method == "ceil" {
            let divisor = pow(10.0, Double(precision))
            return .double((ceil(number * divisor) + 0.0) / divisor)
        } else if method == "floor" {
            let divisor = pow(10.0, Double(precision))
            return .double((floor(number * divisor) + 0.0) / divisor)
        }
        return .double(number)
    }

    /// Capitalizes each word in a string.
    @Sendable public static func title(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        return .string(jinjaTitle(softString(args.first)))
    }

    /// Jinja2's `title` filter: splits on runs of whitespace and `-([{<`, then upper-cases the
    /// first scalar of each piece and lower-cases the rest. Unlike Foundation's `capitalized`,
    /// `_`, digits and apostrophes don't start a new word.
    private static func jinjaTitle(_ str: String) -> String {
        func isBoundary(_ scalar: Unicode.Scalar) -> Bool {
            "-([{<".unicodeScalars.contains(scalar) || isPythonWhitespace(scalar)
        }
        var result = ""
        var piece: [Unicode.Scalar] = []
        var pieceIsBoundary = false
        func flush() {
            guard let first = piece.first else { return }
            result += first.properties.uppercaseMapping
            var rest = String.UnicodeScalarView()
            rest.append(contentsOf: piece.dropFirst())
            result += PropertyMembers.lower(String(rest))
            piece.removeAll()
        }
        for scalar in str.unicodeScalars {
            if isBoundary(scalar) != pieceIsBoundary, !piece.isEmpty {
                flush()
            }
            pieceIsBoundary = isBoundary(scalar)
            piece.append(scalar)
        }
        flush()
        return result
    }

    /// Python's `str.isspace` for one scalar, which is what `\s` matches in a `str` pattern.
    private static func isPythonWhitespace(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.isWhitespace || (0x1C ... 0x1F).contains(scalar.value)
    }

    /// Whether Python's `\w` matches the scalar: `str.isalnum()` or `_`.
    private static func isPythonWordScalar(_ scalar: Unicode.Scalar) -> Bool {
        if scalar == "_" { return true }
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter:
            return true
        default:
            return scalar.properties.numericType != nil
        }
    }

    /// Counts words in a string.
    @Sendable public static func wordcount(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        // Jinja2 counts matches of `\w+`, so punctuation separates words too.
        var count = 0
        var inWord = false
        for scalar in softString(args.first).unicodeScalars {
            let isWord = isPythonWordScalar(scalar)
            if isWord, !inWord { count += 1 }
            inWord = isWord
        }
        return .int(count)
    }

    /// Return string with all occurrences of a substring replaced with a new one.
    /// The first argument is the substring that should be replaced,
    /// the second is the replacement string.
    /// If the optional third argument count is given,
    /// only the first count occurrences are replaced.
    @Sendable public static func replace(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["old", "new", "count"],
            defaults: ["count": .null]
        )

        let str = softString(args.first)
        let old = softString(arguments["old"])
        let new = softString(arguments["new"])

        // Handle count parameter - can be positional (3rd arg) or named (count=)
        // Like Python's `str.replace`, a negative count replaces every occurrence.
        let count: Int?
        if case let .int(c) = arguments["count"], c >= 0 {
            count = c
        } else {
            count = nil
        }

        // Special case: replacing empty string inserts at character boundaries
        if old.isEmpty {
            var result = ""
            var replacements = 0

            // Insert at the beginning
            if count == nil || replacements < count! {
                result += new
                replacements += 1
            }

            // Insert between each character
            for char in str {
                result += String(char)
                if count == nil || replacements < count! {
                    result += new
                    replacements += 1
                }
            }

            return .string(result)
        }

        // Regular case: replace occurrences of the substring
        var result = ""
        var remaining = str
        var replacements = 0

        while let range = remaining.range(of: old) {
            if let count = count, replacements >= count {
                break
            }

            result += remaining[..<range.lowerBound]
            result += new
            remaining = String(remaining[range.upperBound...])
            replacements += 1
        }

        result += remaining
        return .string(result)
    }

    /// URL encodes a string or object.
    @Sendable public static func urlencode(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first else {
            return .string("")
        }

        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        if case let .string(s) = value {
            return .string(s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")
        }
        if value.namespace != nil {
            let safe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~/")
            return .string(value.description.addingPercentEncoding(withAllowedCharacters: safe) ?? "")
        }
        if case .object(let dict) = value {
            var components = URLComponents()
            components.queryItems = dict.map { key, value in
                URLQueryItem(name: key.stringValue, value: value.description)
            }
            return .string(components.percentEncodedQuery ?? "")
        }
        return .string("")
    }

    /// Batches items into groups.
    @Sendable public static func batch(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first, let items = try iterableItems(value) else {
            return .array([])
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["batchSize", "fillWith"],
            defaults: ["fillWith": .null]
        )

        guard case let .int(batchSize) = arguments["batchSize"], batchSize > 0 else {
            throw JinjaError.runtime("batch filter requires positive integer batchSize parameter")
        }

        let fillWith = arguments["fillWith"]!

        var result = [Value]()
        var batch = [Value]()
        for item in items {
            batch.append(item)
            if batch.count == batchSize {
                result.append(.array(batch))
                batch = []
            }
        }
        if !batch.isEmpty {
            // Like Jinja2, fill the last batch only when `fill_with` isn't none.
            if fillWith != .null {
                batch += try repeatedArray(fillWith, count: batchSize - batch.count)
            }
            result.append(.array(batch))
        }
        return .array(result)
    }

    /// Sums values in an array.
    @Sendable public static func sum(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first, case let .array(items) = value else {
            return .int(0)
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["attribute", "start"],
            defaults: ["attribute": .null, "start": .int(0)]
        )

        let start = arguments["start"]!

        let valuesToSum: [Value]
        if case let .string(attribute) = arguments["attribute"] {
            valuesToSum = try items.map { item in
                try resolveAttributeValue(item, attribute: .string(attribute))
            }
        } else {
            valuesToSum = items
        }

        // Python adds booleans as the integers 0 and 1.
        let sum = try valuesToSum.reduce(start) { acc, next in
            try acc.booleanAsInt.add(with: next.booleanAsInt)
        }
        return sum
    }

    /// Truncates a string to a specified length.
    @Sendable public static func truncate(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        let value = args.first ?? .undefined

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["length", "killwords", "end", "leeway"],
            defaults: [
                "length": .int(255),
                "killwords": .boolean(false),
                "end": .string("..."),
                "leeway": .int(5),
            ]
        )

        let length: Int
        if case let .int(l) = arguments["length"]! {
            length = l
        } else {
            length = 255
        }

        let killwords = arguments["killwords"]!.isTruthy

        let leeway: Int
        if case let .int(value) = arguments["leeway"]! {
            leeway = Swift.max(0, value)
        } else {
            leeway = 5
        }

        let end: String
        if case let .string(e) = arguments["end"]! {
            end = e
        } else {
            end = "..."
        }

        // Jinja2 asserts this before it truncates.
        guard length >= end.count else {
            throw JinjaError.runtime("expected length >= \(end.count), got \(length)")
        }

        // Jinja2 only asks for the value's `len()`,
        // so it returns a list or dictionary that is short enough unchanged.
        let count: Int
        switch value {
        case let .string(str):
            count = str.count
        case let .array(items):
            count = items.count
        case let .object(dict):
            try Namespace.requireMapping(dict)
            count = dict.count
        case .undefined:
            count = 0
        default:
            throw JinjaError.runtime("truncate filter requires a value with a length")
        }

        // Both are nonnegative, so an overflow means that the value fits.
        let (maximumLength, overflow) = length.addingReportingOverflow(leeway)
        if overflow || count <= maximumLength {
            return value
        }

        // Jinja2 can't cut a list or dictionary and add `end` to it.
        guard case let .string(str) = value else {
            throw JinjaError.runtime("truncate filter can only shorten a string")
        }

        if killwords {
            return .string(str.prefix(length) + end)
        } else {
            let truncated = str.prefix(length)
            if let lastSpace = truncated.lastIndex(where: { $0.isWhitespace }) {
                return .string(truncated[..<lastSpace] + end)
            } else {
                return .string(truncated + end)
            }
        }
    }

    /// Returns unique items from an array.
    @Sendable public static func unique(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first, let items = try iterableItems(value) else {
            return .array([])
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["case_sensitive", "attribute"],
            defaults: ["case_sensitive": .boolean(false), "attribute": .null]
        )

        let caseSensitive = arguments["case_sensitive"]!.isTruthy

        func normalizedKey(_ value: Value) -> Value {
            if !caseSensitive, case let .string(str) = value {
                return .string(str.lowercased())
            }
            return value
        }

        var seen = Set<Value>()
        var result = [Value]()
        for item in items {
            let key: Value
            if let attribute = arguments["attribute"], attribute != .null {
                key = try resolveAttributeValue(item, attribute: attribute)
            } else {
                key = item
            }
            let normalized = normalizedKey(key)
            if !seen.contains(normalized) {
                seen.insert(normalized)
                result.append(item)
            }
        }
        return .array(result)
    }

    /// Indents text.
    @Sendable public static func indent(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard case let .string(str) = args.first else {
            return .string("")
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["width", "first", "blank"],
            defaults: ["width": .int(4), "first": .boolean(false), "blank": .boolean(false)]
        )

        let widthString: String
        switch arguments["width"] {
        case .int(let n):
            widthString = try repeatedString(" ", count: n)
        case .string(let s):
            widthString = s
        default:
            widthString = "    "
        }

        let first = arguments["first"]!.isTruthy
        let blank = arguments["blank"]!.isTruthy

        // Jinja2 appends a newline before splitting the lines,
        // so a trailing newline leaves an empty last line.
        let lines = pythonSplitLines(str + "\n")
        var result: String
        if blank {
            result = lines.joined(separator: "\n" + widthString)
        } else {
            result = lines[0]
            if lines.count > 1 {
                result += "\n" + lines.dropFirst().map { $0.isEmpty ? $0 : widthString + $0 }.joined(separator: "\n")
            }
        }
        if first {
            result = widthString + result
        }
        return .string(result)
    }

    /// Returns items (key-value pairs) of a dictionary/object.
    @Sendable public static func items(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first else {
            return .array([])
        }

        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        if case let .object(obj) = value {
            try Namespace.requireMapping(obj)
            let pairs = obj.map { key, value in
                Value.array([Value(key), value])
            }
            return .array(pairs)
        }

        return .array([])
    }

    /// Pretty prints a variable (useful for debugging).
    @Sendable public static func pprint(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard let value = args.first else { return .string("") }

        _ = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: [],
            defaults: [:]
        )

        func prettyPrint(_ val: Value, indent: Int = 0) -> String {
            let indentString = String(repeating: "  ", count: indent)
            switch val {
            case let .array(arr):
                if arr.isEmpty { return "[]" }
                let items = arr.map { prettyPrint($0, indent: indent + 1) }
                return "[\n" + items.map { "\(indentString)  \($0)" }.joined(separator: ",\n")
                    + "\n\(indentString)]"
            case let .object(dict):
                if Namespace.get(dict) != nil { return val.description }
                if dict.isEmpty { return "{}" }
                let items = dict.map { key, value in
                    "\(indentString)  \"\(key.stringValue)\": \(prettyPrint(value, indent: indent + 1))"
                }
                return "{\n" + items.joined(separator: ",\n") + "\n\(indentString)}"
            case let .string(str):
                return "\"\(str)\""
            default:
                return val.description
            }
        }

        return .string(prettyPrint(value))
    }

    /// Converts URLs in text into clickable links.
    @Sendable public static func urlize(
        _ args: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Value {
        guard case let .string(text) = args.first else {
            return .string("")
        }

        let arguments = try resolveCallArguments(
            args: Array(args.dropFirst()),
            kwargs: kwargs,
            parameters: ["trim_url_limit", "nofollow", "target", "rel", "extra_schemes"],
            defaults: [
                "trim_url_limit": .null,
                "nofollow": .boolean(false),
                "target": .null,
                "rel": .null,
                "extra_schemes": .null,
            ]
        )

        let trimUrlLimit: Int?
        if case let .int(limit)? = arguments["trim_url_limit"] {
            trimUrlLimit = limit
        } else {
            trimUrlLimit = nil
        }

        let nofollow = arguments["nofollow"]!.isTruthy

        let target: String?
        if case let .string(t)? = arguments["target"] {
            target = t
        } else {
            target = nil
        }

        let rel: String?
        if case let .string(r)? = arguments["rel"] {
            rel = r
        } else {
            rel = nil
        }

        func buildAttributes() -> String {
            var attributes = ""
            if nofollow { attributes += " rel=\"nofollow\"" }
            if let target = target { attributes += " target=\"\(htmlEscape(target))\"" }
            if let rel = rel { attributes += " rel=\"\(htmlEscape(rel))\"" }
            return attributes
        }

        let extraSchemes: Set<String> = {
            guard case let .array(values) = arguments["extra_schemes"] else { return [] }
            return Set(
                values.compactMap { value in
                    if case let .string(scheme) = value { return scheme.lowercased() }
                    return nil
                }
            )
        }()
        let safeSchemes = Set(["http", "https", "mailto"])
        let allowedSchemes = safeSchemes.union(extraSchemes)

        let leadingPunctuation = CharacterSet(charactersIn: "([")
        let trailingPunctuation = CharacterSet(charactersIn: ".,:;!?)\"]")

        let nsText = text as NSString
        let regex = try NSRegularExpression(pattern: "\\S+")
        var result = ""
        var lastIndex = 0
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

        for match in matches {
            let range = match.range
            if range.location > lastIndex {
                result += nsText.substring(with: NSRange(location: lastIndex, length: range.location - lastIndex))
            }
            let word = nsText.substring(with: range)
            var core = word
            var prefix = ""
            var suffix = ""

            while let first = core.unicodeScalars.first, leadingPunctuation.contains(first) {
                prefix.append(Character(first))
                core.removeFirst()
            }
            while let last = core.unicodeScalars.last, trailingPunctuation.contains(last) {
                suffix.insert(Character(last), at: suffix.startIndex)
                core.removeLast()
            }

            var replacement = word
            if !core.isEmpty {
                let lower = core.lowercased()
                let hasScheme = core.contains(":")
                let isMailto = lower.hasPrefix("mailto:")
                let isHttp = lower.hasPrefix("http://") || lower.hasPrefix("https://")
                let isWww = lower.hasPrefix("www.")
                let isEmail = core.contains("@") && !isHttp && !isMailto

                let schemeMatch: Bool = {
                    guard hasScheme else { return false }
                    let scheme = lower.split(separator: ":").first.map(String.init) ?? ""
                    return allowedSchemes.contains(scheme)
                }()

                if isHttp || isWww || isMailto || isEmail || schemeMatch {
                    let url: String
                    if isEmail && !isMailto {
                        url = "mailto:\(core)"
                    } else if isWww {
                        url = "https://\(core)"
                    } else {
                        url = core
                    }

                    let displayUrl: String
                    if let limit = trimUrlLimit, core.count > limit {
                        // Like Python's `url[:limit]`, a negative limit counts from the end.
                        let length = limit >= 0 ? limit : Swift.max(0, core.count + limit)
                        displayUrl = String(core.prefix(length)) + "..."
                    } else {
                        displayUrl = core
                    }
                    let escapedUrl = htmlEscape(url)
                    let escapedDisplayUrl = htmlEscape(displayUrl)
                    replacement =
                        "\(prefix)<a href=\"\(escapedUrl)\"\(buildAttributes())>\(escapedDisplayUrl)</a>\(suffix)"
                }
            }

            result += replacement
            lastIndex = range.location + range.length
        }

        if lastIndex < nsText.length {
            result += nsText.substring(from: lastIndex)
        }

        return .string(result)
    }

    /// Dictionary of all built-in filters available for use in templates.
    ///
    /// Each filter function accepts an array of values (with the input as the first element),
    /// optional keyword arguments, and the current environment, then returns a transformed value.
    public static let builtIn: [String: @Sendable ([Value], [String: Value], Environment) throws -> Value] = [
        "upper": upper,
        "lower": lower,
        "length": length,
        "count": length,  // alias for length
        "join": join,
        "default": `default`,
        "d": `default`,  // alias for default
        "first": first,
        "last": last,
        "random": random,
        "reverse": reverse,
        "sort": sort,
        "groupby": groupby,
        "slice": slice,
        "map": map,
        "select": select,
        "reject": reject,
        "selectattr": selectattr,
        "rejectattr": rejectattr,
        "attr": attr,
        "dictsort": dictsort,
        "forceescape": forceescape,
        "safe": safe,
        "striptags": striptags,
        "format": format,
        "wordwrap": wordwrap,
        "filesizeformat": filesizeformat,
        "xmlattr": xmlattr,
        "string": string,
        "trim": trim,
        "escape": escape,
        "e": escape,  // alias for escape
        "tojson": tojson,
        "abs": abs,
        "capitalize": capitalize,
        "center": center,
        "float": float,
        "int": int,
        "list": list,
        "max": max,
        "min": min,
        "round": round,
        "title": title,
        "wordcount": wordcount,
        "replace": replace,
        "urlencode": urlencode,
        "batch": batch,
        "sum": sum,
        "truncate": truncate,
        "unique": unique,
        "indent": indent,
        "items": items,
        "pprint": pprint,
        "urlize": urlize,
    ]
}

// MARK: -

/// Calls a namespace's items attribute without changing the returned entries.
private func namespaceItems(_ namespace: Namespace, env: Environment) throws -> [Value] {
    let result: Value
    switch namespace.attributes["items"] {
    case let .function(function):
        result = try function([], [:], env)
    case let .macro(macro):
        result = try Interpreter.callMacro(macro: macro, arguments: [], keywordArguments: [:], env: env)
    default:
        throw JinjaError.runtime("Namespace items attribute must be callable")
    }
    return try namespaceIterable(result)
}

/// Iterates a namespace filter result or an entry that xmlattr must unpack.
private func namespaceIterable(_ value: Value) throws -> [Value] {
    switch value {
    case let .array(values): return values
    case let .string(string): return string.unicodeScalars.map { .string(String($0)) }
    case let .object(object):
        try Namespace.requireMapping(object)
        return object.keys.map(Value.init)
    case .undefined: return []
    default: throw JinjaError.runtime("Namespace items must be iterable")
    }
}

/// Indexes an entry as Python's dictsort key function does.
private func namespaceSortComponent(_ entry: Value, at position: Int) throws -> Value {
    switch entry {
    case let .array(values):
        if position < values.count { return values[position] }
    case let .string(string):
        let scalars = Array(string.unicodeScalars)
        if position < scalars.count { return .string(String(scalars[position])) }
    case let .object(object):
        try Namespace.requireMapping(object)
        if let value = object[.int(position)] { return value }
    default: break
    }
    throw JinjaError.runtime("dictsort entry has no component at index \(position)")
}

/// Returns the string form of a value, matching Jinja2's `soft_str`.
///
/// Treats `undefined` as an empty string.
/// Other values, including `null`, use the same representation as template interpolation
/// (`Value.description`).
/// String filters call this instead of requiring a `.string` case,
/// so expressions like `value['type'] | upper` succeed when the value is missing.
///
/// - Parameter value: The value to convert, or `nil` to treat as undefined.
/// - Returns: A string suitable for string filters that accept non-string input.
private func softString(_ value: Value?) -> String {
    (value ?? .undefined).description
}

/// Escapes HTML special characters in a string.
///
/// Replaces `&`, `<`, `>`, `"`, and `'` with their corresponding HTML entities.
///
/// - Parameter string: The string to escape.
/// - Returns: An HTML-safe copy of `string`.
private func htmlEscape(_ string: String) -> String {
    string
        .replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;")
        .replacingOccurrences(of: "\"", with: "&#34;")
        .replacingOccurrences(of: "'", with: "&#39;")
}

/// Escapes non-ASCII characters in a string as `\uXXXX` sequences.
///
/// Iterates UTF-16 code units so non-BMP scalars emit surrogate pairs.
///
/// - Parameter string: The string to escape.
/// - Returns: An ASCII-only string with non-ASCII characters escaped.
/// Returns the value of an attribute on an item.
///
/// Resolves string attribute names through property members,
/// and integer indexes as a subscript does,
/// so that a negative index counts from the end of an array or string,
/// and an integer doesn't match a dictionary's string key.
/// Returns `undefined` when the attribute cannot be resolved.
///
/// - Parameters:
///   - item: The value to read from.
///   - attribute: A string name or integer index identifying the attribute.
/// - Returns: The attribute value, or `undefined` if it is missing.
/// - Throws: An error if evaluating a string attribute fails.
private func resolveAttributeValue(_ item: Value, attribute: Value) throws -> Value {
    switch attribute {
    case let .string(name):
        if case let .object(object) = item,
            let value = (Namespace.get(object)?.attributes ?? object)[.string(name)]
        {
            return value
        }
        return try PropertyMembers.evaluate(item, name)
    case .int:
        return try Interpreter.evaluateComputedMember(item, attribute)
    default:
        return .undefined
    }
}

/// Returns one component of an attribute path, as Jinja2's `_prepare_attribute_parts` does.
///
/// Python's `str.isdigit()` accepts any Unicode digit,
/// and `int()` then reads decimal digits from any script, such as `٠`,
/// but raises for other digits, such as `²`.
/// An integer too large for `Int` matches no array index or dictionary key,
/// so it becomes `undefined`, which every lookup leaves undefined.
///
/// - Parameter component: One dot-separated component of an attribute path.
/// - Returns: An integer index, `undefined` for an integer too large for `Int`, or a string name.
/// - Throws: An error if the component has only digits but some aren't decimal digits.
private func attributePathComponent(_ component: Substring) throws -> Value {
    let scalars = component.unicodeScalars
    guard !scalars.isEmpty,
        scalars.allSatisfy({ $0.properties.numericType == .decimal || $0.properties.numericType == .digit })
    else {
        return .string(String(component))
    }
    var index: Int? = 0
    for scalar in scalars {
        guard scalar.properties.numericType == .decimal, let digit = scalar.properties.numericValue else {
            throw JinjaError.runtime("invalid literal for int() with base 10: '\(component)'")
        }
        if let current = index {
            let (product, multiplyOverflow) = current.multipliedReportingOverflow(by: 10)
            let (sum, addOverflow) = product.addingReportingOverflow(Int(digit))
            index = multiplyOverflow || addOverflow ? nil : sum
        }
    }
    return index.map(Value.int) ?? .undefined
}

/// Returns a sort key function that matches Jinja2's `make_multi_attrgetter`.
///
/// The attribute is a comma-separated list of dotted paths,
/// split without trimming whitespace.
/// A path component of only digits is an integer index,
/// as Python's `int(x) if x.isdigit() else x` makes it.
/// Each key holds one value for each path,
/// or the item itself when the attribute is `none`.
/// A missing value is `undefined`,
/// and looking up a component of an undefined value throws.
/// Strings are lowercased unless `caseSensitive` is true.
///
/// - Parameters:
///   - attribute: The attribute: `none`, a string of paths, or an integer index.
///   - caseSensitive: A Boolean value that indicates whether to keep the case of string keys.
/// - Returns: A function that returns an item's sort key.
/// - Throws: An error if a path component has digits that Python's `int` rejects.
private func multiAttributeGetter(
    _ attribute: Value,
    caseSensitive: Bool
) throws -> (Value) throws -> [Value] {
    let paths: [[Value]]
    switch attribute {
    case .null:
        paths = [[]]
    case let .string(string):
        paths = try string.split(separator: ",", omittingEmptySubsequences: false).map { path in
            try path.split(separator: ".", omittingEmptySubsequences: false).map(attributePathComponent)
        }
    default:
        paths = [[attribute]]
    }

    return { item in
        try paths.map { path in
            var value = item
            for component in path {
                if value == .undefined {
                    throw JinjaError.runtime("Cannot read \(component) of an undefined value")
                }
                value = try resolveAttributeValue(value, attribute: component)
            }
            if !caseSensitive, case let .string(string) = value {
                return .string(string.lowercased())
            }
            return value
        }
    }
}

/// Orders two values as Python's `<` does for sort keys.
///
/// Lists compare element by element:
/// the first pair of elements that aren't equal decides the order,
/// and otherwise the shorter list comes first.
/// Equal values, including two `none` or two undefined values, are equal
/// without an ordering comparison.
///
/// - Parameters:
///   - lhs: The left-hand value.
///   - rhs: The right-hand value.
/// - Returns: A negative value if `lhs` precedes `rhs`,
///   zero if they are equal,
///   and a positive value if `lhs` follows `rhs`.
/// - Throws: An error if Python can't order the first pair of values that differ.
private func pythonOrder(_ lhs: Value, _ rhs: Value) throws -> Int {
    if case let .array(left) = lhs, case let .array(right) = rhs {
        for (a, b) in zip(left, right) where !a.isEquivalent(to: b) {
            return try pythonOrder(a, b)
        }
        return left.count < right.count ? -1 : left.count > right.count ? 1 : 0
    }
    if lhs.isEquivalent(to: rhs) { return 0 }
    return try lhs.compare(to: rhs)
}

/// Compares two values for ordering.
///
/// When both values are strings and comparison is case-insensitive,
/// or when `useStringComparisonWhenCaseSensitive` is true,
/// compares their string forms directly.
/// Otherwise uses ``Value/compare(to:)``,
/// optionally falling back to description-based ordering on failure.
///
/// - Parameters:
///   - lhs: The left-hand value.
///   - rhs: The right-hand value.
///   - caseSensitive: A Boolean value that indicates whether string comparison
///     is case-sensitive.
///   - useStringComparisonWhenCaseSensitive: A Boolean value that indicates whether
///     to compare strings lexicographically even when `caseSensitive` is true.
///   - fallbackToDescription: A Boolean value that indicates whether to compare
///     `description` strings when ``Value/compare(to:)`` fails.
/// - Returns: A negative value if `lhs` precedes `rhs`,
///   zero if they are equal,
///   and a positive value if `lhs` follows `rhs`.
/// - Throws: An error if the values cannot be compared
///   and `fallbackToDescription` is false.
private func compareValues(
    _ lhs: Value,
    _ rhs: Value,
    caseSensitive: Bool,
    useStringComparisonWhenCaseSensitive: Bool = false,
    fallbackToDescription: Bool = false
) throws -> Int {
    if case let .string(aStr) = lhs, case let .string(bStr) = rhs {
        if !caseSensitive || useStringComparisonWhenCaseSensitive {
            let left = caseSensitive ? aStr : aStr.lowercased()
            let right = caseSensitive ? bStr : bStr.lowercased()
            if left == right { return 0 }
            return left < right ? -1 : 1
        }
    }

    do {
        return try lhs.compare(to: rhs)
    } catch {
        if fallbackToDescription {
            let left = lhs.description
            let right = rhs.description
            if left == right { return 0 }
            return left < right ? -1 : 1
        }
        throw error
    }
}
