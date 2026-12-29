import Foundation
import OrderedCollections

/// Parses tokens into an abstract syntax tree for Jinja templates.
///
/// The parser takes a sequence of tokens from the lexer and builds an abstract syntax tree
/// that represents the structure and semantics of the template.
struct Parser: Sendable {
    private let tokens: [Token]
    private var current: Int = 0

    /// The number of statements and expressions around the current position,
    /// which are the calls that the parser makes inside each other.
    private var depth = 0

    /// The height of the tallest syntax tree that the function in progress has parsed so far.
    ///
    /// A chain such as `a + b + c` adds a level for each operator without adding to ``depth``.
    private var height = 0

    /// The deepest nesting that the parser accepts.
    ///
    /// The parser, the interpreter, and the release of the syntax tree use the stack for each level.
    /// Threads other than the main thread get a 512 KB stack by default on Apple platforms,
    /// which holds about 130 levels in a release build.
    private static let maximumDepth = 100

    private init(tokens: [Token]) {
        self.tokens = tokens
    }

    /// Parses tokens into an abstract syntax tree of nodes.
    ///
    /// - Parameter tokens: The sequence of tokens to parse
    /// - Returns: An array of parsed AST nodes representing the template
    /// - Throws: `JinjaError.parser` if the tokens contain syntax errors
    static func parse(_ tokens: [Token]) throws -> [Node] {
        var parser = Parser(tokens: tokens)
        var nodes: [Node] = []
        nodes.reserveCapacity(tokens.count / 3)  // Rough estimate

        while !parser.isAtEnd {
            let node = try parser.parseNode()

            // Text node coalescing: merge adjacent text nodes
            if case .text(let newText) = node,
                case .text(let existingText)? = nodes.last
            {
                // Replace the last node with merged text
                nodes[nodes.count - 1] = .text(existingText + newText)
            } else if case .text(let text) = node, text.isEmpty {
                // do not add empty text nodes
            } else {
                nodes.append(node)
            }
        }

        return ScopeAnalyzer.analyze(nodes)
    }

    /// Records that the syntax at the current position is one level deeper.
    ///
    /// The function that parses the enclosing statement or operand restores ``depth``.
    ///
    /// - Throws: `JinjaError.parser` if the syntax is nested too deeply.
    private mutating func descend() throws {
        guard depth < Self.maximumDepth else {
            throw JinjaError.parser("Template is nested more than \(Self.maximumDepth) levels deep")
        }
        depth += 1
    }

    /// Records that a new node contains the syntax that the function in progress has parsed so far.
    ///
    /// Each function that calls this measures only its own syntax:
    /// it starts with a ``height`` of zero, and merges the result with the siblings before it.
    ///
    /// - Throws: `JinjaError.parser` if the syntax is nested too deeply.
    private mutating func grow() throws {
        guard height < Self.maximumDepth else {
            throw JinjaError.parser("Template is nested more than \(Self.maximumDepth) levels deep")
        }
        height += 1
    }

    // MARK: - Node Parsing

    private mutating func parseNode() throws -> Node {
        let outerDepth = depth
        defer { depth = outerDepth }
        let siblingHeight = height
        height = 0
        defer { height = max(siblingHeight, height) }
        let token = peek()

        switch token.kind {
        case .text:
            advance()
            return .text(String(token.value))

        case .comment:
            advance()
            return .comment(String(token.value))

        case .openExpression:
            try consume(.openExpression, message: "Expected '{{'.")
            let expression = try parseExpression()
            try consume(.closeExpression, message: "Expected '}}' after expression.")
            return .expression(expression)

        case .openStatement:
            try consume(.openStatement, message: "Expected '{%'.")
            try descend()
            let statement = try parseStatement()
            try grow()
            return .statement(statement)

        default:
            if isAtEnd { return .text("") }
            throw JinjaError.parser("Unexpected token type: \(token.kind)")
        }
    }

