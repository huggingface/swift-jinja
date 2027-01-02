import Foundation
@_exported import OrderedCollections

// MARK: - Context

/// A context is a dictionary of variables and their values.
public typealias Context = [String: Value]

// MARK: - Environment

/// Execution environment that stores variables and provides context for template rendering.
///
/// The environment maintains the variable scope during template execution and provides
/// configuration options that affect rendering behavior.
///
/// Rendering reads the environment that you pass but doesn't change it,
/// so you can render templates with one environment from many threads at the same time.
/// The environment doesn't synchronize access to its variables, policies, or call depth limit:
/// don't set a variable, a policy, or ``maximumCallDepth`` on it, or on its parents,
/// while a render that uses it is in progress.
/// A value in the environment that keeps its own state,
/// such as a `cycler` or `joiner` object,
/// shares that state with every render that uses it.
public final class Environment: @unchecked Sendable {
    private let parent: Environment?
    private(set) var variables: [String: Value] = [:]

    /// The number of macro and `caller` invocations in progress
    /// when this environment was created.
    /// A child environment starts with the depth of its parent.
    var callDepth: Int

    /// Whether this environment is the scope of a render.
    /// Assignments from the template stop here,
    /// so that rendering doesn't change the environment that the caller passed.
    var isRenderScope = false

    /// The names of the keyword arguments of the function call in progress from this environment,
    /// in the order of the call.
    ///
    /// A function receives its keyword arguments in a dictionary without an order.
    var keywordNames: [String] = []

    /// Settings that adjust the behavior of built-in filters.
    public struct Policies: Sendable {
        /// The serializer corresponding to Jinja2's `json.dumps_function` policy.
        public var jsonSerializer: JSON.Serializer

        /// Options corresponding to Jinja2's `json.dumps_kwargs` policy.
        /// Explicit non-null `tojson` arguments override these options for that call.
        public var jsonDumpsOptions: JSON.DumpsOptions

        /// The names of the parameters that `tojson` reads positional arguments into, in order.
        ///
        /// Jinja2's filter is `tojson(value, indent=None)`.
        /// Transformers replaces it with
        /// `tojson(x, ensure_ascii=False, indent=None, separators=None, sort_keys=False)`.
        /// The serializer doesn't tell the two apart,
        /// because a caller can change it after choosing a preset.
        private(set) var tojsonParameters = ["ensure_ascii", "indent", "separators", "sort_keys"]

        /// Creates policies with Transformers-compatible defaults.
        ///
        /// The `tojson` filter reads positional arguments in Transformers' order.
        /// For Jinja2's order, start from ``jinja2`` and change its properties.
        public init(
            jsonSerializer: JSON.Serializer = .standard,
            jsonDumpsOptions: JSON.DumpsOptions = .init(ensureASCII: false)
        ) {
            self.jsonSerializer = jsonSerializer
            self.jsonDumpsOptions = jsonDumpsOptions
        }

        /// Plain JSON with non-ASCII characters and insertion order preserved.
        ///
        /// The first positional argument of `tojson` is `ensure_ascii`.
        public static let transformers = Policies()

        /// HTML-safe JSON with sorted keys and non-ASCII characters escaped.
        ///
        /// The first positional argument of `tojson` is `indent`.
        public static let jinja2: Policies = {
            var policies = Policies(
                jsonSerializer: .htmlSafe,
                jsonDumpsOptions: .init(ensureASCII: true, sortKeys: true)
            )
            policies.tojsonParameters = ["indent"]
            return policies
        }()
    }

    /// Settings that adjust how built-in filters behave.
    ///
    /// Policies are inherited from the parent environment until any policy is set.
    /// Mutating a policy copies all inherited settings into this environment;
    /// subsequent parent changes do not affect that copy.
    /// Root environments default to ``Policies/transformers``.
    /// Set `environment.policies = .jinja2` for sorted, ASCII, HTML-safe JSON.
    public var policies: Policies {
        get { policyStorage ?? parent?.policies ?? Environment.defaultPolicies }
        set { policyStorage = newValue }
    }
    private var policyStorage: Policies?

    /// The policies a root environment starts with.
    public static let defaultPolicies: Policies = .transformers

    /// The maximum number of nested macro and `caller` invocations in a render.
    ///
    /// A render that exceeds the limit throws `JinjaError.runtime`.
    /// The limit exists because Swift can't recover from a stack overflow,
    /// so a template that recurses without end would crash the process,
    /// where Jinja2 raises `RecursionError`.
    ///
    /// The stack that each nested call takes grows with how deeply the macro body nests blocks.
    /// Measured on a thread with a 512 KB stack in a release build on arm64,
    /// a call takes about 3 KB for `{{ r() }}`,
    /// 6 KB for `{% if n %}{{ r(n - 1) }}{% endif %}`,
    /// and 19 KB for the type macro of the Hermes 3 tool-use template,
    /// which recurses from an `elif` branch inside a `for` loop.
    /// At 20 calls, that macro used 377 KB of the 512 KB,
    /// so the default of 16 calls takes about 300 KB,
    /// which leaves room for the frames of the code that renders the template.
    /// 32 calls of that macro would overflow a 512 KB stack.
    /// Debug builds take about 2.7 times as much stack per call.
    ///
    /// Threads other than the main thread get a 512 KB stack by default on Apple platforms.
    /// Raise the limit only when the render runs on a thread with a larger stack,
    /// such as a `Thread` with a larger `stackSize`,
    /// and allow for the larger frames of debug builds.
    /// Jinja2 has no limit of its own;
    /// it allows about 250 nested macro calls under Python's default recursion limit.
    ///
    /// A child environment uses its parent's limit until you set its own,
    /// and a render reads the limit from the environment that you pass.
    /// A value less than 1 is stored as 1.
    /// The default value is 16.
    public var maximumCallDepth: Int {
        get {
            // Walk the chain without recursion,
            // because the depth check runs at the deepest point of a recursive render.
            var environment: Environment? = self
            while let current = environment {
                if let limit = current.maximumCallDepthStorage {
                    return limit
                }
                environment = current.parent
            }
            return Environment.defaultMaximumCallDepth
        }
        set { maximumCallDepthStorage = Swift.max(1, newValue) }
    }
    private var maximumCallDepthStorage: Int?

