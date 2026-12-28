import Foundation
import Testing

@testable import Jinja

/// A template with the result that Jinja2 3.1.6 gives for it.
///
/// Each expected output comes from running the template with
/// `uv run Tools/conformance/fuzz.py one '<template>' '<context>' <mode>`.
/// The mode is `default`, for a plain Jinja2 environment,
/// or `transformers`, for the environment that transformers builds for chat templates.
struct Jinja2Case: CustomTestStringConvertible, Sendable {
    let template: String
    /// The context, as JSON.
    var context = "{}"
    var isTransformers = false
    let output: String
    var testDescription: String { template.debugDescription }

    /// Renders the template, and records an issue if the output isn't Jinja2's.
    func check() throws {
        let options = Template.Options(lstripBlocks: isTransformers, trimBlocks: isTransformers)
        let environment = Environment()
        environment.policies = isTransformers ? .transformers : .jinja2
        var values: [String: Value] = [:]
        if case .object(let object) = try parseOrderedJSON(context) {
            for (key, value) in object { values[key.stringValue] = value }
        }
        let rendered = try Template(template, with: options).render(values, environment: environment)
        // Compare code points, because Swift's `==` treats canonically equivalent strings as equal.
        #expect(Array(rendered.unicodeScalars) == Array(output.unicodeScalars))
    }
}
