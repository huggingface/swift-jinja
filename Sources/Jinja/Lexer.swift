/// Tokenizes Jinja template source code into a sequence of tokens.
enum Lexer: Sendable {
    private static let keywords: [String: Token.Kind] = [
        "if": .`if`, "else": .`else`, "elif": .elif, "endif": .endif,
        "for": .`for`, "endfor": .endfor, "in": .`in`, "not": .not,
        "and": .and, "or": .or, "is": .`is`, "set": .set, "endset": .endset,
        "macro": .macro, "endmacro": .endmacro,
        "true": .boolean, "false": .boolean,
        "null": .null, "none": .null,
        "break": .`break`, "continue": .`continue`,
        "call": .call, "endcall": .endcall,
        "filter": .filter, "endfilter": .endfilter,
        "generation": .generation, "endgeneration": .endgeneration,

        // Python-compatible keywords
        "True": .boolean, "False": .boolean, "None": .null,
    ]

    private static let operators: [String: Token.Kind] = [
        "+": .plus, "-": .minus, "*": .multiply, "/": .divide,
        "//": .floorDivide, "**": .power,
        "%": .modulo, "~": .concat,
        "==": .equal, "!=": .notEqual, "<": .less, "<=": .lessEqual,
        ">": .greater, ">=": .greaterEqual, "=": .equals, "|": .pipe,
    ]

    /// Tokenizes template source as Jinja2 does before it parses a template.
    ///
    /// Like Jinja2, this converts `\r\n` and `\r` to `\n`,
    /// and removes one newline at the end unless `keepTrailingNewline` is on.
    ///
    /// - Parameters:
    ///   - template: The Jinja template source code to tokenize
    ///   - options: Options that control whitespace
    /// - Returns: An array of tokens representing the lexical structure
    /// - Throws: `JinjaError.lexer` if the source contains invalid syntax
    static func tokenize(_ template: String, options: Template.Options) throws -> [Token] {
        var source = template
        if source.utf8.contains(UInt8(ascii: "\r")) {
            source = source.replacingOccurrences(of: "\r\n", with: "\n", options: .literal)
                .replacingOccurrences(of: "\r", with: "\n", options: .literal)
        }
        if !options.keepTrailingNewline, source.unicodeScalars.last == "\n" {
            source.unicodeScalars.removeLast()
        }
        return try tokenize(source, lstripBlocks: options.lstripBlocks, trimBlocks: options.trimBlocks)
    }

