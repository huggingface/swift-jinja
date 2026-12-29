import Testing

@testable import Jinja

/// Templates with the results that Jinja2 3.1.6 gives for them; see ``Jinja2Case``.
@Suite("Format numbers and strings like Python")
struct NumberFormatTests {
    static let numberFormatsCases: [Jinja2Case] = [
        Jinja2Case(template: "{{ '[%r]'|format('a b') }}", output: "['a b']"),
        Jinja2Case(template: "{{ '[%r]'|format('abc') }}", output: "['abc']"),
        Jinja2Case(template: "{{ '[%r]'|format(true) }}", output: "[True]"),
        Jinja2Case(template: "{{ '%*d|%-*d|%.*f'|format(5,1,5,2,2,3.14159) }}", output: "    1|2    |3.14"),
        Jinja2Case(
            template:
                "{{ '%s'|format([1,'a']) }}|{{ '%r'|format('a') }}|{{ '%s'|format(none) }}|{{ '%s'|format(missing) }}",
            output: "[1, 'a']|'a'|None|"
        ),
        Jinja2Case(template: "{{ '{:>{w}}|{:{}}'.format(1,2,5,w=4) }}", output: "   1|    2"),
        Jinja2Case(template: "{{ '{!a}|{!r:>6}|{!s:<4}|'.format('\u{E9}','a',1) }}", output: "'\\xe9'|   'a'|1   |"),
        Jinja2Case(template: "{{ '{0:>4}{1:<4}{0}'.format(1,2) }}", output: "   12   1"),
        Jinja2Case(
            template:
                "{{ '{i:,}|{i:_}|{i:015,}|{i:+d}|{n:#x}|{n:#010b}|{n:_X}|{n:o}|{n:c}|{n:e}|{n:%}'.format(i=i, n=n) }}",
            context:
                #"{"i": -1234567, "n": 255, "f": -2.675, "g": 1234567.891, "t": 1e-05, "z": -0.0, "b": true, "s": "n\u00e9"}"#,
            output:
                "-1,234,567|-1_234_567|-00,001,234,567|-1234567|0xff|0b11111111|FF|377|\u{FF}|2.550000e+02|25500.000000%"
        ),
        Jinja2Case(
            template:
                "{{ '{f:.2f}|{f:8.1f}|{f:<8.1f}|{f:^+9.2f}|{f:010.3f}|{g:,.1f}|{g:,}|{g:.3}|{g:.3g}|{g:E}|{g:.0f}|{t:}|{t:.1}|{t:g}|{z:.0f}|{z:z.0f}|{z:.1%}'.format(f=f, g=g, t=t, z=z) }}",
            context:
                #"{"i": -1234567, "n": 255, "f": -2.675, "g": 1234567.891, "t": 1e-05, "z": -0.0, "b": true, "s": "n\u00e9"}"#,
            output:
                "-2.67|    -2.7|-2.7    |  -2.67  |-00002.675|1,234,567.9|1,234,567.891|1.23e+06|1.23e+06|1.234568E+06|1234568|1e-05|1e-05|1e-05|-0|0|-0.0%"
        ),
        Jinja2Case(
            template:
                "{{ '{b:>5}|{b:d}|{s:>5}|{s:*^6}|{s:.1}|{s:05}|{s:5s}|{n:>4}|{n:\u{65E5}^7}|{n:*=+6}'.format(n=n, b=b, s=s) }}",
            context:
                #"{"i": -1234567, "n": 255, "f": -2.675, "g": 1234567.891, "t": 1e-05, "z": -0.0, "b": true, "s": "n\u00e9"}"#,
            output:
                "    1|1|   n\u{E9}|**n\u{E9}**|n|n\u{E9}000|n\u{E9}   | 255|\u{65E5}\u{65E5}255\u{65E5}\u{65E5}|+**255"
        ),
        Jinja2Case(
            template: "{{ '%d|%5d|%-5d|%05d|%+d|% d|%.5d|%x|%#X|%#o'|format(n, n, n, n, n, n, n, n, n, n) }}",
            context:
                #"{"i": -1234567, "n": 255, "f": -2.675, "g": 1234567.891, "t": 1e-05, "z": -0.0, "b": true, "s": "n\u00e9"}"#,
            output: "255|  255|255  |00255|+255| 255|00255|ff|0XFF|0o377"
        ),
        Jinja2Case(
            template: "{{ '%.2f|%8.1f|%-8.1f|%+.0f|%e|%G|%g|%010.2f|%d|%s'|format(g, g, g, g, g, g, g, g, g, g) }}",
            context:
                #"{"i": -1234567, "n": 255, "f": -2.675, "g": 1234567.891, "t": 1e-05, "z": -0.0, "b": true, "s": "n\u00e9"}"#,
            output:
                "1234567.89|1234567.9|1234567.9|+1234568|1.234568e+06|1.23457E+06|1.23457e+06|1234567.89|1234567|1234567.891"
        ),
        Jinja2Case(
            template: "{{ '%5s|%-5s|%.1s|%c|%c|%5.1f%%|%d'|format(s, s, s, 'x', n, f, b) }}",
            context:
                #"{"i": -1234567, "n": 255, "f": -2.675, "g": 1234567.891, "t": 1e-05, "z": -0.0, "b": true, "s": "n\u00e9"}"#,
            output: "   n\u{E9}|n\u{E9}   |n|x|\u{FF}| -2.7%|1"
        ),
        Jinja2Case(
            template:
                "{{ '{:zF}|{:zE}|{:zG}|{:zf}|{:z.1f}|{:z.0e}'.format(x|float, x|float, x|float, x|float, -0.01, -0.0) }}",
            context: #"{"x":"-inf"}"#,
            output: "-INF|-INF|-INF|-inf|0.0|0e+00"
        ),
    ]

