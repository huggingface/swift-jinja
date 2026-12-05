import Testing

@testable import Jinja

@Suite("Template Tests")
struct TemplateTests {
    @Test("Undefined values are iterable")
    func undefinedIsIterable() throws {
        let result = try Template(
            "{{ missing is iterable }}|{{ d.missing is iterable }}|{% if missing is not iterable %}{% for x in 'a' if missing|tojson %}{% endfor %}{% endif %}done"
        ).render(["d": [:]])
        #expect(result == "True|True|done")
    }

    @Test("Block tag names are variable names")
    func blockTagNamesAsVariables() throws {
        // Qwen4's chat template loops over tool calls as `call`.
        let result = try Template(
            "{% for call in calls %}{% if call is mapping and call.get('id') %}{{ call.id }}{% endif %}{% endfor %}|{% set filter = 1 %}{{ filter + 1 }}|{{ {'macro': 2}.macro }}"
        ).render(["calls": [["id": "a"], "x", ["id": "b"]]])
        #expect(result == "ab|2|2")
    }

    @Test("The reject filter treats true as odd")
    func rejectOddBoolean() throws {
        let result = try Template(
            "{{ l1|reject('odd')|list if li|min is divisibleby 2 else 0 }}|{{ [true, false, 3]|select('even')|list }}"
        ).render(["l1": [true], "li": [3, 42, 2]])
        #expect(result == "[]|[False]")
    }

    @Test("Fuzz cases for striptags and indent match Jinja2")
    func striptagsAndIndentFuzzCases() throws {
        let striptags = try Template(#"{{- "<b>&amp;</b>"|striptags }}"#).render([:])
        #expect(striptags == "&")
        let indent = try Template("{{ bos_token|indent(4, first=true, blank=false) -}}x")
            .render(["bos_token": ""])
        #expect(indent == "    x")
    }

    @Test("Booleans are the dictionary keys and indices 0 and 1")
    func booleanKeys() throws {
        let result = try Template(
            "{{ true in {1: 'a'} }}|{{ false in {0: 'a'} }}|{{ true is in({1: 'a'}) }}|{{ 2 in {1: 'a'} }}|{{ {1: 'a'}[true] }}|{{ {0: 'a'}[false] }}|{{ {1: 'a'}.get(true) }}|{{ {'1': 'a'}[true] }}|{{ [10, 20][true] }}|{{ 'ab'[true] }}"
        ).render([:])
        #expect(result == "True|True|True|False|a|a|a||20|b")
    }

    @Test("Chained comparisons compare adjacent operands")
    func chainedComparisons() throws {
        let result = try Template(
            "{{ 1 < 2 < 3 }}|{{ 3 > 2 > 1 }}|{{ 1 < 2 == true }}|{{ 1 < 3 > 2 }}|{{ 2 > 1 < 0 }}|{{ 1 == 1 in [1] }}|{{ 'x' == 'a,b'.split(',') != 100.0 }}"
        ).render([:])
        #expect(result == "True|True|False|True|False|True|False")
    }

    @Test("Chained comparisons stop at the first false comparison")
    func chainedComparisonShortCircuit() throws {
        let result = try Template(
            "{% for k in {'': ''} if '' == 'a' in 0 %}{{ k }}{% endfor %}done"
        ).render([:])
        #expect(result == "done")
    }

    @Test("Chained comparisons evaluate each operand once")
    func chainedComparisonEvaluatesOnce() throws {
        let result = try Template(
            "{% set c = cycler(1, 2, 3) %}{{ 0 < c.next() < 2 }}|{{ c.next() }}"
        ).render([:])
        #expect(result == "True|2")
    }

    @Test("Numeric filters treat booleans as 0 and 1")
    func booleanNumericFilters() throws {
        let result = try Template(
            "{{ true|float }}|{{ true|abs }}|{{ [true, true, 1]|sum }}|{{ [true, 2]|max }}|{{ [false, 0.5]|min }}|{{ [true, 0, 2]|sort }}|{{ true|filesizeformat }}|{{ false < 1 }}"
        ).render([:])
        #expect(result == "1.0|1|3|2|False|[0, True, 2]|1 Byte|True")
    }

    @Test("Booleans equal the numbers 0 and 1")
    func booleanNumericEquality() throws {
        let result = try Template(
            "{{ 0 == false }}|{{ 1 != true }}|{{ 1.0 == true }}|{{ 0 is ne(false) }}|{{ 2 == true }}|{{ true in [1] }}|{{ [1, 0] == [true, false] }}"
        ).render([:])
        #expect(result == "True|False|True|False|False|True|True")
    }

    @Test("Booleans are numbers but not integers")
    func booleanNumberTest() throws {
        let result = try Template(
            "{{ (1 > 0) is number }}|{{ true is integer }}|{{ [true, 1, \"a\"]|select(\"number\")|list }}"
        ).render([:])
        #expect(result == "True|False|[True, 1]")
    }

    @Test("Undefined values are callable")
    func undefinedCallable() throws {
        let result = try Template(
            "{{ missing is callable }}|{{ ''.name is callable }}|{{ none is callable }}"
        ).render([:])
        #expect(result == "True|True|False")
    }

    @Test("Integer filter truncates floating-point strings")
    func floatStringIntegerFilter() throws {
        let result = try Template("{{ [10, '3.5'|int, 10, 10]|sum }}").render([:])
        #expect(result == "33")
    }

    @Test("Integer filter rejects signed hexadecimal floats")
    func signedHexadecimalIntegerFilter() throws {
        let result = try Template("{{ '-0x1p2'|int(7) }}|{{ '+0x1p2'|int(7) }}|{{ '1_0.5'|int(7) }}").render([:])
        #expect(result == "7|7|10")
    }

    @Test("Integer filter keeps zero-width spaces, which Python doesn't strip")
    func zeroWidthSpaceIntegerFilter() throws {
        let result = try Template("{{ v|int(7) }}|{{ w|int(7) }}")
            .render(["v": "\u{200B}2.5\u{200B}", "w": "\u{200B}2"])
        #expect(result == "7|7")
    }

    @Test("Membership preserves shared array storage")
    func aliasedArrayMembership() throws {
        let function = try Template("{% set a = [range] %}{{ a in [a] }}").render([:])
        #expect(function == "True")
        let nan = try Template("{% set a = [n] %}{{ a in [a] }}")
            .render(["n": .double(.nan)])
        #expect(nan == "True")
    }

    @Test("Integer filter converts booleans directly and through map")
    func booleanIntegerFilter() throws {
        let result = try Template(
            "{{ true|int }}|{{ false|int }}|{{ true|int(7) }}|{{ false|int(7) }}|{{ [true, false]|map(\"int\")|list }}"
        ).render([:])
        #expect(result == "1|0|1|0|[1, 0]")
    }

    @Test("Membership compares integer and floating-point values")
    func numericMembership() throws {
        let result = try Template(
            "{{ 0 in values }}|{{ 0 not in values }}|{{ 1.0 in [1] }}|{{ [0] in [[0.0]] }}"
        ).render(["values": [-0.0]])
        #expect(result == "True|False|True|True")
    }

    @Test("Numeric membership preserves large integer precision")
    func largeIntegerMembership() throws {
        let result = try Template(
            "{{ 9007199254740993 in [9007199254740992.0] }}|{{ 9007199254740992.0 in [9007199254740993] }}"
        ).render([:])
        #expect(result == "False|False")
    }

    @Test("Dictionaries and undefined values are sequences")
    func dictionarySequence() throws {
        let result = try Template(
            "{{ {} is sequence }}|{{ {} is not sequence }}|{{ missing is sequence }}|{{ 0 is sequence }}"
        ).render([:])
        #expect(result == "True|False|True|False")
    }

    @Test("Empty template")
    func emptyTemplate() throws {
        let string = ""
        let context: Context = [:]

        let tokens = try Lexer.tokenize(string)
        #expect(tokens == [Token(kind: .eof, value: "", position: 0)])

        let nodes = try Parser.parse(tokens)
        #expect(nodes == [])

        let rendered = try Template(string).render(context)
        #expect(rendered == "")
    }

    @Test("Invalid template")
    func invalidTemplate() throws {
        let string = "{{"
        let context: Context = [:]

        let tokens = try Lexer.tokenize(string)
        #expect(
            tokens == [
                Token(kind: .openExpression, value: "{{", position: 0),
                Token(kind: .eof, value: "", position: 2),
            ]
        )

        #expect(throws: JinjaError.self) {
            try Parser.parse(tokens)
        }