    /// Tokenizes a template source string into an array of tokens.
    ///
    /// - Parameters:
    ///   - template: The Jinja template source code to tokenize
    ///   - lstripBlocks: Whether to remove the whitespace between the start of a line and a block or comment
    ///   - trimBlocks: Whether to remove the newline after a block or comment
    /// - Returns: An array of tokens representing the lexical structure
    /// - Throws: `JinjaError.lexer` if the source contains invalid syntax
    static func tokenize(
        _ template: String,
        lstripBlocks: Bool = false,
        trimBlocks: Bool = false
    ) throws -> [Token] {
        var tokens: [Token] = []
        tokens.reserveCapacity(template.utf8.count / 4)

        // Read code points, as Python does. A combining mark after a delimiter
        // would otherwise join it in one character and hide it.
        let source = template.unicodeScalars
        var position = source.startIndex
        var inTag = false
        var curlyBracketDepth = 0
        // Whether the current position is at the start of a line,
        // where the end of a tag that removed a newline counts too.
        var startsLine = true
        var textStartsLine = false

        // Token positions count characters from the start of the source.
        // Tokens start in order, so count only the characters since the previous token
        // instead of counting from the start for each token.
        var offsetIndex = template.startIndex
        var offset = 0
        func characterOffset(of index: String.Index) -> Int {
            offset += template.distance(from: offsetIndex, to: index)
            offsetIndex = index
            return offset
        }

        while position < source.endIndex {
            if inTag {
                position = skipWhitespace(in: source, at: position)
                if position >= source.endIndex {
                    break
                }
            }

            var (token, newPosition) = try extractToken(
                from: source,
                at: position,
                charPosition: characterOffset(of: position),
                inTag: inTag,
                curlyBracketDepth: curlyBracketDepth
            )

            switch token.kind {
            case .openExpression, .openStatement:
                inTag = true
                curlyBracketDepth = 0
            case .closeExpression, .closeStatement:
                inTag = false
            case .openBrace:
                curlyBracketDepth += 1
            case .closeBrace:
                curlyBracketDepth -= 1
            default:
                break
            }

            if token.kind == .openExpression || token.kind == .openStatement || token.kind == .comment {
                let marker = source[position...].dropFirst(2).first
                if marker == "-" {
                    // `{{-`, `{%-`, and `{#-` strip the whitespace at the end of the text before them,
                    // as Jinja2 does with `str.rstrip()`.
                    trimLastText(in: &tokens) { text in
                        text.lastIndex { !$0.isPythonWhitespace }.map(text.index(after:)) ?? text.startIndex
                    }
                } else if lstripBlocks, marker != "+", token.kind != .openExpression {
                    // Strip the line's text before the tag if it is only whitespace.
                    trimLastText(in: &tokens) { text in
                        let newline = text.lastIndex(of: "\n")
                        guard newline != nil || textStartsLine else { return text.endIndex }
                        let lineStart = newline.map(text.index(after:)) ?? text.startIndex
                        return text[lineStart...].allSatisfy(\.isPythonWhitespace) ? lineStart : text.endIndex
                    }
                }
            }

            if token.kind == .closeStatement || token.kind == .comment {
                // `trim_blocks` removes one newline after `%}` and `#}`, but not after `+%}` and `+#}`.
                // The marker after `{#` can't also be the marker before `#}`, as in `{#+#}`.
                let contentStart =
                    token.kind == .comment
                    ? indexAfterMarker(in: source, at: source.index(position, offsetBy: 2)) : position
                let marker = source[contentStart ..< newPosition].dropLast(2).last
                let end = source[..<newPosition].suffix(2)
                if trimBlocks, marker != "+", end.last == "}",
                    newPosition < source.endIndex, source[newPosition] == "\n"
                {
                    newPosition = source.index(after: newPosition)
                }
            }

            if token.kind == .text {
                textStartsLine = startsLine
            }
            startsLine = source[position ..< newPosition].last == "\n"
            position = newPosition

            if token.kind == .text, token.value.isEmpty {
                continue
            }

            tokens.append(token)

            if token.kind == .eof {
                break
            }
        }

        if tokens.isEmpty || tokens.last?.kind != .eof {
            tokens.append(Token(kind: .eof, value: "", position: characterOffset(of: position)))
        }

        return tokens
    }

    /// Shortens the last token to end at an index if it is text, and removes it if nothing is left.
    private static func trimLastText(
        in tokens: inout [Token],
        end: (Substring.UnicodeScalarView) -> String.Index
    ) {
        guard let last = tokens.last, last.kind == .text else { return }
        let scalars = last.value.unicodeScalars
        let text = scalars[..<end(scalars)]
        tokens.removeLast()
        if !text.isEmpty {
            tokens.append(Token(kind: .text, value: Substring(text), position: last.position))
        }
    }

    private static func skipWhitespace(
        in source: String.UnicodeScalarView,
        at position: String.Index
    ) -> String.Index {
        var pos = position
        while pos < source.endIndex {
            let char = source[pos]
            if char.isPythonWhitespace {
                pos = source.index(after: pos)
            } else {
                break
            }
        }
        return pos
    }

    /// Returns the position after the `-` or `+` that can follow `{{`, `{%`, or `{#`,
    /// or the given position if there's no such marker there.
    private static func indexAfterMarker(
        in source: String.UnicodeScalarView,
        at position: String.Index
    ) -> String.Index {
        position < source.endIndex && (source[position] == "-" || source[position] == "+")
            ? source.index(after: position) : position
    }

    /// Returns the position after the whitespace that `-}}`, `-%}`, or `-#}` strips,
    /// as Jinja2 does with `\s*`.
    private static func skipPythonWhitespace(
        in source: String.UnicodeScalarView,
        at position: String.Index
    ) -> String.Index {
        source[position...].firstIndex { !$0.isPythonWhitespace } ?? source.endIndex
    }