    // Parse nodes until we hit one of the specified statement keywords
    private mutating func parseNodesUntil(_ kinds: Set<Token.Kind>) throws -> [Node] {
        var nodes: [Node] = []

        while !isAtEnd {
            if check(.openStatement) {
                let nextToken = tokens[current + 1]
                if kinds.contains(nextToken.kind) {
                    break
                }
            }

            let node = try parseNode()

            if case .text(let newText) = node,
                case .text(let existingText)? = nodes.last
            {
                nodes[nodes.count - 1] = .text(existingText + newText)
            } else {
                nodes.append(node)
            }
        }

        return nodes
    }

    // MARK: - Statement Parsing

    private mutating func parseStatement() throws -> Statement {
        let keywordToken = peek()

        switch keywordToken.kind {
        case .if:
            advance()
            return try parseIfStatement()
        case .for:
            advance()
            return try parseForStatement()
        case .set:
            advance()
            return try parseSetStatement()
        case .macro:
            advance()
            return try parseMacroStatement()
        case .break:
            advance()
            try consume(.closeStatement, message: "Expected '%}' after break.")
            return .break
        case .continue:
            advance()
            try consume(.closeStatement, message: "Expected '%}' after continue.")
            return .continue
        case .call:
            advance()
            return try parseCallStatement()
        case .filter:
            advance()
            return try parseFilterStatement()
        case .generation:
            advance()
            return try parseGenerationStatement()
        default:
            throw JinjaError.parser("Unknown statement: \(keywordToken.value)")
        }
    }

    private mutating func parseIfStatement() throws -> Statement {
        var branches: [Statement.Branch] = []
        repeat {
            let test = try parseExpression()
            try consume(.closeStatement, message: "Expected '%}' after if condition.")
            branches.append(.init(test: test, body: try parseNodesUntil([.elif, .else, .endif])))
            guard match(.openStatement) else {
                throw JinjaError.parser("Unclosed if statement")
            }
        } while match(.elif)

        var elseBody: [Node] = []
        if match(.else) {
            try consume(.closeStatement, message: "Expected '%}' after else.")
            elseBody = try parseNodesUntil([.endif])
            try consume(.openStatement, message: "Expected '{%' for endif.")
        }
        try consume(.endif, message: "Expected 'endif'.")
        try consume(.closeStatement, message: "Expected '%}' after endif.")

        return .if(branches, else: elseBody)
    }

    private mutating func parseForStatement() throws -> Statement {
        var loopVarParts: [String] = []
        repeat {
            loopVarParts.append(try consumeIdentifier())
        } while match(.comma)

        let loopVar: Statement.LoopVar
        if loopVarParts.count == 1 {
            loopVar = .single(loopVarParts[0])
        } else {
            loopVar = .tuple(loopVarParts)
        }

        try consume(.in, message: "Expected 'in' in for loop.")

        let iterableExpr = try parseOr()
        var testExpr: Expression?

        if match(.if) {
            testExpr = try parseExpression()
        }

        try consume(.closeStatement, message: "Expected '%}' after for loop.")

        let body = try parseNodesUntil([.else, .endfor])
        var elseBody: [Node] = []

        if match(.openStatement) {
            if match(.else) {
                try consume(.closeStatement, message: "Expected '%}' after else.")
                elseBody = try parseNodesUntil([.endfor])
                try consume(.openStatement, message: "Expected '{%' for endfor.")
                try consume(.endfor, message: "Expected 'endfor'.")
                try consume(.closeStatement, message: "Expected '%}' after endfor.")
            } else {
                try consume(.endfor, message: "Expected 'endfor'.")
                try consume(.closeStatement, message: "Expected '%}' after endfor.")
            }
        } else {
            throw JinjaError.parser("Unclosed for loop")
        }

        return .for(loopVar, iterableExpr, body, elseBody, test: testExpr)
    }

