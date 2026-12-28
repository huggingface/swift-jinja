import Testing

@testable import Jinja

/// Templates with the results that Jinja2 3.1.6 gives for them; see ``Jinja2Case``.
@Suite("Filters like Jinja2")
struct FilterResultTests {
    static let wordWrappingCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{{ s|wordwrap(12) }}|{{ s|wordwrap(5) }}|{{ s|wordwrap(5, false) }}",
            context: #"{"s": "well-known  e-mail--addresses supercalifragilistic\\n\\n -- x"}"#,
            output:
                "well-known\ne-mail--\naddresses su\npercalifragi\nlistic\\n\\n\n-- x|well-\nknown\ne-\nmail\n--add\nresse\ns sup\nercal\nifrag\nilist\nic\\n\\\nn --\nx|well-\nknown\ne-mail\n--\naddresses\nsupercalifragilistic\\n\\n\n-- x"
        ),
        Jinja2Case(
            template: "{{ s|wordwrap(9, break_on_hyphens=false) }}|{{ s|wordwrap(4, wrapstring='/') }}",
            context: #"{"s": "one-two-three four\\u00a0five"}"#,
            output: "one-two-t\nhree four\n\\u00a0fiv\ne|one-/two-/thre/e fo/ur\\u/00a0/five"
        ),
        Jinja2Case(
            template: "{{ s|wordwrap }}|{{ '   '|wordwrap(2) }}|{{ '    a'|wordwrap(3) }}",
            context: #"{"s": "\u00a0n\u2028b"}"#,
            output: "\u{A0}n\nb|| a"
        ),
        Jinja2Case(
            template: #"{{ '{"content": ["<b>&am"]}'|wordwrap(10) }}"#,
            output: "{\"content\"\n: [\"<b>&am\n\"]}"
        ),
    ]

    @Test("wordwrap", arguments: wordWrappingCases)
    func wordWrapping(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let prettyPrintingCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ 'ab'|pprint }}{{ [1, 'a', none]|pprint }}{{ {'b': 1, 'a': [2.0]}|pprint }}{{ missing|pprint }}",
            output: "'ab'[1, 'a', None]{'a': [2.0], 'b': 1}Undefined"
        ),
        Jinja2Case(
            template: "{{ s|pprint }}",
            context:
                #"{"s": "The quick brown fox jumps over the lazy dog, and then the quick brown fox jumps over it again."}"#,
            output:
                "('The quick brown fox jumps over the lazy dog, and then the quick brown fox '\n 'jumps over it again.')"
        ),
        Jinja2Case(
            template: "{{ s|pprint }}",
            context:
                #"{"s": {"zeta": ["The quick brown fox jumps over the lazy dog,\nand then the quick brown fox jumps over it again and again.", 1], "b": {"c": 1, "a": [1, 2, 3]}, "a": null}}"#,
            output:
                "{'a': None,\n 'b': {'a': [1, 2, 3], 'c': 1},\n 'zeta': ['The quick brown fox jumps over the lazy dog,\\n'\n          'and then the quick brown fox jumps over it again and again.',\n          1]}"
        ),
        Jinja2Case(
            template: "{{ s|pprint }}",
            context:
                #"{"s": [["aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"], {}, []]}"#,
            output:
                "[['aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'],\n {},\n []]"
        ),
    ]

    @Test("pprint", arguments: prettyPrintingCases)
    func prettyPrinting(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let urlEncodingCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{{ \"a b/c?d=e&f+'\u{E9}~\"|urlencode }}{{ 0|urlencode }}{{ none|urlencode }}",
            output: "a%20b/c%3Fd%3De%26f%2B%27%C3%A9~0None"
        ),
        Jinja2Case(
            template: "{{ {'a b': 'c/d &', 'e': none}|urlencode }}|{{ [['a', 1], ['b', 'c d']]|urlencode }}",
            output: "a+b=c%2Fd+%26&e=None|a=1&b=c+d"
        ),
        Jinja2Case(
            template: #"{{ {'a': [''], 'b"': '<&"\'>', 'c': none}|xmlattr }}"#,
            output: #" a="[&#39;&#39;]" b&#34;="&lt;&amp;&#34;&#39;&gt;""#
        ),
    ]

    @Test("urlencode and xmlattr", arguments: urlEncodingCases)
    func urlEncoding(_ c: Jinja2Case) throws {
        try c.check()
    }
}
