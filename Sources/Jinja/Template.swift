import Foundation
import OrderedCollections

/// A compiled Jinja template that can be rendered with context data.
public struct Template: Hashable, Sendable {
    /// Configuration options for template parsing and rendering behavior.
    public struct Options: Hashable, Sendable {
        /// Whether leading spaces and tabs are stripped from the start of a line to a block.
        /// The default value is `false`.
        public var lstripBlocks: Bool = false

        /// Whether the first newline after a block is removed.
        /// This applies to block tags, not variable tags.
        /// The default value is `false`.
        public var trimBlocks: Bool = false

        /// Whether a single newline at the end of the template is kept.
        /// When this is `false`, one trailing `\n`, `\r\n`, or `\r` is removed.
        /// The default value is `false`.
        public var keepTrailingNewline: Bool = false

        /// Creates template options with the specified settings.
        ///
        /// - Parameters:
        ///   - lstripBlocks: Whether to strip leading whitespace from blocks
        ///   - trimBlocks: Whether to remove the first newline after blocks
        ///   - keepTrailingNewline: Whether to keep a single newline at the end of the template
        public init(lstripBlocks: Bool = false, trimBlocks: Bool = false, keepTrailingNewline: Bool = false) {
            self.lstripBlocks = lstripBlocks
            self.trimBlocks = trimBlocks
            self.keepTrailingNewline = keepTrailingNewline
        }
    }

    let nodes: [Node]

    /// The UTF-8 of each token that isn't ASCII.
    ///
    /// Two templates whose strings are only canonically equivalent have equal nodes, but can render differently.
    private var nonASCIITokens: [[UInt8]] = []

    init(nodes: [Node]) {
        self.nodes = nodes
    }

    /// Creates a template by parsing the given template string.
    ///
    /// - Parameters:
    ///   - template: The Jinja template source code to parse
    ///   - options: Configuration options for template parsing
    /// - Throws: `JinjaError` if the template contains syntax errors
    public init(_ template: String, with options: Options = .init()) throws {
        let tokens = try Lexer.tokenize(template, options: options)
        self.nodes = try Parser.parse(tokens)
        self.nonASCIITokens = tokens.map(\.value.utf8).filter { $0.contains { $0 >= 0x80 } }.map(Array.init)
    }

    /// Renders the template with the given context variables.
    ///
    /// The template renders in a new child scope of `environment`
    /// that holds the context and the variables the template sets,
    /// so rendering doesn't change `environment`,
    /// and no variable carries over from one render to the next.
    /// A context value hides a variable with the same name in `environment`,
    /// including a built-in global such as `range`.
    ///
    /// - Parameters:
    ///   - context: Variables and values to use during template rendering
    ///   - environment: Optional environment containing additional variables and settings
    /// - Returns: The rendered template as a string
    /// - Throws: `JinjaError` if an error occurs during template rendering
    public func render(
        _ context: [String: Value],
        environment: Environment? = nil
    ) throws -> String {
        try Interpreter.interpret(nodes, context: context, environment: environment ?? Environment())
    }
}
