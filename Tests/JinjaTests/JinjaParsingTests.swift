import Testing

@testable import Jinja

/// Templates with the results that Jinja2 3.1.6 gives for them; see ``Jinja2Case``.
@Suite("Parsing and scopes like Jinja2")
struct JinjaParsingTests {
    static let whitespaceControlCases: [Jinja2Case] = [
        Jinja2Case(template: "{%+ if true +%}\n a{#+ c +#}\n{%+ endif %}b", isTransformers: true, output: "\n a\nb"),
        Jinja2Case(
            template: "  {%+ if true %}\n  {% endif %}\n x {% if true %} {% endif %}\n",
            isTransformers: true,
            output: "   x  "
        ),
        Jinja2Case(template: "{{+ 1 }}{{+ not '' }}", output: "1True"),
        Jinja2Case(template: "{% set x +%}\na{% endset +%}\n{{ x }}", isTransformers: true, output: "\n\na"),
        Jinja2Case(template: "a\r\nb\rc\r\n", output: "a\nb\nc"),
        Jinja2Case(template: "{% if true %}\r\n  {% endif %}\r\n{{ 'a\r\nb' }}", isTransformers: true, output: "a\nb"),
        Jinja2Case(
            template: "\u{2028}\t{% if true %}\u{2028}x{% endif %}\u{85}",
            isTransformers: true,
            output: "\u{2028}x\u{85}"
        ),
        Jinja2Case(template: "%}\n#}\n{{ '%}\n' }}\n", isTransformers: true, output: "%}\n#}\n%}\n"),
        Jinja2Case(template: "{{ 1 -}}\n  {% if true %}a{% endif %}", isTransformers: true, output: "1a"),
        Jinja2Case(template: "{{ 1 }}  {% if true %}a{% endif %}", isTransformers: true, output: "1  a"),
        Jinja2Case(template: "{% if true %}\n  {# c #}\n\n b{% endif %}", isTransformers: true, output: "\n b"),
        Jinja2Case(
            template: "{#+#}\nX",
            context: ##"{"x": "X"}"##,
            isTransformers: true,
            output: "X"
        ),
        Jinja2Case(
            template: "{#+ a #}\nX",
            context: ##"{"x": "X"}"##,
            isTransformers: true,
            output: "X"
        ),
        Jinja2Case(
            template: "{#++#}\nX",
            context: ##"{"x": "X"}"##,
            isTransformers: true,
            output: "\nX"
        ),
        Jinja2Case(
            template: "{#-#}\nX",
            context: ##"{"x": "X"}"##,
            isTransformers: true,
            output: "X"
        ),
    ]