    /// The call depth limit of an environment whose chain sets none.
    static let defaultMaximumCallDepth = 16

    // MARK: -

    /// Creates a new environment with optional parent and initial variables.
    ///
    /// An environment without a parent starts with the built-in globals,
    /// such as `range` and `namespace`.
    ///
    /// - Parameters:
    ///   - parent: The parent environment to inherit variables from
    ///   - initial: The initial variables to set in this environment
    public init(
        parent: Environment? = nil,
        initial: [String: Value] = [:]
    ) {
        self.parent = parent
        self.variables = initial
        self.callDepth = parent?.callDepth ?? 0

        if parent == nil {
            // Only add built-ins to the root environment to avoid duplication
            for (name, value) in Globals.builtIn {
                self.variables[name] = value
            }
        }
    }

    /// Gets or sets a variable in the environment.
    ///
    /// When getting a variable, this looks in the current environment first,
    /// then in parent environments. Returns `.undefined` if the variable is not found.
    ///
    /// - Parameter name: The variable name
    /// - Returns: The value associated with the variable name, or `.undefined`
    public subscript(name: String) -> Value {
        get {
            if let value = variables[name] {
                return value
            }

            // Check parent environment
            if let parent = parent {
                return parent[name]
            }

            return .undefined
        }
        set {
            variables[name] = newValue
        }
    }

    /// Sets a variable in the environment where it was originally defined.
    /// This searches up the environment chain to find where the variable exists
    /// and updates it there, ensuring namespace mutations persist across scopes.
    ///
    /// The search stops at the scope of the render.
    /// A variable defined above that scope gets the new value in that scope,
    /// so rendering doesn't change the environment that the caller passed.
    func setInChain(name: String, value: Value) {
        guard variables[name] == nil, !isRenderScope, let parent else {
            self[name] = value
            return
        }
        parent.setInChain(name: name, value: value)
    }
}

// MARK: - Interpreter

/// Internal control flow exceptions for loop statements.
enum ControlFlow: Error, Sendable {
    /// Control flow exception for break statement.
    case `break`
    /// Control flow exception for continue statement.
    case `continue`
}

/// Executes parsed Jinja template nodes to produce rendered output.
enum Interpreter {
    /// Interprets nodes and renders them to a string using the given environment.
    ///
    /// The nodes render in a new child scope of `environment`
    /// that holds the variables the nodes set,
    /// so rendering doesn't change `environment`.
    ///
    /// - Parameters:
    ///   - nodes: The AST nodes to interpret and render
    ///   - environment: The execution environment containing variables
    /// - Returns: The rendered template output as a string
    /// - Throws: `RuntimeError` if an error occurs during interpretation
    static func interpret(_ nodes: [Node], environment: Environment) throws -> String {
        try interpret(nodes, context: [:], environment: environment)
    }

    /// Renders nodes in a new child scope of `environment`
    /// that holds `context` and the variables the nodes set.
    static func interpret(
        _ nodes: [Node],
        context: [String: Value],
        environment: Environment
    ) throws -> String {
        let env = Environment(parent: environment, initial: context)
        env.isRenderScope = true
        var buffer = ""
        buffer.reserveCapacity(1024)
        try interpret(nodes, env: env, into: &buffer)
        return buffer
    }

    // MARK: -

    static func interpret(
        _ nodes: [Node],
        env: Environment,
        into buffer: inout String
    )
        throws
    {
        for node in nodes {
            try interpretNode(node, env: env, into: &buffer)
        }
    }

    static func interpretNode(
        _ node: Node,
        env: Environment,
        into buffer: inout String
    )
        throws
    {
        switch node {
        case let .text(content):
            buffer.append(content)

        case .comment:
            // Comments are ignored during execution
            break

        case let .expression(expr):
            let value = try evaluateExpression(expr, env: env)
            buffer.append(value.description)

        case let .statement(stmt):
            try executeStatementWithOutput(stmt, env: env, into: &buffer)
        }
    }