    private mutating func parseSetStatement() throws -> Statement {
        let target = try parseAssignmentTarget()

        if match(.equals) {
            let value = try parseExpressionSequence()
            try consume(.closeStatement, message: "Expected '%}' after set statement.")
            return .set(target: target, value: value, body: [])
        } else {
            // As in Jinja2, `{% set x | upper %}` filters the block's output.
            let filters = match(.pipe) ? try parseFilterCalls() : []
            try consume(.closeStatement, message: "Expected '%}' after set statement.")
            let body = try parseNodesUntil([.endset])
            try consume(.openStatement, message: "Expected '{%' for endset.")
            try consume(.endset, message: "Expected 'endset'.")
            try consume(.closeStatement, message: "Expected '%}' after endset.")
            return .set(target: target, value: nil, filters: filters, body: body)
        }
    }

    private mutating func parseAssignmentTarget() throws -> Expression {
        var targets = [try parseAccess()]
        while match(.comma) {
            targets.append(try parseAccess())
        }
        return targets.count == 1 ? targets[0] : .tuple(targets)
    }

    private mutating func parseMacroStatement() throws -> Statement {
        let macroName = try consumeIdentifier()
        var parameters: [String] = []
        var defaults: OrderedDictionary<String, Expression> = [:]

        try consume(.openParen, message: "Expected '(' after macro name.")
        if !check(.closeParen) {
            repeat {
                let paramName = try consumeIdentifier()
                parameters.append(paramName)
                if match(.equals) {
                    defaults[paramName] = try parseExpression()
                }
            } while match(.comma)
        }
        try consume(.closeParen, message: "Expected ')' after macro parameters.")
        try consume(.closeStatement, message: "Expected '%}' after macro definition.")

        let body = try parseNodesUntil([.endmacro])

        try consume(.openStatement, message: "Expected '{%' for endmacro.")
        try consume(.endmacro, message: "Expected 'endmacro'.")
        try consume(.closeStatement, message: "Expected '%}' after endmacro.")

        return .macro(macroName, parameters, defaults, body)
    }

    private mutating func parseCallStatement() throws -> Statement {
        var callerArgs: [Expression]?
        if match(.openParen) {
            let (args, _) = try parseArguments()
            callerArgs = args
            try consume(.closeParen, message: "Expected ')' after caller arguments.")
        }

        let callable = try parseExpression()

        try consume(.closeStatement, message: "Expected '%}' after call statement.")

        let body = try parseNodesUntil([.endcall])

        try consume(.openStatement, message: "Expected '{%' for endcall.")
        try consume(.endcall, message: "Expected 'endcall'.")
        try consume(.closeStatement, message: "Expected '%}' after endcall.")

        return .call(callable: callable, callerArgs: callerArgs, body: body)
    }

    private mutating func parseFilterStatement() throws -> Statement {
        let filters = try parseFilterCalls()

        try consume(.closeStatement, message: "Expected '%}' after filter statement.")

        let body = try parseNodesUntil([.endfilter])

        try consume(.openStatement, message: "Expected '{%' for endfilter.")
        try consume(.endfilter, message: "Expected 'endfilter'.")
        try consume(.closeStatement, message: "Expected '%}' after endfilter.")

        return .filter(filters, body: body)
    }

    private mutating func parseGenerationStatement() throws -> Statement {
        try consume(.closeStatement, message: "Expected '%}' after generation statement.")

        let body = try parseNodesUntil([.endgeneration])

        try consume(.openStatement, message: "Expected '{%' for endgeneration.")
        try consume(.endgeneration, message: "Expected 'endgeneration'.")
        try consume(.closeStatement, message: "Expected '%}' after endgeneration.")

        return .generation(body)
    }

    // MARK: - Expression Parsing

    private mutating func parseExpression() throws -> Expression {
        let outerDepth = depth
        defer { depth = outerDepth }
        try descend()
        return try parseTernary()
    }

