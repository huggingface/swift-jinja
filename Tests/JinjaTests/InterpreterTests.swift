import Foundation
import Testing

@testable import Jinja

@Suite("Interpreter")
struct InterpreterTests {
    @Suite("Operators")
    struct OperatorTests {
        @Test("Floor division with integers")
        func floorDivisionIntegers() throws {
            let result = try Interpreter.evaluateBinaryValues(.floorDivide, .int(20), .int(7))
            #expect(result == .int(2))
        }

        @Test("Floor division with mixed types")
        func floorDivisionMixed() throws {
            let result = try Interpreter.evaluateBinaryValues(.floorDivide, .double(20.5), .int(7))
            #expect(result == .double(2))
        }

        /// Expected strings were rendered with jinja2 3.1.6.
        @Test(
            "Floor division and modulo with negative integers floor",
            arguments: [
                ("{{ -1 // 2 }}", "-1"),
                ("{{ -7 // 2 }} {{ 7 // -2 }} {{ -7 // -2 }}", "-4 -4 3"),
                ("{{ -7 % 2 }} {{ 7 % -2 }} {{ -7 % -2 }}", "1 -1 -1"),
                ("{% if x // 2 %}T{% elif missing|tojson %}E{% endif %}", "T"),
            ]
        )
        func floorDivisionNegative(template: String, expected: String) throws {
            #expect(try Template(template).render(["x": -1]) == expected)
        }

        @Test("Floor division by zero throws error")
        func floorDivisionByZero() throws {
            #expect(throws: JinjaError.self) {
                try Interpreter.evaluateBinaryValues(.floorDivide, .int(10), .int(0))
            }
        }

        @Test("Exponentiation with integers")
        func exponentiationIntegers() throws {
            let result = try Interpreter.evaluateBinaryValues(.power, .int(2), .int(3))
            #expect(result == .int(8))
        }

        @Test("Exponentiation with mixed types")
        func exponentiationMixed() throws {
            let result = try Interpreter.evaluateBinaryValues(.power, .int(2), .double(3.0))
            #expect(result == .double(8.0))
        }

        @Test("Exponentiation with negative exponent")
        func exponentiationNegative() throws {
            let result = try Interpreter.evaluateBinaryValues(.power, .int(2), .int(-2))
            #expect(result == .double(0.25))
        }

        @Test("Concatenation binary op")
        func concatenationBinaryOp() throws {
            let result = try Interpreter.evaluateBinaryValues(.concat, .string("a"), .string("b"))
            #expect(result == .string("ab"))
        }

        @Test("In binary op")
        func inBinaryOp() throws {
            let result = try Interpreter.evaluateBinaryValues(
                .in,
                .int(2),
                .array([.int(1), .int(2), .int(3)])
            )
            #expect(result == .boolean(true))
        }