    static func evaluateExpression(_ expr: Expression, env: Environment) throws -> Value {
        switch expr {
        case let .string(value):
            return .string(value)

        case let .number(value):
            return .double(value)

        case let .integer(value):
            return .int(value)

        case let .boolean(value):
            return .boolean(value)

        case .null:
            return .null

        case let .array(elements):
            let values = try elements.map { try evaluateExpression($0, env: env) }
            return .array(values)

        case let .tuple(elements):
            let values = try elements.map { try evaluateExpression($0, env: env) }
            return .array(values)  // Tuples are represented as arrays in the runtime

        case let .object(pairs):
            var dict = OrderedDictionary<ObjectKey, Value>(minimumCapacity: pairs.count)
            for pair in pairs {
                let key = try objectKey(for: evaluateExpression(pair.key, env: env))
                let value = try evaluateExpression(pair.value, env: env)
                if let key { dict[key] = value }
            }
            return .object(dict)

        case let .identifier(name):
            return env[name]

        case let .unary(op, operand):
            let value = try evaluateExpression(operand, env: env)
            return try evaluateUnaryValue(op, value)

        case .binary(.add, _, _), .binary(.concat, _, _):
            return try evaluateJoin(expr, env: env).value

        case let .binary(op, left, right):
            let leftValue = try evaluateExpression(left, env: env)

            // Handle short-circuiting operators
            switch op {
            case .and:
                return leftValue.isTruthy ? try evaluateExpression(right, env: env) : leftValue
            case .or:
                return leftValue.isTruthy ? leftValue : try evaluateExpression(right, env: env)
            default:
                let rightValue = try evaluateExpression(right, env: env)
                // A tuple holds a value for each conversion of a format string.
                // A variable can't, because a tuple becomes an array.
                if op == .modulo, case let .string(format) = leftValue, case .tuple = right,
                    case let .array(values) = rightValue
                {
                    return .string(try pythonPercentFormat(string: format, args: values))
                }
                return try evaluateBinaryValues(op, leftValue, rightValue)
            }

        case let .comparison(first, comparisons):
            var left = try evaluateExpression(first, env: env)
            var result = Value.boolean(true)
            for comparison in comparisons {
                let right = try evaluateExpression(comparison.operand, env: env)
                result = try evaluateBinaryValues(comparison.op, left, right)
                if !result.isTruthy { break }
                left = right
            }
            return result

        case let .ternary(value, test, alternate):
            let testValue = try evaluateExpression(test, env: env)
            if testValue.isTruthy {
                return try evaluateExpression(value, env: env)
            } else if let alternate = alternate {
                return try evaluateExpression(alternate, env: env)
            } else {
                return .undefined
            }

        case let .member(object, property, computed):
            let objectValue = try evaluateExpression(object, env: env)

            if computed {
                let propertyValue = try evaluateExpression(property, env: env)
                return try evaluateComputedMember(objectValue, propertyValue)
            } else {
                guard case let .identifier(propertyName) = property else {
                    throw JinjaError.runtime("Property access requires identifier")
                }
                return try PropertyMembers.evaluate(objectValue, propertyName)
            }

        case let .filter(operand, filterName, args, kwargs):
            let operandValue = try evaluateExpression(operand, env: env)
            let argValues = try [operandValue] + args.map { try evaluateExpression($0, env: env) }
            let kwargValues = try evaluateKeywordArguments(kwargs, env: env)
            return try withKeywordNames(kwargs.keys, in: env) {
                try evaluateFilter(filterName, argValues, kwargs: kwargValues, env: env)
            }

        case let .test(operand, testName, args, negated):
            let operandValue = try evaluateExpression(operand, env: env)
            let argValues = try [operandValue] + args.map { try evaluateExpression($0, env: env) }
            let result = try evaluateTest(testName, argValues, env: env)
            return .boolean(negated ? !result : result)

        case let .call(callableExpr, argsExpr, kwargsExpr):
            let callableValue = try evaluateExpression(callableExpr, env: env)

            // Handle unpacking in arguments
            var argValues: [Value] = []
            for argExpr in argsExpr {
                if case let .unary(.splat, expr) = argExpr {
                    // Unpack the array/tuple
                    let value = try evaluateExpression(expr, env: env)
                    if case let .array(items) = value {
                        argValues.append(contentsOf: items)
                    } else {
                        throw JinjaError.runtime("Cannot unpack non-array value")
                    }
                } else {
                    argValues.append(try evaluateExpression(argExpr, env: env))
                }
            }

            let kwargs = try evaluateKeywordArguments(kwargsExpr, env: env)

            switch callableValue {
            case .function(let function):
                return try callFunction(
                    function,
                    arguments: argValues,
                    keywordArguments: kwargs,
                    keywordNames: kwargsExpr.keys,
                    env: env
                )
            case .macro(let macro):
                return try callMacro(
                    macro: macro,
                    arguments: argValues,
                    keywordArguments: kwargs,
                    env: env
                )
            default:
                throw JinjaError.runtime("Cannot call non-function value")
            }

        case let .slice(array, start, stop, step):
            let value = try evaluateExpression(array, env: env)
            return try evaluateSlice(value: value, start: start, stop: stop, step: step, env: env)
        }
    }

    /// Evaluates `+` or `~`, or another operand of these operators.
    ///
    /// `+` joins a string with a value of any type, which Python refuses.
    /// In `1 ~ 2 + 3`, that would hide a mistake in arithmetic,
    /// so `+` is strict if a `~` in its operands made a string from two other values.
    private static func evaluateJoin(
        _ expression: Expression,
        env: Environment
    ) throws -> (value: Value, isStrict: Bool) {
        guard case let .binary(op, leftExpression, rightExpression) = expression, op == .add || op == .concat else {
            return (try evaluateExpression(expression, env: env), false)
        }
        let left = try evaluateJoin(leftExpression, env: env)
        let right = try evaluateJoin(rightExpression, env: env)
        let isStrict = left.isStrict || right.isStrict
        let areStrings = (left.value.isString, right.value.isString)
        if op == .concat {
            return (try left.value.concatenate(with: right.value), isStrict || areStrings == (false, false))
        }
        guard !isStrict || areStrings == (true, true) else {
            throw JinjaError.runtime("Cannot add values of different types (\(left.value) and \(right.value))")
        }
        return (try left.value.add(with: right.value), isStrict)
    }

