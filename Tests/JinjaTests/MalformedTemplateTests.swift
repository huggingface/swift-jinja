import Foundation
import Testing

@testable import Jinja

/// Templates that once stopped the process.
@Suite("Malformed templates")
struct MalformedTemplateTests {
    @Test(
        "A string that ends in a backslash throws",
        arguments: ["{{ '\\", "{{ \"\\", "{{ 'a\\'\\", "{% set x = 'a\\", "{{ x['\\"]
    )
    func backslashAtEnd(source: String) {
        #expect(throws: JinjaError.self) { try Template(source) }
    }

    /// Renders a template on a new thread with the stack size of the main thread,
    /// because a debug build uses more of the stack than a release build.
    func render(_ source: String) async throws -> String {
        let result: Result<String, any Error> = await withCheckedContinuation { continuation in
            let thread = Thread {
                continuation.resume(returning: Result { try Template(source).render([:]) })
            }
            thread.stackSize = 8 * 1024 * 1024
            thread.start()
        }
        return try result.get()
    }

    /// Text to repeat before, in, and after the center of a template.
    struct Nesting: CustomTestStringConvertible, Sendable {
        var prefix = "{{ "
        var opening = ""
        var center = "1"
        var closing = ""
        var suffix = " }}"
        var testDescription: String { (opening + center + closing).debugDescription }

        func source(depth: Int) -> String {
            prefix + String(repeating: opening, count: depth) + center
                + String(repeating: closing, count: depth) + suffix
        }
    }

    static let nestings = [
        Nesting(opening: "(", closing: ")"),
        Nesting(opening: "[", closing: "]"),
        Nesting(opening: "{'a': ", closing: "}"),
        Nesting(opening: "1|default(", closing: ")"),
        Nesting(opening: "x[", closing: "]"),
        Nesting(opening: "not "),
        Nesting(opening: "- "),
        Nesting(opening: "1 if true else "),
        Nesting(closing: " + 1"),
        Nesting(closing: " and 1"),
        Nesting(closing: " or 1"),
        Nesting(closing: " * 1"),
        Nesting(closing: " ** 1"),
        Nesting(center: "'a'", closing: " ~ 'a'"),
        Nesting(closing: "|string"),
        Nesting(center: "x", closing: ".a"),
        Nesting(center: "x", closing: "[0]"),
        Nesting(center: "x", closing: "[:]"),
        Nesting(center: "x", closing: "()"),
        Nesting(prefix: "", opening: "{% if true %}", center: "a", closing: "{% endif %}", suffix: ""),
        Nesting(prefix: "", opening: "{% for i in [1] %}", center: "a", closing: "{% endfor %}", suffix: ""),
    ]

    @Test("Syntax that nests too deeply throws", arguments: nestings)
    func deepNesting(nesting: Nesting) async throws {
        do {
            let rendered = try await render(nesting.source(depth: 20_000))
            Issue.record("Expected a parser error; rendered \(rendered)")
        } catch JinjaError.parser(let message) {
            #expect(message == "Template is nested more than 100 levels deep")
        }
    }

    @Test("Syntax within the limit renders")
    func nestingWithinLimit() async throws {
        #expect(try await render(Nesting(opening: "(", closing: ")").source(depth: 99)) == "1")
        #expect(try await render(Nesting(closing: " + 1").source(depth: 99)) == "100")
        // Only nested syntax counts, not the length of a template.
        let sum = Nesting(closing: " + 1").source(depth: 60)
        #expect(try await render(String(repeating: sum, count: 10)) == String(repeating: "61", count: 10))
        let branches = Nesting(
            prefix: "{% if false %}",
            center: "",
            closing: "{% elif false %}",
            suffix: "{% else %}a{% endif %}"
        )
        #expect(try await render(branches.source(depth: 1_000)) == "a")
        let list = "{{ [" + String(repeating: "x.a.b|default(1), ", count: 500) + "]|length }}"
        #expect(try await render(list) == "500")
    }

    @Test("Operands beside each other don't add to the depth")
    func siblingOperands() async throws {
        #expect(try await render(Nesting(center: "1 * 1", closing: " + 1 * 1").source(depth: 90)) == "91")
        #expect(try await render(Nesting(center: "not 0", closing: " and 1|int == 2 - 1").source(depth: 90)) == "True")
        #expect(try await render(Nesting(center: "'a'", closing: " ~ 'b'|upper|lower").source(depth: 90)).count == 91)
    }

    @Test("A chain adds to the depth of a chain in its first operand")
    func nestedChains() async throws {
        let chain = String(repeating: " + 1", count: 40)
        #expect(try await render("{{ ((1\(chain))\(chain)) }}") == "81")
        do {
            let rendered = try await render("{{ (((1\(chain))\(chain))\(chain)) }}")
            Issue.record("Expected a parser error; rendered \(rendered)")
        } catch JinjaError.parser(let message) {
            #expect(message == "Template is nested more than 100 levels deep")
        }
    }
}
