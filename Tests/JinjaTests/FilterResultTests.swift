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

    static let truncationCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{{ s|truncate(10) }}|{{ s|truncate(9, true, '..', 0) }}|{{ s|truncate(9, end='', leeway=0) }}",
            context: #"{"s": "they're bill's friends"}"#,
            output: "they're...|they're..|they're"
        ),
        Jinja2Case(
            template: "{{ '<|begin_of_text|>'|truncate(5) }}|{{ 'a\\tb c'|truncate(4, leeway=0, end='') }}",
            output: "<|...|a\tb"
        ),
        Jinja2Case(
            template: "{{ none|center(5) }}|{{ 'ab'|center(5) }}|{{ 'a'|center(4) }}|{{ 'abc'|center(2) }}",
            output: " None|  ab | a  |abc"
        ),
    ]

    @Test("truncate and center", arguments: truncationCases)
    func truncation(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let undefinedInputCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ missing|first }}{{ missing|last }}{{ missing|join('a') }}{{ missing|list }}{{ missing|slice(2)|list }}{{ missing|sort }}{{ ''['x']|first }}",
            output: "[][[], []][]"
        ),
        Jinja2Case(template: "{{ {'b': 1, 'a': 2}|reverse|list }}{{ missing|reverse|list }}", output: "['a', 'b'][]"),
        Jinja2Case(
            template:
                "{{ [1, 'a']|safe|length }}{{ (5|safe) == '5' }}{{ (missing|safe) is string }}{{ ''.join([0|safe]) }}",
            output: "8TrueTrue0"
        ),
        Jinja2Case(template: "{{ {'a': 1}|attr('a') is undefined }}{{ ({'a': 1}|attr('get'))('a') }}", output: "True1"),
    ]

    @Test("Filters of undefined values, mappings, and safe", arguments: undefinedInputCases)
    func undefinedInput(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let argumentNamesCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{{ [1]|map(attribute=none)|list }}{{ [1, 2]|map(attribute=none, default=3)|list }}",
            output: "[1][1, 2]"
        ),
        Jinja2Case(
            template: "{{ [1, {'a': 2}]|tojson(indent=' ') }}",
            isTransformers: true,
            output: "[\n 1,\n {\n  \"a\": 2\n }\n]"
        ),
        Jinja2Case(template: "{{ [1]|tojson(indent='--') }}", isTransformers: true, output: "[\n--1\n]"),
        Jinja2Case(template: "{{ [1]|tojson(' ') }}", output: "[\n 1\n]"),
        Jinja2Case(template: "{{ [1]|tojson(separators=',:') }}", isTransformers: true, output: "[1]"),
        Jinja2Case(template: "{{ [1]|tojson(separators=[',', ':']) }}", isTransformers: true, output: "[1]"),
        Jinja2Case(template: "{{ {'a': 1}|tojson(indent='') }}", isTransformers: true, output: "{\n\"a\": 1\n}"),
        Jinja2Case(
            template: "{{ [1]|slice(slices=2)|list }}{{ [1]|batch(linecount=2, fill_with=0)|list }}",
            output: "[[1], []][[1, 0]]"
        ),
        Jinja2Case(template: "{{ [1, 2]|join(d='-') }}", output: "1-2"),
        Jinja2Case(
            template: "{{ 'a.b'.split(sep='.') }}{{ 'a.b.c'.split('.', maxsplit=1) }}",
            output: "['a', 'b']['a', 'b.c']"
        ),
    ]

    @Test("Arguments of filters and methods", arguments: argumentNamesCases)
    func argumentNames(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let batchSizesCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ ''|batch(0)|list }}|{{ [1,2,3]|batch(0)|list }}|{{ [1,2,3]|batch(-1, 0)|list }}|{{ [1,2,3]|batch(2, 0)|list }}|{{ [1,2]|batch(2)|list }}",
            output: "[]|[[], [1, 2, 3]]|[[1, 2, 3]]|[[1, 2], [3, 0]]|[[1, 2]]"
        )
    ]

    @Test("batch accepts any size", arguments: batchSizesCases)
    func batchSizes(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let largeNumberStringsCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{{ s|int }}|{{ 'inf'|int(3) }}|{{ '-1e400'|int(2) }}|{{ '1e18'|int }}",
            context: #"{"s": "9e18"}"#,
            output: "9000000000000000000|3|2|1000000000000000000"
        ),
        Jinja2Case(template: "{{ d|xmlattr }}", context: #"{"d": {"a\u2003b": 1}}"#, output: " a\u{2003}b=\"1\""),
    ]

    @Test("int of a string and xmlattr names", arguments: largeNumberStringsCases)
    func largeNumberStrings(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let urlsCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{{ s|urlize }}",
            context:
                #"{"s": "<script>x</script> http://a.b/\"x (see www.x.com/a_(b)). me@x.com, mailto:me@x.com <http://1.2.3.4:80/> ftp://h http://a.b/\u0301"}"#,
            output:
                "&lt;script&gt;x&lt;/script&gt; http://a.b/&#34;x (see <a href=\"https://www.x.com/a_(b)\" rel=\"noopener\">www.x.com/a_(b)</a>). <a href=\"mailto:me@x.com\">me@x.com</a>, <a href=\"mailto:me@x.com\">me@x.com</a> &lt;<a href=\"http://1.2.3.4:80/\" rel=\"noopener\">http://1.2.3.4:80/</a>&gt; ftp://h http://a.b/\u{301}"
        ),
        Jinja2Case(
            template: #"{{ s|urlize(12, true, target='_blank', rel='me"') }}"#,
            context: #"{"s": "http://example.com/long/path?a=1&b=2"}"#,
            output:
                #"<a href="http://example.com/long/path?a=1&amp;b=2" rel="me&#34; nofollow noopener" target="_blank">http://examp...</a>"#
        ),
        Jinja2Case(
            template: "{{ s|urlize(extra_schemes=['tel:', 'ftp:']) }}",
            context: #"{"s": "tel:+1 ftp://h x"}"#,
            output: #"<a href="tel:+1" rel="noopener">tel:+1</a> <a href="ftp://h" rel="noopener">ftp://h</a> x"#
        ),
        Jinja2Case(template: "{{ 5|urlize }}|{{ [1, '<a>']|urlize }}", output: "5|[1, &#39;&lt;a&gt;&#39;]"),
    ]

    @Test("urlize", arguments: urlsCases)
    func urls(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let groupItemsCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{% for g in d|groupby('a') %}{{ g|length }}{{ g|list }}{{ g|last }}{{ g[0] }}{{ g[1] }}{{ g[-1] }}{{ g[2] }}{{ g.grouper }}{% for x in g %}[{{ x }}]{% endfor %}{{ g|first }}{{ g|reverse|list }}{% endfor %}",
            context: #"{"d":[{"a":2},{"a":1}]}"#,
            output:
                "2[1, [{'a': 1}]][{'a': 1}]1[{'a': 1}][{'a': 1}]1[1][[{'a': 1}]]1[[{'a': 1}], 1]2[2, [{'a': 2}]][{'a': 2}]2[{'a': 2}][{'a': 2}]2[2][[{'a': 2}]]2[[{'a': 2}], 2]"
        ),
        Jinja2Case(
            template:
                "{% for g in d|groupby('a') %}{{ g[:1]|join }}|{{ g[1:]|length }}|{{ g[::-1]|last }}|{{ g[5:]|length }}{% endfor %}",
            context: #"{"d": [{"a": 3}]}"#,
            output: "3|1|3|0"
        ),
        Jinja2Case(
            template:
                "{% for g in d|groupby('a') %}{% set k, v = g %}{{ k }}{{ v }}{{ g|map('string')|join('|') }}{% endfor %}",
            context: #"{"d":[{"a":2},{"a":1}]}"#,
            output: "1[{'a': 1}]1|[{'a': 1}]2[{'a': 2}]2|[{'a': 2}]"
        ),
    ]

    @Test("the items of a group", arguments: groupItemsCases)
    func groupItems(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let roundingCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ x|round(1, 'ceil') }}|{{ x|round(400, 'ceil') }}|{{ x|round(-3, 'ceil') }}|{{ (x + 3)|round(1, 'floor') }}",
            context: #"{"x":9007199254740988}"#,
            output: "9007199254740988.0|9007199254740988.0|9007199254741000.0|9007199254740991.0"
        ),
        Jinja2Case(
            template:
                "{{ 2.5|round(none) }}|{{ 3.5|round(none) }}|{{ x|round(true) }}|{{ x|round(true, 'ceil') }}|{{ x|round(-323, 'ceil') }}",
            context: #"{"x":3.14159}"#,
            output: "2|4|3.1|3.2|inf"
        ),
        Jinja2Case(
            template: "{{ x|float|round }}|{{ x|float|round(1) }}|{{ 'nan'|float|round }}",
            context: #"{"x":"-inf"}"#,
            output: "-inf|-inf|nan"
        ),
    ]

    @Test("round of infinite values, large integers, and booleans", arguments: roundingCases)
    func rounding(_ c: Jinja2Case) throws {
        try c.check()
    }

    @Test(
        "round refuses a value or precision without a result",
        arguments: [
            "{{ 'inf'|float|round(0, 'floor') }}",
            "{{ '-inf'|float|round(1, 'ceil') }}",
            "{{ 'nan'|float|round(0, 'ceil') }}",
            "{{ 'inf'|float|round(none) }}",
            "{{ 1.5|round(400, 'floor') }}",
            "{{ 1000.0|round(308, 'floor') }}",
            "{{ 1|round(-400, 'ceil') }}",
        ]
    )
    func refusedRounding(_ template: String) {
        #expect(throws: JinjaError.self) { try Template(template).render(["x": .null]) }
    }

    static let fileSizeOfStringCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ '3'|filesizeformat }}|{{ ' 3e3 '|filesizeformat }}|{{ '-5'|filesizeformat }}|{{ '1'|filesizeformat }}|{{ '1_000'|filesizeformat }}|{{ '1500'|filesizeformat(true) }}|{{ 'inf'|filesizeformat }}",
            output: "3 Bytes|3.0 kB|-5 Bytes|1 Byte|1.0 kB|1.5 KiB|inf YB"
        )
    ]

    @Test("filesizeformat of a string", arguments: fileSizeOfStringCases)
    func fileSizeOfString(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let urlizeEdgesCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{{ a|urlize }}|{{ b|urlize }}|{{ c|urlize }}",
            context: #"{"a": "(\u0301http://a.com", "b": "http://a.com/\u0600.", "c": "http://a.com.\u0301"}"#,
            output:
                "(\u{301}http://a.com|<a href=\"http://a.com/\u{600}\" rel=\"noopener\">http://a.com/\u{600}</a>.|http://a.com.\u{301}"
        ),
        Jinja2Case(
            template: "{{ 5|urlize }}|{{ ['<']|urlize }}|{{ none|urlize }}|{{ missing|urlize }}",
            output: "5|[&#39;&lt;&#39;]|None|"
        ),
        Jinja2Case(
            template: "{{ 'http://a.com'|urlize(nofollow=true, rel='x nofollow', target='_blank') }}",
            output: "<a href=\"http://a.com\" rel=\"nofollow noopener x\" target=\"_blank\">http://a.com</a>"
        ),
    ]

    @Test("urlize of other values, and beside punctuation", arguments: urlizeEdgesCases)
    func urlizeEdges(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let attributeCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{% for m in ['a', 'b'] %}{{ loop|attr('index') }}{{ loop|attr('last') }}{{ (loop|attr('cycle'))(1, 2) }}{{ loop|attr('items') is defined }}{% endfor %}",
            output: "1False1False2True2False"
        ),
        Jinja2Case(
            template:
                "{% set g = [{'role': 'user'}]|groupby('role')|first %}{{ g|attr('grouper') }}{{ g|attr('list') }}",
            output: "user[{'role': 'user'}]"
        ),
        Jinja2Case(
            template: "{% set c = cycler('a', 'b') %}{{ c|attr('current') }}{{ (c|attr('next'))() }}",
            output: "aa"
        ),
        Jinja2Case(
            template: "{{ {'a': 1}|attr('a') is defined }}{{ namespace(a=1)|attr('a') }}{{ 'x'|attr(name='upper')() }}",
            output: "False1X"
        ),
        Jinja2Case(
            template:
                "{% set r = {'reset': range} %}{% set c = {'cycle': range} %}{{ r|list }}{{ r|length }}{{ r|attr('reset') is defined }}{{ c|list }}{{ c|attr('cycle') is defined }}",
            output: "['reset']1False['cycle']False"
        ),
    ]

    @Test("attr of loop, groups, cyclers, and other values", arguments: attributeCases)
    func attributes(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let affixCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ 'user'.startswith('us', 0) }}{{ 'user'.startswith('er', -2) }}{{ 'user'.startswith('se', 1, 3) }}{{ 'user'.startswith('se', 1, 2) }}{{ 'user'.startswith('u', none, none) }}{{ 'user'.startswith('u', true) }}",
            output: "TrueTrueTrueFalseTrueFalse"
        ),
        Jinja2Case(
            template:
                "{{ 'assistant'.endswith('ant', 1) }}{{ 'assistant'.endswith('st', 0, -4) }}{{ 'ab'.endswith('ab', 1) }}{{ 'ab'.endswith('b', -9, 9) }}",
            output: "TrueFalseFalseTrue"
        ),
        Jinja2Case(
            template: "{{ 'ab'.startswith('', 2) }}{{ 'ab'.startswith('', 3) }}{{ 'ab'.endswith('', 2, 1) }}",
            output: "TrueFalseFalse"
        ),
        Jinja2Case(
            template: "{{ s.startswith('e') }}{{ s.startswith(t, 1) }}{{ s.endswith(t) }}",
            context: #"{"s": "e\u0301", "t": "\u0301"}"#,
            output: "TrueTrueTrue"
        ),
    ]

    @Test("startswith and endswith with a start and an end", arguments: affixCases)
    func affixes(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let argumentTypeCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{{ 'hello'|urlize(false) }}{{ 'hello'|urlize('x') }}{{ 'http://a.com'|urlize(true) }}",
            output: "hellohello<a href=\"http://a.com\" rel=\"noopener\">h...</a>"
        ),
        Jinja2Case(
            template:
                "{{ [1, 2]|select('divisibleby', num=2)|list }}{{ [{'a': 1}]|rejectattr('a', 'divisibleby', num=2)|list }}{{ [0, 1]|select(num=1)|list }}{{ missing|reject(num=1)|list }}",
            output: "[2][{'a': 1}][1][]"
        ),
        Jinja2Case(
            template:
                "{{ [1, 2]|reject('in', seq=[1])|list }}{{ [1]|select('in', seq=missing)|list }}{{ 1 is in missing }}",
            output: "[2][]False"
        ),
        Jinja2Case(
            template:
                "{{ [1, 2, 3]|batch(2.0)|list }}{{ [1, 2]|batch(true)|list }}{{ [1, 2]|batch('')|list }}{{ missing|batch(none, 1)|list }}",
            output: "[[1, 2], [3]][[1], [2]][[1, 2]][]"
        ),
        Jinja2Case(template: "{{ [1, 2]|batch(2.0, 0)|list }}", output: "[[1, 2]]"),
        Jinja2Case(
            template:
                "{{ 'abcdef'|truncate(5, leeway=1.5) }}{{ 'abcdef'|truncate(5.5) }}{{ 'abcdef'|truncate(5, leeway=0) }}",
            output: "abcdefabcdefab..."
        ),
        Jinja2Case(
            template: "{{ 'a b c'.split(maxsplit=true) }}{{ 'a-b'.split(sep='-') }}",
            output: "['a', 'b c']['a', 'b']"
        ),
    ]

    @Test("Types of arguments", arguments: argumentTypeCases)
    func argumentTypes(_ c: Jinja2Case) throws {
        try c.check()
    }

    @Test(
        "Arguments that Jinja2 refuses",
        arguments: [
            "{{ [1]|map|list }}", "{{ [1]|map(none)|list }}", "{{ [1]|select(1)|list }}", "{{ [1]|selectattr|list }}",
            "{{ 'abc'|truncate(3, leeway=-1) }}", "{{ 'abc'|truncate('3') }}",
            "{{ 'abcdefghi'|truncate(3.5, leeway=0) }}",
            "{{ 1|round(method='x') }}", "{{ 1|round(0, 1) }}", "{{ 'bad'|filesizeformat }}",
            "{{ none|filesizeformat }}",
            "{{ 'http://a.com'|urlize('x') }}", "{{ [1]|batch(2.0, 0)|list }}", "{{ cycler(1)|list }}",
            "{{ 'a'.startswith('a', '0') }}", "{{ 'a'.startswith(prefix='a') }}", "{{ 'a'.startswith('a', 0, 1, 2) }}",
            "{{ [1, 2]|select('eq', b=2)|list }}", "{{ [1, 2]|reject('lessthan', b=2)|list }}",
            "{{ [1, 2]|reject('in', seq=none)|list }}", "{{ 1 is in none }}", "{{ 1 is in 5 }}",
            "{{ [1, 2]|reject('divisibleby', num=0)|list }}", "{{ 1.5 is divisibleby 0 }}",
            "{{ 1 is divisibleby(0.0) }}",
            "{{ 'a'.split('') }}", "{{ 'a'.split(1) }}", "{{ 'a'.split(' ', none) }}",
        ]
    )
    func refusedArguments(_ template: String) {
        #expect(throws: JinjaError.self) { try Template(template).render([:]) }
    }
}