    /// The key for a value in an object literal,
    /// or `nil` for a value that Python accepts as a key but ``ObjectKey`` can't hold.
    ///
    /// An undefined value, none, a fraction, and a macro are such values.
    /// The object leaves out their entries, so that its other entries stay available.
    ///
    /// - Throws: `JinjaError.runtime` for a list or a dictionary, which Python refuses as a key.
    private static func objectKey(for value: Value) throws -> ObjectKey? {
        switch value {
        case .array:
            throw JinjaError.runtime("Object key can't be an array")
        case .object where value.namespace == nil:
            throw JinjaError.runtime("Object key can't be an object")
        default:
            return ObjectKey(equalTo: value)
        }
    }

    /// Synchronous statement execution with output
    static func executeStatementWithOutput(
        _ statement: Statement,
        env: Environment,
        into buffer: inout String
    )
        throws
    {
        switch statement {
        case let .if(branches, elseBody):
            let branch = try branches.first { try evaluateExpression($0.test, env: env).isTruthy }

            for node in branch?.body ?? elseBody {
                try interpretNode(node, env: env, into: &buffer)
            }

        case let .for(loopVar, iterable, body, elseBody, test):
            let iterableValue = try evaluateExpression(iterable, env: env)

            // The values that the loop iterates over,
            // which are also the `loop.previtem`/`loop.nextitem` items,
            // per Python jinja2 `LoopContext`.
            var items: [Value]
            switch iterableValue {
            case let .array(values):
                items = values
            case let .object(dict):
                try Namespace.requireMapping(dict)
                // Keys for a single loop variable,
                // and `[key, value]` pairs for tuple unpacking (`for k, v in d`),
                // where Jinja2 would unpack each key instead.
                switch loopVar {
                case .single:
                    items = try Filters.iterableItems(.object(dict)) ?? []
                case .tuple:
                    items = dict.map { .array([Value($0.key), $0.value]) }
                }
            case let .string(str):
                items = str.pythonItems
            case .undefined:
                // Jinja2's `Undefined` iterates as an empty sequence.
                items = []
            default:
                throw JinjaError.runtime("Cannot iterate over non-iterable value")
            }

            // Jinja2 computes the loop variables, and whether the `else` block runs,
            // over the items that pass the test.
            // The test sees the loop variables, but not this loop's `loop`.
            // Like Jinja2, the loop tests each item just before the body runs with it,
            // so the test sees changes that the body makes to a namespace.
            // When the body reads `loop.last`, `loop.length`, `loop.revindex`,
            // `loop.revindex0`, or `loop.nextitem`, the loop tests every item first.
            // Then a test that reads state that the body changes can differ from Jinja2,
            // which tests later items only when the body reads one of those attributes.
            let testEnv = Environment(parent: env)
            var testEachItem = false
            if let test = test {
                if bodyReadsLaterItems(body) {
                    items = try items.filter { item in
                        try bindLoopVariables(loopVar, to: item, in: testEnv)
                        return try evaluateExpression(test, env: testEnv).isTruthy
                    }
                } else {
                    testEachItem = true
                }
            }

            var index = 0
            var previtem = Value.undefined
            // Like Jinja2, the `else` block runs unless an iteration reaches the end of the body,
            // so an iteration that ends with `break` or `continue` doesn't count.
            var completedIteration = false
            for item in items {
                if testEachItem, let test = test {
                    try bindLoopVariables(loopVar, to: item, in: testEnv)
                    if !(try evaluateExpression(test, env: testEnv).isTruthy) { continue }
                }

                // Like Jinja2, each iteration starts with the outer values,
                // so an assignment in the body doesn't carry into the next iteration.
                let childEnv = Environment(parent: env)
                try bindLoopVariables(loopVar, to: item, in: childEnv)
                childEnv["loop"] = makeLoopObject(
                    index: index,
                    previtem: previtem,
                    items: testEachItem ? nil : items
                )
                index += 1
                previtem = item

                var shouldBreak = false
                var shouldContinue = false
                for node in body {
                    do {
                        try interpretNode(node, env: childEnv, into: &buffer)
                    } catch ControlFlow.break {
                        shouldBreak = true
                        break
                    } catch ControlFlow.continue {
                        shouldContinue = true
                        break  // Break from inner loop (current iteration)
                    }
                }
                if shouldBreak { break }
                if !shouldContinue { completedIteration = true }
            }

            if !completedIteration {
                // Like Jinja2, assignments in the `else` block stay local to the loop.
                let elseEnv = Environment(parent: env)
                for node in elseBody {
                    try interpretNode(node, env: elseEnv, into: &buffer)
                }
            }

        case let .set(target, value, filters, body):
            let assigned: Value
            if let value {
                assigned = try evaluateExpression(value, env: env)
            } else {
                assigned = try evaluateBlock(body, filters: filters, env: env)
            }
            try assign(target: target, value: assigned, env: env)

        case let .macro(name, parameters, defaults, body):
            var macro = Macro(name: name, parameters: parameters, defaults: defaults, body: body)
            macro.scope = Macro.Scope(env)
            env[name] = .macro(macro)

        case let .reserve(names):
            for name in names {
                env[name] = .undefined
            }

        case let .program(nodes):
            try interpret(nodes, env: env, into: &buffer)

        case let .call(callExpr, callerParameters, body):
            let callable: Expression
            let args: [Expression]
            let kwargs: OrderedDictionary<String, Expression>
            switch callExpr {
            case let .call(c, a, k):
                callable = c
                args = a
                kwargs = k
            default:
                callable = callExpr
                args = []
                kwargs = [:]
            }

            let callableValue = try evaluateExpression(callable, env: env)

            let callTimeEnv = Environment(parent: env)
            callTimeEnv["caller"] = .function { callerArgs, _, callerEnv in
                // The body looks up variables where the call block is,
                // but takes its depth and limit from the invocation,
                // which can be in a later render that saved `caller`.
                let bodyEnv = Environment(parent: env)
                bodyEnv.callDepth = try nextCallDepth(after: callerEnv)
                bodyEnv.maximumCallDepth = callerEnv.maximumCallDepth
                for (paramName, value) in zip(callerParameters ?? [], callerArgs) {
                    guard case let .identifier(paramName) = paramName else {
                        throw JinjaError.runtime("Caller parameter must be an identifier")
                    }
                    bodyEnv[paramName] = value
                }
                var bodyBuffer = ""
                try interpret(body, env: bodyEnv, into: &bodyBuffer)
                return .string(bodyBuffer)
            }

            let finalArgs = try args.map { try evaluateExpression($0, env: env) }
            let finalKwargs = try evaluateKeywordArguments(kwargs, env: env)

            switch callableValue {
            case .function(let function):
                let result = try callFunction(
                    function,
                    arguments: finalArgs,
                    keywordArguments: finalKwargs,
                    keywordNames: kwargs.keys,
                    env: callTimeEnv
                )
                buffer.append(result.description)
            case .macro(let macro):
                let result = try callMacro(
                    macro: macro,
                    arguments: finalArgs,
                    keywordArguments: finalKwargs,
                    env: callTimeEnv
                )
                buffer.append(result.description)
            default:
                throw JinjaError.runtime("Cannot call non-function value")
            }

        case let .filter(filters, body):
            buffer.append(try evaluateBlock(body, filters: filters, env: env).description)

        case let .generation(body):
            // transformers renders the body as a call block,
            // so assignments in the body stay local to it.
            try interpret(body, env: Environment(parent: env), into: &buffer)

        case .break:
            throw ControlFlow.break
        case .continue:
            throw ControlFlow.continue
        }
    }