    private mutating func parseExpressionSequence() throws -> Expression {
        var expressions: [Expression] = [try parseExpression()]
        while match(.comma) {
            expressions.append(try parseExpression())
        }
        return expressions.count == 1 ? expressions[0] : .tuple(expressions)
    }

    private mutating func parseTernary() throws -> Expression {
        let siblingHeight = height
        height = 0
        defer { height = max(siblingHeight, height) }
        var expr = try parseOr()

        // As in Jinja2, `a if b if c` is `(a if b) if c`.
        while match(.if) {
            let test = try parseOr()
            let alternate = match(.else) ? try parseExpression() : nil
            try grow()
            expr = .ternary(expr, test: test, alternate: alternate)
        }

        return expr
    }

    private mutating func parseOr() throws -> Expression {
        let siblingHeight = height
        height = 0
        defer { height = max(siblingHeight, height) }
        var expr = try parseAnd()
        while match(.or) {
            let right = try parseAnd()
            try grow()
            expr = .binary(.or, expr, right)
        }
        return expr
    }

    private mutating func parseAnd() throws -> Expression {
        let siblingHeight = height
        height = 0
        defer { height = max(siblingHeight, height) }
        var expr = try parseNot()
        while match(.and) {
            let right = try parseNot()
            try grow()
            expr = .binary(.and, expr, right)
        }
        return expr
    }

    private mutating func parseNot() throws -> Expression {
        let outerDepth = depth
        defer { depth = outerDepth }
        let siblingHeight = height
        height = 0
        defer { height = max(siblingHeight, height) }
        if match(.not) {
            try descend()
            let expr = try parseNot()
            try grow()
            return .unary(.not, expr)
        }
        return try parseComparison()
    }

    private mutating func parseComparison() throws -> Expression {
        let siblingHeight = height
        height = 0
        defer { height = max(siblingHeight, height) }
        let first = try parseTerm()
        var comparisons: [Expression.Comparison] = []
        while true {
            let op: Expression.BinaryOp
            if match(.equal) {
                op = .equal
            } else if match(.notEqual) {
                op = .notEqual
            } else if match(.less) {
                op = .less
            } else if match(.lessEqual) {
                op = .lessEqual
            } else if match(.greater) {
                op = .greater
            } else if match(.greaterEqual) {
                op = .greaterEqual
            } else if match(.in) {
                op = .in
            } else if match(.not), match(.in) {
                op = .notIn
            } else {
                break
            }
            comparisons.append(.init(op: op, operand: try parseTerm()))
        }
        switch comparisons.count {
        case 0:
            return first
        case 1:
            try grow()
            return .binary(comparisons[0].op, first, comparisons[0].operand)
        default:
            try grow()
            // `a < b < c` means `a < b and b < c`, as in Python.
            return .comparison(first, comparisons)
        }
    }

    private mutating func parseTerm() throws -> Expression {
        let siblingHeight = height
        height = 0
        defer { height = max(siblingHeight, height) }
        var expr = try parseConcat()
        while true {
            if match(.plus) {
                let right = try parseConcat()
                try grow()
                expr = .binary(.add, expr, right)
            } else if match(.minus) {
                let right = try parseConcat()
                try grow()
                expr = .binary(.subtract, expr, right)
            } else {
                break
            }
        }
        return expr
    }

    private mutating func parseConcat() throws -> Expression {
        let siblingHeight = height
        height = 0
        defer { height = max(siblingHeight, height) }
        var expr = try parseFactor()
        while match(.concat) {
            let right = try parseFactor()
            try grow()
            expr = .binary(.concat, expr, right)
        }
        return expr
    }

    private mutating func parseFactor() throws -> Expression {
        let siblingHeight = height
        height = 0
        defer { height = max(siblingHeight, height) }
        var expr = try parseExponent()
        while true {
            if match(.multiply) {
                let right = try parseExponent()
                try grow()
                expr = .binary(.multiply, expr, right)
            } else if match(.divide) {
                let right = try parseExponent()
                try grow()
                expr = .binary(.divide, expr, right)
            } else if match(.floorDivide) {
                let right = try parseExponent()
                try grow()
                expr = .binary(.floorDivide, expr, right)
            } else if match(.modulo) {
                let right = try parseExponent()
                try grow()
                expr = .binary(.modulo, expr, right)
            } else {
                break
            }
        }
        return expr
    }

