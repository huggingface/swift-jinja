import Testing

@testable import Jinja

/// Templates with the results that Jinja2 3.1.6 gives for them; see ``Jinja2Case``.
@Suite("Values like Python")
struct PythonValueTests {
    static let concatenationCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{{ 1 ~ 2 }}{{ none ~ true }}{{ [1] ~ {'a': 1.0} }}{{ missing ~ 1 }}",
            output: "12NoneTrue[1]{'a': 1.0}1"
        ),
        Jinja2Case(
            template: "{{ 1 ~ 2 + '3' }}{{ '0' + 1 ~ 2 }}",
            output: "123012"
        ),
    ]

    @Test("~ joins the strings of any two values", arguments: concatenationCases)
    func concatenation(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let arithmeticCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ true + 1 }}{{ true + true }}{{ true * 3 }}{{ 'ab' * true }}{{ 5 - true }}{{ 1.5 + true }}{{ 3 % true }}{{ true / 2 }}{{ true ** 2 }}{{ -true }}{{ +false }}{{ 7 // true }}",
            output: "223ab42.500.51-107"
        ),
        Jinja2Case(
            template: "{{ [1, 2] * 2 }}{{ 0 * [1] }}{{ [none] * -1 }}{{ [] * 3 }}{{ [1] * true }}",
            output: "[1, 2, 1, 2][][][][1]"
        ),
        Jinja2Case(
            template:
                "{{ 5.5 % 2 }}|{{ -5.5 % 2 }}|{{ 5.5 % -2 }}|{{ 4.0 % 2 }}|{{ -4.0 % 2 }}|{{ 4 % -2.0 }}|{{ 0.3 % 0.1 }}",
            output: "1.5|0.5|-0.5|0.0|0.0|-0.0|0.09999999999999998"
        ),
        Jinja2Case(
            template: "{{ a / b }}|{{ b / a }}|{{ a / 3 }}|{{ 3 / a }}|{{ -a / 7 }}|{{ a / 1 }}|{{ 1 / a }}",
            context: #"{"a": 9007199254740993, "b": 9223372036854775807}"#,
            output:
                "0.0009765625000000002|1023.9999999999999|3002399751580331.0|3.330669073875469e-16|-1286742750677284.8|9007199254740992.0|1.1102230246251564e-16"
        ),
        Jinja2Case(
            template: "{{ x // 7 }}|{{ x % 7 }}|{{ -x // 3.5 }}",
            context: #"{"x": 1e22}"#,
            output: "1.4285714285714287e+21|4.0|-2.8571428571428574e+21"
        ),
        Jinja2Case(
            template: "{{ (a - 1) / b }}|{{ b / (a + 2) }}|{{ -b / (b - 1) }}|{{ 1099511627776 / a }}",
            context: #"{"a": 9007199254740993, "b": 9223372036854775807}"#,
            output: "0.0009765625|1023.9999999999997|-1.0|0.00012207031249999999"
        ),
        Jinja2Case(
            template: "{{ 0 / -9007199254740993 }}|{{ 0 / 9007199254740993 }}|{{ false / -9007199254740993 }}",
            output: "-0.0|0.0|-0.0"
        ),
        Jinja2Case(
            template: "{{ n ** 2 }}|{{ 0.0 ** -n }}|{{ 2.0 ** n }}|{{ 0.0 ** 0 }}|{{ 2 ** -1 }}",
            context: #"{"n": 1e999}"#,
            output: "inf|inf|inf|1.0|0.5"
        ),
    ]

    @Test("Arithmetic with booleans, lists, floats, and large integers", arguments: arithmeticCases)
    func arithmetic(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let floorDivisionCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{{ 7.5 // 2 }}|{{ -7.5 // 2 }}|{{ 7 // -2.0 }}|{{ 1.0 // 3 }}|{{ -0.0 // 1 }}|{{ 0.3 // 0.1 }}",
            output: "3.0|-4.0|-4.0|0.0|-0.0|2.0"
        )
    ]

    @Test("Floor division of floats", arguments: floorDivisionCases)
    func floorDivision(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let comparisonCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ {'a': 1, 'b': 2} == {'b': 2, 'a': 1} }}{{ {'a': 1, 'b': 2} != {'b': 2, 'a': 1} }}{{ {'a': 1, 'b': 2} == {'b': 1, 'a': 2} }}{{ {'a': 1} == {'a': 1, 'b': 2} }}",
            output: "TrueFalseFalseFalse"
        ),
        Jinja2Case(
            template:
                "{{ {'a': 1, 'b': {'c': 1, 'd': 2.0}} in [{'b': {'d': 2, 'c': true}, 'a': 1}] }}{{ [{'a': 1, 'b': 2}] == [{'b': 2, 'a': 1}] }}",
            output: "TrueTrue"
        ),
        Jinja2Case(
            template: "{{ [{'a': 1, 'b': 2}] is in [[{'b': 2, 'a': 1}]] }}{{ {'a': none} == {'b': none} }}",
            output: "TrueFalse"
        ),
        Jinja2Case(
            template:
                "{{ [[2, 'b'], [1, 'a']]|sort }}{{ [[1, 2], [1]]|min }}{{ [1, 2] < [1, 3] }}{{ [1] <= [1] }}{{ [[1, {'a': 1, 'b': 2}, 3], [1, {'b': 2, 'a': 1}, 2]]|sort }}{{ (1, 2) > (1,) }}",
            output: "[[1, 'a'], [2, 'b']][1]TrueTrue[[1, {'b': 2, 'a': 1}, 2], [1, {'a': 1, 'b': 2}, 3]]True"
        ),
    ]

    @Test("Equality, order, and membership", arguments: comparisonCases)
    func comparison(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let membershipTestsCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ 2 is in ['a', 2] }}{{ missing is in ['a', none] }}{{ none is in [none] }}{{ true is in [1] }}{{ 'a' is in 'abc' }}{{ 'a' is in {'a': 1} }}{{ 1 is in {'a': 1} }}",
            output: "TrueFalseTrueTrueTrueTrueFalse"
        ),
        Jinja2Case(
            template:
                "{{ [{'a': 1}, {}]|selectattr('a', 'in', [1, 'b'])|list }}{{ ['a', 1, none]|reject('in', [none, 'a'])|list }}",
            output: "[{'a': 1}][1]"
        ),
        Jinja2Case(
            template:
                "{{ 1 is sameas 1 }}{{ 1 is sameas 'a' }}{{ none is sameas missing }}{{ 1 is sameas 1.0 }}{{ 'a' is not sameas 1 }}{{ [1] is sameas {'a': 1} }}{{ none is sameas none }}",
            output: "TrueFalseFalseFalseTrueFalseTrue"
        ),
    ]

    @Test("The in and sameas tests", arguments: membershipTestsCases)
    func membershipTests(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let caseTestsCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ '' is lower }}{{ '1' is upper }}{{ 'aB' is lower }}{{ 'ab 1' is lower }}{{ 'AB_' is upper }}{{ none is upper }}{{ 1 is lower }}{{ missing is lower }}{{ '\u{DF}' is lower }}{{ '\u{65E5}' is upper }}{{ 0.0000001 is lower }}",
            output: "FalseFalseFalseTrueTrueFalseFalseFalseTrueFalseTrue"
        )
    ]

    @Test("The lower and upper tests", arguments: caseTestsCases)
    func caseTests(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let floatTextCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{{ a }}|{{ b }}|{{ c }}|{{ d ~ 'x' }}|{{ d|string }}|{{ [a, d] }}",
            context: #"{"a": 9007199254740996.0, "b": 1e16, "c": 0.00001, "d": 123456789012345680.0}"#,
            output:
                "9007199254740996.0|1e+16|1e-05|1.2345678901234568e+17x|1.2345678901234568e+17|[9007199254740996.0, 1.2345678901234568e+17]"
        )
    ]

    @Test("Floats print as Python's repr", arguments: floatTextCases)
    func floatText(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let unpackingCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ [1,2,3,4][-1:0:-1] }}{{ [1,2,3][5:-9:-2] }}{{ 'abc'[::-1] }}{{ [1,2,3][true:] }}",
            output: "[4, 3, 2][3, 1]cba[2, 3]"
        ),
        Jinja2Case(
            template:
                "{{ [1, 2, 3][-2:none:none] }}{{ 'abcd'[10:-10:-2] }}{{ [1,2,3,4][-3:-1:1] }}{{ [1,2,3][:-9:-1] }}",
            output: "[2, 3]db[2, 3][3, 2, 1]"
        ),
        Jinja2Case(
            template:
                "{% for g, items in [{'a': 1, 'b': 2}, {'a': 0}, {'a': 1}]|groupby('a') %}{{ g }}{{ items|length }}{% endfor %}",
            output: "0112"
        ),
        Jinja2Case(
            template:
                "{% for a, b in ['xy', {'k': 1, 'l': 2}, [3, 4]] %}{{ a }}{{ b }}{% endfor %}{% set c, d = 'zw' %}{{ d }}",
            output: "xykl34w"
        ),
        Jinja2Case(
            template: "{{ items[a:b:c] }}{{ items[t:] }}{{ items[:b] }}{{ text[a::c] }}",
            context: #"{"items": [1, 2, 3], "text": "abc", "a": 2, "b": null, "c": -1, "t": true}"#,
            output: "[3, 2, 1][2, 3][1, 2, 3]cba"
        ),
        Jinja2Case(
            template:
                "{% set groups = [{'a': 1}, {'a': 2}]|groupby('a')|list %}{% for g in groups %}{% set a, b = g %}{{ a }}{{ b }}{{ g.grouper }}{% endfor %}",
            output: "1[{'a': 1}]12[{'a': 2}]2"
        ),
    ]

    @Test("Slices, and unpacking of groups and strings", arguments: unpackingCases)
    func unpacking(_ c: Jinja2Case) throws {
        try c.check()
    }

    @Test("A dictionary with the keys of a group unpacks as a group")
    func groupForm() throws {
        // Jinja2 unpacks each of these dictionaries into its keys.
        let source = "{% set a, b = d %}{{ a }}-{{ b }}"
        var group: OrderedDictionary<ObjectKey, Value> = ["grouper": 1, "list": 2]
        #expect(try Template(source).render(["d": .object(group)]) == "1-2")
        // The rule depends only on the value, and not on how the dictionary was made.
        group.reserveCapacity(100)
        group["other"] = 3
        group["other"] = nil
        #expect(try Template(source).render(["d": .object(group)]) == "1-2")
        #expect(try Template(source).render(["d": .object(["list": 2, "grouper": 1])]) == "list-grouper")
    }

    static let dictionaryKeyCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ {1: 'a'}[x // 2] }}{{ {1: 'a'}[true] }}{{ {1: 'a'}.get(x // 2) }}{{ {1: 'a'}[1.5] is undefined }}",
            context: #"{"x": 2.0}"#,
            output: "aaaTrue"
        ),
        Jinja2Case(
            template:
                "{{ x / 2 in {1: 'a'} }}{{ (x // 2) is in {1: 'a'} }}{{ true in {1: 'a'} }}{{ 1.5 in {1: 'a'} }}{{ '1e30'|float in {1: 'a'} }}",
            context: #"{"x": 2.0}"#,
            output: "TrueTrueTrueFalseFalse"
        ),
    ]

    @Test("Numbers that equal a dictionary key find it", arguments: dictionaryKeyCases)
    func dictionaryKey(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let undefinedIdentityCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{{ missing is sameas missing }}|{{ ''.a is sameas(''['a']) }}|{{ missing is not sameas(none) }}|{{ 'a' is sameas 'a' }}",
            output: "False|False|True|True"
        )
    ]

    @Test("Two undefined names are not the same object", arguments: undefinedIdentityCases)
    func undefinedIdentity(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let nanOrderCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{% set n = s|float %}{{ 0 >= n }}{{ n <= n }}{{ n < 1 }}{{ n is ge(0) }}{{ n is le(n) }}{{ 1 is gt n }}{{ n == n }}",
            context: #"{"s": "nan"}"#,
            output: "FalseFalseFalseFalseFalseFalseFalse"
        ),
        Jinja2Case(
            template:
                "{% set n = s|float %}{{ [n] is le([1]) }}{{ [n] <= [1] }}{{ [n] >= [1] }}{{ [1] is ge([n]) }}{{ [[n]] <= [[1]] }}{{ [0, 1] <= [0, n] }}{{ [1, n] < [2, 1] }}",
            context: #"{"s": "nan"}"#,
            output: "FalseFalseFalseFalseFalseFalseTrue"
        ),
        Jinja2Case(
            template:
                "{% set n = s|float %}{{ n is sameas n }}{{ n is in [n] }}{{ n in [n] }}{{ n is sameas 1.0 }}{{ n is in [1.0] }}{{ [1, n]|select('in', [n])|list }}",
            context: #"{"s": "nan"}"#,
            output: "TrueTrueTrueFalseFalse[nan]"
        ),
    ]

    @Test("NaN has no order", arguments: nanOrderCases)
    func nanOrder(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let containedNamespaceCases: [Jinja2Case] = [
        Jinja2Case(
            template:
                "{% set n = namespace(a=1) %}{% set n.b = n %}{{ n }}|{{ [n] }}|{{ n|pprint }}|{{ n|string|length }}",
            output:
                "<Namespace {'a': 1, 'b': <Namespace {...}>}>|[<Namespace {'a': 1, 'b': <Namespace {...}>}>]|<Namespace {'a': 1, 'b': <Namespace {...}>}>|44"
        ),
        Jinja2Case(
            template: "{% set n = namespace() %}{% set n.b = [n] %}{% set n.c = {'k': n} %}{{ n }}",
            output: "<Namespace {'b': [<Namespace {...}>], 'c': {'k': <Namespace {...}>}}>"
        ),
        Jinja2Case(
            template:
                "{% set n = namespace(z=1) %}{% set m = namespace(n=n) %}{% set n.m = m %}{{ n }}|{{ m.n.z }}|{{ [n, n] == [n, n] }}",
            output: "<Namespace {'z': 1, 'm': <Namespace {'n': <Namespace {...}>}>}>|1|True"
        ),
        Jinja2Case(
            template:
                "{% set n = namespace() %}{% for i in range(40) %}{% set n.a = n %}{% set n.b = n %}{% endfor %}{{ n }}",
            output: "<Namespace {'a': <Namespace {...}>, 'b': <Namespace {...}>}>"
        ),
    ]

    @Test("a namespace inside itself prints as {...}", arguments: containedNamespaceCases)
    func containedNamespace(_ c: Jinja2Case) throws {
        try c.check()
    }

    @Test(
        "none has no members",
        arguments: [
            "{{ '' in none }}",
            "{{ '' not in none }}",
            "{{ none in none }}",
            "{% if [1] in x %}{% endif %}",
        ]
    )
    func refusedNoneMembership(_ template: String) {
        #expect(throws: JinjaError.self) { try Template(template).render(["x": .null]) }
    }

    @Test(
        "Values and bounds that Python refuses in a slice throw",
        arguments: [
            "{{ none_[1:] }}", "{{ dict_[1:] }}", "{{ int_[1:] }}", "{{ float_[1:] }}", "{{ true_[1:] }}",
            "{{ missing[1:] }}", "{{ missing[missing:] }}", "{{ int_[1:] is undefined }}",
            "{{ list_[:float_] }}", "{{ list_[missing:] }}", "{{ list_[string_:] }}", "{{ string_[float_:] }}",
            "{{ list_[float_::0] }}", "{{ list_[::0] }}",
        ]
    )
    func refusedSlice(_ template: String) {
        let context: Context = [
            "none_": .null, "dict_": ["a": 1], "int_": 5, "float_": 1.5, "true_": true,
            "list_": [1, 2], "string_": "ab",
        ]
        #expect(throws: JinjaError.self) { try Template(template).render(context) }
    }

    @Test(
        "Arithmetic that Python refuses throws",
        arguments: [
            "{{ 0 ** -1 }}", "{{ 0.0 ** -1 }}", "{{ false ** -1 }}", "{{ 0 ** -true }}", "{{ 0 ** -0.5 }}",
            "{{ 2.0 ** 1024 }}", "{{ 2 ** 1024.0 }}",
            "{{ 1 ~ 2 + 3 }}", "{{ a ~ a + 3 }}", "{{ 3 + 1 ~ 2 }}", "{{ (1 ~ 2) + 3 }}", "{{ 1 ~ 2 ~ 3 + [4] }}",
            "{{ 1 ~ 2 + '3' + 4 }}",
            "{{ [1, 2] * 9000000000000000000 }}",
        ]
    )
    func refusedArithmetic(_ template: String) {
        #expect(throws: JinjaError.self) { try Template(template).render(["a": 1]) }
    }
}
