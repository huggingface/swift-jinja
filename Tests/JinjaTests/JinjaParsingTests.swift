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
    ]

    @Test(
        "Filter blocks, chained inline ifs, tuple subscripts, and trailing commas",
        arguments: blocksAndExpressionsCases
    )
    func blocksAndExpressions(_ c: Jinja2Case) throws {
        try c.check()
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
}