    /// Renders the body of a `filter` or `set` block, and applies the block's filters to the output.
    ///
    /// Like Jinja2, assignments in the body stay local to the block,
    /// and the filters' arguments see them.
    private static func evaluateBlock(
        _ body: [Node],
        filters: [FilterCall],
        env: Environment
    ) throws -> Value {
        let blockEnv = Environment(parent: env)
        var buffer = ""
        try interpret(body, env: blockEnv, into: &buffer)
        return try filters.reduce(.string(buffer)) { value, filter in
            let args = try [value] + filter.arguments.map { try evaluateExpression($0, env: blockEnv) }
            let kwargs = try evaluateKeywordArguments(filter.keywordArguments, env: blockEnv)
            return try withKeywordNames(filter.keywordArguments.keys, in: blockEnv) {
                try evaluateFilter(filter.name, args, kwargs: kwargs, env: blockEnv)
            }
        }
    }

    /// Evaluates keyword arguments in the order of the call.
    private static func evaluateKeywordArguments(
        _ arguments: OrderedDictionary<String, Expression>,
        env: Environment
    ) throws -> [String: Value] {
        var values = [String: Value](minimumCapacity: arguments.count)
        for (name, expression) in arguments {
            values[name] = try evaluateExpression(expression, env: env)
        }
        return values
    }

    /// Calls a function, and records the order of the keyword arguments for it.
    private static func callFunction(
        _ function: @Sendable ([Value], [String: Value], Environment) throws -> Value,
        arguments: [Value],
        keywordArguments: [String: Value],
        keywordNames: some Collection<String>,
        env: Environment
    ) throws -> Value {
        try withKeywordNames(keywordNames, in: env) { try function(arguments, keywordArguments, env) }
    }

    /// Evaluates a function or filter that can read the order of its keyword arguments.
    private static func withKeywordNames<Result>(
        _ names: some Collection<String>,
        in env: Environment,
        evaluate: () throws -> Result
    ) rethrows -> Result {
        let outerNames = env.keywordNames
        env.keywordNames = Array(names)
        defer { env.keywordNames = outerNames }
        return try evaluate()
    }

    static func assign(target: Expression, value: Value, env: Environment) throws {
        switch target {
        case .identifier(let name):
            env[name] = value
        case .tuple(let expressions):
            guard let values = try Filters.iterableItems(value) else {
                throw JinjaError.runtime("Cannot unpack non-array value for tuple assignment.")
            }
            guard expressions.count == values.count else {
                throw JinjaError.runtime(
                    "Tuple assignment mismatch: \(expressions.count) variables and \(values.count) values."
                )
            }
            for (expr, val) in zip(expressions, values) {
                try assign(target: expr, value: val, env: env)
            }
        case .member(let objectExpr, let propertyExpr, let computed):
            let objectValue = try evaluateExpression(objectExpr, env: env)
            let key: ObjectKey
            if computed {
                let propertyValue = try evaluateExpression(propertyExpr, env: env)
                guard let propertyKey = ObjectKey(propertyValue) else {
                    throw JinjaError.runtime("Computed property key must be a string or integer")
                }
                key = propertyKey
            } else {
                guard case let .identifier(propertyName) = propertyExpr else {
                    throw JinjaError.runtime("Property assignment requires identifier")
                }
                key = .string(propertyName)
            }

            if case var .object(dict) = objectValue {
                let updated: Value
                if var namespace = Namespace.get(dict) {
                    namespace.attributes[key] = value
                    updated = namespace.value
                } else {
                    dict[key] = value
                    updated = .object(dict)
                }
                if case let .identifier(name) = objectExpr {
                    env.setInChain(name: name, value: updated)
                }
            }
        default:
            throw JinjaError.runtime("Invalid target for assignment: \(target)")
        }
    }

    // MARK: -

