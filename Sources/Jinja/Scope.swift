/// Finds the names that Jinja2 leaves undefined until a template sets them.
///
/// Jinja2 decides where a name comes from when it compiles a template.
/// If the first use of a name in a scope is an assignment,
/// the name is local to that scope from the start,
/// and a loop or other block before the assignment sees it as undefined,
/// even if the context has a value for it:
///
///     {% for i in [1] %}{{ x }}{% endfor %}{% set x = 1 %}
///
/// This pass adds a ``Statement/reserve(_:)`` statement at the start of such a scope.
/// It follows `FrameSymbolVisitor` in Jinja2's `idtracking.py`.
enum ScopeAnalyzer {
    /// How a scope uses names, in the order of the template.
    private enum Use {
        /// The scope reads the names.
        case read(Set<String>)
        /// The scope assigns the name, perhaps in only some branches of an `if` statement.
        case assign(String, isConditional: Bool)
        /// A block that has a scope of its own mentions the names.
        case block(Set<String>)

        var names: Set<String> {
            switch self {
            case let .read(names), let .block(names): names
            case let .assign(name, _): [name]
            }
        }
    }

    /// Returns a template's nodes with the names of each scope reserved.
    static func analyze(_ nodes: [Node]) -> [Node] {
        reservingNames(in: nodes, used: [], outerNames: [])
    }

    /// Reserves names in one scope and in the scopes inside it.
    ///
    /// - Parameters:
    ///   - nodes: The nodes of the scope.
    ///   - used: The names that the scope uses before its nodes, such as the parameters of a macro.
    ///   - outerNames: The names that the enclosing scopes use.
    private static func reservingNames(in nodes: [Node], used: Set<String>, outerNames: Set<String>) -> [Node] {
        var names = used
        var namesInBlocks: Set<String> = []
        var reserved: [String] = []
        for use in uses(in: nodes) {
            switch use {
            case let .read(read):
                names.formUnion(read)
            case let .block(mentioned):
                namesInBlocks.formUnion(mentioned)
            case let .assign(name, isConditional):
                // Jinja2 reads the context for a name that only some branches set.
                if names.insert(name).inserted, !isConditional, !outerNames.contains(name),
                    namesInBlocks.contains(name)
                {
                    reserved.append(name)
                }
            }
        }
        let analyzed = reservingNames(inBlocksOf: nodes, outerNames: outerNames.union(names))
        return reserved.isEmpty ? analyzed : [.statement(.reserve(reserved))] + analyzed
    }

    /// Reserves names in the blocks that have a scope of their own.
    private static func reservingNames(inBlocksOf nodes: [Node], outerNames: Set<String>) -> [Node] {
        func same(_ nodes: [Node]) -> [Node] {
            reservingNames(inBlocksOf: nodes, outerNames: outerNames)
        }
        func inner(_ nodes: [Node], used: Set<String> = []) -> [Node] {
            reservingNames(in: nodes, used: used, outerNames: outerNames)
        }
        return nodes.map { node in
            guard case let .statement(statement) = node else { return node }
            switch statement {
            case let .program(nodes):
                return .statement(.program(same(nodes)))
            case let .if(branches, elseBody):
                let branches = branches.map { Statement.Branch(test: $0.test, body: same($0.body)) }
                return .statement(.if(branches, else: same(elseBody)))
            case let .set(target, value, filters, body):
                return .statement(.set(target: target, value: value, filters: filters, body: inner(body)))
            case let .for(variable, iterable, body, elseBody, test):
                let body = inner(body, used: variable.names.union(["loop"]))
                return .statement(.for(variable, iterable, body, inner(elseBody), test: test))
            case let .macro(name, parameters, defaults, body):
                let used = names(in: defaults.values).union(parameters).union(["caller"])
                return .statement(.macro(name, parameters, defaults, inner(body, used: used)))
            case let .call(callable, callerArgs, body):
                let body = inner(body, used: names(in: callerArgs ?? []))
                return .statement(.call(callable: callable, callerArgs: callerArgs, body: body))
            case let .filter(filters, body):
                return .statement(.filter(filters, body: inner(body)))
            case let .generation(body):
                return .statement(.generation(inner(body)))
            case .break, .continue, .reserve:
                return node
            }
        }
    }