    private mutating func parseExponent() throws -> Expression {
        let siblingHeight = height
        height = 0
        defer { height = max(siblingHeight, height) }
        var expr = try parseUnary()
        while match(.power) {
            let right = try parseUnary()
            try grow()
            expr = .binary(.power, expr, right)
        }
        return expr
    }

    /// As in Jinja2, filters and tests bind tighter than the binary operators,
    /// and apply to the result of a unary minus or plus,
    /// so `-x|abs` is `(-x)|abs` and `2 * x|length` is `2 * (x|length)`.
    private mutating func parseUnary(withFilters: Bool = true) throws -> Expression {
        let outerDepth = depth
        defer { depth = outerDepth }
        let siblingHeight = height
        height = 0
        defer { height = max(siblingHeight, height) }
        var expr: Expression
        if match(.minus) {
            try descend()
            expr = .unary(.minus, try parseUnary(withFilters: false))
            try grow()
        } else if match(.plus) {
            try descend()
            expr = .unary(.plus, try parseUnary(withFilters: false))
            try grow()
        } else {
            expr = try parseAccess()
        }
        return withFilters ? try parseFiltersAndTests(expr) : expr
    }

    private mutating func parseFiltersAndTests(_ operand: Expression) throws -> Expression {
        var expr = operand
        while true {
            if match(.pipe) {
                let filter = try parseFilterCall()
                try grow()
                expr = .filter(expr, filter.name, filter.arguments, filter.keywordArguments)
            } else if match(.is) {
                expr = try parseTest(expr)
                try grow()
            } else if match(.openParen) {
                // As in Jinja2, the result of a filter or test can be called.
                let (args, kwargs) = try parseArguments()
                try consume(.closeParen, message: "Expected ')' after arguments.")
                try grow()
                expr = .call(expr, args, kwargs)
            } else {
                break
            }
        }
        return expr
    }

    /// Parses the filters of a `filter` or `set` block, such as `trim|indent(2)`.
    private mutating func parseFilterCalls() throws -> [FilterCall] {
        var filters = [try parseFilterCall()]
        while match(.pipe) {
            filters.append(try parseFilterCall())
        }
        return filters
    }

    private mutating func parseFilterCall() throws -> FilterCall {
        let name = try consumeIdentifier()
        guard match(.openParen) else {
            return FilterCall(name: name, arguments: [], keywordArguments: [:])
        }
        let (arguments, keywordArguments) = try parseArguments()
        try consume(.closeParen, message: "Expected ')' after filter arguments.")
        return FilterCall(name: name, arguments: arguments, keywordArguments: keywordArguments)
    }

    private mutating func parseTest(_ operand: Expression) throws -> Expression {
        let negated = match(.not)
        let testName: String
        let token = peek()
        if check(anyOf: Token.Kind.allowedAsIdentifier) {
            testName = try consumeIdentifier()
        } else if token.kind == .boolean || token.kind == .null {
            testName = String(token.value)
            advance()
        } else {
            throw JinjaError.parser("Expected test name but found \(token.kind).")
        }
        var args: [Expression] = []
        if match(.openParen) {
            (args, _) = try parseArguments()
            try consume(.closeParen, message: "Expected ')' after test arguments.")
        } else if check(anyOf: Token.Kind.testArgumentStarters) {
            // As in Jinja2, a test takes one argument without parentheses,
            // such as `x is divisibleby 3`, but filters and operators after it
            // apply to the result of the test.
            if check(.is) {
                throw JinjaError.parser("Multiple tests can't be chained with 'is'.")
            }
            args = [try parseAccess()]
        }
        return .test(operand, testName, args, negated: negated)
    }

