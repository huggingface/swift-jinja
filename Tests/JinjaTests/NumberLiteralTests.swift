import Testing

@testable import Jinja

/// Number literals in the forms that Jinja2's lexer accepts.
/// The expected output comes from Jinja2 3.1.6.
@Suite("Number literals")
struct NumberLiteralTests {
    @Test(
        "forms of a number",
        arguments: [
            ("1e3", "1000.0"), ("1E+3", "1000.0"), ("1.5e-3", "0.0015"), ("01e1", "10.0"), ("01.5", "1.5"),
            ("1e400", "inf"), ("1_000", "1000"), ("1_0.2_5e1_0", "102500000000.0"), ("0x10", "16"), ("0XfF", "255"),
            ("0x_1f", "31"), ("0x1e3", "483"), ("0xe+1", "15"), ("0o17", "15"), ("0O1_7", "15"), ("0b11", "3"),
            ("0B_1", "1"), ("0_0", "0"), ("00", "0"), ("-0x10", "-16"), ("0x7fffffffffffffff", "9223372036854775807"),
            ("[1e1, 0x2]", "[10.0, 2]"), ("1e3if x else 2", "1000.0"), ("3 is divisibleby 0x3", "True"),
            ("x[0x1]", "2"), ("x.0x1", "2"), ("x.0_0", "1"),
        ]
    )
    func accepted(_ expression: String, _ expected: String) throws {
        #expect(try Template("{{ \(expression) }}").render(["x": [1, 2, 3]]) == expected)
    }

    @Test(
        "text that isn't a number",
        arguments: [
            "1__0", "1_", "1e", "1e+", "1e_3", "1_.5", "1_a", "1.", "01", "012", "0_1", "0x", "0xg", "0x1g", "0o8",
            "0b2", "0b12", "1e5e", "1.0_", "x.1e0", "x.01", "\u{B2}", "1\u{B2}", "\u{663}",
        ]
    )
    func refused(_ expression: String) {
        #expect(throws: JinjaError.self) { try Template("{{ \(expression) }}") }
    }

    @Test(
        "a slice with an empty step",
        arguments: [
            ("x[::]", "[1, 2, 3]"), ("x[ : : ]", "[1, 2, 3]"), ("x[1::]", "[2, 3]"), ("x[:1:]", "[1]"),
            ("'abc'[::]", "abc"), ("x[::][0]", "1"),
        ]
    )
    func emptyStep(_ expression: String, _ expected: String) throws {
        #expect(try Template("{{ \(expression) }}").render(["x": [1, 2, 3]]) == expected)
    }
}