    /// Returns the call depth for an invocation from the given environment.
    ///
    /// - Throws: `JinjaError.runtime` if the invocation would exceed
    ///   the environment's ``Environment/maximumCallDepth``.
    static func nextCallDepth(after env: Environment) throws -> Int {
        let limit = env.maximumCallDepth
        guard env.callDepth < limit else {
            throw JinjaError.runtime("Maximum recursion depth of \(limit) exceeded")
        }
        return env.callDepth + 1
    }

    static func callMacro(
        macro: Macro,
        arguments: [Value],
        keywordArguments: [String: Value],
        env: Environment
    ) throws -> Value {
        // A macro sees the scope that defines it, and not the variables of its caller.
        let macroEnv = Environment(parent: macro.scope.environment ?? env)
        macroEnv.callDepth = try nextCallDepth(after: env)
        macroEnv.maximumCallDepth = env.maximumCallDepth

        let caller = env["caller"]
        if caller != .undefined {
            macroEnv["caller"] = caller
        }

        for (index, name) in macro.parameters.enumerated() {
            macroEnv[name] = index < arguments.count ? arguments[index] : .undefined
        }
        for (name, value) in keywordArguments {
            macroEnv[name] = value
        }

        // Like Jinja2, evaluate the default of a parameter only if the call doesn't pass it.
        // A default can use the parameters before it.
        for (index, name) in macro.parameters.enumerated()
        where index >= arguments.count && keywordArguments[name] == nil {
            if let expression = macro.defaults[name] {
                macroEnv[name] = try evaluateExpression(expression, env: macroEnv)
            }
        }

        var macroBuffer = ""
        try interpret(macro.body, env: macroEnv, into: &macroBuffer)
        return .string(macroBuffer)
    }

    static func evaluateBinaryValues(
        _ op: Expression.BinaryOp,
        _ left: Value,
        _ right: Value
    ) throws
        -> Value
    {
        switch op {
        case .add:
            return try left.add(with: right)
        case .subtract:
            return try left.subtract(by: right)
        case .multiply:
            return try left.multiply(by: right)
        case .divide:
            return try left.divide(by: right)
        case .floorDivide:
            return try left.floorDivide(by: right)
        case .power:
            return try left.power(by: right)
        case .modulo:
            return try left.modulo(by: right)
        case .concat:
            return try left.concatenate(with: right)
        case .equal:
            return .boolean(left.isEquivalent(to: right))
        case .notEqual:
            return .boolean(!left.isEquivalent(to: right))
        case .less:
            return .boolean(try left.isOrdered(with: right) { $0 < 0 })
        case .lessEqual:
            return .boolean(try left.isOrdered(with: right) { $0 <= 0 })
        case .greater:
            return .boolean(try left.isOrdered(with: right) { $0 > 0 })
        case .greaterEqual:
            return .boolean(try left.isOrdered(with: right) { $0 >= 0 })
        case .and:
            return left.isTruthy ? right : left
        case .or:
            return left.isTruthy ? left : right
        case .`in`:
            return .boolean(try left.isContained(in: right))
        case .notIn:
            return .boolean(!(try left.isContained(in: right)))
        }
    }

    static func evaluateUnaryValue(_ op: Expression.UnaryOp, _ value: Value) throws -> Value {
        switch op {
        case .not:
            return .boolean(!value.isTruthy)
        case .minus:
            // Python's booleans are the integers 0 and 1.
            switch value.booleanAsInt {
            case let .double(n):
                return .double(-n)
            case let .int(i):
                return .int(try checkedInt(Int(0).subtractingReportingOverflow(i), "-(\(i))"))
            default:
                throw JinjaError.runtime("Cannot negate non-numeric value")
            }
        case .plus:
            switch value.booleanAsInt {
            case let number where number.isInt || number.isDouble:
                return number
            default:
                throw JinjaError.runtime("Cannot apply unary plus to non-numeric value")
            }
        case .splat:
            // This should not be evaluated directly - it's only used for unpacking in calls
            throw JinjaError.runtime("Unpacking operator can only be used in function calls")
        }
    }

    static func evaluateComputedMember(_ object: Value, _ property: Value) throws -> Value {
        // Python indexes with `True` and `False` as the integers 1 and 0.
        switch (object, property.booleanAsInt) {
        case let (.array(arr), .int(index)):
            let safeIndex = index < 0 ? arr.count + index : index
            guard safeIndex >= 0 && safeIndex < arr.count else {
                return .undefined
            }
            return arr[safeIndex]

        case let (.object(obj), .int(key)) where Filters.isGroup(obj):
            let values = obj.values
            let index = key < 0 ? values.count + key : key
            return values.indices.contains(index) ? values[index] : .undefined

        case let (.object(obj), key):
            guard let key = ObjectKey(equalTo: key) else { return .undefined }
            return (Namespace.get(obj)?.attributes ?? obj)[key] ?? .undefined

        case let (.string(str), .int(index)):
            let scalars = str.unicodeScalars
            // Offset from the nearer end, without counting the whole string.
            let position =
                index < 0
                ? scalars.index(scalars.endIndex, offsetBy: index, limitedBy: scalars.startIndex)
                : scalars.index(scalars.startIndex, offsetBy: index, limitedBy: scalars.endIndex)
            guard let position, position < scalars.endIndex else { return .undefined }
            return .string(String(scalars[position]))

        case (.int, .string(let name)), (.double, .string(let name)), (.boolean, .string(let name)):
            // As in Jinja2, `n['real']` is `n.real`.
            return try PropertyMembers.evaluate(object, name)

        default:
            return .undefined
        }
    }