    private static func extractToken(
        from source: String.UnicodeScalarView,
        at position: String.Index,
        charPosition: Int,
        inTag: Bool,
        curlyBracketDepth: Int = 0
    ) throws -> (Token, String.Index) {
        guard position < source.endIndex else {
            return (Token(kind: .eof, value: "", position: charPosition), position)
        }

        let char = source[position]

        // Template delimiters - check for {{, {%, and {#
        if char == "{" {
            let nextIndex = source.index(after: position)
            if nextIndex < source.endIndex {
                let nextChar = source[nextIndex]
                if nextChar == "{" {  // "{{", "{{-", or "{{+"
                    let endIndex = indexAfterMarker(in: source, at: source.index(after: nextIndex))
                    return (
                        Token(
                            kind: .openExpression,
                            value: Substring(source[position ..< endIndex]),
                            position: charPosition
                        ), endIndex
                    )
                } else if nextChar == "%" {  // "{%", "{%-", or "{%+"
                    let endIndex = indexAfterMarker(in: source, at: source.index(after: nextIndex))
                    return (
                        Token(
                            kind: .openStatement,
                            value: Substring(source[position ..< endIndex]),
                            position: charPosition
                        ), endIndex
                    )
                } else if nextChar == "#" {  // "{#"
                    return try extractCommentToken(from: source, at: position, charPosition: charPosition)
                }
            }
        }

        // Closing delimiters are only meaningful inside {{ ... }} / {% ... %}
        if inTag {
            // `-}}` and `-%}` also strip the whitespace after them.
            // `+%}` keeps the newline after it when `trim_blocks` is on.
            if char == "-" || char == "+" {
                let rest = source[source.index(after: position)...]
                let kind: Token.Kind? =
                    char == "-" && rest.starts(with: "}}".unicodeScalars) && curlyBracketDepth == 0
                    ? .closeExpression : rest.starts(with: "%}".unicodeScalars) ? .closeStatement : nil
                if let kind {
                    let endIndex = source.index(position, offsetBy: 3)
                    return (
                        Token(kind: kind, value: Substring(source[position ..< endIndex]), position: charPosition),
                        char == "-" ? skipPythonWhitespace(in: source, at: endIndex) : endIndex
                    )
                }
            }
            if char == "}" {
                let nextIndex = source.index(after: position)
                if nextIndex < source.endIndex && source[nextIndex] == "}"
                    && curlyBracketDepth == 0
                {
                    let endIndex = source.index(after: nextIndex)
                    return (
                        Token(
                            kind: .closeExpression,
                            value: Substring(source[position ..< endIndex]),
                            position: charPosition
                        ), endIndex
                    )
                }
            }
            if char == "%" {
                let nextIndex = source.index(after: position)
                if nextIndex < source.endIndex && source[nextIndex] == "}" {
                    let endIndex = source.index(after: nextIndex)
                    return (
                        Token(
                            kind: .closeStatement,
                            value: Substring(source[position ..< endIndex]),
                            position: charPosition
                        ), endIndex
                    )
                }
            }
        } else {
            return extractTextToken(from: source, at: position, charPosition: charPosition)
        }

        // Single character tokens
        let nextIndex = source.index(after: position)
        switch char {
        case "(":
            return (
                Token(
                    kind: .openParen,
                    value: Substring(source[position ..< nextIndex]),
                    position: charPosition
                ),
                nextIndex
            )
        case ")":
            return (
                Token(
                    kind: .closeParen,
                    value: Substring(source[position ..< nextIndex]),
                    position: charPosition
                ),
                nextIndex
            )
        case "[":
            return (
                Token(
                    kind: .openBracket,
                    value: Substring(source[position ..< nextIndex]),
                    position: charPosition
                ),
                nextIndex
            )
        case "]":
            return (
                Token(
                    kind: .closeBracket,
                    value: Substring(source[position ..< nextIndex]),
                    position: charPosition
                ), nextIndex
            )
        case "{":
            return (
                Token(
                    kind: .openBrace,
                    value: Substring(source[position ..< nextIndex]),
                    position: charPosition
                ),
                nextIndex
            )
        case "}":
            return (
                Token(
                    kind: .closeBrace,
                    value: Substring(source[position ..< nextIndex]),
                    position: charPosition
                ),
                nextIndex
            )
        case ",":
            return (
                Token(kind: .comma, value: Substring(source[position ..< nextIndex]), position: charPosition),
                nextIndex
            )
        case ".":
            return (
                Token(kind: .dot, value: Substring(source[position ..< nextIndex]), position: charPosition),
                nextIndex
            )
        case ":":
            return (
                Token(kind: .colon, value: Substring(source[position ..< nextIndex]), position: charPosition),
                nextIndex
            )
        case "|":
            return (
                Token(kind: .pipe, value: Substring(source[position ..< nextIndex]), position: charPosition),
                nextIndex
            )
        default: break
        }

        // Multi-character operators
        for length in [2, 1] {
            var endIndex = position
            for _ in 0 ..< length {
                guard endIndex < source.endIndex else { break }
                endIndex = source.index(after: endIndex)
            }
            if endIndex <= source.endIndex {
                let op = String(Substring(source[position ..< endIndex]))
                if let tokenKind = operators[op] {
                    return (
                        Token(
                            kind: tokenKind,
                            value: Substring(source[position ..< endIndex]),
                            position: charPosition
                        ), endIndex
                    )
                }
            }
        }

        // String literals
        if char == "'" || char == "\"" {
            return try extractStringToken(from: source, at: position, charPosition: charPosition, delimiter: char)
        }

        // Numbers
        if isDecimalDigit(char) {
            // As in Jinja2, a number right after a dot has no fraction,
            // so `foo.0.1` is `foo[0][1]`, not `foo` and `0.1`.
            let followsDot = position > source.startIndex && source[source.index(before: position)] == "."
            if let end = numberEnd(in: source, from: position, allowsFloat: !followsDot) {
                return (Token(kind: .number, value: Substring(source[position ..< end]), position: charPosition), end)
            }
        }

        // Identifiers and keywords
        if char.properties.isAlphabetic || char == "_" {
            return extractIdentifierToken(from: source, at: position, charPosition: charPosition)
        }

        throw JinjaError.lexer(
            "Unexpected character '\(char)' at position \(charPosition)"
        )
    }