    private mutating func parseAccess() throws -> Expression {
        let siblingHeight = height
        height = 0
        defer { height = max(siblingHeight, height) }
        var expr = try parsePrimary()

        while true {
            if match(.dot) {
                if check(.number) {
                    // As in Jinja2, `foo.0` is `foo[0]`.
                    let index = try consumeIntegerAttribute()
                    try grow()
                    expr = .member(expr, .integer(index), computed: true)
                } else if check(anyOf: Token.Kind.allowedAsIdentifier) {
                    let name = try consumeIdentifier()
                    try grow()
                    expr = .member(expr, .identifier(name), computed: false)
                } else {
                    throw JinjaError.parser("Expected identifier or integer after '.' but found \(peek().kind).")
                }
            } else if match(.openBracket) {
                // Slice or subscript
                let start = try check(.colon) || check(.closeBracket) ? nil : parseExpression()
                if match(.colon) {
                    let stop = try check(.colon) || check(.closeBracket) ? nil : parseExpression()
                    let step = match(.colon) && !check(.closeBracket) ? try parseExpression() : nil
                    try grow()
                    expr = .slice(expr, start: start, stop: stop, step: step)
                } else if let index = start {
                    // As in Jinja2, `x[a, b]` is `x[(a, b)]`.
                    var elements = [index]
                    while match(.comma) {
                        elements.append(try parseExpression())
                    }
                    try grow()
                    expr = .member(expr, elements.count == 1 ? index : .tuple(elements), computed: true)
                } else {
                    // As in Jinja2, `x[]` is `x[()]`.
                    try grow()
                    expr = .member(expr, .tuple([]), computed: true)
                }
                try consume(.closeBracket, message: "Expected ']' after index.")
            } else if match(.openParen) {
                let (args, kwargs) = try parseArguments()
                try consume(.closeParen, message: "Expected ')' after arguments.")
                try grow()
                expr = .call(expr, args, kwargs)
            } else {
                break
            }
        }

        return expr
    }

    private mutating func parsePrimary() throws -> Expression {
        let siblingHeight = height
        height = 0
        defer { height = max(siblingHeight, height) }
        let token = peek()
        switch token.kind {
        case .string:
            advance()
            // As in Jinja2, adjacent string literals are joined, as in `'a' 'b'`.
            var value = String(token.value)
            while check(.string) {
                value += advance().value
            }
            return .string(value)
        case .number:
            advance()
            if token.isFloatLiteral {
                guard let value = Double(token.value.filter { $0 != "_" }) else {
                    throw JinjaError.parser("Invalid number literal '\(token.value)'.")
                }
                return .number(value)
            } else {
                return .integer(try parseIntegerLiteral(token))
            }
        case .boolean:
            advance()
            return .boolean(token.value == "true" || token.value == "True")
        case .null:
            advance()
            return .null
        case .openBracket:
            advance()
            var elements: [Expression] = []
            if !check(.closeBracket) {
                repeat {
                    elements.append(try parseExpression())
                    if !check(.closeBracket) && !match(.comma) {
                        break
                    }
                } while !check(.closeBracket)
            }
            try consume(.closeBracket, message: "Expected ']' after array literal.")
            try grow()
            return .array(elements)
        case .openBrace:
            advance()
            var pairs: [Expression.Pair] = []
            if !check(.closeBrace) {
                repeat {
                    let key = try parseExpression()
                    try consume(.colon, message: "Expected ':' after object key.")
                    pairs.append(.init(key: key, value: try parseExpression()))
                    if !check(.closeBrace) && !match(.comma) {
                        break
                    }
                } while !check(.closeBrace)
            }
            try consume(.closeBrace, message: "Expected '}' after object literal.")
            try grow()
            return .object(pairs)
        case .openParen:
            advance()
            // Handle empty tuple
            if check(.closeParen) {
                advance()
                return .tuple([])
            }

            let firstExpr = try parseExpression()

            // Check if this is a tuple (has comma) or just a parenthesized expression
            if match(.comma) {
                var expressions = [firstExpr]

                // Handle trailing comma case like (a,)
                if !check(.closeParen) {
                    repeat {
                        expressions.append(try parseExpression())
                    } while match(.comma) && !check(.closeParen)
                }

                try consume(.closeParen, message: "Expected ')' after tuple.")
                try grow()
                return .tuple(expressions)
            } else {
                try consume(.closeParen, message: "Expected ')' after expression.")
                return firstExpr
            }

        case .identifier:
            advance()
            return .identifier(String(token.value))
        // Handle context-specific keywords that can be used as identifiers in expressions
        case let kind where Token.Kind.allowedAsIdentifier.contains(kind):
            advance()
            return .identifier(String(token.value))
        case .multiply:
            // Handle unpacking operator *
            advance()
            try descend()
            let expr = try parsePrimary()
            try grow()
            return .unary(.splat, expr)
        default:
            throw JinjaError.parser("Unexpected token for primary expression: \(token.kind)")
        }
    }

