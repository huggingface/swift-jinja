import Testing

@testable import Jinja

/// Templates with the results that Jinja2 3.1.6 gives for them; see ``Jinja2Case``.
@Suite("Values like Python")
struct PythonValueTests {
    static let concatenationCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{{ 1 ~ 2 }}{{ none ~ true }}{{ [1] ~ {'a': 1.0} }}{{ missing ~ 1 }}",
            output: "12NoneTrue[1]{'a': 1.0}1"
        )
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
    ]

    @Test("Arithmetic with booleans, lists, floats, and large integers", arguments: arithmeticCases)
    func arithmetic(_ c: Jinja2Case) throws {
        try c.check()
    }

    static let floorDivisionCases: [Jinja2Case] = [
        Jinja2Case(
            template: "{{ 7.5 // 2 }}|{{ -7.5 // 2 }}|{{ 7 // -2.0 }}|{{ 1.0 // 3 }}|{{ -0.0 // 1 }}|{{ 0.3 // 0.1 }}",
            output: "3.0|-4.0|-4.0|0.0|-0.0|2.0"
        ),
        Jinja2Case(template: "{{ l * 9000000000000000000 if false else 1 }}", output: "1"),
    ]

    @Test("Floor division of floats", arguments: floorDivisionCases)
    func floorDivision(_ c: Jinja2Case) throws {
        try c.check()
    }
}
