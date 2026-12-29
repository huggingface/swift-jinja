import Testing

@testable import Jinja

/// Templates with the results that Jinja2 3.1.6 gives for them; see ``Jinja2Case``.
@Suite("Strings are sequences of code points")
struct CodePointTests {
    static let codePointsCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ '\u{1F44B}\u{1F3FD}'|length }}|{{ '\u{1F44B}\u{1F3FD}'[0] }}|{{ '\u{1F44B}\u{1F3FD}'[-1] }}|{{ 'e\u{301}x'[1:] }}|{{ 'e\u{301}x'[::-1] }}",
            output: "2|\u{1F44B}|\u{1F3FD}|\u{301}x|x\u{301}e"
        ),
        Jinja2Case(
            template:
                "{{ 'e\u{301}'|list }}|{{ 'e\u{301}x'|reverse }}|{{ 'e\u{301}x'|first }}|{{ 'e\u{301}x'|last }}|{{ 'e\u{301}x'|batch(2)|list }}",
            output: "['e', '\u{301}']|x\u{301}e|e|x|[['e', '\u{301}'], ['x']]"
        ),
        Jinja2Case(
            template:
                "{{ '\u{E9}' == 'e\u{301}' }}|{{ '\u{E9}' in 'e\u{301}' }}|{{ 'e' in 'e\u{301}' }}|{{ '\u{E9}' in ['e\u{301}'] }}|{{ ['\u{E9}','e\u{301}']|unique|list }}",
            output: "False|False|True|False|['\u{E9}', 'e\u{301}']"
        ),
        Jinja2Case(
            template:
                "{{ ['\u{E9}','e\u{301}','f','\u{FFFD}','\u{1F44B}']|sort }}|{{ '\u{E9}' < 'f' }}|{{ '\u{FFFD}' < '\u{1F44B}' }}|{{ ['\u{E9}','z']|max }}",
            output: "['e\u{301}', 'f', '\u{E9}', '\u{FFFD}', '\u{1F44B}']|False|True|\u{E9}"
        ),
        Jinja2Case(
            template:
                "{{ 'e\u{301}e'.replace('e','x') }}|{{ 'e\u{301}'.split('e') }}|{{ 'e\u{301}'.startswith('e') }}|{{ 'xe\u{301}'.endswith('\u{301}') }}|{{ 'e\u{301}'|replace('', '-') }}",
            output: "x\u{301}x|['', '\u{301}']|True|True|-e-\u{301}-"
        ),
        Jinja2Case(
            template:
                "{{ 'e\u{301}\u{1F44B}\u{1F3FD}'|center(8) }}|{{ '\u{1F44B}\u{1F3FD}\u{1F44B}\u{1F3FD} aa'|truncate(4, true, '', 0) }}|{{ 'e\u{301} '|trim }}|{{ 'e\u{301}'|trim('\u{301}') }}",
            output: "  e\u{301}\u{1F44B}\u{1F3FD}  |\u{1F44B}\u{1F3FD}\u{1F44B}\u{1F3FD}|e\u{301}|e"
        ),
        Jinja2Case(
            template:
                "{{ '\u{301}a'.strip('a') }}|{{ 'a\r\nb'|length }}|{{ 'a\r\nb'[1] }}|{{ 'aa\r\n'.rstrip() }}|{{ '\r\n'|list|length }}|{{ 'a-b-c'.rsplit('-',1) if false }}",
            output: "\u{301}|3|\n|aa|1|"
        ),
        Jinja2Case(
            template:
                "{{ 'abcabc'.replace('abc','x',1) }}|{{ 'aaa'.replace('aa','b') }}|{{ 'a,b,,c'.split(',') }}|{{ 'a,b,,c'.split(',',2) }}|{{ 'abc'.replace('','-',2) }}|{{ ''.replace('','-') }}|{{ ''.split(',') }}",
            output: "xabc|ba|['a', 'b', '', 'c']|['a', 'b', ',c']|-a-bc|-|['']"
        ),
        Jinja2Case(
            template:
                "{{ 'xxabxx'.strip('x') }}|{{ 'xxabxx'.lstrip('x') }}|{{ 'xxabxx'.rstrip('x') }}|{{ '\u{1C} a\u{200B} '.strip()|length }}|{{ 'abc'[5] is defined }}|{{ 'abc'[-4] is defined }}|{{ 'abc'[-3] }}",
            output: "ab|abxx|xxab|2|False|False|a"
        ),
    ]

    @Test("strings are sequences of code points", arguments: codePointsCases)
    func codePoints(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let decomposedKeysCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{% set d = {'\u{E9}': 1, 'e\u{301}': 2} %}{{ d }}{{ d['\u{E9}'] }}{{ d['e\u{301}'] }}{{ d|length }}{{ 'e\u{301}' in {'\u{E9}': 1} }}{{ {'\u{E9}': 1} == {'e\u{301}': 1} }}",
            output: "{'\u{E9}': 1, 'e\u{301}': 2}122FalseFalse"
        ),
        Jinja2Case(
            template:
                "{{ {'\u{E9}': 1}|xmlattr }}{{ dict(a=1)|pprint }}{{ ['\u{E9}', 'z', 'e\u{301}']|min }}{{ '\u{E9}' is eq 'e\u{301}' }}",
            output: " \u{E9}=\"1\"{'a': 1}e\u{301}False"
        ),
    ]

    @Test("dictionary keys are sequences of code points", arguments: decomposedKeysCases)
    func decomposedKeys(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let combiningMarksCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{{ s|striptags }}",
            context: #"{"s": "\u0600&lt;b"}"#,
            output: "\u{600}<b"
        ),
        Jinja2Case(
            template: "{{ s|e }}|{{ s|forceescape }}|{{ s|escape|length }}",
            context:
                #"{"s": "<\u0301b>\u0301 &\u0301 \"\u0301 '\u0301 \\\u0301 \n\u0301", "k": "a\u0301b", "h": "&\u0301amp; &amp;\u0301 <\u0301b>\u0301x</b>\u0301y", "f": 1e+22, "o": {"<\u0301b>\u0301 &\u0301 \"\u0301 '\u0301 \\\u0301 \n\u0301": "<\u0301b>\u0301 &\u0301 \"\u0301 '\u0301 \\\u0301 \n\u0301"}}"#,
            output:
                "&lt;\u{301}b&gt;\u{301} &amp;\u{301} &#34;\u{301} &#39;\u{301} \\\u{301} \n\u{301}|&lt;\u{301}b&gt;\u{301} &amp;\u{301} &#34;\u{301} &#39;\u{301} \\\u{301} \n\u{301}|38"
        ),
        Jinja2Case(
            template: "{{ s|tojson }}|{{ o|tojson }}",
            context:
                #"{"s": "<\u0301b>\u0301 &\u0301 \"\u0301 '\u0301 \\\u0301 \n\u0301", "k": "a\u0301b", "h": "&\u0301amp; &amp;\u0301 <\u0301b>\u0301x</b>\u0301y", "f": 1e+22, "o": {"<\u0301b>\u0301 &\u0301 \"\u0301 '\u0301 \\\u0301 \n\u0301": "<\u0301b>\u0301 &\u0301 \"\u0301 '\u0301 \\\u0301 \n\u0301"}}"#,
            output:
                #""\u003c\u0301b\u003e\u0301 \u0026\u0301 \"\u0301 \u0027\u0301 \\\u0301 \n\u0301"|{"\u003c\u0301b\u003e\u0301 \u0026\u0301 \"\u0301 \u0027\u0301 \\\u0301 \n\u0301": "\u003c\u0301b\u003e\u0301 \u0026\u0301 \"\u0301 \u0027\u0301 \\\u0301 \n\u0301"}"#
        ),
        Jinja2Case(
            template: "{{ h|striptags }}|{{ {'a': s}|xmlattr }}|{{ [s] }}|{{ s|pprint }}|{{ o }}",
            context:
                #"{"s": "<\u0301b>\u0301 &\u0301 \"\u0301 '\u0301 \\\u0301 \n\u0301", "k": "a\u0301b", "h": "&\u0301amp; &amp;\u0301 <\u0301b>\u0301x</b>\u0301y", "f": 1e+22, "o": {"<\u0301b>\u0301 &\u0301 \"\u0301 '\u0301 \\\u0301 \n\u0301": "<\u0301b>\u0301 &\u0301 \"\u0301 '\u0301 \\\u0301 \n\u0301"}}"#,
            output:
                "&\u{301}amp; &\u{301} \u{301}x\u{301}y| a=\"&lt;\u{301}b&gt;\u{301} &amp;\u{301} &#34;\u{301} &#39;\u{301} \\\u{301} \n\u{301}\"|['<\u{301}b>\u{301} &\u{301} \"\u{301} \\'\u{301} \\\\\u{301} \\n\u{301}']|'<\u{301}b>\u{301} &\u{301} \"\u{301} \\'\u{301} \\\\\u{301} \\n\u{301}'|{'<\u{301}b>\u{301} &\u{301} \"\u{301} \\'\u{301} \\\\\u{301} \\n\u{301}': '<\u{301}b>\u{301} &\u{301} \"\u{301} \\'\u{301} \\\\\u{301} \\n\u{301}'}"
        ),
        Jinja2Case(
            template:
                "{{ s|urlencode }}|{{ s|title }}|{{ s.split('<') }}|{{ s|indent }}|{{ s|wordcount }}|{{ s|trim('<\u{301}') }}",
            context:
                #"{"s": "<\u0301b>\u0301 &\u0301 \"\u0301 '\u0301 \\\u0301 \n\u0301", "k": "a\u0301b", "h": "&\u0301amp; &amp;\u0301 <\u0301b>\u0301x</b>\u0301y", "f": 1e+22, "o": {"<\u0301b>\u0301 &\u0301 \"\u0301 '\u0301 \\\u0301 \n\u0301": "<\u0301b>\u0301 &\u0301 \"\u0301 '\u0301 \\\u0301 \n\u0301"}}"#,
            output:
                "%3C%CC%81b%3E%CC%81%20%26%CC%81%20%22%CC%81%20%27%CC%81%20%5C%CC%81%20%0A%CC%81|<\u{301}b>\u{301} &\u{301} \"\u{301} '\u{301} \\\u{301} \n\u{301}|['', '\u{301}b>\u{301} &\u{301} \"\u{301} \\'\u{301} \\\\\u{301} \\n\u{301}']|<\u{301}b>\u{301} &\u{301} \"\u{301} '\u{301} \\\u{301} \n    \u{301}|1|b>\u{301} &\u{301} \"\u{301} '\u{301} \\\u{301} \n"
        ),
        Jinja2Case(
            template: "{{ s|tojson }}|{{ o|tojson }}",
            context:
                #"{"s": "<\u0301b>\u0301 &\u0301 \"\u0301 '\u0301 \\\u0301 \n\u0301", "k": "a\u0301b", "h": "&\u0301amp; &amp;\u0301 <\u0301b>\u0301x</b>\u0301y", "f": 1e+22, "o": {"<\u0301b>\u0301 &\u0301 \"\u0301 '\u0301 \\\u0301 \n\u0301": "<\u0301b>\u0301 &\u0301 \"\u0301 '\u0301 \\\u0301 \n\u0301"}}"#,
            isTransformers: true,
            output:
                "\"<\u{301}b>\u{301} &\u{301} \\\"\u{301} '\u{301} \\\\\u{301} \\n\u{301}\"|{\"<\u{301}b>\u{301} &\u{301} \\\"\u{301} '\u{301} \\\\\u{301} \\n\u{301}\": \"<\u{301}b>\u{301} &\u{301} \\\"\u{301} '\u{301} \\\\\u{301} \\n\u{301}\"}"
        ),
    ]

    @Test("a combining mark doesn't hide the character before it", arguments: combiningMarksCases)
    func combiningMarks(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let limitsCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ s.replace('e','x',false) }}|{{ s.replace('e','x',true) }}|{{ s.split('e',false) }}|{{ s|replace('e','x',false) }}|{{ s|replace('e','x',true) }}|{{ s|replace('e','x',none) }}",
            context: #"{"s":"e\u0301e"}"#,
            output: "e\u{301}e|x\u{301}e|['e\u{301}e']|e\u{301}e|x\u{301}e|x\u{301}x"
        )
    ]

    @Test("a Boolean limit is 0 or 1", arguments: limitsCases)
    func limits(_ c: Jinja2Case) throws {
        try c.check()
    }

    @Test(
        "a limit must be an integer",
        arguments: [
            "{{ 'a'|replace('a', 'b', 1.5) }}", "{{ 'a'|replace('a', 'b', '1') }}", "{{ 'a'.replace('a', 'b', 1.5) }}",
            "{{ 'a'.replace('a', 'b', none) }}",
        ]
    )
    func refusedLimits(_ template: String) {
        #expect(throws: JinjaError.self) { try Template(template).render([:]) }
    }

    static let nestedCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ [t] in [[s]] }}{{ [t] in [[t]] }}{{ (t,) is in [(s,)] }}{{ {'a': t} in [{'a': s}] }}{{ [t, (missing, 233)]|unique|list|length }}{{ [(t,), (s,), (t,)]|unique|list|length }}",
            context: #"{"s":"e\u0301","t":"\u00e9"}"#,
            output: "FalseTrueFalseFalse22"
        )
    ]

    @Test("values and keys compare by code points", arguments: nestedCases)
    func nested(_ c: Jinja2Case) throws {
        try c.check()
    }

    @Test("keys that are canonically equivalent have an order")
    func keyOrder() {
        let decomposed = ObjectKey.string("e\u{301}")
        let precomposed = ObjectKey.string("\u{E9}")
        #expect(decomposed != precomposed)
        #expect(decomposed < precomposed)
        #expect(precomposed.compare(decomposed) == .orderedDescending)
        #expect(precomposed.compare(precomposed) == .orderedSame)
        #expect(ObjectKey.string("A").compare("a", options: .caseInsensitive) == .orderedSame)
        #expect(Value.string("e\u{301}") != Value.string("\u{E9}"))
    }

    static let separatorsCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ [{'a': {u: 1}}]|map(attribute='a.' + u)|list }}|{{ [{'a': 1, u: 2}, {'a': 1, u: 1}]|sort(attribute='a,' + u)|map(attribute=u)|list }}",
            context: #"{"u":"\u0301"}"#,
            output: "[1]|[1, 2]"
        ),
        Jinja2Case(
            template: "{{ ('{:' + u + '>3}').format('a') }}|{{ ('{!r:' + u + '^5}').format('a') }}",
            context: #"{"u":"\u0301"}"#,
            output: "\u{301}\u{301}a|\u{301}'a'\u{301}"
        ),
        Jinja2Case(
            template: "{{ 'http://a.com'|urlize(rel=t ~ ' ' ~ s) }}",
            context: #"{"s":"e\u0301","t":"\u00e9"}"#,
            output: "<a href=\"http://a.com\" rel=\"e\u{301} noopener \u{E9}\">http://a.com</a>"
        ),
    ]

    @Test("a combining mark after a separator", arguments: separatorsCases)
    func separators(_ c: Jinja2Case) throws {
        try c.check()
    }

    /// A string that is copied for each code point takes minutes here.
    @Test("replacing an empty string takes linear time", .timeLimit(.minutes(1)))
    func emptyReplacement() throws {
        let count = 1_000_000
        let text = Value.string(String(repeating: "a", count: count))
        #expect(try Template("{{ s.replace('', '-') }}").render(["s": text]).utf8.count == 2 * count + 1)
    }

    @Test("random picks a code point")
    func randomCodePoint() throws {
        let mark: Value = "e\u{301}"
        let picks = try (0 ..< 200).map { _ in try Template("{{ s|random }}").render(["s": mark]) }
        #expect(Set(picks) == ["e", "\u{301}"])
        #expect(try Template("{{ ''|random is defined }}").render([:]) == "False")
    }

    static let keywordNamesCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{{ dict(e\u{301}=7) }}|{{ dict(e\u{301}=7).\u{E9} }}|{{ dict(e\u{301}=7).e\u{301} }}",
            output: "{'\u{E9}': 7}|7|"
        ),
        Jinja2Case(template: "{{ namespace(e\u{301}=7).\u{E9} }}|{{ dict(\u{FB01}=7) }}", output: "7|{'fi': 7}"),
        Jinja2Case(
            template: "{{ '{\u{E9}}'.format(e\u{301}=7) }}|{{ '%(\u{E9})s'|format(e\u{301}=7) }}",
            output: "7|7"
        ),
        Jinja2Case(
            template: "{% macro m(\u{E9}) %}{{ \u{E9} }}{% endmacro %}{{ m(e\u{301}=7) }}{{ m(\u{E9}=8) }}",
            output: "78"
        ),
    ]

    @Test("the name of a keyword argument is in the form NFKC", arguments: keywordNamesCases)
    func keywordNames(_ c: Jinja2Case) throws {
        try c.check()
    }

    @Test(
        "a keyword argument in the form NFKC doesn't match another form",
        arguments: [
            "{{ '{e\u{301}}'.format(e\u{301}=7) }}", "{{ '{e\u{301}}'.format(\u{E9}=7) }}",
            "{{ dict(e\u{301}=7, \u{E9}=8) }}",
            "{{ dict(\u{FB01}=7, fi=8) }}",
        ]
    )
    func refusedKeywordNames(_ template: String) {
        #expect(throws: JinjaError.self) { try Template(template).render([:]) }
    }

    @Test("templates that differ in code points aren't equal")
    func templateEquality() throws {
        let precomposed = try Template("{{ '\u{E9}'|length }}")
        #expect(try precomposed != Template("{{ 'e\u{301}'|length }}"))
        #expect(try Template("\u{E9}") != Template("e\u{301}"))
        #expect(try precomposed == Template("{{'\u{E9}' | length}}"))
        #expect(try Set([precomposed, Template("{{ '\u{E9}'|length }}")]).count == 1)
    }
}
