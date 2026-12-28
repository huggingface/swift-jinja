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
}
