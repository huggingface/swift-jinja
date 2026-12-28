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

    /// Jinja2 gives the expected values with its `urlize.rel` policy set to none,
    /// because swift-jinja has no such policy and doesn't add `rel="noopener"`.
    @Test(
        "urlize escapes its input",
        arguments: [
            (marked, escaped),
            (#"<script>alert("1")</script>"#, "&lt;script&gt;alert(&#34;1&#34;)&lt;/script&gt;"),
            ("a & b 'c'", "a &amp; b &#39;c&#39;"),
            ("&lt;", "&amp;lt;"),
            (
                "(http://a.com/\"\u{301}x).",
                "(<a href=\"http://a.com/&#34;\u{301}x\">http://a.com/&#34;\u{301}x</a>)."
            ),
            (
                "http://a.com/?a=1&b=2, <b>",
                #"<a href="http://a.com/?a=1&amp;b=2">http://a.com/?a=1&amp;b=2</a>, &lt;b&gt;"#
            ),
            ("www.a.com/<b", #"<a href="https://www.a.com/&lt;b">www.a.com/&lt;b</a>"#),
        ]
    )
    func urlize(text: String, expected: String) throws {
        #expect(try render("{{ s|urlize }}", ["s": .string(text)]) == Array(expected.unicodeScalars))
    }

    @Test(
        "urlize escapes its arguments",
        arguments: [
            ("target=q", "\"\u{301} x=\"", " target=\"&#34;\u{301} x=&#34;\""),
            ("rel=q", "\"\u{301}", " rel=\"&#34;\u{301}\""),
        ]
    )
    func urlizeArguments(argument: String, value: String, attribute: String) throws {
        #expect(
            try render("{{ 'http://a.com'|urlize(\(argument)) }}", ["q": .string(value)])
                == Array("<a href=\"http://a.com\"\(attribute)>http://a.com</a>".unicodeScalars)
        )
    }

    /// Jinja2 refuses this scheme, which isn't a valid prefix of a URI.
    @Test("urlize escapes a link with an extra scheme")
    func urlizeExtraScheme() throws {
        #expect(
            try render("{{ s|urlize(extra_schemes=[q]) }}", ["q": "x\"\u{301}", "s": "x\"\u{301}:<"])
                == Array("<a href=\"x&#34;\u{301}:&lt;\">x&#34;\u{301}:&lt;</a>".unicodeScalars)
        )
    }
}
