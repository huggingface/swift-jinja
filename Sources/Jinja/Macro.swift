/// Represents a reusable template macro that can be invoked with arguments.
///
/// Macros allow you to define reusable template fragments that can accept parameters
/// and generate dynamic content. They're useful for creating template components
/// and reducing code duplication.
public struct Macro: Hashable, Sendable {
    // Only an internal object marker carries namespace metadata.
    // Decoding an ordinary macro never creates this payload.
    var namespace: Namespace? = nil

    /// The scope that defines the macro.
    var scope = Scope(nil)

    /// The name of the macro.
    public let name: String

    /// The parameter names that the macro accepts.
    public let parameters: [String]

    /// The default values for optional parameters.
    let defaults: OrderedDictionary<String, Expression>

    /// The template nodes that make up the macro's body.
    let body: [Node]

    /// Creates a new macro definition.
    ///
    /// - Parameters:
    ///   - name: The name of the macro
    ///   - parameters: The parameter names the macro accepts
    ///   - defaults: Default values for optional parameters
    ///   - body: The template nodes that form the macro body
    init(
        name: String,
        parameters: [String],
        defaults: OrderedDictionary<String, Expression>,
        body: [Node]
    ) {
        self.name = name
        self.parameters = parameters
        self.defaults = defaults
        self.body = body
    }
}

// MARK: - Scope

extension Macro {
    /// A reference to the scope that defines a macro.
    ///
    /// The reference is weak because the scope's variables hold the macro.
    /// It has no effect on whether two macros are equal.
    final class Scope: Hashable, @unchecked Sendable {
        private(set) weak var environment: Environment?

        init(_ environment: Environment?) {
            self.environment = environment
        }

        static func == (lhs: Scope, rhs: Scope) -> Bool { true }

        func hash(into hasher: inout Hasher) {}
    }
}

// MARK: - Codable

extension Macro: Codable {
    private enum CodingKeys: String, CodingKey {
        case name, parameters, defaults, body
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        parameters = try container.decode([String].self, forKey: .parameters)
        var orderedDictionary: OrderedDictionary<String, Expression> = [:]

        let decodedDefaults = try container.decode([String: Expression].self, forKey: .defaults)
        for key in decodedDefaults.keys.sorted() {
            orderedDictionary[key] = decodedDefaults[key]
        }
        defaults = orderedDictionary

        body = try container.decode([Node].self, forKey: .body)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(parameters, forKey: .parameters)

        var dictionary: [String: Expression] = [:]
        for (key, value) in defaults {
            dictionary[key] = value
        }
        try container.encode(dictionary, forKey: .defaults)

        try container.encode(body, forKey: .body)
    }
}