    private static func extractTextToken(
        from source: String.UnicodeScalarView,
        at position: String.Index,
        charPosition: Int
    ) -> (Token, String.Index) {
        var pos = position
        let startPos = position

        while pos < source.endIndex {
            let char = source[pos]
            let nextIndex = source.index(after: pos)

            // Only opening delimiters end a text run; bare }}, %}, and #} are literal text.
            if char == "{" && nextIndex < source.endIndex {
                let nextChar = source[nextIndex]
                if nextChar == "{" || nextChar == "%" || nextChar == "#" {
                    break
                }
            }
            pos = nextIndex
        }

        return (Token(kind: .text, value: Substring(source[startPos ..< pos]), position: charPosition), pos)
    }

    private static func extractStringToken(
        from source: String.UnicodeScalarView,
        at position: String.Index,
        charPosition: Int,
        delimiter: Unicode.Scalar
    ) throws -> (Token, String.Index) {
        var pos = source.index(after: position)
        var value = ""

        while pos < source.endIndex {
            let char = source[pos]

            if char == delimiter {
                let nextPos = source.index(after: pos)
                return (Token(kind: .string, value: value, position: charPosition), nextPos)
            }

            if char == "\\" {
                pos = source.index(after: pos)
                // A backslash can be the last character of the source.
                guard pos < source.endIndex else { break }
                let escaped = source[pos]
                switch escaped {
                case "n": value += "\n"
                case "t": value += "\t"
                case "r": value += "\r"
                case "b": value += "\u{8}"  // backspace
                case "f": value += "\u{C}"  // form feed
                case "v": value += "\u{B}"  // vertical tab
                case "\\": value += "\\"
                case "\"": value += "\""
                case "'": value += "'"
                default:
                    value.unicodeScalars.append(escaped)
                }
            } else {
                value.unicodeScalars.append(char)
            }

            pos = source.index(after: pos)
        }

        throw JinjaError.lexer("Unclosed string at position \(charPosition)")
    }

    /// Whether a scalar is an ASCII digit.
    ///
    /// Jinja2 also accepts digits of other scripts after the first digit of a number.
    /// This lexer doesn't, for the reason that ``pythonNumericText(_:)`` gives.
    private static func isDecimalDigit(_ scalar: Unicode.Scalar) -> Bool {
        ("0" ... "9").contains(scalar)
    }