    // MARK: - Names

    private static func names(in nodes: [Node]) -> Set<String> {
        uses(in: nodes).reduce(into: []) { $0.formUnion($1.names) }
    }

    private static func uses(in nodes: [Node], isConditional: Bool = false) -> [Use] {
        nodes.flatMap { node -> [Use] in
            switch node {
            case .text, .comment: []
            case let .expression(expression): [.read(names(in: expression))]
            case let .statement(statement): uses(in: statement, isConditional: isConditional)
            }
        }
    }

    private static func uses(in statement: Statement, isConditional: Bool) -> [Use] {
        switch statement {
        case let .program(nodes):
            return uses(in: nodes, isConditional: isConditional)
        case let .set(target, value, filters, body):
            return [
                .read(value.map(names) ?? []),
                .block(names(in: body).union(names(in: filters))),
            ] + assignments(to: target, isConditional: isConditional)
        case let .if(branches, elseBody):
            return branches.flatMap { [.read(names(in: $0.test))] + uses(in: $0.body, isConditional: true) }
                + uses(in: elseBody, isConditional: true)
        case let .for(_, iterable, body, elseBody, test):
            let block = names(in: body).union(names(in: elseBody)).union(test.map(names) ?? [])
            return [.read(names(in: iterable)), .block(block)]
        case let .macro(name, _, defaults, body):
            return [
                .assign(name, isConditional: isConditional),
                .block(names(in: body).union(names(in: defaults.values))),
            ]
        case let .call(callable, _, body):
            return [.read(names(in: callable)), .block(names(in: body))]
        case let .filter(filters, body):
            return [.read(names(in: filters)), .block(names(in: body))]
        case let .generation(body):
            return [.block(names(in: body))]
        case .break, .continue, .reserve:
            return []
        }
    }

    private static func assignments(to target: Expression, isConditional: Bool) -> [Use] {
        switch target {
        case let .identifier(name):
            [.assign(name, isConditional: isConditional)]
        case let .tuple(targets):
            targets.flatMap { assignments(to: $0, isConditional: isConditional) }
        default:
            [.read(names(in: target))]
        }
    }

    private static func names(in filters: [FilterCall]) -> Set<String> {
        filters.reduce(into: []) {
            $0.formUnion(names(in: $1.arguments))
            $0.formUnion(names(in: $1.keywordArguments.values))
        }
    }

    private static func names(in expressions: some Sequence<Expression>) -> Set<String> {
        expressions.reduce(into: []) { $0.formUnion(names(in: $1)) }
    }

    private static func names(in expression: Expression) -> Set<String> {
        switch expression {
        case let .identifier(name):
            return [name]
        case .string, .number, .integer, .boolean, .null:
            return []
        case let .array(values), let .tuple(values):
            return names(in: values)
        case let .object(pairs):
            return names(in: pairs.keys).union(names(in: pairs.values))
        case let .unary(_, operand):
            return names(in: operand)
        case let .binary(_, left, right):
            return names(in: [left, right])
        case let .comparison(first, comparisons):
            return names(in: [first] + comparisons.map(\.operand))
        case let .ternary(value, test, alternate):
            return names(in: [value, test] + (alternate.map { [$0] } ?? []))
        case let .call(callee, arguments, keywordArguments):
            return names(in: [callee] + arguments + keywordArguments.values)
        case let .member(object, property, computed):
            // The property of `x.name` is not a variable.
            return names(in: computed ? [object, property] : [object])
        case let .slice(object, start, stop, step):
            return names(in: [object] + [start, stop, step].compactMap { $0 })
        case let .filter(operand, _, arguments, keywordArguments):
            return names(in: [operand] + arguments + keywordArguments.values)
        case let .test(operand, _, arguments, _):
            return names(in: [operand] + arguments)
        }
    }
}

extension Statement.LoopVar {
    fileprivate var names: Set<String> {
        switch self {
        case let .single(name): [name]
        case let .tuple(names): Set(names)
        }
    }
}