    static func evaluateTest(
        _ testName: String,
        _ argValues: [Value],
        kwargs: [String: Value] = [:],
        env: Environment
    ) throws -> Bool {
        // Try environment-provided tests first
        let testValue = env[testName]
        if case let .function(fn) = testValue {
            let result = try fn(argValues, kwargs, env)
            if case let .boolean(b) = result { return b }
            return result.isTruthy
        }

        // Fallback to built-in tests
        if let testFunction = Tests.builtIn[testName] {
            return try testFunction(argValues, kwargs, env)
        }

        throw JinjaError.runtime("Unknown test: \(testName)")
    }

    static func evaluateFilter(
        _ filterName: String,
        _ argValues: [Value],
        kwargs: [String: Value],
        env: Environment
    )
        throws -> Value
    {
        // Try environment-provided filters first
        let filterValue = env[filterName]
        if case let .function(fn) = filterValue {
            return try fn(argValues, kwargs, env)
        }

        // Fallback to built-in filters
        if let filterFunction = Filters.builtIn[filterName] {
            return try filterFunction(argValues, kwargs, env)
        }

        throw JinjaError.runtime("Unknown filter: \(filterName)")
    }

    /// Assigns an item of a for loop to the loop variables.
    private static func bindLoopVariables(
        _ loopVar: Statement.LoopVar,
        to item: Value,
        in env: Environment
    ) throws {
        switch loopVar {
        case let .single(varName):
            env[varName] = item
        case let .tuple(varNames):
            guard let values = try Filters.iterableItems(item) else {
                throw JinjaError.runtime(
                    "Cannot unpack \(typeName(of: item)) into \(varNames.count) loop variables"
                )
            }
            guard values.count == varNames.count else {
                throw JinjaError.runtime(
                    "Cannot unpack array of \(values.count) values into \(varNames.count) loop variables"
                )
            }
            for (varName, value) in zip(varNames, values) {
                env[varName] = value
            }
        }
    }

    /// Returns the `loop` object for an iteration of a for loop.
    ///
    /// - Parameters:
    ///   - index: The zero-based index of the iteration.
    ///   - previtem: The item of the previous iteration, or `.undefined`.
    ///   - items: All the items of the loop,
    ///     or `nil` when the loop tests each item as it reaches it.
    ///     Without them, `loop` has no `last`, `length`, `revindex`,
    ///     `revindex0`, or `nextitem`.
    private static func makeLoopObject(
        index: Int,
        previtem: Value,
        items: [Value]?
    ) -> Value {
        var loopContext: OrderedDictionary<ObjectKey, Value> = [
            "index": .int(index + 1),
            "index0": .int(index),
            "first": .boolean(index == 0),
        ]
        if let items = items {
            let count = items.count
            loopContext["last"] = .boolean(index == count - 1)
            loopContext["length"] = .int(count)
            loopContext["revindex"] = .int(count - index)
            loopContext["revindex0"] = .int(count - index - 1)
        }
        loopContext["previtem"] = previtem
        if let items = items {
            loopContext["nextitem"] = index + 1 < items.count ? items[index + 1] : .undefined
        }

        loopContext["cycle"] = .function { args, _, _ in
            guard !args.isEmpty else { return .string("") }
            let cycleIndex = index % args.count
            return args[cycleIndex]
        }

        return .object(loopContext)
    }

    /// The `loop` attributes that Jinja2's `LoopContext` computes
    /// without the later items of the loop.
    private static let loopAttributesWithoutLaterItems: Set<String> = [
        "index", "index0", "first", "previtem", "cycle",
    ]

    /// Returns whether a for loop body may read a `loop` attribute
    /// that needs the later items of the loop, such as `loop.last` or `loop.length`.
    ///
    /// The check is conservative: any use of `loop` other than an attribute
    /// in ``loopAttributesWithoutLaterItems`` counts,
    /// such as `loop['index']` or passing `loop` to a macro.
    /// The body of a nested for loop doesn't count,
    /// because its `loop` is the nested loop's.
    private static func bodyReadsLaterItems(_ nodes: [Node]) -> Bool {
        nodes.contains { node in
            switch node {
            case .text, .comment:
                return false
            case let .expression(expr):
                return readsLaterItems(expr)
            case let .statement(statement):
                switch statement {
                case let .program(nodes), let .generation(nodes):
                    return bodyReadsLaterItems(nodes)
                case let .set(target, value, filters, body):
                    return readsLaterItems(target) || value.map(readsLaterItems) == true
                        || filters.contains(where: readsLaterItems)
                        || bodyReadsLaterItems(body)
                case let .if(branches, elseBody):
                    return branches.contains { readsLaterItems($0.test) || bodyReadsLaterItems($0.body) }
                        || bodyReadsLaterItems(elseBody)
                case let .for(_, iterable, _, elseBody, test):
                    return readsLaterItems(iterable) || test.map(readsLaterItems) == true
                        || bodyReadsLaterItems(elseBody)
                case let .macro(_, _, defaults, body):
                    return defaults.values.contains(where: readsLaterItems)
                        || bodyReadsLaterItems(body)
                case .break, .continue, .reserve:
                    return false
                case let .call(callable, callerArgs, body):
                    return readsLaterItems(callable)
                        || (callerArgs ?? []).contains(where: readsLaterItems)
                        || bodyReadsLaterItems(body)
                case let .filter(filters, body):
                    return filters.contains(where: readsLaterItems) || bodyReadsLaterItems(body)
                }
            }
        }
    }