        @Test("NotIn binary op")
        func notInBinaryOp() throws {
            let result = try Interpreter.evaluateBinaryValues(
                .notIn,
                .int(4),
                .array([.int(1), .int(2), .int(3)])
            )
            #expect(result == .boolean(true))
        }
    }

    // MARK: - Environment setInChain

    @Test("Environment setInChain falls through to current")
    func setInChainFallsThrough() throws {
        let env = Environment()
        env.setInChain(name: "newVar", value: .int(42))
        #expect(env["newVar"] == .int(42))
    }

    // MARK: - Ternary without alternate

    @Test("Ternary without alternate returns undefined")
    func ternaryWithoutAlternate() throws {
        let template = try Template("{{ x if false }}")
        let result = try template.render([:])
        #expect(result == "")
    }

    // MARK: - Computed member access

    @Test("Computed member access")
    func computedMemberAccess() throws {
        let template = try Template("{{ obj['key'] }}")
        let result = try template.render(["obj": .object(["key": .string("value")])])
        #expect(result == "value")
    }

    // MARK: - Call with macro

    @Test("Calling a macro value")
    func callMacro() throws {
        let template = try Template("{% macro greet(name) %}Hello {{ name }}{% endmacro %}{{ greet('World') }}")
        let result = try template.render([:])
        #expect(result == "Hello World")
    }

    // MARK: - Call with non-function

    @Test("Calling a non-callable throws")
    func callNonCallable() throws {
        let template = try Template("{{ x() }}")
        #expect(throws: JinjaError.self) {
            try template.render(["x": .int(42)])
        }
    }

    // MARK: - Call with splat unpacking

    @Test("Call with splat unpacking")
    func callWithSplatUnpacking() throws {
        let template = try Template("{{ range(*args) }}")
        let result = try template.render(["args": .array([.int(3)])])
        #expect(result == "[0, 1, 2]")
    }

    @Test("Splat on non-array throws")
    func splatOnNonArray() throws {
        let template = try Template("{{ range(*x) }}")
        #expect(throws: JinjaError.self) {
            try template.render(["x": .int(5)])
        }
    }

    // MARK: - For loop with object

    @Test("For loop over object")
    func forLoopOverObject() throws {
        let template = try Template("{% for k in obj %}{{ k }}{% endfor %}")
        let result = try template.render(["obj": .object(["a": .int(1), "b": .int(2)])])
        #expect(result == "ab")
    }

    @Test("For loop over object with tuple unpacking")
    func forLoopOverObjectTupleUnpacking() throws {
        let template = try Template("{% for k, v in obj.items() %}{{ k }}={{ v }} {% endfor %}")
        let result = try template.render(["obj": .object(["x": .int(1), "y": .int(2)])])
        #expect(result == "x=1 y=2 ")
    }

    @Test("For loop over string")
    func forLoopOverString() throws {
        let template = try Template("{% for c in s %}{{ c }}{% endfor %}")
        let result = try template.render(["s": .string("abc")])
        #expect(result == "abc")
    }

    // MARK: - For loop with tuple unpacking

    @Test("For loop with tuple unpacking in array")
    func forLoopTupleUnpackingArray() throws {
        let template = try Template("{% for a, b in items %}{{ a }}-{{ b }} {% endfor %}")
        let result = try template.render([
            "items": .array([
                .array([.string("x"), .int(1)]),
                .array([.string("y"), .int(2)]),
            ])
        ])
        #expect(result == "x-1 y-2 ")
    }

    // MARK: - For loop with empty iterable else block

    @Test("For loop with empty object else block")
    func forLoopEmptyObjectElse() throws {
        let template = try Template("{% for k in obj %}{{ k }}{% else %}empty{% endfor %}")
        let result = try template.render(["obj": .object([:])])
        #expect(result == "empty")
    }

    @Test("For loop with empty string else block")
    func forLoopEmptyStringElse() throws {
        let template = try Template("{% for c in s %}{{ c }}{% else %}empty{% endfor %}")
        let result = try template.render(["s": .string("")])
        #expect(result == "empty")
    }

    // MARK: - For loop loop.previtem / loop.nextitem

    @Test("loop.previtem on array")
    func loopPrevitemArray() throws {
        let template = try Template(
            "{% for x in items %}[{{ loop.previtem }}|{{ x }}]{% endfor %}"
        )
        let result = try template.render([
            "items": .array([.int(1), .int(2), .int(3)])
        ])
        #expect(result == "[|1][1|2][2|3]")
    }

    @Test("loop.nextitem on array")
    func loopNextitemArray() throws {
        let template = try Template(
            "{% for x in items %}[{{ x }}|{{ loop.nextitem }}]{% endfor %}"
        )
        let result = try template.render([
            "items": .array([.int(1), .int(2), .int(3)])
        ])
        #expect(result == "[1|2][2|3][3|]")
    }

    @Test("loop.previtem is undefined at the first iteration")
    func loopPrevitemFirstIndexUndefined() throws {
        // Real-world chat templates guard with `if loop.previtem['role'] != 'assistant'`
        // and rely on `.undefined` being falsy at the first iteration.
        let template = try Template(
            "{% for x in items %}{{ 'has' if loop.previtem else 'none' }},{% endfor %}"
        )
        let result = try template.render(["items": .array([.int(1), .int(2)])])
        #expect(result == "none,has,")
    }

    @Test("loop.nextitem is undefined at the last iteration")
    func loopNextitemLastIndexUndefined() throws {
        let template = try Template(
            "{% for x in items %}{{ 'has' if loop.nextitem else 'none' }},{% endfor %}"
        )
        let result = try template.render(["items": .array([.int(1), .int(2)])])
        #expect(result == "has,none,")
    }

    @Test("loop.previtem returns falsy values rather than reporting undefined")
    func loopPrevitemFalsyValues() throws {
        // Falsy items (`0`, `""`, `false`) must come through as defined —
        // truthiness alone can't distinguish them from `.undefined`.
        let template = try Template(
            "{% for x in items %}{{ 'def' if loop.previtem is defined else 'undef' }},{% endfor %}"
        )
        let result = try template.render([
            "items": .array([.int(0), .string(""), .boolean(false)])
        ])
        #expect(result == "undef,def,def,")
    }

    @Test("loop.previtem on dict with tuple unpacking returns [key, value]")
    func loopPrevitemDictTuple() throws {
        // Under tuple unpacking, `loop.previtem` should be a `(key, value)` 2-tuple,
        // matching Python jinja2's `LoopContext.previtem`.
        let template = try Template(
            "{% for k, v in obj.items() %}{% if not loop.first %}<{{ loop.previtem[0] }}={{ loop.previtem[1] }}>{% endif %}{% endfor %}"
        )
        let result = try template.render([
            "obj": .object(["a": .int(1), "b": .int(2), "c": .int(3)])
        ])
        #expect(result == "<a=1><b=2>")
    }

    @Test("loop.previtem on dict with single-var iteration returns key")
    func loopPrevitemDictSingle() throws {
        let template = try Template(
            "{% for k in obj %}[{{ loop.previtem }}|{{ k }}]{% endfor %}"
        )
        let result = try template.render([
            "obj": .object(["a": .int(1), "b": .int(2), "c": .int(3)])
        ])
        #expect(result == "[|a][a|b][b|c]")
    }

    @Test("loop.previtem and loop.nextitem on string iteration")
    func loopPrevitemNextitemString() throws {
        let template = try Template(
            "{% for c in s %}[{{ loop.previtem }}{{ c }}{{ loop.nextitem }}]{% endfor %}"
        )
        let result = try template.render(["s": .string("abc")])
        #expect(result == "[ab][abc][bc]")
    }

    // MARK: - For loop with test

    @Test("Filtered for loop")
    func filteredForLoop() throws {
        let template = try Template("{% for x in items if x > 2 %}{{ x }}{% endfor %}")
        let result = try template.render(["items": .array([.int(1), .int(2), .int(3), .int(4)])])
        #expect(result == "34")
    }

    @Test("Filtered for loop computes loop variables over the filtered items")
    func filteredForLoopVariables() throws {
        let template = try Template(
            "{% for x in items if x > 1 %}{{ x }}:{{ loop.index }}{{ loop.index0 }}{{ loop.length }}{{ loop.revindex }}{{ loop.revindex0 }}{{ 'F' if loop.first }}{{ 'L' if loop.last }}{{ loop.cycle('a', 'b') }};{% endfor %}"
        )
        let result = try template.render([
            "items": .array([.int(1), .int(2), .int(3), .int(1), .int(4), .int(0)])
        ])
        #expect(result == "2:10332Fa;3:21321b;4:32310La;")
    }

    @Test("Filtered for loop computes loop.previtem and loop.nextitem over the filtered items")
    func filteredForLoopPrevitemNextitem() throws {
        let template = try Template(
            "{% for x in items if x > 1 %}{{ loop.previtem }}-{{ loop.nextitem }},{% endfor %}"
        )
        let result = try template.render([
            "items": .array([.int(1), .int(2), .int(3), .int(1), .int(4), .int(0)])
        ])
        #expect(result == "-3,2-4,3-,")
    }

    @Test("Filtered for loop runs the else block when the test rejects every item")
    func filteredForLoopElse() throws {
        let template = try Template("{% for x in items if x > 10 %}{{ x }}{% else %}empty{% endfor %}")
        let result = try template.render(["items": .array([.int(1), .int(2), .int(3)])])
        #expect(result == "empty")
    }

    /// Expected strings were rendered with jinja2 3.1.6.
    @Test(
        "Assignments in a for loop's else block stay local to the loop",
        arguments: [
            ("{% for k1, v2 in '' %}{% else %}{% set v3 = 0 %}{{ v3 }}{% endfor %}|{{ v3 }}", "0|"),
            ("{% set v3 = 1 %}{% for x in [] %}{% else %}{% set v3 = 0 %}{{ v3 }}{% endfor %}|{{ v3 }}", "0|1"),
            ("{% set ns = namespace(a=1) %}{% for x in [] %}{% else %}{% set ns.a = 2 %}{% endfor %}{{ ns.a }}", "2"),
        ]
    )
    func forLoopElseScope(template: String, expected: String) throws {
        #expect(try Template(template).render([:]) == expected)
    }

    /// Expected strings were rendered with jinja2 3.1.6.
    @Test(
        "Assignments in a for loop body don't carry into the next iteration",
        arguments: [
            (
                "{% for i in [1, 2, 3] %}{{ x }}{% set x = i %}{{ x }}{% endfor %}|{{ x }}",
                ["x": Value.int(9)], "919293|9"
            ),
            ("{% for i in [1, 2] %}{% set x = x ~ i %}{{ x }}{% endfor %}", ["x": .string("a")], "a1a2"),
            ("{% for i in [1, 2] %}{{ x }}{% if true %}{% set x = i %}{% endif %}{% endfor %}", [:], ""),
            ("{% for i in [1, 2] %}{{ x }}{% set x = i %}{% else %}e{% endfor %}", ["x": .int(0)], "00"),
            ("{% for m in [1, 2] %}{% if d %}<{% endif %}{% set d = '' %}{% endfor %}", ["d": .boolean(true)], "<<"),
        ]
    )
    func forLoopBodyScope(template: String, context: [String: Value], expected: String) throws {
        #expect(try Template(template).render(context) == expected)
    }

    /// Jinja2 runs the `else` block unless an iteration reaches the end of the body.
    /// Expected strings were rendered with jinja2 3.1.6.
    @Test(
        "For loop runs the else block when no iteration completes",
        arguments: [
            ("{% for x in items %}{% break %}{% else %}A{% endfor %}", "A"),
            ("{% for x in items %}{% continue %}{% else %}B{% endfor %}", "B"),
            ("{% for x in items %}{% if x == 1 %}{% continue %}{% endif %}{% else %}C{% endfor %}", ""),
            ("{% for x in items %}{% if x == 2 %}{% break %}{% endif %}{{ x }}{% else %}D{% endfor %}", "1"),
        ]
    )
    func forLoopElseAfterLoopControl(template: String, expected: String) throws {
        let result = try Template(template).render(["items": .array([.int(1), .int(2)])])
        #expect(result == expected)
    }

    /// Jinja2 keeps assignments in a block body local to the block,
    /// but a namespace attribute that the body sets stays set.
    /// Expected strings were rendered with jinja2 3.1.6.
    @Test(
        "Assignments in a block body stay local to the block",
        arguments: [
            ("{% set blk %}{% set v = 1 %}{% set ns.a = 2 %}{% endset %}{{ v is defined }} {{ ns.a }}", "False 2"),
            (
                "{% filter upper %}{% set v = 1 %}{% set ns.a = 3 %}{% endfilter %}"
                    + "{{ v is defined }} {{ ns.a }}",
                "False 3"
            ),
            (
                "{% generation %}{% set v = 1 %}{% set ns.a = 4 %}{% endgeneration %}"
                    + "{{ v is defined }} {{ ns.a }}",
                "False 4"
            ),
            ("{% set v = 5 %}{% filter upper %}{{ v }}{% set v = 6 %}{{ v }}{% endfilter %}{{ v }}", "565"),
            ("{% set x = 'A' %}{% filter upper|replace(x, 'C') %}B{% set x = 'B' %}{% endfilter %}{{ x }}", "CA"),
        ]
    )
    func blockBodyAssignmentsStayLocal(template: String, expected: String) throws {
        let source = "{% set ns = namespace(a=1) %}" + template
        #expect(try Template(source).render([:]) == expected)
    }

    @Test("Filtered for loop skips the else block when an item passes the test")
    func filteredForLoopNoElse() throws {
        let template = try Template("{% for x in items if x > 1 %}{{ x }}{% else %}empty{% endfor %}")
        let result = try template.render(["items": .array([.int(1), .int(2), .int(3)])])
        #expect(result == "23")
    }

    @Test(
        "Filtered for loop computes loop variables for every kind of iterable",
        arguments: [
            (
                "{% for k, v in items if v %}{{ k }}{{ loop.index }}/{{ loop.length }}{{ '!' if loop.last }}{% endfor %}",
                Value.array([
                    .array([.string("a"), .int(1)]),
                    .array([.string("b"), .int(0)]),
                    .array([.string("c"), .int(2)]),
                    .array([.string("d"), .int(0)]),
                ])
            ),
            (
                "{% for k in items if items[k] %}{{ k }}{{ loop.index }}/{{ loop.length }}{{ '!' if loop.last }}{% endfor %}",
                Value.object(["a": .int(1), "b": .int(0), "c": .int(2), "d": .int(0)])
            ),
            (
                "{% for k, v in items.items() if v %}{{ k }}{{ loop.index }}/{{ loop.length }}{{ '!' if loop.last }}{% endfor %}",
                Value.object(["a": .int(1), "b": .int(0), "c": .int(2), "d": .int(0)])
            ),
            (
                "{% for k in items if k != '-' %}{{ k }}{{ loop.index }}/{{ loop.length }}{{ '!' if loop.last }}{% endfor %}",
                Value.string("a-c-")
            ),
        ]
    )
    func filteredForLoopVariablesForEachIterable(source: String, items: Value) throws {
        let template = try Template(source)
        let result = try template.render(["items": items])
        #expect(result == "a1/2c2/2!")
    }

    @Test("Filtered for loop sets loop.last on the last item that passes the test")
    func filteredForLoopLastSeparator() throws {
        // Mistral-7B-Instruct-v0.3 skips a tool's "return" key this way;
        // a separator after the last item produces malformed JSON.
        let template = try Template(
            "{% for k in obj if k != 'return' %}\"{{ k }}\"{% if not loop.last %}, {% endif %}{% endfor %}"
        )
        let result = try template.render([
            "obj": .object(["a": .int(1), "b": .int(2), "return": .int(3)])
        ])
        #expect(result == "\"a\", \"b\"")
    }

    @Test("Filtered for loop test sees the enclosing loop's loop variable")
    func filteredForLoopTestOuterLoop() throws {
        let template = try Template(
            "{% for o in [1, 2] %}{% for x in items if loop.index == 1 %}{{ x }}{% endfor %};{% endfor %}"
        )
        let result = try template.render(["items": .array([.int(10), .int(20), .int(30)])])
        #expect(result == "102030;;")
    }

    @Test("Filtered for loop test doesn't see its own loop variable")
    func filteredForLoopTestOwnLoopUndefined() throws {
        let template = try Template("{% for x in items if loop is defined %}{{ x }}{% endfor %}")
        let result = try template.render(["items": .array([.int(1), .int(2)])])
        #expect(result == "")
    }

    @Test("Filtered for loop test doesn't see assignments in the loop body")
    func filteredForLoopTestIgnoresBodyAssignments() throws {
        let template = try Template(
            "{% set y = 0 %}{% for x in items if x != y %}{% set y = x %}{{ x }}{% endfor %}"
        )
        let result = try template.render(["items": .array([.int(0), .int(1), .int(1), .int(2)])])
        #expect(result == "112")
    }

    @Test("Filtered for loop with continue keeps the filtered loop.index")
    func filteredForLoopContinue() throws {
        let template = try Template(
            "{% for x in items if x > 1 %}{% if x == 3 %}{% continue %}{% endif %}{{ x }}{{ loop.index }}{% endfor %}"
        )
        let result = try template.render([
            "items": .array([.int(1), .int(2), .int(3), .int(1), .int(4)])
        ])
        #expect(result == "2143")
    }

    @Test("Filtered for loop computes loop variables that don't need later items")
    func filteredForLoopVariablesWithoutLaterItems() throws {
        let template = try Template(
            "{% for x in items if x > 1 %}{{ loop.index }}{{ loop.index0 }}{{ 'F' if loop.first }}{{ loop.previtem }}{{ loop.cycle('a', 'b') }};{% endfor %}"
        )
        let result = try template.render([
            "items": .array([.int(1), .int(2), .int(3), .int(1), .int(4)])
        ])
        #expect(result == "10Fa;212b;323a;")
    }

    @Test(
        "Filtered for loop tests each item with the state that the body leaves",
        arguments: [
            // The test sees each change that the body makes to the namespace.
            ("{{ x }}", [1, 2, 3, 4], "12"),
            ("{{ x }}{{ loop.index }}", [1, 2, 3, 4], "1122"),
            // `loop.last` in a nested loop is the nested loop's.
            ("{% for y in [0] %}{{ loop.last }}{% endfor %}{{ x }}", [1, 2, 3, 4], "True1True2"),
            ("{{ x }}", [], "empty"),
            // `loop.length` needs every item,
            // so Jinja2 tests them all before the body changes the namespace.
            ("{{ x }}{{ loop.length }}", [1, 2, 3, 4], "14243444"),
        ]
    )
    func filteredForLoopStatefulTest(body: String, items: [Int], expected: String) throws {
        let template = try Template(
            "{% set ns = namespace(n=0) %}{% for x in items if ns.n < 2 %}\(body){% set ns.n = ns.n + 1 %}{% else %}empty{% endfor %}"
        )
        let result = try template.render(["items": .array(items.map { .int($0) })])
        #expect(result == expected)
    }

    // MARK: - Set with body

    @Test("Set block with body")
    func setBlockWithBody() throws {
        let template = try Template("{% set content %}hello world{% endset %}{{ content }}")
        let result = try template.render([:])
        #expect(result == "hello world")
    }

    // MARK: - Filter blocks

    @Test("Filter block")
    func filterBlock() throws {
        let template = try Template("{% filter upper %}hello{% endfilter %}")
        let result = try template.render([:])
        #expect(result == "HELLO")
    }

    // MARK: - Generation blocks

    @Test("Generation block")
    func generationBlock() throws {
        let template = try Template("{% generation %}content{% endgeneration %}")
        let result = try template.render([:])
        #expect(result == "content")
    }

    // MARK: - Unary operations

    @Test("Unary plus on integer")
    func unaryPlusInteger() throws {
        let result = try Interpreter.evaluateUnaryValue(.plus, .int(5))
        #expect(result == .int(5))
    }

    @Test("Unary plus on double")
    func unaryPlusDouble() throws {
        let result = try Interpreter.evaluateUnaryValue(.plus, .double(3.14))
        #expect(result == .double(3.14))
    }

    @Test("Unary plus on non-numeric throws")
    func unaryPlusNonNumeric() throws {
        #expect(throws: JinjaError.self) {
            try Interpreter.evaluateUnaryValue(.plus, .string("hello"))
        }
    }

    @Test("Unary minus on double")
    func unaryMinusDouble() throws {
        let result = try Interpreter.evaluateUnaryValue(.minus, .double(3.14))
        #expect(result == .double(-3.14))
    }

    @Test("Splat operator throws")
    func splatOperatorThrows() throws {
        #expect(throws: JinjaError.self) {
            try Interpreter.evaluateUnaryValue(.splat, .array([.int(1)]))
        }
    }

    // MARK: - Computed member evaluation

    @Test("Array negative index")
    func arrayNegativeIndex() throws {
        let result = try Interpreter.evaluateComputedMember(
            .array([.int(1), .int(2), .int(3)]),
            .int(-1)
        )
        #expect(result == .int(3))
    }

    @Test("String index")
    func stringIndex() throws {
        let result = try Interpreter.evaluateComputedMember(.string("hello"), .int(1))
        #expect(result == .string("e"))
    }

    @Test("Array out of bounds")
    func arrayOutOfBounds() throws {
        let result = try Interpreter.evaluateComputedMember(.array([.int(1)]), .int(5))
        #expect(result == .undefined)
    }

    @Test("String out of bounds")
    func stringOutOfBounds() throws {
        let result = try Interpreter.evaluateComputedMember(.string("hi"), .int(5))
        #expect(result == .undefined)
    }

    @Test("Computed member default case")
    func computedMemberDefault() throws {
        let result = try Interpreter.evaluateComputedMember(.int(42), .int(0))
        #expect(result == .undefined)
    }

    // MARK: - Slice evaluation

    @Test("Array slice with step")
    func arraySliceWithStep() throws {
        let template = try Template("{{ items[::2] }}")
        let result = try template.render([
            "items": .array([.int(0), .int(1), .int(2), .int(3), .int(4)])
        ])
        #expect(result == "[0, 2, 4]")
    }

    @Test("Array slice with negative indices")
    func arraySliceWithNegativeIndices() throws {
        let template = try Template("{{ items[-3:-1] }}")
        let result = try template.render([
            "items": .array([.int(0), .int(1), .int(2), .int(3), .int(4)])
        ])
        #expect(result == "[2, 3]")
    }

    @Test("Slice step=0 throws")
    func sliceStepZero() throws {
        let template = try Template("{{ items[::0] }}")
        #expect(throws: JinjaError.self) {
            try template.render(["items": .array([.int(1)])])
        }
    }

    @Test("String slicing")
    func stringSlicing() throws {
        let template = try Template("{{ s[1:4] }}")
        let result = try template.render(["s": .string("hello")])
        #expect(result == "ell")
    }

    // MARK: - Evaluate test

    @Test("Unknown test throws")
    func unknownTestThrows() throws {
        #expect(throws: JinjaError.self) {
            try Interpreter.evaluateTest("nonexistent_test", [.int(1)], env: Environment())
        }
    }

    @Test("Env-provided test")
    func envProvidedTest() throws {
        let env = Environment()
        env["custom_test"] = .function { args, _, _ in
            .boolean(args.first == .int(42))
        }
        let result = try Interpreter.evaluateTest("custom_test", [.int(42)], env: env)
        #expect(result == true)
    }

    // MARK: - Evaluate filter

    @Test("Unknown filter throws")
    func unknownFilterThrows() throws {
        #expect(throws: JinjaError.self) {
            try Interpreter.evaluateFilter("nonexistent_filter", [.string("x")], kwargs: [:], env: Environment())
        }
    }

    @Test("Env-provided filter")
    func envProvidedFilter() throws {
        let env = Environment()
        env["custom_filter"] = .function { args, _, _ in
            if case let .string(s) = args.first {
                return .string(s + "!")
            }
            return .null
        }
        let result = try Interpreter.evaluateFilter("custom_filter", [.string("hi")], kwargs: [:], env: env)
        #expect(result == .string("hi!"))
    }

    // MARK: - Assignment

    @Test("Tuple assignment")
    func tupleAssignment() throws {
        let template = try Template("{% set a, b = [1, 2] %}{{ a }}-{{ b }}")
        let result = try template.render([:])
        #expect(result == "1-2")
    }

    @Test("Computed member assignment")
    func computedMemberAssignment() throws {
        let template = try Template("{% set ns = namespace(x=1) %}{% set ns['x'] = 2 %}{{ ns.x }}")
        let result = try template.render([:])
        #expect(result == "2")
    }

    @Test("Member assignment")
    func memberAssignment() throws {
        let template = try Template("{% set ns = namespace(x=1) %}{% set ns.x = 42 %}{{ ns.x }}")
        let result = try template.render([:])
        #expect(result == "42")
    }

    @Test("Namespace mutation in macro loop")
    func namespaceMutationInMacroLoop() throws {
        let template = try Template(
            """
            {%- macro fmt(items) -%}
              {%- set ns = namespace(found_first=false) -%}
              {%- for k in items -%}
                {%- if ns.found_first %},{% endif -%}
                {%- set ns.found_first = true -%}{{ k }}
              {%- endfor -%}
            {%- endmacro -%}
            {{ fmt(['a', 'b', 'c']) }}
            """
        )
        let result = try template.render([:])
        #expect(result.trimmingCharacters(in: .whitespacesAndNewlines) == "a,b,c")
    }

    @Test("Invalid assignment target throws")
    func invalidAssignmentTarget() throws {
        #expect(throws: JinjaError.self) {
            try Interpreter.assign(target: .number(3.14), value: .int(1), env: Environment())
        }
    }

    // MARK: - executeStatementWithOutput

    @Test("If statement with truthy condition")
    func ifStatementTruthy() throws {
        let template = try Template("{% if true %}yes{% endif %}")
        let result = try template.render([:])
        #expect(result == "yes")
    }

    @Test("If statement with falsy condition and alternate")
    func ifStatementFalsyAlternate() throws {
        let template = try Template("{% if false %}yes{% else %}no{% endif %}")
        let result = try template.render([:])
        #expect(result == "no")
    }

    @Test("For loop with break")
    func forLoopBreak() throws {
        let template = try Template("{% for i in range(10) %}{% if i == 3 %}{% break %}{% endif %}{{ i }}{% endfor %}")
        let result = try template.render([:])
        #expect(result == "012")
    }

    @Test("For loop with continue")
    func forLoopContinue() throws {
        let template = try Template(
            "{% for i in range(5) %}{% if i == 2 %}{% continue %}{% endif %}{{ i }}{% endfor %}"
        )
        let result = try template.render([:])
        #expect(result == "0134")
    }

    @Test("For loop over non-iterable throws")
    func forLoopNonIterable() throws {
        let template = try Template("{% for x in items %}{{ x }}{% endfor %}")
        #expect(throws: JinjaError.self) {
            try template.render(["items": .int(42)])
        }
    }

    @Test("For loop over none throws")
    func forLoopNone() throws {
        let template = try Template("{% for x in items %}{{ x }}{% endfor %}")
        #expect(throws: JinjaError.self) {
            try template.render(["items": .null])
        }
    }

    @Test("For loop over undefined runs no iterations")
    func forLoopUndefined() throws {
        let template = try Template("[{% for x in missing %}{{ x }}{% endfor %}]")
        let result = try template.render([:])
        #expect(result == "[]")
    }

    @Test("For loop over undefined runs the else block")
    func forLoopUndefinedElse() throws {
        let template = try Template("{% for x in missing %}{{ x }}{% else %}empty{% endfor %}")
        let result = try template.render([:])
        #expect(result == "empty")
    }

    @Test("For loop over undefined attribute runs the else block")
    func forLoopUndefinedAttributeElse() throws {
        let template = try Template(
            "{% for x in m.tool_calls %}{{ x }}{% else %}empty{% endfor %}"
        )
        let result = try template.render(["m": .object(["role": .string("assistant")])])
        #expect(result == "empty")
    }

    @Test("For loop over undefined with tuple unpacking runs the else block")
    func forLoopUndefinedTupleElse() throws {
        let template = try Template("{% for a, b in missing %}{{ a }}{% else %}empty{% endfor %}")
        let result = try template.render([:])
        #expect(result == "empty")
    }

    @Test("For loop over object with break")
    func forLoopObjectBreak() throws {
        let template = try Template("{% for k in obj %}{{ k }}{% break %}{% endfor %}")
        let result = try template.render(["obj": .object(["a": .int(1), "b": .int(2)])])
        #expect(result == "a")
    }

    @Test("For loop over object with continue")
    func forLoopObjectContinue() throws {
        let template = try Template(
            "{% for k in obj %}{% if k == 'a' %}{% continue %}{% endif %}{{ k }}{% endfor %}"
        )
        let result = try template.render(["obj": .object(["a": .int(1), "b": .int(2)])])
        #expect(result == "b")
    }

    @Test("For loop over string with break")
    func forLoopStringBreak() throws {
        let template = try Template(
            "{% for c in s %}{{ c }}{% if c == 'b' %}{% break %}{% endif %}{% endfor %}"
        )
        let result = try template.render(["s": .string("abc")])
        #expect(result == "ab")
    }

    @Test("For loop over string with continue")
    func forLoopStringContinue() throws {
        let template = try Template(
            "{% for c in s %}{% if c == 'b' %}{% continue %}{% endif %}{{ c }}{% endfor %}"
        )
        let result = try template.render(["s": .string("abc")])
        #expect(result == "ac")
    }

    @Test(
        "Loop variables are the same for every kind of iterable",
        arguments: [
            Value.array([.int(1), .int(2), .int(3)]),
            Value.object(["a": .int(1), "b": .int(2), "c": .int(3)]),
            Value.string("abc"),
        ]
    )
    func loopVariablesForEachIterable(items: Value) throws {
        let template = try Template(
            "{% for x in items %}{{ loop.index }}{{ loop.index0 }}{{ loop.length }}{{ loop.revindex }}{{ loop.revindex0 }}{{ 'F' if loop.first }}{{ 'L' if loop.last }}{{ loop.cycle('x', 'y') }};{% endfor %}"
        )
        let result = try template.render(["items": items])
        #expect(result == "10332Fx;21321y;32310Lx;")
    }

    @Test(
        "For loop tuple unpacking throws when an item can't be unpacked",
        arguments: [
            // Items that aren't arrays.
            Value.array([.int(1), .int(2)]),
            Value.array([.object(["k": .string("a")])]),
            Value.string("ab"),
            // Arrays with too few or too many values.
            Value.array([.array([.int(1)]), .array([.int(2)])]),
            Value.array([.array([.int(1), .int(2), .int(3)])]),
        ]
    )
    func forLoopTupleUnpackingMismatchThrows(items: Value) throws {
        let template = try Template("{% for a, b in items %}{{ a }}{{ b }}{% endfor %}")
        #expect(throws: JinjaError.self) {
            try template.render(["items": items])
        }
    }

    @Test("For loop with loop.cycle")
    func forLoopCycle() throws {
        let template = try Template("{% for i in range(4) %}{{ loop.cycle('a', 'b') }}{% endfor %}")
        let result = try template.render([:])
        #expect(result == "abab")
    }

    @Test("For loop variables")
    func forLoopVariables() throws {
        let template = try Template(
            "{% for i in [10, 20, 30] %}{{ loop.index }}-{{ loop.index0 }}-{{ loop.first }}-{{ loop.last }}-{{ loop.length }}-{{ loop.revindex }}-{{ loop.revindex0 }} {% endfor %}"
        )
        let result = try template.render([:])
        #expect(result == "1-0-True-False-3-3-2 2-1-False-False-3-2-1 3-2-False-True-3-1-0 ")
    }

    @Test("Call block with macro")
    func callBlockWithMacro() throws {
        let template = try Template(
            """
            {% macro render_dialog(title) %}<dialog>{{ title }}:{{ caller() }}</dialog>{% endmacro %}{% call render_dialog('Hello') %}World{% endcall %}
            """
        )
        let result = try template.render([:])
        #expect(result == "<dialog>Hello:World</dialog>")
    }

    @Test("Call block with non-callable throws")
    func callBlockNonCallable() throws {
        let template = try Template("{% call x() %}body{% endcall %}")
        #expect(throws: JinjaError.self) {
            try template.render(["x": .int(42)])
        }
    }

    @Test("Filter block with filter name")
    func filterBlockWithName() throws {
        let template = try Template("{% filter lower %}HELLO{% endfilter %}")
        let result = try template.render([:])
        #expect(result == "hello")
    }

    @Test("Set statement with expression value")
    func setStatementExpression() throws {
        let template = try Template("{% set x = 1 + 2 %}{{ x }}")
        let result = try template.render([:])
        #expect(result == "3")
    }

    @Test("Macro with default parameters")
    func macroWithDefaults() throws {
        let template = try Template("{% macro greet(name='World') %}Hello {{ name }}{% endmacro %}{{ greet() }}")
        let result = try template.render([:])
        #expect(result == "Hello World")
    }

    @Test("Macro with keyword arguments")
    func macroWithKwargs() throws {
        let template = try Template(
            "{% macro greet(name, greeting='Hi') %}{{ greeting }} {{ name }}{% endmacro %}{{ greet('Bob', greeting='Hey') }}"
        )
        let result = try template.render([:])
        #expect(result == "Hey Bob")
    }

    @Test("Generation block renders content")
    func generationBlockContent() throws {
        let template = try Template("before{% generation %}inside{% endgeneration %}after")
        let result = try template.render([:])
        #expect(result == "beforeinsideafter")
    }

    @Test("Nested for loops")
    func nestedForLoops() throws {
        let template = try Template(
            "{% for i in [1, 2] %}{% for j in ['a', 'b'] %}{{ i }}{{ j }}{% endfor %}{% endfor %}"
        )
        let result = try template.render([:])
        #expect(result == "1a1b2a2b")
    }

    @Test("For loop tuple unpacking with object items()")
    func forLoopTupleUnpackingObjectItems() throws {
        let template = try Template("{% for k, v in obj.items() %}{{ k }}:{{ v }};{% endfor %}")
        let result = try template.render(["obj": .object(["x": .int(1)])])
        #expect(result == "x:1;")
    }

    @Test("Tuple assignment mismatch throws")
    func tupleAssignmentMismatch() throws {
        let template = try Template("{% set a, b, c = [1, 2] %}{{ a }}")
        #expect(throws: JinjaError.self) {
            try template.render([:])
        }
    }

    @Test("Tuple assignment non-array throws")
    func tupleAssignmentNonArray() throws {
        let template = try Template("{% set a, b = 42 %}{{ a }}")
        #expect(throws: JinjaError.self) {
            try template.render([:])
        }
    }

    // MARK: - Division

    @Test("Division with integers")
    func divisionIntegers() throws {
        let result = try Interpreter.evaluateBinaryValues(.divide, .int(10), .int(3))
        #expect(result == .double(10.0 / 3.0))
    }

    @Test("Division by zero throws error")
    func divisionByZero() throws {
        #expect(throws: JinjaError.self) {
            try Interpreter.evaluateBinaryValues(.divide, .int(10), .int(0))
        }
    }

    @Test("Division with doubles")
    func divisionDoubles() throws {
        let result = try Interpreter.evaluateBinaryValues(.divide, .double(7.5), .double(2.5))
        #expect(result == .double(3.0))
    }

    @Test("Division with mixed types")
    func divisionMixed() throws {
        let result = try Interpreter.evaluateBinaryValues(.divide, .int(10), .double(2.5))
        #expect(result == .double(4.0))
    }

    // MARK: - And / Or

    @Test("And with truthy left returns right")
    func andTruthyLeft() throws {
        let result = try Interpreter.evaluateBinaryValues(.and, .int(1), .string("hello"))
        #expect(result == .string("hello"))
    }

    @Test("And with falsy left returns left")
    func andFalsyLeft() throws {
        let result = try Interpreter.evaluateBinaryValues(.and, .int(0), .string("hello"))
        #expect(result == .int(0))
    }

    @Test("Or with truthy left returns left")
    func orTruthyLeft() throws {
        let result = try Interpreter.evaluateBinaryValues(.or, .int(1), .string("hello"))
        #expect(result == .int(1))
    }

    @Test("Or with falsy left returns right")
    func orFalsyLeft() throws {
        let result = try Interpreter.evaluateBinaryValues(.or, .int(0), .string("hello"))
        #expect(result == .string("hello"))
    }

    @Test("Or with both falsy returns right")
    func orBothFalsy() throws {
        let result = try Interpreter.evaluateBinaryValues(.or, .boolean(false), .int(0))
        #expect(result == .int(0))
    }

    // MARK: - resolveCallArguments

    @Test("resolveCallArguments positional and keyword conflict throws")
    func resolveCallArgumentsConflict() throws {
        #expect(throws: JinjaError.self) {
            try resolveCallArguments(
                args: [.string("value")],
                kwargs: ["name": .string("other")],
                parameters: ["name"],
                defaults: [:]
            )
        }
    }

    @Test("resolveCallArguments unexpected keyword throws")
    func resolveCallArgumentsUnexpectedKeyword() throws {
        #expect(throws: JinjaError.self) {
            try resolveCallArguments(
                args: [],
                kwargs: ["unknown": .string("value")],
                parameters: ["name"],
                defaults: ["name": .string("default")]
            )
        }
    }

    @Test("resolveCallArguments missing required argument throws")
    func resolveCallArgumentsMissingRequired() throws {
        #expect(throws: JinjaError.self) {
            try resolveCallArguments(
                args: [],
                kwargs: [:],
                parameters: ["required_param"],
                defaults: [:]
            )
        }
    }

    @Test("resolveCallArguments applies defaults")
    func resolveCallArgumentsDefaults() throws {
        let result = try resolveCallArguments(
            args: [],
            kwargs: [:],
            parameters: ["name"],
            defaults: ["name": .string("default")]
        )
        #expect(result["name"] == .string("default"))
    }

    @Test("resolveCallArguments positional overrides default")
    func resolveCallArgumentsPositionalOverridesDefault() throws {
        let result = try resolveCallArguments(
            args: [.string("provided")],
            kwargs: [:],
            parameters: ["name"],
            defaults: ["name": .string("default")]
        )
        #expect(result["name"] == .string("provided"))
    }

    @Test("resolveCallArguments rejects extra positional arguments")
    func resolveCallArgumentsExtraPositional() {
        #expect(throws: JinjaError.self) {
            try resolveCallArguments(
                args: [.string("a"), .string("b"), .string("extra")],
                kwargs: [:],
                parameters: ["first", "second"]
            )
        }
    }

    @Test(
        "Templates can't pass arguments that a filter, test, or method doesn't have",
        arguments: [
            "{{ 'a'|upper(1) }}", "{{ 'a'|replace('a', 'b', 1, 2) }}", "{{ 'a'.upper(1) }}",
            "{{ 1 is odd(1) }}", "{{ [1]|select('odd', 1)|list }}", "{{ [1]|tojson(false, 1, none, true, 5) }}",
        ]
    )
    func extraArguments(_ template: String) {
        #expect(throws: JinjaError.self) { try Template(template).render([:]) }
    }

    @Test(
        "Jinja2's own tojson only has an indent argument",
        arguments: ["{{ [1]|tojson(2, 3) }}", "{{ [1]|tojson(ensure_ascii=true) }}", "{{ 1|tojson(sort_keys=true) }}"]
    )
    func jinja2ToJSONArguments(_ template: String) {
        let environment = Environment()
        environment.policies = .jinja2
        #expect(throws: JinjaError.self) { try Template(template).render([:], environment: environment) }
    }
}
