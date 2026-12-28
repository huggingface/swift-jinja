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
}