    /// Returns whether an expression may read a `loop` attribute
    /// that needs the later items of the loop.
    private static func readsLaterItems(_ filter: FilterCall) -> Bool {
        filter.arguments.contains(where: readsLaterItems)
            || filter.keywordArguments.values.contains(where: readsLaterItems)
    }

    private static func readsLaterItems(_ expr: Expression) -> Bool {
        switch expr {
        case let .member(.identifier("loop"), .identifier(name), computed: false):
            return !loopAttributesWithoutLaterItems.contains(name)
        case .identifier(let name):
            return name == "loop"
        case .string, .number, .integer, .boolean, .null:
            return false
        case let .array(values), let .tuple(values):
            return values.contains(where: readsLaterItems)
        case let .object(pairs):
            return pairs.contains { readsLaterItems($0.key) || readsLaterItems($0.value) }
        case let .unary(_, operand):
            return readsLaterItems(operand)
        case let .binary(_, left, right):
            return readsLaterItems(left) || readsLaterItems(right)
        case let .comparison(first, comparisons):
            return readsLaterItems(first) || comparisons.contains { readsLaterItems($0.operand) }
        case let .ternary(value, test, alternate):
            return readsLaterItems(value) || readsLaterItems(test)
                || alternate.map(readsLaterItems) == true
        case let .call(callee, args, kwargs):
            return readsLaterItems(callee) || args.contains(where: readsLaterItems)
                || kwargs.values.contains(where: readsLaterItems)
        case let .member(object, property, computed):
            // The property of `foo.loop` is a name, not a variable.
            return readsLaterItems(object) || (computed && readsLaterItems(property))
        case let .slice(object, start, stop, step):
            return readsLaterItems(object) || [start, stop, step].contains { $0.map(readsLaterItems) == true }
        case let .filter(operand, _, args, kwargs):
            return readsLaterItems(operand) || args.contains(where: readsLaterItems)
                || kwargs.values.contains(where: readsLaterItems)
        case let .test(operand, _, args, _):
            return readsLaterItems(operand) || args.contains(where: readsLaterItems)
        }
    }

    /// The name of a value's type, for error messages.
    private static func typeName(of value: Value) -> String {
        switch value {
        case .null: return "none"
        case .undefined: return "undefined"
        case .boolean: return "boolean"
        case .int: return "int"
        case .double: return "float"
        case .string: return "string"
        case .array: return "array"
        case .object: return "object"
        case .function: return "function"
        case .macro: return "macro"
        }
    }

    /// Returns the start and stop indices of a slice of a sequence of `count` items,
    /// clamped as Python's `slice.indices` clamps them,
    /// so that a slice like `[:9223372036854775807]` visits only the items.
    private static func sliceIndices(start: Value?, stop: Value?, step: Int, count: Int) -> (Int, Int) {
        func index(_ value: Value?, default defaultIndex: Int) -> Int {
            guard case let .int(index)? = value else { return defaultIndex }
            if index < 0 {
                return Swift.max(count + index, step > 0 ? 0 : -1)
            }
            return Swift.min(index, step > 0 ? count : count - 1)
        }
        return (index(start, default: step > 0 ? 0 : count - 1), index(stop, default: step > 0 ? count : -1))
    }

    private static func evaluateSlice(
        value: Value,
        start: Expression?,
        stop: Expression?,
        step: Expression?,
        env: Environment
    ) throws -> Value {
        let startVal = try start.map { try evaluateExpression($0, env: env) }
        let stopVal = try stop.map { try evaluateExpression($0, env: env) }
        let stepVal = try step.map { try evaluateExpression($0, env: env) }

        var value = value
        if case let .object(object) = value, Filters.isGroup(object) {
            value = .array(Array(object.values))
        }

        // Python slices sequences by integers and `none`, and refuses anything else.
        guard value.isArray || value.isString else {
            throw JinjaError.runtime("Slice requires array or string, not \(typeName(of: value))")
        }
        let bounds = [startVal, stopVal, stepVal].map { ($0 ?? .null).booleanAsInt }
        if let bound = bounds.first(where: { !$0.isInt && !$0.isNull }) {
            throw JinjaError.runtime("Slice bounds must be integers or none, not \(typeName(of: bound))")
        }

        let step: Int
        if case let .int(value) = bounds[2] {
            if value == 0 { throw JinjaError.runtime("Slice step cannot be zero") }
            step = value
        } else {
            step = 1
        }

        switch value {
        case .array(let items):
            let count = items.count

            let (startIdx, stopIdx) = sliceIndices(start: bounds[0], stop: bounds[1], step: step, count: count)

            var result: [Value] = []
            for i in stride(from: startIdx, to: stopIdx, by: step) {
                if i >= 0 && i < count {
                    result.append(items[i])
                }
            }
            return .array(result)

        case .string(let str):
            let scalars = str.unicodeScalars
            let count = scalars.count

            let (startIdx, stopIdx) = sliceIndices(start: bounds[0], stop: bounds[1], step: step, count: count)

            if step == 1 {
                // A contiguous run of code points; offset each bound once.
                guard startIdx < stopIdx else { return .string("") }
                let lower = scalars.index(scalars.startIndex, offsetBy: startIdx)
                let upper = scalars.index(lower, offsetBy: stopIdx - startIdx)
                return .string(String(scalars[lower ..< upper]))
            }
            // Index the code points once, instead of offsetting from the start for each.
            let characters = Array(scalars)
            var result = String.UnicodeScalarView()
            for i in stride(from: startIdx, to: stopIdx, by: step) {
                if i >= 0 && i < count {
                    result.append(characters[i])
                }
            }
            return .string(String(result))

        default:
            throw JinjaError.runtime("Slice requires array or string")
        }
    }
}