    @Test("Whitespace control and newlines", arguments: whitespaceControlCases)
    func whitespaceControl(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let blocksAndExpressionsCases: [Jinja2Case] = [
        Jinja2Case(template: "{% set x | upper %}ab{% endset %}{{ x }}", output: "AB"),
        Jinja2Case(template: "{% set x | replace('a', 'b') | upper %}ab{% endset %}{{ x }}", output: "BB"),
        Jinja2Case(template: "{% filter indent(2, first=true) %}a{% endfilter %}", output: "  a"),
        Jinja2Case(template: "{% filter trim | upper %} a {% endfilter %}", output: "A"),
        Jinja2Case(template: "{% filter replace('a', 'b') %}a{% set y = 1 %}{% endfilter %}{{ y }}", output: "b"),
        Jinja2Case(
            template: "{{ ('a' if true if false) ~ '|' ~ ('b' if false if true) ~ ('c' if true if true else 'd') }}",
            output: "|c"
        ),
        Jinja2Case(template: "{{ 'a' if false else 'b' if true if true }}", output: "b"),
        Jinja2Case(
            template: "{{ [1, 2][0, 1] is undefined }}{{ {'a': 1}['a', 'b'] is undefined }}",
            output: "TrueTrue"
        ),
        Jinja2Case(template: "{{ 'a-b'.split('-',) }}{{ [3, 1]|sort(reverse=true,) }}", output: "['a', 'b'][3, 1]"),
        Jinja2Case(template: "{% set a, b = [1, 2] %}{{ a }}{{ b }}", output: "12"),
        Jinja2Case(
            template: ##"{{ {x: 1} }}"##,
            context: ##"{"x": "X"}"##,
            output: "{'X': 1}"
        ),
        Jinja2Case(
            template: ##"{{ {x: 1, 'X': 2} }}"##,
            context: ##"{"x": "X"}"##,
            output: "{'X': 2}"
        ),
        Jinja2Case(
            template: ##"{{ {x: 1}[x] }}"##,
            context: ##"{"x": "X"}"##,
            output: "1"
        ),
        Jinja2Case(
            template: ##"{% macro f(a, b) %}{{ a }}{{ b }}{% endmacro %}{{ f(*[1], b=2) }}{{ f(b=2, *[1]) }}"##,
            context: ##"{"x": "X"}"##,
            output: "1212"
        ),
        Jinja2Case(
            template: "{{ {x: 1, 'x': 2, x: 3}['x'] }}{{ {x: 1, 'b': 2, 'x': 3} }}",
            context: #"{"x": "x"}"#,
            output: "3{'x': 3, 'b': 2}"
        ),
    ]

    @Test(
        "Filter blocks, chained inline ifs, tuple subscripts, and trailing commas",
        arguments: blocksAndExpressionsCases
    )
    func blocksAndExpressions(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let dictionaryKeyCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{% set roles = {'user': 'U', extra_role: 'E'} %}{{ roles[message.role] }}",
            context: #"{"message": {"role": "user"}}"#,
            output: "U"
        ),
        Jinja2Case(
            template:
                "{% set roles = {'user': 'U', extra_role: 'E'} %}{{ roles[message.role] }}",
            context: #"{"message": {"role": "user"}, "extra_role": null}"#,
            output: "U"
        ),
        Jinja2Case(
            template:
                "{% set roles = {'user': 'U', extra_role: 'E'} %}{{ roles[message.role] }}",
            context: #"{"message": {"role": "user"}, "extra_role": 1.5}"#,
            output: "U"
        ),
        Jinja2Case(
            template:
                "{% set roles = {'user': 'U', extra_role: 'E'} %}{{ roles[message.role] }}{{ roles[1] }}",
            context: #"{"message": {"role": "user"}, "extra_role": 1.0}"#,
            output: "UE"
        ),
        Jinja2Case(
            template:
                "{% set roles = {'user': 'U', extra_role: 'E'} %}{{ roles[message.role] }}{{ roles[1] }}",
            context: #"{"message": {"role": "user"}, "extra_role": true}"#,
            output: "UE"
        ),
        Jinja2Case(
            template:
                "{% macro m() %}{% endmacro %}{% set n = namespace() %}{{ {m: 1, n: 2, 'a': 3}['a'] }}",
            context: #"{}"#,
            output: "3"
        ),
        Jinja2Case(
            template:
                "{{ {true: 't', false: 'f'}[1] }}{{ {1.0: 'a'}[1] }}{{ {'a' ~ 'b': 1}['ab'] }}{{ {x.y: 1}['z'] }}{{ {-1: 2}[-1] }}{{ {none: 1, 'a': 2}['a'] }}",
            context: #"{"x": {"y": "z"}}"#,
            output: "ta1122"
        ),
    ]

    @Test("Keys of a dictionary literal", arguments: dictionaryKeyCases)
    func dictionaryKey(_ c: Jinja2Case) throws {
        try c.check()
    }

    /// Jinja2 raises `TypeError`, because these keys aren't hashable.
    @Test("A list or a dictionary can't be a key", arguments: ["{{ {[1]: 2} }}", "{{ {{}: 2} }}", "{{ {list: 2} }}"])
    func unhashableKey(source: String) {
        #expect(throws: JinjaError.self) { try Template(source).render(["list": [1]]) }
    }