    /// The end of the number literal at a position, or `nil` if there is none.
    ///
    /// The rules are those of Jinja2's lexer, which takes the longest number
    /// and reads the text after it as another token:
    /// `1__0` is `1` and the name `__0`, and `01` is `0` and `1`.
    private static func numberEnd(
        in source: String.UnicodeScalarView,
        from start: String.Index,
        allowsFloat: Bool
    ) -> String.Index? {
        func scalar(at index: String.Index) -> Unicode.Scalar? {
            index < source.endIndex ? source[index] : nil
        }
        func decimalDigitsEnd(from index: String.Index) -> String.Index? {
            digitsEnd(in: source, from: index, where: isDecimalDigit)
        }

        guard let wholeEnd = decimalDigitsEnd(from: start) else { return nil }

        if allowsFloat {
            var end = wholeEnd
            if scalar(at: end) == ".", let fractionEnd = decimalDigitsEnd(from: source.index(after: end)) {
                end = fractionEnd
            }
            if let marker = scalar(at: end), marker == "e" || marker == "E" {
                var exponent = source.index(after: end)
                if let sign = scalar(at: exponent), sign == "+" || sign == "-" {
                    exponent = source.index(after: exponent)
                }
                end = decimalDigitsEnd(from: exponent) ?? end
            }
            if end != wholeEnd { return end }
        }

        guard source[start] == "0" else { return wholeEnd }
        let marker = source.index(after: start)
        let isDigit: (Unicode.Scalar) -> Bool
        switch scalar(at: marker) {
        case "b", "B":
            isDigit = { ("0" ... "1").contains($0) }
        case "o", "O":
            isDigit = { ("0" ... "7").contains($0) }
        case "x", "X":
            isDigit = { isDecimalDigit($0) || ("a" ... "f").contains($0) || ("A" ... "F").contains($0) }
        default:
            return digitsEnd(in: source, from: start, where: { $0 == "0" })
        }
        return digitsEnd(in: source, from: source.index(after: marker), afterPrefix: true, where: isDigit) ?? marker
    }

    /// The end of a run of digits that single underscores can separate, or `nil` if there are no digits.
    private static func digitsEnd(
        in source: String.UnicodeScalarView,
        from start: String.Index,
        afterPrefix: Bool = false,
        where isDigit: (Unicode.Scalar) -> Bool
    ) -> String.Index? {
        var end: String.Index?
        var index = start
        while index < source.endIndex {
            if source[index] == "_", afterPrefix || end != nil {
                index = source.index(after: index)
            }
            guard index < source.endIndex, isDigit(source[index]) else { break }
            index = source.index(after: index)
            end = index
        }
        return end
    }

    private static func extractIdentifierToken(
        from source: String.UnicodeScalarView,
        at position: String.Index,
        charPosition: Int
    ) -> (Token, String.Index) {
        var pos = position
        let startPos = position

        while pos < source.endIndex {
            let char = source[pos]
            if char.properties.isXIDContinue {
                pos = source.index(after: pos)
            } else {
                break
            }
        }

        let value = String(Substring(source[startPos ..< pos]))
        let tokenKind = keywords[value] ?? .identifier
        return (Token(kind: tokenKind, value: Substring(source[startPos ..< pos]), position: charPosition), pos)
    }

    private static func extractCommentToken(
        from source: String.UnicodeScalarView,
        at position: String.Index,
        charPosition: Int
    ) throws -> (Token, String.Index) {
        // Skip the opening {#, {#-, or {#+
        var pos = indexAfterMarker(in: source, at: source.index(position, offsetBy: 2))
        var value = ""

        while pos < source.endIndex {
            let char = source[pos]
            let nextIndex = source.index(after: pos)

            // `-#}` also strips the whitespace after it.
            if char == "-" || char == "+", source[nextIndex...].starts(with: "#}".unicodeScalars) {
                let endPos = source.index(nextIndex, offsetBy: 2)
                return (
                    Token(kind: .comment, value: value, position: charPosition),
                    char == "-" ? skipPythonWhitespace(in: source, at: endPos) : endPos
                )
            }

            if nextIndex < source.endIndex && char == "#" && source[nextIndex] == "}" {
                let endPos = source.index(after: nextIndex)
                return (Token(kind: .comment, value: value, position: charPosition), endPos)
            }

            value.unicodeScalars.append(char)
            pos = nextIndex
        }

        throw JinjaError.lexer("Unclosed comment at position \(charPosition)")
    }

}