    @Test("format specs and percent formats", arguments: numberFormatsCases)
    func numberFormats(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let percentOperatorCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ '%s' % 1 }}|{{ '%s %s' % (1, 'a') }}|{{ '%s' % [1, 2] }}|{{ '%s' % (1,) }}|{{ '%s' % true }}|{{ '%s%%' % none }}",
            output: "1|1 a|[1, 2]|1|True|None%"
        ),
        Jinja2Case(
            template: "{{ '%(a)s' % {'a': 1} }}|{{ '%s' % {'a': 1} }}|{{ '%s %(a)s' % {'a': 1, 'b': 2} }}",
            output: "1|{'a': 1}|{'a': 1, 'b': 2} 1"
        ),
        Jinja2Case(
            template:
                "{{ 'a' % {} }}{{ 'b' % {'b': 1} }}{{ 'c' % [1] }}{{ 'd' % () }}{{ 'e' % missing }}{{ '%s' % missing }}",
            output: "abcde"
        ),
        Jinja2Case(
            template:
                "{{ x % 3 }}|{{ '%*d' % (3, 4) }}|{{ '%d' % 1.5 }}|{{ '<%s>' % 'a'|upper ~ 'b' }}|{{ '%s' % namespace(a=1) }}",
            context: #"{"x":"%05d"}"#,
            output: "00003|  4|1|<A>b|<Namespace {'a': 1}>"
        ),
    ]

    @Test("% formats a string", arguments: percentOperatorCases)
    func percentOperator(_ c: Jinja2Case) throws {
        try c.check()
    }

    @Test(
        "% refuses values that don't fit the format",
        arguments: [
            "{{ 'a' % 1 }}",
            "{{ 'a' % none }}",
            "{{ '%s' % () }}",
            "{{ '%s' % (1, 2) }}",
            "{{ '%s %s' % [1, 2] }}",
            "{{ '%(a)s' % 'x' }}",
            "{{ '%(a)s' % [1] }}",
            "{{ '%(a)s' % {'b': 1} }}",
            "{{ 'a' % namespace(a=1) }}",
            "{{ '%5%' % {} }}",
            "{{ '%s%5%' % 1 }}",
            "{{ '%s%-%' % (1, 2) }}",
            "{{ '%(a)%' % {'a': 1} }}",
            "{{ '%5%'|format }}",
            "{{ 1 % 'a' }}",
        ]
    )
    func refusedPercentOperator(_ template: String) {
        #expect(throws: JinjaError.self) { try Template(template).render(["x": .null]) }
    }

    static let keywordCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{{ '%s'|format(z=1, a=2) }}|{{ ['%s']|map('format', z=1, a=2)|join }}",
            output: "{'z': 1, 'a': 2}|{'z': 1, 'a': 2}"
        ),
        Jinja2Case(
            template:
                "{% filter format(z=1, a=2) %}%s{% endfilter %}{% set x|format(d=1, c=2) %}%s{% endset %}|{{ x }}",
            output: "{'z': 1, 'a': 2}|{'d': 1, 'c': 2}"
        ),
        Jinja2Case(
            template: "{{ '%s'|format(z='%s'|format(d=1, c=2), a=2) }}",
            output: #"{'z': "{'d': 1, 'c': 2}", 'a': 2}"#
        ),
        Jinja2Case(template: "{{ '%(self)s%(args)s'|format(self=4, args=2) }}", output: "42"),
    ]

    @Test("filters keep the order of keyword arguments", arguments: keywordCases)
    func keywordOrder(_ c: Jinja2Case) throws {
        try c.check()
    }

    @Test(
        "a keyword argument can't repeat a filter's own parameter",
        arguments: [
            "{{ '%(value)s'|format(value=42) }}",
            "{{ []|map('upper', value=1)|list }}",
            "{{ []|map(attribute='a', context=1)|list }}",
            "{{ []|select(value=1)|list }}",
            "{{ []|reject('odd', context=1)|list }}",
            "{{ []|selectattr('a', value=1)|list }}",
            "{{ []|rejectattr('a', context=1)|list }}",
        ]
    )
    func repeatedParameter(_ template: String) {
        #expect(throws: JinjaError.self) { try Template(template).render([:]) }
    }

    /// A string that is copied for each field takes minutes here.
    @Test("many replacement fields take linear time", .timeLimit(.minutes(1)))
    func manyFields() throws {
        let fields = 1_000_000
        let result = try Template("{{ x.format(1) }}").render(["x": .string(String(repeating: "{0}", count: fields))])
        #expect(result.utf8.count == fields)
    }
}