    /// Jinja2 keeps the entry, and prints `2`, `{None: 'E', 'a': 1}`, and `[None, 'a']`.
    @Test("An object leaves out an entry whose key it can't hold")
    func unsupportedKey() throws {
        let source = "{% set d = {k: 'E', 'a': 1} %}{{ d|length }}{{ d }}{{ d|list }}{{ d[k] is undefined }}"
        #expect(try Template(source).render(["k": .null]) == "1{'a': 1}['a']True")
    }

    static let keywordOrderCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{{ dict(b=1, a=2, c=3) }}{{ dict(z=1, a=2)|tojson }}",
            isTransformers: true,
            output: #"{'b': 1, 'a': 2, 'c': 3}{"z": 1, "a": 2}"#
        ),
        Jinja2Case(template: "{{ namespace(b=1, a='x') }}", output: "<Namespace {'b': 1, 'a': 'x'}>"),
        Jinja2Case(
            template: "{% set ns = namespace(z=1, b=2) %}{% set ns.a = 3 %}{{ ns }}",
            output: "<Namespace {'z': 1, 'b': 2, 'a': 3}>"
        ),
    ]

    @Test("dict and namespace keep the order of their arguments", arguments: keywordOrderCases)
    func keywordOrder(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let macroDefaultsCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{% macro m(a, b=missing|tojson) %}{{ a }}{{ b }}{% endmacro %}{{ m(1, 2) }}{{ m(1, b=3) }}",
            output: "1213"
        ),
        Jinja2Case(
            template: "{% macro m(a=1, b=a) %}{{ a }}{{ b }}{% endmacro %}{{ m() }}{{ m(3) }}{{ m(b=2) }}",
            output: "113312"
        ),
        Jinja2Case(
            template: "{% macro m(a=b, b=2) %}[{{ a }}]{{ b }}{% endmacro %}{{ m() }}",
            context: #"{"b": 7}"#,
            output: "[]2"
        ),
    ]

    @Test("Macro defaults", arguments: macroDefaultsCases)
    func macroDefaults(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let lateAssignmentCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{% for i in [1] %}{{ x is defined }}{% endfor %}{% set x = 1 %}{{ x }}",
            context: #"{"x": 5}"#,
            output: "False1"
        ),
        Jinja2Case(
            template: "{% for i in [1, 2] if x is defined %}{{ i }}{% endfor %}{% set x = 1 %}",
            context: #"{"x": 5}"#,
            output: ""
        ),
        Jinja2Case(
            template: "{% if x %}{% endif %}{% for i in [1] %}{{ x }}{% endfor %}{% set x = 1 %}{{ x }}",
            context: #"{"x": 5}"#,
            output: "51"
        ),
        Jinja2Case(
            template: "{% for i in [1] %}{{ x }}{% endfor %}{% if true %}{% set x = 1 %}{% endif %}{{ x }}",
            context: #"{"x": 5}"#,
            output: "51"
        ),
        Jinja2Case(
            template:
                "{% for i in [1] %}{{ x }}{% endfor %}{% if true %}{% set x = 1 %}{% else %}{% set x = 2 %}{% endif %}{{ x }}",
            context: #"{"x": 5}"#,
            output: "51"
        ),
        Jinja2Case(
            template:
                "{% for i in [1, 2] %}{% for j in [1] %}[{{ x }}]{% endfor %}{% set x = i %}{{ x }}{% endfor %}{{ x }}",
            context: #"{"x": 5}"#,
            output: "[5]1[5]25"
        ),
        Jinja2Case(
            template: "{% for i in [1, 2] %}{% for j in [1] %}[{{ x }}]{% endfor %}{% set x = i %}{{ x }}{% endfor %}",
            context: #"{"x": 5}"#,
            output: "[]1[]2"
        ),
        Jinja2Case(
            template: "{% macro m() %}{{ x }}{% endmacro %}{{ m() }}|{% set x = 1 %}{{ m() }}",
            context: #"{"x": 5}"#,
            output: "|1"
        ),
        Jinja2Case(
            template: "{% set b %}{{ x }}{% endset %}{% set x = 1 %}{{ b }}{{ x }}",
            context: #"{"x": 5}"#,
            output: "1"
        ),
        Jinja2Case(
            template: "{% filter upper %}{{ x }}{% endfilter %}{% set x = 'b' %}{{ x }}",
            context: #"{"x": "a"}"#,
            output: "b"
        ),
        Jinja2Case(
            template: "{% generation %}{{ x }}{% endgeneration %}{% set x = 'b' %}{{ x }}",
            context: #"{"x": "a"}"#,
            isTransformers: true,
            output: "b"
        ),
        Jinja2Case(
            template: "{% for i in [1] %}{{ x }}{% set x = 2 %}{% endfor %}{{ x }}",
            context: #"{"x": 5}"#,
            output: "55"
        ),
        Jinja2Case(
            template: "{% for i in [1] %}{{ x }}{% endfor %}{% set x = x %}{{ x }}",
            context: #"{"x": 5}"#,
            output: "55"
        ),
        Jinja2Case(
            template: "{% for i in [1] %}{{ a }}{% endfor %}{% set a, c = [1, 2] %}{{ a }}",
            context: #"{"a": 5}"#,
            output: "1"
        ),
        Jinja2Case(
            template:
                "{% for i in [1] %}{% if x %}a{% endif %}{% endfor %}{% if true %}{% for i in [1] %}{{ x }}{% endfor %}{% set x = 1 %}{% endif %}",
            context: #"{"x": 5}"#,
            output: "a5"
        ),
        Jinja2Case(
            template:
                ##"{% macro m(a=x) %}{% for i in [1] %}{{ x }}{% endfor %}{% set x = 0 %}{% endmacro %}{{ m() }}{{ m(1) }}"##,
            context: ##"{"x": "X"}"##,
            output: "XX"
        ),
        Jinja2Case(
            template: ##"{% for i in [1] %}{{ x }}{% endfor %}{% set d = {x: 1} %}{% set x = 0 %}{{ d|length }}"##,
            context: ##"{"x": "X"}"##,
            output: "X1"
        ),
        Jinja2Case(
            template: ##"{% set x %}{{ x }}{% endset %}{{ x }}"##,
            context: ##"{"x": "X"}"##,
            output: ""
        ),
        Jinja2Case(
            template: ##"{{ x }}{% set x %}{{ x }}{% endset %}{{ x }}"##,
            context: ##"{"x": "X"}"##,
            output: "XX"
        ),
        Jinja2Case(
            template: ##"{% set x %}{% set x %}{{ x }}a{% endset %}{{ x }}{% endset %}{{ x }}"##,
            context: ##"{"x": "X"}"##,
            output: "a"
        ),
    ]

    @Test("Names that a scope sets after a block", arguments: lateAssignmentCases)
    func lateAssignment(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let macroScopeCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{% macro m() %}[{{ item }}{{ loop }}]{% endmacro %}{% for item in [1] %}{{ m() }}{% endfor %}",
            output: "[]"
        ),
        Jinja2Case(
            template:
                "{% macro m(p) %}{{ p }}{{ y }}{% endmacro %}{% set y = 1 %}{{ m(0) }}{% set y = 2 %}{{ m(0) }}{% for y in [5] %}{{ m(0) }}{% endfor %}",
            output: "010202"
        ),
        Jinja2Case(
            template:
                "{% for x in [1, 2] %}{% macro m() %}{{ x }}{{ loop.index }}{% endmacro %}{% for x in [7, 8] %}{{ m() }}{% endfor %}{% endfor %}",
            output: "11112222"
        ),
        Jinja2Case(
            template:
                "{% macro a(n) %}{{ n }}{{ z }}{% if n > 0 %}{{ a(n - 1) }}{% endif %}{% endmacro %}{% macro b() %}{% set z = 9 %}{{ a(2) }}{% endmacro %}{{ b() }}",
            output: "210"
        ),
        Jinja2Case(
            template:
                "{% macro a(q) %}<{{ caller() }}>{% endmacro %}{% for i in [1, 2] %}{% call a(i) %}{{ i }}{{ q }}{% endcall %}{% endfor %}",
            output: "<1><2>"
        ),
        Jinja2Case(
            template:
                "{% macro a(x, y=x) %}{{ x }}{{ y }}{% endmacro %}{% for x in [3] %}{{ a(1) }}{{ a(x) }}{% endfor %}",
            output: "1133"
        ),
        Jinja2Case(
            template:
                "{% macro a(q=w) %}{{ q }}{% endmacro %}{% set f = a %}{% for w in [3] %}{{ a() }}{{ f() }}{% endfor %}",
            output: ""
        ),
        Jinja2Case(
            template:
                "{% macro a() %}A{{ v }}{% endmacro %}{% macro b(f) %}{% set v = 1 %}{{ f() }}{% endmacro %}{{ b(a) }}",
            output: "A"
        ),
        Jinja2Case(
            template: ##"{% macro m() %}{{ x }}{% endmacro %}{% macro b(m, x) %}{{ m() }}{% endmacro %}{{ b(m, 2) }}"##,
            context: ##"{"x": "X"}"##,
            output: "X"
        ),
        Jinja2Case(
            template:
                ##"{% macro m() %}{{ x }}{% endmacro %}{% set n = m %}{% macro b(x) %}{{ n() }}{% endmacro %}{{ b(2) }}"##,
            context: ##"{"x": "X"}"##,
            output: "X"
        ),
        Jinja2Case(
            template:
                ##"{% macro m() %}{{ x }}{% endmacro %}{% macro b(f, x) %}{% macro m() %}{{ x }}{% endmacro %}{{ f() }}{{ m() }}{% endmacro %}{{ b(m, 2) }}"##,
            context: ##"{"x": "X"}"##,
            output: "X2"
        ),
    ]

    @Test("a macro sees the scope that defines it", arguments: macroScopeCases)
    func macroScope(_ c: Jinja2Case) throws {
        try c.check()
    }

    /// Jinja2 raises `TemplateSyntaxError`, or Python raises `SyntaxError`, for each of these templates.
    @Test(
        "Invalid filters and arguments throw",
        arguments: [
            "{% filter |upper %}a{% endfilter %}",
            "{{ dict(a=1, a=2,) }}",
            "{{ dict(a=1, a=2) }}",
            "{{ dict(a=1, 2,) }}",
            "{{ dict(a=1, 2) }}",
            "{{ x|default(default_value=1, default_value=2) }}",
            "{{ range(*[1], 2) }}",
            "{{ range(*[1], *[2]) }}",
        ]
    )
    func invalidArguments(source: String) {
        #expect(throws: JinjaError.self) { try Template(source) }
    }

    @Test("A function gets the scope of its call")
    func functionScope() throws {
        let scopes = Scopes()
        let function = Value.function { arguments, keywordArguments, environment in
            scopes.add(environment)
            environment["count"] = .int(scopes.count)
            return .string("")
        }
        let source = "{{ f() }}{{ f(a=1) }}{{ f(a=1, b=2) }}{{ f(b=1, a=2, c=3) }}{{ count }}"
        #expect(try Template(source).render(["f": function]) == "4")
        #expect(scopes.areIdentical)
    }

    private final class Scopes: @unchecked Sendable {
        private var environments: [Environment] = []
        var count: Int { environments.count }
        var areIdentical: Bool { environments.allSatisfy { $0 === environments[0] } }
        func add(_ environment: Environment) { environments.append(environment) }
    }

    private final class WeakScope: @unchecked Sendable {
        weak var environment: Environment?
        var wasSet = false
    }

    @Test("A macro doesn't keep its scope alive")
    func macroScopeIsReleased() throws {
        let scope = WeakScope()
        let function = Value.function { _, _, environment in
            scope.environment = environment
            scope.wasSet = true
            return .string("")
        }
        _ = try Template("{% macro m() %}{% endmacro %}{{ m() }}{{ f() }}").render(["f": function])
        #expect(scope.wasSet && scope.environment == nil)
    }
}