    private mutating func parseArguments() throws -> ([Expression], OrderedDictionary<String, Expression>) {
        var args: [Expression] = []
        var kwargs: OrderedDictionary<String, Expression> = [:]
        var hasSplat = false

        if !check(.closeParen) {
            repeat {
                // Look ahead for keyword argument
                let lookahead = peek()
                if lookahead.kind == .identifier,
                    current + 1 < tokens.count,
                    tokens[current + 1].kind == .equals
                {
                    advance()  // consume identifier
                    advance()  // consume equals
                    let value = try parseExpression()
                    // Jinja2 compiles the name to Python, which reads an identifier in the form NFKC.
                    let isASCII = lookahead.value.utf8.allSatisfy { $0 < 0x80 }
                    let name =
                        isASCII ? String(lookahead.value) : lookahead.value.precomposedStringWithCompatibilityMapping
                    guard kwargs.updateValue(value, forKey: name) == nil else {
                        throw JinjaError.parser("Keyword argument '\(lookahead.value)' is repeated.")
                    }
                } else {
                    // As in Jinja2, `*args` can follow keyword arguments,
                    // but no positional argument can follow either.
                    let isSplat = check(.multiply)
                    guard !hasSplat, isSplat || kwargs.isEmpty else {
                        throw JinjaError.parser("Positional argument follows keyword argument or '*' argument.")
                    }
                    hasSplat = isSplat
                    args.append(try parseExpression())
                }
                // As in Python, a comma can follow the last argument.
            } while match(.comma) && !check(.closeParen)
        }

        return (args, kwargs)
    }

    // MARK: - Helpers

    /// Converts an integer literal token to `Int`,
    /// throwing instead of substituting another value when it doesn't fit.
    private func parseIntegerLiteral(_ token: Token) throws -> Int {
        guard let value = pythonInt(String(token.value), base: 0) else {
            // The lexer accepts only valid literals, so the value is outside the range of `Int`.
            throw JinjaError.parser("Integer literal '\(token.value)' is too large.")
        }
        return value
    }

    @inline(__always)
    private var isAtEnd: Bool {
        current >= tokens.count || peek().kind == .eof
    }

    @inline(__always)
    private func peek() -> Token {
        guard current < tokens.count else {
            return Token(kind: .eof, value: "", position: tokens.last?.position ?? 0)
        }
        return tokens[current]
    }

    @discardableResult
    @inline(__always)
    private mutating func advance() -> Token {
        if !isAtEnd { current += 1 }
        return previous()
    }

    @inline(__always)
    private func previous() -> Token {
        guard current > 0 else {
            return Token(kind: .eof, value: "", position: 0)
        }
        return tokens[current - 1]
    }

    @inline(__always)
    private func check(_ kind: Token.Kind) -> Bool {
        isAtEnd ? false : peek().kind == kind
    }

