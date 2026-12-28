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
}
