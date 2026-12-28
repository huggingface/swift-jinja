import Testing

@testable import Jinja

/// Escaping text for HTML.
///
/// Foundation's string search skips a character that a combining mark follows,
/// but an HTML parser reads code points, so it still sees `<` or `"`.
/// The expected values come from Jinja2 3.1.6.
@Suite("HTML escaping")
struct HTMLEscapingTests {
    /// Each special character, followed by a code point that joins its grapheme cluster.
    static let marked = "<\u{301}b\u{301}>\u{338} &\u{FE0F} '\u{301} \"\u{301}"
    static let escaped = "&lt;\u{301}b\u{301}&gt;\u{338} &amp;\u{FE0F} &#39;\u{301} &#34;\u{301}"

    /// Renders to code points, because `==` on strings ignores differences in normalization.
    private func render(
        _ template: String,
        _ context: [String: Value],
        policies: Environment.Policies = .jinja2
    ) throws -> [Unicode.Scalar] {
        let environment = Environment()
        environment.policies = policies
        return Array(try Template(template).render(context, environment: environment).unicodeScalars)
    }

    @Test("escape filters escape a character that a combining mark follows", arguments: ["e", "escape", "forceescape"])
    func escape(filter: String) throws {
        #expect(try render("{{ s|\(filter) }}", ["s": .string(Self.marked)]) == Array(Self.escaped.unicodeScalars))
        #expect(
            try render("{{ [s]|\(filter) }}", ["s": "<\u{301}"]) == Array("[&#39;&lt;\u{301}&#39;]".unicodeScalars)
        )
    }

    /// Jinja2 gives the expected value with `ensure_ascii` set to false in its `json.dumps_kwargs` policy.
    @Test("tojson escapes a character that a combining mark follows")
    func tojson() throws {
        let expected = Array(
            #""\u003c\#u{301}b\#u{301}\u003e\#u{338} \u0026\#u{FE0F} \u0027\#u{301} \"\#u{301}""#.unicodeScalars
        )
        let context: [String: Value] = ["s": .string(Self.marked)]
        var policies = Environment.Policies.jinja2
        policies.jsonDumpsOptions.ensureASCII = false
        #expect(try render("{{ s|tojson }}", context, policies: policies) == expected)
        let json = try JSON.htmlSafeDumps(.string(Self.marked), options: .init(ensureASCII: false))
        #expect(Array(json.unicodeScalars) == expected)
    }

    @Test("xmlattr escapes keys and values")
    func xmlattr() throws {
        let attributes: Value = [
            "a": .string(Self.marked), "b": "'\"", "<\"\u{301}": 1, "c": ["'"],
        ]
        let expected = " a=\"\(Self.escaped)\" b=\"&#39;&#34;\" &lt;&#34;\u{301}=\"1\" c=\"[&#34;&#39;&#34;]\""
        #expect(try render("{{ d|xmlattr }}", ["d": attributes]) == Array(expected.unicodeScalars))
    }

    @Test(
        "xmlattr refuses a key that ends the attribute name",
        arguments: [" ", "\t", "\n", "\r", "\u{0B}", "\u{0C}", "/", ">", "="],
        ["", "\u{301}"]
    )
    func xmlattrInvalidKey(separator: String, mark: String) {
        #expect(throws: JinjaError.self) {
            try render("{{ d|xmlattr }}", ["d": .object([.string("a\(separator)\(mark)b"): 1])])
        }
    }
}