    @inline(__always)
    private func check(anyOf kinds: Set<Token.Kind>) -> Bool {
        isAtEnd ? false : kinds.contains(peek().kind)
    }

    @inline(__always)
    private mutating func match(_ kind: Token.Kind) -> Bool {
        if check(kind) {
            advance()
            return true
        }
        return false
    }

    @discardableResult
    private mutating func consume(_ kind: Token.Kind, message: String) throws -> Token {
        if check(kind) { return advance() }
        throw JinjaError.parser("\(message) Got \(describe(peek())) instead.")
    }

    /// Describes a token for an error message, such as `'none' (null)`.
    private func describe(_ token: Token) -> String {
        token.kind == .eof ? "end of input" : "'\(token.value)' (\(token.kind))"
    }

    @discardableResult
    private mutating func consumeIdentifier(_ name: String? = nil) throws -> String {
        let token = peek()

        if Token.Kind.allowedAsIdentifier.contains(token.kind) {
            if let name = name, token.value != name {
                throw JinjaError.parser("Expected identifier '\(name)' but found '\(token.value)'.")
            }
            advance()
            return String(token.value)
        }
        throw JinjaError.parser("Expected identifier but found \(token.kind).")
    }

    /// Consumes the integer in an attribute such as `foo.0`.
    ///
    /// Jinja2 rejects a decimal (`foo. 1.5`), a leading zero (`foo.01`),
    /// and a name or literal after the integer (`foo.0abc`, `foo.1e2`),
    /// so these throw instead of becoming an index or an implicit concatenation.
    /// An integer too large for `Int` also throws, as other integer literals do.
    private mutating func consumeIntegerAttribute() throws -> Int {
        let token = advance()
        let digits = token.value
        guard !token.isFloatLiteral else {
            throw JinjaError.parser("Invalid integer '\(digits)' after '.'.")
        }
        let index = try parseIntegerLiteral(token)
        if check(anyOf: Token.Kind.invalidAfterIntegerAttribute) {
            let token = peek()
            throw JinjaError.parser("Unexpected \(token.kind) '\(token.value)' after '.\(digits)'.")
        }
        return index
    }
}

// MARK: -

extension Token {
    /// Whether a number token has a fraction or an exponent.
    /// The letter `e` in `0xe` is a digit.
    fileprivate var isFloatLiteral: Bool {
        let isHexadecimal = value.hasPrefix("0x") || value.hasPrefix("0X")
        return !isHexadecimal && value.contains { ".eE".contains($0) }
    }
}

extension Token.Kind {
    fileprivate static let allowedAsIdentifier: Set<Token.Kind> = [
        .identifier, .if, .for, .in, .and, .or, .not, .is, .else, .set, .break, .continue,
        // Jinja2 reserves no block tag name: `{% for call in calls %}` is valid.
        .elif, .endif, .endfor, .endset, .macro, .endmacro, .call, .endcall, .filter,
        .endfilter, .generation, .endgeneration,
    ]

    fileprivate static let primaryExpressionStarters: Set<Token.Kind> = [
        .string, .identifier, .number, .boolean, .openParen, .openBracket, .openBrace,
    ]

    /// Tokens that start the argument of a test without parentheses, as in Jinja2.
    /// A name starts an argument unless it is `else`, `or`, or `and`.
    fileprivate static let testArgumentStarters = allowedAsIdentifier.subtracting([.else, .or, .and])
        .union([.boolean, .null, .string, .number, .openBracket, .openBrace])

    /// Tokens that can't follow an integer attribute such as `foo.0`,
    /// as in `foo.0abc` and `foo.1e2`.
    /// Calls and subscripts, such as `foo.0()` and `foo.0[1]`, still parse.
    fileprivate static let invalidAfterIntegerAttribute = primaryExpressionStarters.subtracting([
        .openParen, .openBracket,
    ])
}
