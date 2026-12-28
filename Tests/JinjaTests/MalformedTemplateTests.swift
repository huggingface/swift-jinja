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
}