        #expect(throws: JinjaError.self) {
            try Template(string).render(context)
        }
    }

    @Test("No template")
    func noTemplate() throws {
        let string = #"Hello, world!"#
        let context: Context = [:]

        // Check result of lexer
        let tokens = try Lexer.tokenize(string)
        #expect(
            tokens == [
                Token(kind: .text, value: "Hello, world!", position: 0),
                Token(kind: .eof, value: "", position: 13),
            ]
        )

        // Check result of parser
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .text("Hello, world!")
            ]
        )

        // Check result of template initialized with string
        let rendered = try Template(string).render(context)
        #expect(rendered == "Hello, world!")

        // Check result of template initialized with nodes
        #expect(try rendered == Template(nodes: nodes).render(context))
    }

    @Test("Literal closing braces in text are not close-expression delimiters")
    func literalClosingBracesInText() throws {
        // https://github.com/huggingface/swift-jinja/issues/63
        let string = #"{"parameters": {}}"#
        let context: Context = [:]

        let tokens = try Lexer.tokenize(string)
        #expect(
            tokens == [
                Token(kind: .text, value: #"{"parameters": {}}"#, position: 0),
                Token(kind: .eof, value: "", position: 18),
            ]
        )

        let nodes = try Parser.parse(tokens)
        #expect(nodes == [.text(#"{"parameters": {}}"#)])

        let rendered = try Template(string).render(context)
        #expect(rendered == #"{"parameters": {}}"#)
    }

    @Test("Text nodes")
    func textNodes() throws {
        let string = #"0{{ 'A' }}1{{ 'B' }}{{ 'C' }}2{{ 'D' }}3"#
        let context: Context = [:]

        // Check result of lexer
        let tokens = try Lexer.tokenize(string)
        #expect(
            tokens == [
                Token(kind: .text, value: "0", position: 0),
                Token(kind: .openExpression, value: "{{", position: 1),
                Token(kind: .string, value: "A", position: 4),
                Token(kind: .closeExpression, value: "}}", position: 8),
                Token(kind: .text, value: "1", position: 10),
                Token(kind: .openExpression, value: "{{", position: 11),
                Token(kind: .string, value: "B", position: 14),
                Token(kind: .closeExpression, value: "}}", position: 18),
                Token(kind: .openExpression, value: "{{", position: 20),
                Token(kind: .string, value: "C", position: 23),
                Token(kind: .closeExpression, value: "}}", position: 27),
                Token(kind: .text, value: "2", position: 29),
                Token(kind: .openExpression, value: "{{", position: 30),
                Token(kind: .string, value: "D", position: 33),
                Token(kind: .closeExpression, value: "}}", position: 37),
                Token(kind: .text, value: "3", position: 39),
                Token(kind: .eof, value: "", position: 40),
            ]
        )

        // Check result of parser
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .text("0"),
                .expression(.string("A")),
                .text("1"),
                .expression(.string("B")),
                .expression(.string("C")),
                .text("2"),
                .expression(.string("D")),
                .text("3"),
            ]
        )

        // Check result of template initialized with string
        let rendered = try Template(string).render(context)
        #expect(rendered == "0A1BC2D3")

        // Check result of template initialized with nodes
        #expect(try rendered == Template(nodes: nodes).render(context))
    }

    @Test("Boolean literals")
    func booleanLiterals() throws {
        let string = #"|{{ true }}|{{ false }}|{{ True }}|{{ False }}|"#
        let context: Context = [:]

        // Check result of lexer
        let tokens = try Lexer.tokenize(string)
        #expect(
            tokens == [
                Token(kind: .text, value: "|", position: 0),
                Token(kind: .openExpression, value: "{{", position: 1),
                Token(kind: .boolean, value: "true", position: 4),
                Token(kind: .closeExpression, value: "}}", position: 9),
                Token(kind: .text, value: "|", position: 11),
                Token(kind: .openExpression, value: "{{", position: 12),
                Token(kind: .boolean, value: "false", position: 15),
                Token(kind: .closeExpression, value: "}}", position: 21),
                Token(kind: .text, value: "|", position: 23),
                Token(kind: .openExpression, value: "{{", position: 24),
                Token(kind: .boolean, value: "True", position: 27),
                Token(kind: .closeExpression, value: "}}", position: 32),
                Token(kind: .text, value: "|", position: 34),
                Token(kind: .openExpression, value: "{{", position: 35),
                Token(kind: .boolean, value: "False", position: 38),
                Token(kind: .closeExpression, value: "}}", position: 44),
                Token(kind: .text, value: "|", position: 46),
                Token(kind: .eof, value: "", position: 47),
            ]
        )

        // Check result of parser
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .text("|"),
                .expression(.boolean(true)),
                .text("|"),
                .expression(.boolean(false)),
                .text("|"),
                .expression(.boolean(true)),
                .text("|"),
                .expression(.boolean(false)),
                .text("|"),
            ]
        )

        // Check result of template initialized with string
        let rendered = try Template(string).render(context)
        #expect(rendered == "|True|False|True|False|")

        // Check result of template initialized with nodes
        #expect(try rendered == Template(nodes: nodes).render(context))
    }

    // Expected strings were rendered with jinja2 3.1.6.
    @Test(
        "Booleans and none print as Python's str() writes them",
        arguments: [
            ("{{ true }}|{{ false }}|{{ none }}", "True|False|None"),
            ("{{ true|string }}|{{ false|string }}|{{ none|string }}", "True|False|None"),
            ("{{ [true, false, none]|join(', ') }}", "True, False, None"),
            ("{{ items|join(',', attribute='v') }}", "True,None"),
            ("{{ 'x' ~ true ~ false ~ none }}", "xTrueFalseNone"),
            ("{{ '%s %s %s'|format(true, false, none) }}", "True False None"),
            ("{{ value }}|{{ value|default('d') }}|{{ value|default('d', true) }}", "None|None|d"),
            ("{{ value|default('', true)|string|trim }}", ""),
            ("{{ missing }}|{{ missing|string }}", "|"),
            ("{{ 'x' if false }}|{{ ('x' if false) is defined }}", "|False"),
            ("{{ [true, none] }}|{{ {'a': none} }}", "[True, None]|{'a': None}"),
        ]
    )
    func booleansAndNonePrintAsPython(template: String, expected: String) throws {
        let context: Context = [
            "value": .null,
            "items": [["v": true], ["v": .null]],
        ]
        #expect(try Template(template).render(context) == expected)
    }

    @Test("Logical AND operator")
    func logicalAnd() throws {
        let string =
            #"{{ true and true }}{{ true and false }}{{ false and true }}{{ false and false }}"#
        let context: Context = [:]

        // Check result of lexer
        let tokens = try Lexer.tokenize(string)
        #expect(
            tokens == [
                Token(kind: .openExpression, value: "{{", position: 0),
                Token(kind: .boolean, value: "true", position: 3),
                Token(kind: .and, value: "and", position: 8),
                Token(kind: .boolean, value: "true", position: 12),
                Token(kind: .closeExpression, value: "}}", position: 17),
                Token(kind: .openExpression, value: "{{", position: 19),
                Token(kind: .boolean, value: "true", position: 22),
                Token(kind: .and, value: "and", position: 27),
                Token(kind: .boolean, value: "false", position: 31),
                Token(kind: .closeExpression, value: "}}", position: 37),
                Token(kind: .openExpression, value: "{{", position: 39),
                Token(kind: .boolean, value: "false", position: 42),
                Token(kind: .and, value: "and", position: 48),
                Token(kind: .boolean, value: "true", position: 52),
                Token(kind: .closeExpression, value: "}}", position: 57),
                Token(kind: .openExpression, value: "{{", position: 59),
                Token(kind: .boolean, value: "false", position: 62),
                Token(kind: .and, value: "and", position: 68),
                Token(kind: .boolean, value: "false", position: 72),
                Token(kind: .closeExpression, value: "}}", position: 78),
                Token(kind: .eof, value: "", position: 80),
            ]
        )

        // Check result of parser
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .expression(.binary(.and, .boolean(true), .boolean(true))),
                .expression(.binary(.and, .boolean(true), .boolean(false))),
                .expression(.binary(.and, .boolean(false), .boolean(true))),
                .expression(.binary(.and, .boolean(false), .boolean(false))),
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "TrueFalseFalseFalse")
    }

    @Test("Logical OR operator")
    func logicalOr() throws {
        let string =
            #"{{ true or true }}{{ true or false }}{{ false or true }}{{ false or false }}"#
        let context: Context = [:]

        // Check result of lexer
        let tokens = try Lexer.tokenize(string)
        #expect(
            tokens == [
                Token(kind: .openExpression, value: "{{", position: 0),
                Token(kind: .boolean, value: "true", position: 3),
                Token(kind: .or, value: "or", position: 8),
                Token(kind: .boolean, value: "true", position: 11),
                Token(kind: .closeExpression, value: "}}", position: 16),
                Token(kind: .openExpression, value: "{{", position: 18),
                Token(kind: .boolean, value: "true", position: 21),
                Token(kind: .or, value: "or", position: 26),
                Token(kind: .boolean, value: "false", position: 29),
                Token(kind: .closeExpression, value: "}}", position: 35),
                Token(kind: .openExpression, value: "{{", position: 37),
                Token(kind: .boolean, value: "false", position: 40),
                Token(kind: .or, value: "or", position: 46),
                Token(kind: .boolean, value: "true", position: 49),
                Token(kind: .closeExpression, value: "}}", position: 54),
                Token(kind: .openExpression, value: "{{", position: 56),
                Token(kind: .boolean, value: "false", position: 59),
                Token(kind: .or, value: "or", position: 65),
                Token(kind: .boolean, value: "false", position: 68),
                Token(kind: .closeExpression, value: "}}", position: 74),
                Token(kind: .eof, value: "", position: 76),
            ]
        )

        // Check result of parser
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .expression(.binary(.or, .boolean(true), .boolean(true))),
                .expression(.binary(.or, .boolean(true), .boolean(false))),
                .expression(.binary(.or, .boolean(false), .boolean(true))),
                .expression(.binary(.or, .boolean(false), .boolean(false))),
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "TrueTrueTrueFalse")
    }

    @Test("Logical NOT operator")
    func logicalNot() throws {
        let string = #"{{ not true }}{{ not false }}"#
        let context: Context = [:]

        // Check result of lexer
        let tokens = try Lexer.tokenize(string)
        #expect(
            tokens == [
                Token(kind: .openExpression, value: "{{", position: 0),
                Token(kind: .not, value: "not", position: 3),
                Token(kind: .boolean, value: "true", position: 7),
                Token(kind: .closeExpression, value: "}}", position: 12),
                Token(kind: .openExpression, value: "{{", position: 14),
                Token(kind: .not, value: "not", position: 17),
                Token(kind: .boolean, value: "false", position: 21),
                Token(kind: .closeExpression, value: "}}", position: 27),
                Token(kind: .eof, value: "", position: 29),
            ]
        )

        // Check result of parser
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .expression(.unary(.not, .boolean(true))),
                .expression(.unary(.not, .boolean(false))),
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "FalseTrue")
    }

    @Test("Logical NOT NOT operator")
    func logicalNotNot() throws {
        let string = #"{{ not not true }}{{ not not false }}"#
        let context: Context = [:]

        // Check result of parser
        let tokens = try Lexer.tokenize(string)
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .expression(.unary(.not, .unary(.not, .boolean(true)))),
                .expression(.unary(.not, .unary(.not, .boolean(false)))),
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "TrueFalse")
    }

    @Test("Logical AND OR combination")
    func logicalAndOr() throws {
        let string =
            #"{{ true and true or false }}{{ true and false or true }}{{ false and true or true }}{{ false and false or true }}{{ false and false or false }}"#
        let context: Context = [:]

        // Check result of parser
        let tokens = try Lexer.tokenize(string)
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .expression(
                    .binary(.or, .binary(.and, .boolean(true), .boolean(true)), .boolean(false))
                ),
                .expression(
                    .binary(.or, .binary(.and, .boolean(true), .boolean(false)), .boolean(true))
                ),
                .expression(
                    .binary(.or, .binary(.and, .boolean(false), .boolean(true)), .boolean(true))
                ),
                .expression(
                    .binary(.or, .binary(.and, .boolean(false), .boolean(false)), .boolean(true))
                ),
                .expression(
                    .binary(.or, .binary(.and, .boolean(false), .boolean(false)), .boolean(false))
                ),
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "TrueTrueTrueTrueFalse")
    }

    @Test("Logical AND NOT combination")
    func logicalAndNot() throws {
        let string =
            #"{{ true and not true }}{{ true and not false }}{{ false and not true }}{{ false and not false }}"#
        let context: Context = [:]

        // Check result of parser
        let tokens = try Lexer.tokenize(string)
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .expression(.binary(.and, .boolean(true), .unary(.not, .boolean(true)))),
                .expression(.binary(.and, .boolean(true), .unary(.not, .boolean(false)))),
                .expression(.binary(.and, .boolean(false), .unary(.not, .boolean(true)))),
                .expression(.binary(.and, .boolean(false), .unary(.not, .boolean(false)))),
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "FalseTrueFalseFalse")
    }

    @Test("Logical OR NOT combination")
    func logicalOrNot() throws {
        let string =
            #"{{ true or not true }}{{ true or not false }}{{ false or not true }}{{ false or not false }}"#
        let context: Context = [:]

        // Check result of parser
        let tokens = try Lexer.tokenize(string)
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .expression(.binary(.or, .boolean(true), .unary(.not, .boolean(true)))),
                .expression(.binary(.or, .boolean(true), .unary(.not, .boolean(false)))),
                .expression(.binary(.or, .boolean(false), .unary(.not, .boolean(true)))),
                .expression(.binary(.or, .boolean(false), .unary(.not, .boolean(false)))),
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "TrueTrueFalseTrue")
    }

    @Test("Logical combined with comparison")
    func logicalCombined() throws {
        let string = #"{{ 1 == 2 and 2 == 2 }}{{ 1 == 2 or 2 == 2 }}"#
        let context: Context = [:]

        // Check result of parser
        let tokens = try Lexer.tokenize(string)
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .expression(
                    .binary(
                        .and,
                        .binary(.equal, .integer(1), .integer(2)),
                        .binary(.equal, .integer(2), .integer(2))
                    )
                ),
                .expression(
                    .binary(
                        .or,
                        .binary(.equal, .integer(1), .integer(2)),
                        .binary(.equal, .integer(2), .integer(2))
                    )
                ),
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "FalseTrue")
    }

    @Test("If statement only")
    func ifOnly() throws {
        let string = #"{% if 1 == 1 %}{{ 'A' }}{% endif %}{{ 'B' }}"#
        let context: Context = [:]

        // Check result of lexer
        let tokens = try Lexer.tokenize(string)
        #expect(
            tokens == [
                Token(kind: .openStatement, value: "{%", position: 0),
                Token(kind: .if, value: "if", position: 3),
                Token(kind: .number, value: "1", position: 6),
                Token(kind: .equal, value: "==", position: 8),
                Token(kind: .number, value: "1", position: 11),
                Token(kind: .closeStatement, value: "%}", position: 13),
                Token(kind: .openExpression, value: "{{", position: 15),
                Token(kind: .string, value: "A", position: 18),
                Token(kind: .closeExpression, value: "}}", position: 22),
                Token(kind: .openStatement, value: "{%", position: 24),
                Token(kind: .endif, value: "endif", position: 27),
                Token(kind: .closeStatement, value: "%}", position: 33),
                Token(kind: .openExpression, value: "{{", position: 35),
                Token(kind: .string, value: "B", position: 38),
                Token(kind: .closeExpression, value: "}}", position: 42),
                Token(kind: .eof, value: "", position: 44),
            ]
        )

        // Check result of parser
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .statement(
                    .if(.binary(.equal, .integer(1), .integer(1)), [.expression(.string("A"))], [])
                ),
                .expression(.string("B")),
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "AB")
    }

    @Test("If else statement")
    func ifElseOnly() throws {
        let string = #"{% if 1 == 2 %}{{ 'A' }}{% else %}{{ 'B' }}{% endif %}{{ 'C' }}"#
        let context: Context = [:]

        // Check result of parser
        let tokens = try Lexer.tokenize(string)
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .statement(
                    .if(
                        .binary(.equal, .integer(1), .integer(2)),
                        [.expression(.string("A"))],
                        [.expression(.string("B"))]
                    )
                ),
                .expression(.string("C")),
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "BC")
    }

    @Test("If elif else statement")
    func ifElifElse() throws {
        let string =
            #"{% if 1 == 2 %}{{ 'A' }}{{ 'B' }}{{ 'C' }}{% elif 1 == 2 %}{{ 'D' }}{% elif 1 == 3 %}{{ 'E' }}{{ 'F' }}{% else %}{{ 'G' }}{{ 'H' }}{{ 'I' }}{% endif %}{{ 'J' }}"#
        let context: Context = [:]

        // Check result of parser
        let tokens = try Lexer.tokenize(string)
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .statement(
                    .if(
                        .binary(.equal, .integer(1), .integer(2)),
                        [
                            .expression(.string("A")), .expression(.string("B")),
                            .expression(.string("C")),
                        ],
                        [
                            .statement(
                                .if(
                                    .binary(.equal, .integer(1), .integer(2)),
                                    [.expression(.string("D"))],
                                    [
                                        .statement(
                                            .if(
                                                .binary(.equal, .integer(1), .integer(3)),
                                                [
                                                    .expression(.string("E")),
                                                    .expression(.string("F")),
                                                ],
                                                [
                                                    .expression(.string("G")),
                                                    .expression(.string("H")),
                                                    .expression(.string("I")),
                                                ]
                                            )
                                        )
                                    ]
                                )
                            )
                        ]
                    )
                ),
                .expression(.string("J")),
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "GHIJ")
    }

    @Test("Nested statements")
    func nestedStatements() throws {
        let string =
            #"{% set a = 0 %}{% set b = 0 %}{% set c = 0 %}{% set d = 0 %}{% if 1 == 1 %}{% set a = 2 %}{% set b = 3 %}{% elif 1 == 2 %}{% set c = 4 %}{% else %}{% set d = 5 %}{% endif %}{{ a }}{{ b }}{{ c }}{{ d }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "2300")
    }

    @Test("For loop")
    func forLoop() throws {
        let string = #"{% for message in messages %}{{ message['content'] }}{% endfor %}"#
        let context: Context = [
            "messages": [
                ["role": "user", "content": "A"],
                ["role": "assistant", "content": "B"],
                ["role": "user", "content": "C"],
            ]
        ]

        // Check result of parser
        let tokens = try Lexer.tokenize(string)
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .statement(
                    .for(
                        .single("message"),
                        .identifier("messages"),
                        [
                            .expression(
                                .member(.identifier("message"), .string("content"), computed: true)
                            )
                        ],
                        [],
                        test: nil
                    )
                )
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "ABC")
    }

    @Test("For loop unpacking")
    func forLoopUnpacking() throws {
        let string = #"|{% for x, y in [ [1, 2], [3, 4] ] %}|{{ x + ' ' + y }}|{% endfor %}|"#
        let context: Context = [:]

        // Check result of parser
        let tokens = try Lexer.tokenize(string)
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .text("|"),
                .statement(
                    .for(
                        .tuple(["x", "y"]),
                        .array([
                            .array([.integer(1), .integer(2)]), .array([.integer(3), .integer(4)]),
                        ]),
                        [
                            .text("|"),
                            .expression(
                                .binary(
                                    .add,
                                    .binary(.add, .identifier("x"), .string(" ")),
                                    .identifier("y")
                                )
                            ), .text("|"),
                        ],
                        [],
                        test: nil
                    )
                ),
                .text("|"),
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "||1 2||3 4||")
    }

    @Test("For loop with else")
    func forLoopDefault() throws {
        let string = #"{% for x in [] %}{{ 'A' }}{% else %}{{'B'}}{% endfor %}"#
        let context: Context = [:]

        // Check result of parser
        let tokens = try Lexer.tokenize(string)
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .statement(
                    .for(
                        .single("x"),
                        .array([]),
                        [.expression(.string("A"))],
                        [.expression(.string("B"))],
                        test: nil
                    )
                )
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "B")
    }

    @Test("For loop with if filter")
    func forLoopIfFilter() throws {
        let string = #"{% for x in [1, 2, 3, 4] if x > 2 %}{{ x }}{% endfor %}"#
        let context: Context = [:]

        // Check result of parser
        let tokens = try Lexer.tokenize(string)
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .statement(
                    .for(
                        .single("x"),
                        .array([.integer(1), .integer(2), .integer(3), .integer(4)]),
                        [.expression(.identifier("x"))],
                        [],
                        test: .binary(.greater, .identifier("x"), .integer(2))
                    )
                )
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "34")
    }

    @Test("For loop accepts arbitrary expressions")
    func forLoopIterableAcceptsBinaryPlus() throws {
        let string =
            #"{%- set base = ["a", "b"] -%}{%- for x in base + ["c"] -%}{{- x -}}{%- endfor -%}"#
        let context: Context = [:]
        let rendered = try Template(string).render(context)
        #expect(rendered == "abc")
    }

    @Test("For loop with selectattr")
    func forLoopWithSelectAttr() throws {
        let string =
            #"{% for x in arr | selectattr('value', 'equalto', 'a') %}{{ x['value'] }}{% endfor %}"#
        let context: Context = [
            "arr": [
                ["value": "a"],
                ["value": "b"],
                ["value": "c"],
                ["value": "a"],
            ]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "aa")
    }

    @Test("For loop with break")
    func forLoopBreak() throws {
        let string =
            #"{% for x in [1, 2, 3, 4] %}{% if x == 3 %}{% break %}{% endif %}{{ x }}{% endfor %}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "12")
    }

    @Test("For loop with continue")
    func forLoopContinue() throws {
        let string =
            #"{% for x in [1, 2, 3, 4] %}{% if x == 3 %}{% continue %}{% endif %}{{ x }}{% endfor %}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "124")
    }

    @Test("For loop with objects")
    func forLoopObjects() throws {
        let string = #"{% for x in obj %}{{ x + ':' + obj[x] + ';' }}{% endfor %}"#
        let context: Context = [
            "obj": [
                "a": 1,
                "b": 2,
                "c": 3,
            ]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "a:1;b:2;c:3;")
    }

    @Test("Variable assignment")
    func variables() throws {
        let string = #"{% set x = 'Hello' %}{% set y = 'World' %}{{ x + ' ' + y }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "Hello World")
    }

    @Test("Variable assignment with method call")
    func variableAssignmentWithMethodCall() throws {
        let string = #"{% set x = 'Hello'.split('el')[-1] %}{{ x }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "lo")
    }

    @Test("Variable block assignment")
    func variablesBlock() throws {
        let string = "{% set x %}Hello!\nMultiline/block set!\n{% endset %}{{ x }}"
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "Hello!\nMultiline/block set!\n")
    }

    @Test("Variable unpacking")
    func variablesUnpacking() throws {
        let string =
            #"|{% set x, y = 1, 2 %}{{ x }}{{ y }}|{% set (x, y) = [1, 2] %}{{ x }}{{ y }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|12|12|")
    }

    @Test("Numbers and arithmetic")
    func numbers() throws {
        let string = #"|{{ 5 }}|{{ -5 }}|{{ add(3, -1) }}|{{ (3 - 1) + (a - 5) - (a + 5)}}|"#
        let context: Context = [
            "a": 0,
            "add": .function { (args: [Value], _, _) -> Value in
                guard args.count == 2,
                    case let .int(x) = args[0],
                    case let .int(y) = args[1]
                else {
                    throw JinjaError.runtime("Invalid arguments for add function")
                }
                return .int(x + y)
            },
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|5|-5|2|-8|")
    }

    @Test("Binary expressions")
    func binopExpr() throws {
        let string =
            #"{{ 1 % 2 }}{{ 1 < 2 }}{{ 1 > 2 }}{{ 1 >= 2 }}{{ 2 <= 2 }}{{ 2 == 2 }}{{ 2 != 3 }}{{ 2 + 3 }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "1TrueFalseFalseTrueTrueTrue5")
    }

    @Test("Binary expressions with concatenation")
    func binaryExpressionsWithConcatenation() throws {
        let string = #"{{ 1 ~ "+" ~ 2 ~ "=" ~ 3 ~ " is " ~ true }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "1+2=3 is True")
    }

    @Test("String literals")
    func strings() throws {
        let string = #"{{ 'Bye' }}{{ bos_token + '[INST] ' }}"#
        let context: Context = [
            "bos_token": "<s>"
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "Bye<s>[INST] ")
    }

    @Test("String literals with quotes")
    func stringLiteralsWithQuotes() throws {
        // Test basic double quotes
        let simple1 = #"{{ "test" }}"#
        #expect(try Template(simple1).render([:]) == "test")

        // Test basic single quotes
        let simple2 = #"{{ 'test' }}"#
        #expect(try Template(simple2).render([:]) == "test")

        // Test mixed quotes in concatenation
        let simple3 = #"{{ "a" + 'b' + "c" }}"#
        #expect(try Template(simple3).render([:]) == "abc")

        // Test escaped single quote
        let simple4 = #"{{ '\'' }}"#
        #expect(try Template(simple4).render([:]) == "'")

        // Test escaped double quote
        let simple5 = #"{{ "\"" }}"#
        #expect(try Template(simple5).render([:]) == "\"")
    }

    @Test("String length")
    func stringLength() throws {
        let string = #"|{{ "" | length }}|{{ "a" | length }}|{{ '' | length }}|{{ 'a' | length }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|0|1|0|1|")
    }

    @Test("String literals with template syntax")
    func stringLiteralsWithTemplateSyntax() throws {
        let string = #"|{{ '{{ "hi" }}' }}|{{ '{% if true %}{% endif %}' }}|"#
        let context: Context = [:]

        // Check result of lexer
        let tokens = try Lexer.tokenize(string)
        #expect(
            tokens == [
                Token(kind: .text, value: "|", position: 0),
                Token(kind: .openExpression, value: "{{", position: 1),
                Token(kind: .string, value: "{{ \"hi\" }}", position: 4),
                Token(kind: .closeExpression, value: "}}", position: 17),
                Token(kind: .text, value: "|", position: 19),
                Token(kind: .openExpression, value: "{{", position: 20),
                Token(kind: .string, value: "{% if true %}{% endif %}", position: 23),
                Token(kind: .closeExpression, value: "}}", position: 50),
                Token(kind: .text, value: "|", position: 52),
                Token(kind: .eof, value: "", position: 53),
            ]
        )

        // Check result of parser
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .text("|"),
                .expression(.string("{{ \"hi\" }}")),
                .text("|"),
                .expression(.string("{% if true %}{% endif %}")),
                .text("|"),
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|{{ \"hi\" }}|{% if true %}{% endif %}|")

        // Check result of template initialized with nodes
        #expect(try rendered == Template(nodes: nodes).render(context))
    }

    @Test("String concatenation")
    func stringConcatenation() throws {
        let string = #"{{ 'a' + 'b' 'c' }}"#
        let context: Context = [:]

        // Check result of lexer
        let tokens = try Lexer.tokenize(string)
        #expect(
            tokens == [
                Token(kind: .openExpression, value: "{{", position: 0),
                Token(kind: .string, value: "a", position: 3),
                Token(kind: .plus, value: "+", position: 7),
                Token(kind: .string, value: "b", position: 9),
                Token(kind: .string, value: "c", position: 13),
                Token(kind: .closeExpression, value: "}}", position: 17),
                Token(kind: .eof, value: "", position: 19),
            ]
        )

        // Check result of parser
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .expression(.binary(.add, .string("a"), .string("bc")))
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "abc")
    }

    @Test("Function calls")
    func functions() throws {
        let string = #"{{ func() }}{{ func(apple) }}{{ func(x, 'test', 2, false) }}"#
        let context: Context = [
            "x": 10,
            "apple": "apple",
            "func": .function { (args: [Value], _, _) -> Value in
                return .int(args.count)
            },
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "014")
    }

    @Test("Object properties")
    func properties() throws {
        let string = #"{{ obj.x + obj.y }}{{ obj['x'] + obj.y }}"#
        let context: Context = [
            "obj": [
                "x": 10,
                "y": 20,
            ]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "3030")
    }

    @Test("Object subscripts nested")
    func objectSubscriptsNested() throws {
        let string = #"{{ obj['a']['b']['c'] }}"#
        let context: Context = [
            "obj": [
                "a": [
                    "b": [
                        "c": "ok"
                    ]
                ]
            ]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "ok")
    }

    @Test("Integer attributes")
    func integerAttributes() throws {
        // As in Jinja2, `foo.0` is `foo[0]`.
        let string = #"{{ foo.0.1.type }}"#
        let context: Context = [
            "foo": [["a", ["type": "text"]]]
        ]

        // Check result of lexer
        let tokens = try Lexer.tokenize(string)
        #expect(
            tokens == [
                Token(kind: .openExpression, value: "{{", position: 0),
                Token(kind: .identifier, value: "foo", position: 3),
                Token(kind: .dot, value: ".", position: 6),
                Token(kind: .number, value: "0", position: 7),
                Token(kind: .dot, value: ".", position: 8),
                Token(kind: .number, value: "1", position: 9),
                Token(kind: .dot, value: ".", position: 10),
                Token(kind: .identifier, value: "type", position: 11),
                Token(kind: .closeExpression, value: "}}", position: 16),
                Token(kind: .eof, value: "", position: 18),
            ]
        )

        // Check result of parser
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .expression(
                    .member(
                        .member(
                            .member(.identifier("foo"), .integer(0), computed: true),
                            .integer(1),
                            computed: true
                        ),
                        .identifier("type"),
                        computed: false
                    )
                )
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "text")
        #expect(try rendered == Template(nodes: nodes).render(context))
    }

    @Test("Numbers after a dot have no fraction")
    func numbersAfterDotHaveNoFraction() throws {
        // As in Jinja2, `x.1.5` is `x[1][5]`, and `1.5` elsewhere is a decimal.
        let string = #"{{ x.1.5 + 1.5 }}"#
        let context: Context = [
            "x": [0, [0, 1, 2, 3, 4, 5]]
        ]

        // Check result of lexer
        let tokens = try Lexer.tokenize(string)
        #expect(
            tokens == [
                Token(kind: .openExpression, value: "{{", position: 0),
                Token(kind: .identifier, value: "x", position: 3),
                Token(kind: .dot, value: ".", position: 4),
                Token(kind: .number, value: "1", position: 5),
                Token(kind: .dot, value: ".", position: 6),
                Token(kind: .number, value: "5", position: 7),
                Token(kind: .plus, value: "+", position: 9),
                Token(kind: .number, value: "1.5", position: 11),
                Token(kind: .closeExpression, value: "}}", position: 15),
                Token(kind: .eof, value: "", position: 17),
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "6.5")
    }

    // Expected strings were rendered with jinja2 3.1.6.
    @Test(
        "Integer attributes match Jinja2",
        arguments: [
            ("{{ foo.0 }}", "a"),
            ("{{ foo.1 }}", "b"),
            ("{{ letters.10 }}", "k"),
            ("{{ nested.0.1 }}", "b"),
            ("{{ nested.1.1.name }}", "n"),
            ("{{ messages.0.content.0.type }}", "image"),
            (#"{{ "abc".0 }}{{ "abc".2 }}"#, "ac"),
            ("{{ mixed.0 }}|{{ mixed['0'] }}", "int|str"),
            (#"{% set d = {"0": "str"} %}{{ "undefined" if d.0 is undefined else d.0 }}"#, "undefined"),
            ("[{{ foo.5 }}]", "[]"),
            (#"{{ "undefined" if foo.5 is undefined else foo.5 }}"#, "undefined"),
            ("{{ foo.00 }}", "a"),
            ("{{ foo . 1 }}", "b"),
            ("{{ x + 1.5 }}", "2.5"),
            ("{{ 1.5 + numbers.0.0 }}", "2.5"),
            ("{% for n in numbers.0 %}{{ n }},{% endfor %}", "1,2,3,"),
            ("{% set first = foo.0 %}{{ first }}", "a"),
            ("{{ numbers.0|length }}", "3"),
            ("{{ foo.0|upper }}", "A"),
            (#"{{ "defined" if foo.0 is defined else "undefined" }}"#, "defined"),
            (#"{{ "defined" if foo.0is defined else "undefined" }}"#, "defined"),
            ("{{ foo.0 ~ foo.1 }}", "ab"),
            (#"{{ "equal" if foo.0 == "a" else "not equal" }}"#, "equal"),
            ("{{ nested.0[1] }}", "b"),
            ("{{ nested[0].1 }}", "b"),
            ("{{ handlers.0() }}", "called"),
            ("{{ (foo).1 }}", "b"),
            ("{% if foo.0 %}yes{% endif %}", "yes"),
        ]
    )
    func integerAttributesMatchJinja2(template: String, expected: String) throws {
        let context: Context = [
            "foo": ["a", "b"],
            "letters": ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k"],
            "nested": [["a", "b"], ["c", ["name": "n"]]],
            "messages": [["content": [["type": "image"]]]],
            "numbers": [[1, 2, 3]],
            "mixed": .object([.int(0): "int", .string("0"): "str"]),
            "x": 1,
            "handlers": [.function { _, _, _ in "called" }],
        ]
        #expect(try Template(template).render(context) == expected)
    }

    // Jinja2 raises a TemplateSyntaxError for each of these.
    @Test(
        "Invalid integer attributes",
        arguments: [
            "{{ foo.0abc }}",
            "{{ foo.0 abc }}",
            "{{ foo.0 'x' }}",
            "{{ foo.-1 }}",
            "{{ foo.01 }}",
            "{{ foo.1e2 }}",
            "{{ foo. 1.5 }}",
            "{{ foo.0. }}",
        ]
    )
    func invalidIntegerAttributes(template: String) {
        #expect(throws: JinjaError.self) {
            try Template(template)
        }
    }

    // Jinja2 reads these as `foo[1]`, `foo[10]`, and `foo[99999999999999999999]`,
    // but this package has no hexadecimal, underscore-separated, or arbitrary-precision integers,
    // so these throw instead of reading a different item.
    @Test(
        "Unsupported integer attributes",
        arguments: [
            "{{ foo.0x1 }}",
            "{{ foo.1_0 }}",
            "{{ foo.99999999999999999999 }}",
        ]
    )
    func unsupportedIntegerAttributes(template: String) {
        #expect(throws: JinjaError.self) {
            try Template(template)
        }
    }

    @Test("Object methods")
    func objMethods() throws {
        let string = #"{{ obj.x(x, y) }}{{ ' ' + obj.x() + ' ' }}{{ obj.z[x](x, y) }}"#
        let context: Context = [
            "x": "A",
            "y": "B",
            "obj": [
                "x": .function { (args: [Value], _, _) -> Value in
                    let strings = args.compactMap { value in
                        if case .string(let str) = value { return str }
                        return nil
                    }
                    return .string(strings.joined(separator: ""))
                },
                "z": [
                    "A": .function { (args: [Value], _, _) -> Value in
                        let strings = args.compactMap { value in
                            if case .string(let str) = value { return str }
                            return nil
                        }
                        return .string(strings.joined(separator: "_"))
                    }
                ],
            ],
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "AB  A_B")
    }

    @Test("String methods")
    func stringMethods() throws {
        let string =
            #"{{ '  A  '.strip() }}{% set x = '  B  ' %}{{ x.strip() }}{% set y = ' aBcD ' %}{{ y.upper() }}{{ y.lower() }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "AB ABCD  abcd ")
    }

    @Test("String methods title")
    func stringMethods2() throws {
        let string = #"{{ 'test test'.title() }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "Test Test")
    }

    @Test("String rstrip")
    func rstrip() throws {
        let string = #"{{ "   test it  ".rstrip() }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "   test it")
    }

    @Test("String rstrip with chars")
    func rstripWithChars() throws {
        let string = #"{{ "hello...".rstrip(".") }}"#
        let rendered = try Template(string).render([:])
        #expect(rendered == "hello")
    }

    @Test("String lstrip")
    func lstrip() throws {
        let string = #"{{ "   test it  ".lstrip() }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "test it  ")
    }

    @Test("String lstrip with chars")
    func lstripWithChars() throws {
        let string = #"{{ "///path".lstrip("/") }}"#
        let rendered = try Template(string).render([:])
        #expect(rendered == "path")
    }

    @Test("String strip with chars")
    func stripWithChars() throws {
        // Matches jinja2: chars is a set, so '</answer>' peels the whole suffix.
        let string = #"{{ "xy</answer>".strip('</answer>') }}"#
        let rendered = try Template(string).render([:])
        #expect(rendered == "xy")
    }

    @Test("String split")
    func split() throws {
        let string = #"|{{ "   test it  ".split() | join("|") }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|test|it|")
    }

    @Test("String split with separator")
    func stringSplitWithSeparator() throws {
        let string = #"|{{ "   test it  ".split(" ") | join("|") }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "||||test|it|||")
    }

    @Test("String split with limit")
    func stringSplitWithLimit() throws {
        let string = #"|{{ "   test it  ".split(" ", 4) | join("|") }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "||||test|it  |")
    }

    @Test("String startswith")
    func stringStartswith() throws {
        let string = #"{{ "hello world".startswith("hello") }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "True")
    }

    @Test("String startswith false")
    func stringStartswithFalse() throws {
        let string = #"{{ "hello world".startswith("world") }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "False")
    }

    @Test("String endswith")
    func stringEndswith() throws {
        let string = #"{{ "hello world".endswith("world") }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "True")
    }

    @Test("String endswith false")
    func stringEndswithFalse() throws {
        let string = #"{{ "hello world".endswith("hello") }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "False")
    }

    @Test("String replace")
    func replace() throws {
        let string =
            #"|{{ "test test".replace("test", "TEST") }}|{{ "test test".replace("test", "TEST", 1) }}|{{ "test test".replace("", "_", 2) }}|{{ "abcabc".replace("a", "x", count=1) }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|TEST TEST|TEST test|_t_est test|xbcabc|")
    }

    @Test("String slicing")
    func stringSlicing() throws {
        let string =
            #"|{{ x[0] }}|{{ x[:] }}|{{ x[:3] }}|{{ x[1:4] }}|{{ x[1:-1] }}|{{ x[1::2] }}|{{ x[5::-1] }}|"#
        let context: Context = [
            "x": "0123456789"
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|0|0123456789|012|123|12345678|13579|543210|")
    }

    @Test("Array slicing")
    func arraySlicing() throws {
        let string =
            #"|{{ strings[0] }}|{% for s in strings[:] %}{{ s }}{% endfor %}|{% for s in strings[:3] %}{{ s }}{% endfor %}|{% for s in strings[1:4] %}{{ s }}{% endfor %}|{% for s in strings[1:-1] %}{{ s }}{% endfor %}|{% for s in strings[1::2] %}{{ s }}{% endfor %}|{% for s in strings[5::-1] %}{{ s }}{% endfor %}|"#
        let context: Context = [
            "strings": ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|0|0123456789|012|123|12345678|13579|543210|")
    }

    @Test("Membership operators")
    func membership() throws {
        let string =
            #"|{{ 0 in arr }}|{{ 1 in arr }}|{{ true in arr }}|{{ false in arr }}|{{ 'a' in arr }}|{{ 'b' in arr }}|"#
        let context: Context = [
            "arr": [0, true, "a"]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|True|True|True|True|True|False|")
    }

    @Test("Membership negation with not")
    func membershipNegationWithNot() throws {
        let string =
            #"|{{ not 0 in arr }}|{{ not 1 in arr }}|{{ not true in arr }}|{{ not false in arr }}|{{ not 'a' in arr }}|{{ not 'b' in arr }}|"#
        let context: Context = [
            "arr": [0, true, "a"]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|False|False|False|False|False|True|")
    }

    @Test("Membership negation with not in")
    func membershipNegationWithNotIn() throws {
        let string =
            #"|{{ 0 not in arr }}|{{ 1 not in arr }}|{{ true not in arr }}|{{ false not in arr }}|{{ 'a' not in arr }}|{{ 'b' not in arr }}|"#
        let context: Context = [
            "arr": [0, true, "a"]
        ]

        // Check result of parser
        let tokens = try Lexer.tokenize(string)
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .text("|"),
                .expression(.binary(.notIn, .integer(0), .identifier("arr"))),
                .text("|"),
                .expression(.binary(.notIn, .integer(1), .identifier("arr"))),
                .text("|"),
                .expression(.binary(.notIn, .boolean(true), .identifier("arr"))),
                .text("|"),
                .expression(.binary(.notIn, .boolean(false), .identifier("arr"))),
                .text("|"),
                .expression(.binary(.notIn, .string("a"), .identifier("arr"))),
                .text("|"),
                .expression(.binary(.notIn, .string("b"), .identifier("arr"))),
                .text("|"),
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|False|False|False|False|False|True|")
    }

    @Test("Membership with undefined")
    func membershipUndefined() throws {
        let string =
            #"|{{ x is defined }}|{{ y is defined }}|{{ x in y }}|{{ y in x }}|{{ 1 in y }}|{{ 1 in x }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|False|False|False|False|False|False|")
    }

    @Test("Escaped characters")
    func escapedChars() throws {
        // Start with simpler cases
        let simple1 = "{{ '\\n' }}"
        #expect(try Template(simple1).render([:]) == "\n")

        let simple2 = "{{ '\\t' }}"
        #expect(try Template(simple2).render([:]) == "\t")

        let simple3 = "{{ '\\\\' }}"
        #expect(try Template(simple3).render([:]) == "\\")

        // More complex case
        let string = "{{ '\\n' }}{{ '\\t' }}{{ '\\\\' }}"
        let rendered = try Template(string).render([:])
        #expect(rendered == "\n\t\\")
    }

    @Test("Substring inclusion")
    func substringInclusion() throws {
        let string =
            #"|{{ '' in 'abc' }}|{{ 'a' in 'abc' }}|{{ 'd' in 'abc' }}|{{ 'ab' in 'abc' }}|{{ 'ac' in 'abc' }}|{{ 'abc' in 'abc' }}|{{ 'abcd' in 'abc' }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|True|True|False|True|False|True|False|")
    }

    @Test("Filter operator")
    func filterOperator() throws {
        let string =
            #"{{ arr | length }}{{ 1 + arr | length }}{{ 2 + arr | sort | length }}{{ (arr | sort)[0] }}"#
        let context: Context = [
            "arr": [3, 2, 1]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "3451")
    }

    @Test("Filter operator string transformations")
    func filterOperatorStringTransformations() throws {
        let string =
            #"|{{ 'abc' | length }}|{{ 'aBcD' | upper }}|{{ 'aBcD' | lower }}|{{ 'test test' | capitalize}}|{{ 'test test' | title }}|{{ ' a b ' | trim }}|{{ '  A  B  ' | trim | lower | length }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|3|ABCD|abcd|Test test|Test Test|a b|4|")
    }

    @Test("Filter operator abs")
    func filterOperatorAbs() throws {
        let string = #"|{{ -1 | abs }}|{{ 1 | abs }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|1|1|")
    }

    @Test("Filter operator selectattr")
    func filterOperatorSelectAttr() throws {
        let string = #"{{ items | selectattr('key') | length }}"#
        let context: Context = [
            "items": [
                ["key": "a"],
                ["key": 0],
                ["key": 1],
                [:],
                ["key": false],
            ]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "2")
    }

    @Test("Filter operator selectattr with equalto")
    func filterOperatorSelectAttrWithEqualTo() throws {
        let string = #"{{ messages | selectattr('role', 'equalto', 'system') | length }}"#
        let context: Context = [
            "messages": [
                ["role": "system"],
                ["role": "user"],
                ["role": "assistant"],
            ]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "1")
    }

    @Test("Filter operator tojson")
    func filterOperatorToJson() throws {
        let string =
            #"|{{ obj | tojson }}|{{ "test" | tojson }}|{{ 1 | tojson }}|{{ true | tojson }}|{{ null | tojson }}|{{ [1,2,3] | tojson }}|"#
        let context: Context = [
            "obj": [
                "string": "world",
                "number": 5,
                "boolean": true,
                "null": nil,
                "array": [1, 2, 3],
                "object": ["key": "value"],
            ]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered.contains("\"key\": \"value\""))
        #expect(rendered.contains("\"test\""))
        #expect(rendered.contains("1"))
        #expect(rendered.contains("true"))
        #expect(rendered.contains("null"))
        #expect(rendered.contains("[1, 2, 3]"))
    }

    @Test("Filter statements")
    func filterStatements() throws {
        let string = #"{% filter upper %}text{% endfilter %}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "TEXT")
    }

    @Test("Boolean operations with numbers")
    func booleanNumerical() throws {
        let string =
            #"|{{ 1 and 2 }}|{{ 1 and 0 }}|{{ 0 and 1 }}|{{ 0 and 0 }}|{{ 1 or 2 }}|{{ 1 or 0 }}|{{ 0 or 1 }}|{{ 0 or 0 }}|{{ not 1 }}|{{ not 0 }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|2|0|0|0|1|1|1|0|False|True|")
    }

    @Test("Boolean operations with strings")
    func booleanStrings() throws {
        let string =
            #"|{{ 'a' and 'b' }}|{{ 'a' and '' }}|{{ '' and 'a' }}|{{ '' and '' }}|{{ 'a' or 'b' }}|{{ 'a' or '' }}|{{ '' or 'a' }}|{{ '' or '' }}|{{ not 'a' }}|{{ not '' }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|b||||a|a|a||False|True|")
    }

    @Test("Boolean operations mixed")
    func booleanMixed() throws {
        let string =
            #"|{{ true and 1 }}|{{ true and 0 }}|{{ false and 1 }}|{{ false and 0 }}|{{ true or 1 }}|{{ true or 0 }}|{{ false or 1 }}|{{ false or 0 }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|1|0|False|False|True|True|1|0|")
    }

    @Test("Boolean operations mixed with strings")
    func booleanOperationsMixedWithStrings() throws {
        let string =
            #"|{{ true and '' }}|{{ true and 'a' }}|{{ false or '' }}|{{ false or 'a' }}|{{ '' and true }}|{{ 'a' and true }}|{{ '' or false }}|{{ 'a' or false }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "||a||a||True|False|a|")
    }

    @Test("Boolean operations in if statements")
    func booleanMixedIf() throws {
        let string =
            #"{% if '' %}{{ 'A' }}{% endif %}{% if 'a' %}{{ 'B' }}{% endif %}{% if true and '' %}{{ 'C' }}{% endif %}{% if true and 'a' %}{{ 'D' }}{% endif %}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "BD")
    }

    @Test("Ternary operator")
    func ternaryOperator() throws {
        let string =
            #"|{{ 'a' if true else 'b' }}|{{ 'a' if false else 'b' }}|{{ 'a' if 1 + 1 == 2 else 'b' }}|{{ 'a' if 1 + 1 == 3 or 1 * 2 == 3 else 'b' }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|a|b|a|b|")
    }

    @Test("Ternary operator with length")
    func ternaryOperatorWithLength() throws {
        let string = #"{{ (x if true else []) | length }}"#
        let context: Context = [
            "x": [[:], [:], [:]]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "3")
    }

    @Test("Ternary set")
    func ternarySet() throws {
        let string = #"{% set x = 1 if True else 2 %}{{ x }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "1")
    }

    @Test("Ternary consecutive")
    func ternaryConsecutive() throws {
        let string = #"{% set x = 1 if False else 2 if False else 3 %}{{ x }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "3")
    }

    @Test("Ternary shortcut")
    func ternaryShortcut() throws {
        let string = #"{{ 'foo' if false }}{{ 'bar' if true }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "bar")
    }

    @Test("Array literals")
    func arrayLiterals() throws {
        let string = #"{{ [1, true, 'hello', [1, 2, 3, 4], var] | length }}"#
        let context: Context = [
            "var": true
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "5")
    }

    @Test("Tuple literals")
    func tupleLiterals() throws {
        let string = #"{{ (1, (1, 2)) | length }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "2")
    }

    @Test("Object literals")
    func objectLiterals() throws {
        let string =
            #"{{ { 'key': 'value', 'key2': 'value2', "key3": [1, {'foo': 'bar'} ] }['key'] }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "value")
    }

    @Test("Object literals with integer keys")
    func objectLiteralsWithIntegerKeys() throws {
        let string = #"{% set d = {0: "a", 512: "b"} %}{{ d[512] }}"#
        let rendered = try Template(string).render([:])
        #expect(rendered == "b")
    }

    @Test("Object literals with integer keys sort numerically")
    func objectLiteralsIntegerKeysDictsort() throws {
        let string = #"""
            {%- set budget_reflections = {
                 0:      0,
                 512:    128,
                 1024:   256,
                 2048:   512,
                 4096:   512,
                 8192:   1024,
                 16384:  1024
            } -%}
            {%- set thinking_budget = 1000 -%}
            {%- set ns = namespace(chosen=none) -%}
            {%- for budget, reflection in budget_reflections|dictsort -%}
              {%- if thinking_budget >= budget -%}
                {%- set ns.chosen = reflection -%}
              {%- endif -%}
            {%- endfor -%}
            {{ ns.chosen }}
            """#
        let rendered = try Template(string).render([:])
        #expect(rendered == "128")
    }

    @Test("Integer object keys remain distinct from string keys")
    func integerObjectKeysDistinctFromStrings() throws {
        let string = #"{% set d = {512: "int"} %}{{ d[512] }}|{{ d['512'] is undefined }}"#
        let rendered = try Template(string).render([:])
        #expect(rendered == "int|True")
    }

    @Test("Object literals nested")
    func objectLiteralsNested() throws {
        // Test simple object with minimal spacing
        let simple = #"{{ {'key': 'value'}}}"#
        let simpleRendered = try Template(simple).render([:])
        #expect(simpleRendered.contains("key"))

        // Test nested object
        let nested = #"{{ {'outer': {'inner': 'value'}} }}"#
        let nestedRendered = try Template(nested).render([:])
        #expect(nestedRendered.contains("inner"))

        // Test with member access - this was failing
        let string = #"{{ {'key': {'key': 'value'}}['key']['key'] }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "value")
    }

    // Python prints each element of a list or dict with `repr()`.
    // Expected values are Jinja2 3.1.6 output.
    @Test(
        "Containers print elements with Python repr",
        arguments: [
            ("{{ ['a', 'b'] }}", "['a', 'b']"),
            ("{{ {'a': 'b'} }}", "{'a': 'b'}"),
            ("{{ [true, false, none] }}", "[True, False, None]"),
            ("{{ {'a': true, 'b': none} }}", "{'a': True, 'b': None}"),
            ("{{ [missing] }}", "[Undefined]"),
            ("{{ {'k': missing} }}", "{'k': Undefined}"),
            ("{{ single_quote }}", #"["it's"]"#),
            ("{{ double_quote }}", #"['say "hi"']"#),
            ("{{ both_quotes }}", #"['it\'s "both"']"#),
            ("{{ backslash }}", #"['back\\slash']"#),
            ("{{ control }}", #"['tab\there', 'cr\rlf\n', 'nul\x00', 'bell\x07', 'del\x7f']"#),
            (
                "{{ unicode }}",
                #"['café', '\xa0nbsp', '\x85nel', 'zw\u200bsp', 'ls\u2028', 'emoji 😀', 'rtl\u202e', 'bom\ufeff', 'priv\ue000', 'e\#u{301}', '\U000e0001tag', '\U0010ffff']"#
            ),
            ("{{ keys }}", #"{"it's": 'v', 'k\n': 1}"#),
            ("{{ floats }}", "[1.0, 0.1, 1e+16, 9300000000000000.0, 1e-05, -0.0, 3, nan, inf, -inf]"),
            ("{{ nested }}", "[[['deep']], {'a': {'b': 'c'}}]"),
            ("{{ mixed_keys }}", "{1: 'a', '1': 'b'}"),
            ("{{ message.content }}", "[{'type': 'text', 'text': 'Describe this.'}]"),
            ("{{ items|string }}", "['a', True, None]"),
            ("{{ 'v' ~ items }}", "v['a', True, None]"),
            ("{{ containers|join(', ') }}", "['a'], {'k': 'v'}, s"),
            ("{% macro m() %}{% endmacro %}{{ [m] }}", "[<Macro 'm'>]"),
        ]
    )
    func containersPrintElementsWithPythonRepr(template: String, expected: String) throws {
        let context: Context = [
            "single_quote": ["it's"],
            "double_quote": ["say \"hi\""],
            "both_quotes": ["it's \"both\""],
            "backslash": ["back\\slash"],
            "control": ["tab\there", "cr\rlf\n", "nul\u{0}", "bell\u{7}", "del\u{7f}"],
            "unicode": [
                "café", "\u{a0}nbsp", "\u{85}nel", "zw\u{200b}sp", "ls\u{2028}", "emoji 😀",
                "rtl\u{202e}", "bom\u{feff}", "priv\u{e000}", "e\u{301}", "\u{e0001}tag", "\u{10ffff}",
            ],
            "keys": ["it's": "v", "k\n": 1],
            "floats": [1.0, 0.1, 1e16, 9.3e15, 1e-5, -0.0, 3, .double(.nan), .double(.infinity), .double(-.infinity)],
            "nested": [[["deep"]], ["a": ["b": "c"]]],
            "mixed_keys": .object([.int(1): "a", .string("1"): "b"]),
            "message": ["content": [["type": "text", "text": "Describe this."]]],
            "items": ["a", true, nil],
            "containers": [["a"], ["k": "v"], "s"],
        ]
        #expect(try Template(template).render(context) == expected)
    }

    @Test("Array operators")
    func arrayOperators() throws {
        let string = #"{{ ([1, 2, 3] + [4, 5, 6]) | length }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "6")
    }

    @Test("Object operators")
    func objectOperators() throws {
        let string =
            #"|{{ 'known' in obj }}|{{ 'known' not in obj }}|{{ 'unknown' in obj }}|{{ 'unknown' not in obj }}|"#
        let context: Context = [
            "obj": [
                "known": true
            ]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|True|False|False|True|")
    }

    @Test("Object get method")
    func objectGetMethod() throws {
        let string =
            #"|{{ obj.get('known') }}|{{ obj.get('unknown') is none }}|{{ obj.get('unknown') is defined }}|"#
        let context: Context = [
            "obj": [
                "known": true
            ]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|True|True|True|")
    }

    @Test("Object items method")
    func objectItemsMethod() throws {
        let string = #"|{% for x, y in obj.items() %}|{{ x + ' ' + y }}|{% endfor %}|"#
        let context: Context = [
            "obj": [
                "a": 1,
                "b": 2,
                "c": 3,
            ]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "||a 1||b 2||c 3||")
    }

    @Test("Scope without namespace")
    func scopeWithoutNamespace() throws {
        let string =
            #"{% set found = false %}{% for num in nums %}{% if num == 1 %}{{ 'found=' }}{% set found = true %}{% endif %}{% endfor %}{{ found }}"#
        let context: Context = [
            "nums": [1, 2, 3]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "found=False")
    }

    @Test("Undefined variables")
    func undefinedVariables() throws {
        let string = #"{{ undefined_variable }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "")
    }

    @Test("Undefined access")
    func undefinedAccess() throws {
        let string = #"{{ object.undefined_attribute }}"#
        let context: Context = [
            "object": [:]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "")
    }

    @Test("Null variable")
    func nullVariable() throws {
        let string =
            #"{% if not null_val is defined %}{% set null_val = none %}{% endif %}{% if null_val is not none %}{{ 'fail' }}{% else %}{{ 'pass' }}{% endif %}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "pass")
    }

    @Test("Macros")
    func macros() throws {
        let string =
            #"{% macro hello(name) %}{{ 'Hello ' + name }}{% endmacro %}|{{ hello('Bob') }}|{{ hello('Alice') }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|Hello Bob|Hello Alice|")
    }

    @Test("Macros with default parameters")
    func macrosWithDefaultParameters() throws {
        let string =
            #"{% macro hello(name, suffix='.') %}{{ 'Hello ' + name + suffix }}{% endmacro %}|{{ hello('A') }}|{{ hello('B', '!') }}|{{ hello('C', suffix='?') }}|"#
        let context: Context = [:]

        let tokens = try Lexer.tokenize(string)
        let nodes = try Parser.parse(tokens)
        #expect(
            nodes == [
                .statement(
                    .macro(
                        "hello",
                        ["name", "suffix"],
                        ["suffix": .string(".")],
                        [
                            .expression(
                                .binary(
                                    .add,
                                    .binary(.add, .string("Hello "), .identifier("name")),
                                    .identifier("suffix")
                                )
                            )
                        ]
                    )
                ),
                .text("|"),
                .expression(.call(.identifier("hello"), [.string("A")], [:])),
                .text("|"),
                .expression(.call(.identifier("hello"), [.string("B"), .string("!")], [:])),
                .text("|"),
                .expression(.call(.identifier("hello"), [.string("C")], ["suffix": .string("?")])),
                .text("|"),
            ]
        )

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|Hello A.|Hello B!|Hello C?|")
    }

    @Test("Macros with multiple default parameters")
    func macrosWithMultipleDefaultParameters() throws {
        let string =
            #"{% macro fn(x, y=2, z=3) %}{{ x + ',' + y + ',' + z }}{% endmacro %}|{{ fn(1) }}|{{ fn(1, 0) }}|{{ fn(1, 0, -1) }}|{{ fn(1, y=0, z=-1) }}|{{ fn(1, z=0) }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|1,2,3|1,0,3|1,0,-1|1,0,-1|1,2,0|")
    }

    @Test("Macros with caller")
    func macrosWithCaller() throws {
        let string =
            #"{%- macro dummy(a, b='!') -%}{{ a }} {{ caller() }}{{ b }}{%- endmacro %}{%- call dummy('hello') -%}name{%- endcall -%}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "hello name!")
    }

    @Test("Macros with caller and parameters")
    func macrosWithCallerAndParameters() throws {
        let string =
            "{%- macro print_users(users) -%}{%- for user in users -%}{{ caller(user) }}{%- endfor -%}{%- endmacro %}{% call(user) print_users(users) %}  - {{ user.firstname }} {{ user.lastname }}\n{% endcall %}"
        let context: Context = [
            "users": [
                ["firstname": "John", "lastname": "Doe"],
                ["firstname": "Jane", "lastname": "Smith"],
            ]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "  - John Doe\n  - Jane Smith\n")
    }

    @Test("Context-specific keywords")
    func contextKeywords() throws {
        let string =
            #"{% if if in in %}a{% endif %}{% set if = "a" %}{% set in = "abc" %}{% if if in in %}b{% endif %}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "b")
    }

    @Test("Context-specific keywords with assignment")
    func contextKeywordsWithAssignment() throws {
        let string = #"|{{ if }}|{% set if = 2 %}{% if if == 2 %}{{ if }}{% endif %}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "||2|")
    }

    @Test("Unpacking")
    func unpacking() throws {
        let string =
            #"{% macro mul(a, b, c) %}{{ a * b * c }}{% endmacro %}|{{ mul(1, 2, 3) }}|{{ mul(*[1, 2, 3]) }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|6|6|")
    }

    @Test("Filter operator with items")
    func filterOperatorWithItems() throws {
        let string = #"|{{ obj | length }}|{{ (obj | items)[1:] | length }}|"#
        let context: Context = [
            "obj": [
                "a": 1,
                "b": 2,
                "c": 3,
            ]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|3|2|")
    }

    @Test("Filter operator with tojson indent")
    func filterOperatorWithToJsonIndent() throws {
        let string = #"{{ obj | tojson(indent=2) }}"#
        let context: Context = [
            "obj": [
                "string": "world",
                "number": 5,
                "boolean": true,
                "null": nil,
                "array": [1, 2, 3],
                "object": ["key": "value"],
            ]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered.contains(#""string": "world""#))
        #expect(rendered.contains(#""number": 5"#))
    }

    @Test("Filter operator with map")
    func filterOperatorWithMap() throws {
        let string = #"{{ data | map(attribute='val') | list | tojson }}"#
        let context: Context = [
            "data": [
                ["val": "a"],
                ["val": "b"],
                ["val": "c"],
            ]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered.contains("a"))
        #expect(rendered.contains("b"))
        #expect(rendered.contains("c"))
    }

    @Test("Filter operator with indent")
    func filterOperatorWithIndent() throws {
        let string =
            #"|{{ " 1 \n 2 \n 3 \n\n " | indent }}|{{ " 1 \n 2 \n 3 \n\n " | indent(2) }}|{{ " 1 \n 2 \n 3 \n\n " | indent(first=True) }}|{{ " 1 \n 2 \n 3 \n\n " | indent(blank=True) }}|{{ " 1 \n 2 \n 3 \n\n " | indent(4, first=True) }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered.contains(" 1"))
        #expect(rendered.contains(" 2"))
        #expect(rendered.contains(" 3"))
    }

    @Test("Filter operator with rejectattr")
    func filterOperatorWithRejectAttr() throws {
        let string = #"{{ items | rejectattr('key') | length }}"#
        let context: Context = [
            "items": [
                ["key": "a"],
                ["key": 0],
                ["key": 1],
                [:],
                ["key": false],
            ]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "3")
    }

    @Test("Filter operator with rejectattr equalto")
    func filterOperatorWithRejectAttrEqualTo() throws {
        let string = #"{{ messages | rejectattr('role', 'equalto', 'system') | length }}"#
        let context: Context = [
            "messages": [
                ["role": "system"],
                ["role": "user"],
                ["role": "assistant"],
            ]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "2")
    }

    @Test("Filter operator with string conversion")
    func filterOperatorWithStringConversion() throws {
        let string = #"{{ tools | string }}"#
        let context: Context = [
            "tools": [1, 2, 3]
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "[1, 2, 3]")
    }

    @Test("Filter operator with int conversion")
    func filterOperatorWithIntConversion() throws {
        // Test simple filter first
        let simple = #"{{ "1" | int }}"#
        #expect(try Template(simple).render([:]) == "1")

        // Test simple arithmetic
        let arithmetic = #"{{ 1 + 2 }}"#
        #expect(try Template(arithmetic).render([:]) == "3")

        // Test filter with arithmetic - this currently fails
        let withArith = #"{{ "1" | int + 2 }}"#
        #expect(try Template(withArith).render([:]) == "3")
    }

    @Test("Filter operator with float conversion")
    func filterOperatorWithFloatConversion() throws {
        let string =
            #"|{{ "1.5" | float }}|{{ "invalid" | float }}|{{ "invalid" | float("hello") }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|1.5|0.0|hello|")
    }

    @Test("Filter operator with replace count")
    func filterOperatorWithReplaceCount() throws {
        let string =
            #"|{{ "abcabcabc" | replace("a", "b") }}|{{ "abcabcabc" | replace("a", "b", 1) }}|{{ "abcabcabc" | replace("a", "b", count=1) }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|bbcbbcbbc|bbcabcabc|bbcabcabc|")
    }

    @Test("Filter operator with default")
    func filterOperatorWithDefault() throws {
        let string =
            #"|{{ undefined | default("hello") }}|{{ false | default("hello") }}|{{ false | default("hello", true) }}|{{ 0 | default("hello", boolean=true) }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|hello|False|hello|hello|")
    }

    @Test("Filter operator with unique")
    func filterOperatorWithUnique() throws {
        let string = #"{{ [1, 2, 1, -1, 2] | unique | list | length }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "3")
    }

    @Test("Is operator with defined")
    func isOperatorWithDefined() throws {
        let string =
            #"|{{ unknown_var is defined }}|{{ unknown_var is not defined }}|{{ known_var is defined }}|{{ known_var is not defined }}|"#
        let context: Context = [
            "known_var": "test"
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|False|True|True|False|")
    }

    @Test("Is operator with boolean")
    func isOperatorWithBoolean() throws {
        let string =
            #"|{{ true is true }}|{{ true is not true }}|{{ true is false }}|{{ true is not false }}|{{ true is boolean }}|{{ 1 is boolean }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|True|False|False|True|True|False|")
    }

    @Test("Is operator with odd even")
    func isOperatorWithOddEven() throws {
        let string =
            #"|{{ 1 is odd }}|{{ 2 is odd }}|{{ 1 is even }}|{{ 2 is even }}|{{ 2 is number }}|{{ '2' is number }}|{{ 2 is integer }}|{{ '2' is integer }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|True|False|False|True|True|False|True|False|")
    }

    @Test("Is operator with callable")
    func isOperatorWithCallable() throws {
        let string =
            #"|{{ func is callable }}|{{ 2 is callable }}|{{ 1 is iterable }}|{{ 'hello' is iterable }}|"#
        let context: Context = [
            "func": .function { _, _, _ in .string("test") }
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|True|False|False|True|")
    }

    @Test("Is operator with case")
    func isOperatorWithCase() throws {
        let string =
            #"|{{ 'a' is lower }}|{{ 'A' is lower }}|{{ 'a' is upper }}|{{ 'A' is upper }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|True|False|False|True|")
    }

    @Test("Is operator with divisibleby")
    func isOperatorWithDivisibleby() throws {
        let string =
            #"|{{ 10 is divisibleby(2) }}|{{ 10 is divisibleby(3) }}|{{ 10 is divisibleby(2.0) }}|{{ 10.0 is divisibleby(2) }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|True|False|True|True|")
    }

    @Test("Is operator with divisibleby without parentheses")
    func isOperatorWithDivisiblebyWithoutParens() throws {
        let string =
            #"|{{ 10 is divisibleby 2 }}|{{ 10 is divisibleby 3 }}|{{ 10.0 is divisibleby 2 }}|"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|True|False|True|")
    }

    @Test("Is operator with fractional numbers even")
    func isOperatorWithFractionalNumbersEven() throws {
        let string = #"|{{ 4.5 is even }}|{{ 3.7 is even }}|{{ 0.1 is even }}|{{ 2.0 is even }}|"#
        let context: Context = [:]

        let rendered = try Template(string).render(context)
        #expect(rendered == "|False|False|False|True|")
    }

    @Test("Is operator with fractional numbers odd")
    func isOperatorWithFractionalNumbersOdd() throws {
        let string = #"|{{ 4.5 is odd }}|{{ 3.7 is odd }}|{{ 0.1 is odd }}|{{ 3.0 is odd }}|"#
        let context: Context = [:]

        let rendered = try Template(string).render(context)
        #expect(rendered == "|False|False|False|True|")
    }

    @Test("Is operator with mapping")
    func isOperatorWithMapping() throws {
        let string =
            #"|{{ string is mapping }}|{{ number is mapping }}|{{ array is mapping }}|{{ object is mapping }}|"#
        let context: Context = [
            "string": "hello",
            "number": 42,
            "array": [1, 2, 3],
            "object": ["key": "value"],
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|False|False|False|True|")
    }

    @Test("Short circuit with false and")
    func shortCircuitWithFalseAnd() throws {
        let string = #"{{ false and raise_exception('This should not be printed') }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "False")
    }

    @Test("Short circuit with true or")
    func shortCircuitWithTrueOr() throws {
        let string = #"{{ true or raise_exception('This should not be printed') }}"#
        let context: Context = [:]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "True")
    }

    @Test("Filter with arguments")
    func filterWithArguments() throws {
        let string = #"{{ "hello world"|replace("world", "jinja") }}"#
        let context: Context = [
            "a": 0,
            "add": .function { (args: [Value], _, _) -> Value in
                guard args.count == 2,
                    case let .int(x) = args[0],
                    case let .int(y) = args[1]
                else {
                    throw JinjaError.runtime("Invalid arguments for add function")
                }
                return .int(x + y)
            },
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "hello jinja")
    }

    @Test("Callable test")
    func callableTest() throws {
        let string =
            #"|{{ func is callable }}|{{ 2 is callable }}|{{ 1 is iterable }}|{{ 'hello' is iterable }}|"#
        let context: Context = [
            "func": .function { _, _, _ in .string("test") }
        ]

        // Check result of template
        let rendered = try Template(string).render(context)
        #expect(rendered == "|True|False|False|True|")
    }

    @Test("Keyword arguments")
    func keywordArguments() throws {
        let string = #"{{ greet(name="world") }}"#
        let context: Context = [
            "greet": .function { args, kwargs, _ in
                guard case let .string(name) = kwargs["name"] else {
                    return .string("Hello, stranger!")
                }
                return .string("Hello, \(name)!")
            }
        ]

        let rendered = try Template(string).render(context)
        #expect(rendered == "Hello, world!")
    }

    @Test("Floor division operator template")
    func floorDivisionTemplate() throws {
        let string = "{{ 20 // 7 }}"
        let context: Context = [:]

        let rendered = try Template(string).render(context)
        #expect(rendered == "2")
    }

    @Test("Exponentiation operator template")
    func exponentiationTemplate() throws {
        let string = "{{ 2**3 }}"
        let context: Context = [:]

        let rendered = try Template(string).render(context)
        #expect(rendered == "8")
    }

    @Test("Chained exponentiation left-to-right")
    func chainedExponentiationTemplate() throws {
        let string = "{{ 3**3**3 }}"
        let context: Context = [:]

        let rendered = try Template(string).render(context)
        // This should evaluate as (3**3)**3 = 27**3 = 19683
        #expect(rendered == "19683")
    }

    @Test("Mixed operators precedence")
    func mixedOperatorsPrecedence() throws {
        let string = "{{ 2 + 3 * 4**2 }}"
        let context: Context = [:]

        let rendered = try Template(string).render(context)
        // This should evaluate as 2 + (3 * (4**2)) = 2 + (3 * 16) = 2 + 48 = 50
        #expect(rendered == "50")
    }

    @Test("raise_exception template")
    func raiseExceptionTemplate() throws {
        let string = "{{ raise_exception() }}"
        let context: Context = [:]

        #expect(throws: TemplateException.self) {
            try Template(string).render(context)
        }
    }

    @Test("raise_exception with message template")
    func raiseExceptionWithMessageTemplate() throws {
        let string = #"{{ raise_exception("Template error: invalid input") }}"#
        let context: Context = [:]

        do {
            _ = try Template(string).render(context)
            Issue.record("Expected exception to be thrown")
        } catch let error as TemplateException {
            #expect(error.message == "Template error: invalid input")
        }
    }

    @Test("int filter with default parameter")
    func intFilterWithDefault() throws {
        let template = try Template("{{ 'invalid'|int(default=99) }}")
        let result = try template.render([:])
        #expect(result == "99", "Should return default value when conversion fails")
    }

    @Test("float filter with default parameter")
    func floatFilterWithDefault() throws {
        let template = try Template("{{ 'invalid'|float(default=1.5) }}")
        let result = try template.render([:])
        #expect(result == "1.5", "Should return default value when conversion fails")
    }

    @Test("max filter with attribute parameter")
    func maxFilterWithAttribute() throws {
        let context = [
            "users": Value.array([
                .object(["name": .string("John"), "age": .int(30)]),
                .object(["name": .string("Jane"), "age": .int(25)]),
                .object(["name": .string("Bob"), "age": .int(35)]),
            ])
        ]

        let template = try Template("{{ (users|max(attribute='age')).name }}")
        let result = try template.render(context)
        #expect(result == "Bob", "Should return user with highest age")
    }

    @Test("min filter with attribute parameter")
    func minFilterWithAttribute() throws {
        let context = [
            "users": Value.array([
                .object(["name": .string("John"), "age": .int(30)]),
                .object(["name": .string("Jane"), "age": .int(25)]),
                .object(["name": .string("Bob"), "age": .int(35)]),
            ])
        ]

        let template = try Template("{{ (users|min(attribute='age')).name }}")
        let result = try template.render(context)
        #expect(result == "Jane", "Should return user with lowest age")
    }

    @Test("select filter without testname parameter")
    func selectFilterWithoutTestName() throws {
        let context = [
            "items": Value.array([
                .string("hello"),
                .string(""),
                .string("world"),
                .null,
                .string("test"),
            ])
        ]

        let template = try Template("{{ items|select|join(',') }}")
        let result = try template.render(context)
        #expect(result == "hello,world,test", "Should select truthy values")
    }

    @Test("reject filter without testname parameter")
    func rejectFilterWithoutTestName() throws {
        let context = [
            "items": Value.array([
                .string("hello"),
                .string(""),
                .string("world"),
                .null,
                .string("test"),
            ])
        ]

        let template = try Template("{{ items|reject|join(',') }}")
        let result = try template.render(context)
        #expect(result == ",None", "Should reject truthy values, leaving empty string and null")
    }

    @Test("escape filter HTML entity encoding")
    func escapeFilterHTMLEntityEncoding() throws {
        let template = try Template("{{ text|escape }}")
        let result = try template.render(["text": .string("<\">& ")])
        #expect(result == "&lt;&#34;&gt;&amp; ", "Should use numeric entities for quotes")
    }

    @Test("Namespace attribute mutations should persist after loops")
    func namespaceAttributeMutationPersistence() throws {
        let template = """
            {% set ns = namespace(is_last_user=false) %}
            {% for message in messages %}
            {% if message.role == 'user' %}
            {% set ns.is_last_user = true %}
            {% endif %}
            {% endfor %}
            {{ ns.is_last_user }}
            """

        let context: [String: Value] = [
            "messages": .array([
                .object([
                    "role": .string("user"),
                    "content": .string("Hello"),
                ])
            ])
        ]

        let rendered = try Template(template).render(context)
        #expect(rendered.trimmingCharacters(in: .whitespacesAndNewlines) == "True")
    }

    @Test("Simple namespace test")
    func simpleNamespaceTest() throws {
        let template = """
            {% set ns = namespace(last=false) %}
            {% for x in [1] %}
            {% set ns.last = true %}
            {% endfor %}
            {{ ns.last }}
            """

        let rendered = try Template(template).render([:])
        #expect(rendered.trimmingCharacters(in: .whitespacesAndNewlines) == "True")
    }

    @Test("Namespace vs regular variable scoping difference")
    func namespaceVsRegularVariableScoping() throws {
        // Regular variable should NOT persist outside loop
        let regularVarTemplate = """
            {% set found = false %}
            {% for num in [1] %}
            {% set found = true %}
            {% endfor %}
            {{ found }}
            """

        let regularResult = try Template(regularVarTemplate).render([:])
        #expect(regularResult.trimmingCharacters(in: .whitespacesAndNewlines) == "False")

        let namespaceTemplate = """
            {% set ns = namespace(found=false) %}
            {% for num in [1] %}
            {% set ns.found = true %}
            {% endfor %}
            {{ ns.found }}
            """

        let namespaceResult = try Template(namespaceTemplate).render([:])
        #expect(namespaceResult.trimmingCharacters(in: .whitespacesAndNewlines) == "True")
    }

    @Test("Generation statements (HuggingFace extension)")
    func generationStatements() throws {
        // The {% generation %} tag is a HuggingFace extension for marking
        // assistant-generated content. During rendering, it outputs its
        // content normally, so templates with and without the tag should
        // produce identical results.
        let context: Context = [
            "name": "Alice",
            "role": "assistant",
        ]

        let withoutTag = "Hello, {{ name }}! I am an {{ role }}."
        let withTag = "{% generation %}Hello, {{ name }}! I am an {{ role }}.{% endgeneration %}"

        let renderedWithout = try Template(withoutTag).render(context)
        let renderedWith = try Template(withTag).render(context)

        #expect(renderedWithout == "Hello, Alice! I am an assistant.")
        #expect(renderedWith == renderedWithout)
    }

    @Test("Macro with pipe filter in dict access - Issue #42")
    func macroWithPipeFilterInDictAccess() throws {
        // The following template from FunctionGemma was failing with:
        // "Parser error: Unexpected token for primary expression: modulo"
        // The bug was in whitespace-stripping:
        // a literal `{` followed by whitespace and `{%-` (e.g., "}\n{%-")
        // became `}{%-` after stripping,
        // which the lexer tokenized as `}` `{{` `%`,
        // where `%` (modulo) then caused the parser error.
        let template = """
            {% macro format_function_declaration(tool_data) -%}
            declaration:{{- tool_data['function']['name'] -}}
            {description:<escape>{{- tool_data['function']['description'] -}}<escape>
            {%- set params = tool_data['function']['parameters'] -%}
            {%- if params -%}
                ,parameters:{
                {%- if params['type'] -%}
                    type:<escape>{{- params['type'] | upper -}}<escape>}
                {%- endif -%}
            {%- endif -%}
            }
            {%- endmacro -%}
            {{ format_function_declaration(tool) }}
            """

        let context: Context = [
            "tool": [
                "function": [
                    "name": "get_weather",
                    "description": "Gets the weather",
                    "parameters": [
                        "type": "object"
                    ],
                ]
            ]
        ]

        let rendered = try Template(template).render(context)
        #expect(rendered.contains("declaration:get_weather"))
        #expect(rendered.contains("type:<escape>OBJECT<escape>"))
    }
}
