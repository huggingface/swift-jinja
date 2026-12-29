import Foundation
import Testing

@testable import Jinja

@Suite("Filters Tests")
struct FiltersTests {
    let env = Environment()

    @Test("upper filter")
    func upperFilter() throws {
        let result = try Filters.upper([.string("hello world")], kwargs: [:], env: env)
        #expect(result == .string("HELLO WORLD"))
    }

    @Test("lower filter")
    func lowerFilter() throws {
        let result = try Filters.lower([.string("HELLO WORLD")], kwargs: [:], env: env)
        #expect(result == .string("hello world"))
    }

    @Test("upper filter coerces non-strings (Jinja2 soft_str)")
    func upperFilterCoercesNonStrings() throws {
        #expect(try Filters.upper([.undefined], kwargs: [:], env: env) == .string(""))
        #expect(try Filters.upper([.null], kwargs: [:], env: env) == .string("NONE"))
        #expect(try Filters.upper([.int(5)], kwargs: [:], env: env) == .string("5"))
    }

    @Test("lower filter coerces non-strings (Jinja2 soft_str)")
    func lowerFilterCoercesNonStrings() throws {
        #expect(try Filters.lower([.undefined], kwargs: [:], env: env) == .string(""))
        #expect(try Filters.lower([.int(42)], kwargs: [:], env: env) == .string("42"))
    }

    @Test("upper on an undefined value renders empty instead of raising")
    func upperOnUndefinedRendersEmpty() throws {
        // Mirrors chat templates that apply `| upper` to a possibly-absent value.
        // For example, a JSON Schema property using `anyOf` with no scalar `type`
        // yields `value['type'] | upper`.
        #expect(try Template("{{ missing | upper }}").render([:]) == "")
    }

    @Test("capitalize filter coerces non-strings (Jinja2 soft_str)")
    func capitalizeFilterCoercesNonStrings() throws {
        #expect(try Filters.capitalize([.undefined], kwargs: [:], env: env) == .string(""))
        #expect(try Filters.capitalize([.null], kwargs: [:], env: env) == .string("None"))
        #expect(try Filters.capitalize([.int(42)], kwargs: [:], env: env) == .string("42"))
        #expect(try Filters.capitalize([.string("hello")], kwargs: [:], env: env) == .string("Hello"))
    }

    @Test("title filter coerces non-strings (Jinja2 soft_str)")
    func titleFilterCoercesNonStrings() throws {
        #expect(try Filters.title([.undefined], kwargs: [:], env: env) == .string(""))
        #expect(try Filters.title([.int(42)], kwargs: [:], env: env) == .string("42"))
    }

    @Test("trim filter coerces non-strings (Jinja2 soft_str)")
    func trimFilterCoercesNonStrings() throws {
        #expect(try Filters.trim([.undefined], kwargs: [:], env: env) == .string(""))
        #expect(try Filters.trim([.int(42)], kwargs: [:], env: env) == .string("42"))
    }

    @Test("center filter coerces non-strings (Jinja2 soft_str)")
    func centerFilterCoercesNonStrings() throws {
        #expect(try Filters.center([.undefined, .int(4)], kwargs: [:], env: env) == .string("    "))
        #expect(try Filters.center([.int(5), .int(1)], kwargs: [:], env: env) == .string("5"))
        #expect(try Filters.center([.int(5), .int(5)], kwargs: [:], env: env) == .string("  5  "))
    }

    @Test("wordcount filter coerces non-strings (Jinja2 soft_str)")
    func wordcountFilterCoercesNonStrings() throws {
        #expect(try Filters.wordcount([.undefined], kwargs: [:], env: env) == .int(0))
        #expect(try Filters.wordcount([.int(42)], kwargs: [:], env: env) == .int(1))
    }

    @Test("replace filter coerces non-strings (Jinja2 soft_str)")
    func replaceFilterCoercesNonStrings() throws {
        #expect(
            try Filters.replace([.undefined, .string("a"), .string("b")], kwargs: [:], env: env)
                == .string("")
        )
        #expect(
            try Filters.replace([.int(42), .string("4"), .string("x")], kwargs: [:], env: env)
                == .string("x2")
        )
        #expect(
            try Filters.replace([.string("a1"), .int(1), .int(9)], kwargs: [:], env: env)
                == .string("a9")
        )
    }

    @Test("format filter coerces non-strings (Jinja2 soft_str)")
    func formatFilterCoercesNonStrings() throws {
        #expect(try Filters.format([.undefined], kwargs: [:], env: env) == .string(""))
        #expect(try Filters.format([.int(42)], kwargs: [:], env: env) == .string("42"))
        #expect(
            try Filters.format([.string("n=%s"), .int(7)], kwargs: [:], env: env) == .string("n=7")
        )
    }

    @Test("join filter coerces non-string separator (Jinja2 soft_str)")
    func joinFilterCoercesNonStringSeparator() throws {
        let values = [Value.string("a"), .string("b")]
        #expect(
            try Filters.join([.array(values), .int(0)], kwargs: [:], env: env) == .string("a0b")
        )
    }

    @Test("length filter for strings")
    func lengthFilterString() throws {
        let result = try Filters.length([.string("hello")], kwargs: [:], env: env)
        #expect(result == .int(5))
    }

    @Test("length filter for arrays")
    func lengthFilterArray() throws {
        let values = [Value.int(1), .int(2), .int(3)]
        let result = try Filters.length([.array(values)], kwargs: [:], env: env)
        #expect(result == .int(3))
    }

    @Test("length filter for undefined")
    func lengthFilterUndefined() throws {
        let result = try Filters.length([.undefined], kwargs: [:], env: env)
        #expect(result == .int(0))
    }

    @Test("join filter")
    func joinFilter() throws {
        let values = [Value.string("a"), .string("b"), .string("c")]
        let result = try Filters.join([.array(values), .string(", ")], kwargs: [:], env: env)
        #expect(result == .string("a, b, c"))
    }

    @Test("join filter with attribute")
    func joinFilterWithAttribute() throws {
        let values: [Value] = [
            .object(["name": .string("a")]),
            .object(["name": .string("b")]),
        ]
        let result = try Filters.join(
            [.array(values), .string(", "), .string("name")],
            kwargs: [:],
            env: env
        )
        #expect(result == .string("a, b"))
    }

    @Test("join filter with integer attribute")
    func joinFilterWithIntegerAttribute() throws {
        let values: [Value] = [
            .array([.string("a"), .string("b")]),
            .array([.string("c"), .string("d")]),
        ]
        let result = try Filters.join(
            [.array(values), .string(", "), .int(1)],
            kwargs: [:],
            env: env
        )
        #expect(result == .string("b, d"))
    }

    @Test("default filter alias d")
    func defaultFilterAlias() throws {
        guard let fn = Filters.builtIn["d"] else {
            Issue.record("Expected default alias 'd' to be registered")
            return
        }
        let result = try fn([.undefined, .string("fallback")], [:], env)
        #expect(result == .string("fallback"))
    }

    @Test("default filter with undefined")
    func defaultFilterWithUndefined() throws {
        let result = try Filters.default(
            [.undefined, .string("fallback")],
            kwargs: [:],
            env: env
        )
        #expect(result == .string("fallback"))
    }

    @Test("default filter with defined value")
    func defaultFilterWithDefinedValue() throws {
        let result = try Filters.default(
            [.string("actual"), .string("fallback")],
            kwargs: [:],
            env: env
        )
        #expect(result == .string("actual"))
    }

    @Test("first filter with array")
    func firstFilterWithArray() throws {
        let values = [Value.string("a"), .string("b"), .string("c")]
        let result = try Filters.first([.array(values)], kwargs: [:], env: env)
        #expect(result == .string("a"))
    }

    @Test("last filter with array")
    func lastFilterWithArray() throws {
        let values = [Value.string("a"), .string("b"), .string("c")]
        let result = try Filters.last([.array(values)], kwargs: [:], env: env)
        #expect(result == .string("c"))
    }

    @Test("reverse filter with array")
    func reverseFilterWithArray() throws {
        let values = [Value.int(1), .int(2), .int(3)]
        let result = try Filters.reverse([.array(values)], kwargs: [:], env: env)
        let expected = Value.array([.int(3), .int(2), .int(1)])
        #expect(result == expected)
    }

    @Test("abs filter with negative integer")
    func absFilterWithNegativeInteger() throws {
        let result = try Filters.abs([.int(-5)], kwargs: [:], env: env)
        #expect(result == .int(5))
    }

    @Test("abs filter with negative number")
    func absFilterWithNegativeNumber() throws {
        let result = try Filters.abs([.double(-3.14)], kwargs: [:], env: env)
        #expect(result == .double(3.14))
    }

    @Test("capitalize filter")
    func capitalizeFilter() throws {
        let result = try Filters.capitalize([.string("hello world")], kwargs: [:], env: env)
        #expect(result == .string("Hello world"))
    }

    @Test("trim filter")
    func trimFilter() throws {
        let result = try Filters.trim([.string("  hello world  ")], kwargs: [:], env: env)
        #expect(result == .string("hello world"))
    }

    @Test("trim filter with chars")
    func trimFilterWithChars() throws {
        let result = try Filters.trim([.string("--hello--"), .string("-")], kwargs: [:], env: env)
        #expect(result == .string("hello"))
    }

    @Test("float filter")
    func floatFilter() throws {
        let result = try Filters.float([.int(42)], kwargs: [:], env: env)
        #expect(result == .double(42.0))
    }

    @Test("int filter")
    func intFilter() throws {
        let result = try Filters.int([.double(3.14)], kwargs: [:], env: env)
        #expect(result == .int(3))
    }

    @Test("int filter accepts a prefix only for its base or base 0")
    func intFilterWithBaseAndPrefix() throws {
        // Python's `int("0x10", 10)` raises `ValueError`, so Jinja2 returns the default.
        let prefixed = try Filters.int([.string("0x10")], kwargs: [:], env: env)
        #expect(prefixed == .int(0))
        let hexadecimal = try Filters.int([.string("0x10")], kwargs: ["base": .int(16)], env: env)
        #expect(hexadecimal == .int(16))
        let automatic = try Filters.int([.string("0x10")], kwargs: ["base": .int(0)], env: env)
        #expect(automatic == .int(16))
        // In base 16, "0b101" is a hexadecimal number, not a binary prefix.
        let binaryDigits = try Filters.int([.string("0b101")], kwargs: ["base": .int(16)], env: env)
        #expect(binaryDigits == .int(45313))

        let baseResult = try Filters.int(
            [.string("ff"), .int(0), .int(16)],
            kwargs: [:],
            env: env
        )
        #expect(baseResult == .int(255))
    }

    @Test("unique filter")
    func uniqueFilter() throws {
        let values = [Value.int(1), .int(2), .int(1), .int(3), .int(2)]
        let result = try Filters.unique([.array(values)], kwargs: [:], env: env)
        let expected = Value.array([.int(1), .int(2), .int(3)])
        #expect(result == expected)
    }

    @Test("unique filter with case sensitivity and attribute")
    func uniqueFilterWithCaseSensitiveAndAttribute() throws {
        let values = [Value.string("A"), .string("a")]
        let result = try Filters.unique([.array(values)], kwargs: [:], env: env)
        #expect(result == .array([.string("A")]))

        let objects: [Value] = [
            .object(["id": .int(1)]),
            .object(["id": .int(1)]),
            .object(["id": .int(2)]),
        ]
        let attributeResult = try Filters.unique(
            [.array(objects)],
            kwargs: ["attribute": .string("id")],
            env: env
        )
        #expect(attributeResult == .array([objects[0], objects[2]]))

        let listItems: [Value] = [
            .array([.int(1), .int(10)]),
            .array([.int(1), .int(20)]),
            .array([.int(2), .int(30)]),
        ]
        let indexResult = try Filters.unique(
            [.array(listItems)],
            kwargs: ["attribute": .int(0)],
            env: env
        )
        #expect(indexResult == .array([listItems[0], listItems[2]]))
    }

    @Test("groupby filter with default and case-insensitive")
    func groupbyFilterWithDefaultAndCaseInsensitive() throws {
        let items: [Value] = [
            .object(["city": .string("NY")]),
            .object(["city": .string("CA")]),
            .object(["city": .string("ca")]),
        ]
        let result = try Filters.groupby([.array(items), .string("city")], kwargs: [:], env: env)
        guard case let .array(groups) = result else {
            Issue.record("Expected array result")
            return
        }
        #expect(groups.count == 2)

        if case let .object(group) = groups.first {
            #expect(group["list"] == .array([items[1], items[2]]))
        } else {
            Issue.record("Expected object group result")
        }

        let defaultResult = try Filters.groupby(
            [.array([.object(["name": .string("a")])]), .string("city")],
            kwargs: ["default": .string("Unknown")],
            env: env
        )
        if case let .array(defaultGroups) = defaultResult,
            case let .object(group) = defaultGroups.first
        {
            #expect(group["grouper"] == .string("Unknown"))
        } else {
            Issue.record("Expected default group result")
        }
    }

    // Expected strings were rendered with jinja2 3.1.6.
    @Test(
        "lower, title and wordcount match Jinja2",
        arguments: [
            ("{{ 'ΟΔΟΣ'|lower }}", "οδος"),
            ("{{ 'ΟΔΟΣ ΟΔΟΣ.'|lower }}", "οδος οδος."),
            ("{{ 'HeLLo'|lower }}", "hello"),
            ("{{ 'foo_bar 3rd x2y'|title }}", "Foo_bar 3rd X2y"),
            ("{{ 'hello-world (foo) [bar] {baz} <qux>'|title }}", "Hello-World (Foo) [Bar] {Baz} <Qux>"),
            ("{{ \"o'neil mcDONALD\"|title }}", "O'neil Mcdonald"),
            ("{{ 'ΟΔΟΣ ΟΔΟΣ'|title }}", "Οδος Οδος"),
            ("{{ 'ǆung ßabc'|title }}", "Ǆung SSabc"),
            ("{{ '  two  spaces\ttab\nline'|title }}", "  Two  Spaces\tTab\nLine"),
            ("{{ 'hello world, foo-bar baz'|wordcount }}", "5"),
            ("{{ 'a.b.c'|wordcount }}", "3"),
            ("{{ '1,000'|wordcount }}", "2"),
            ("{{ 'snake_case words'|wordcount }}", "2"),
            ("{{ ''|wordcount }}", "0"),
            ("{{ 'naïve café ２０２６'|wordcount }}", "3"),
            ("{{ '— -- !!'|wordcount }}", "0"),
        ]
    )
    func stringFiltersMatchJinja2(template: String, expected: String) throws {
        #expect(try Template(template).render([:]) == expected)
    }

    // Expected strings were rendered with jinja2 3.1.6, which iterates a string's characters
    // and a mapping's keys wherever a filter takes a sequence.
    @Test(
        "sequence filters iterate strings and mappings",
        arguments: [
            ("{{ {'b': 2, 'a': 1}|sort }}", "['a', 'b']"),
            ("{{ 'cab'|sort|join }}", "abc"),
            ("{{ 'abc'|join('-') }}", "a-b-c"),
            ("{{ {'b': 2, 'a': 1}|join(',') }}", "b,a"),
            ("{{ {'b': 2, 'a': 1}|first }}", "b"),
            ("{{ {'b': 2, 'a': 1}|last }}", "a"),
            ("{{ {'b': 2, 'a': 1}|max }}", "b"),
            ("{{ 'hello'|min }}", "e"),
            ("{{ 'abca'|unique|join }}", "abc"),
            ("{{ {'x': 1, 'y': 2}|map('upper')|join(',') }}", "X,Y"),
            ("{{ 'a1b2'|select('number')|list }}", "[]"),
            ("{{ 'ab1'|reject('in', '1')|join }}", "ab"),
            ("{{ 'abcde'|batch(2)|list }}", "[['a', 'b'], ['c', 'd'], ['e']]"),
            ("{{ 'abcde'|slice(2)|list }}", "[['a', 'b', 'c'], ['d', 'e']]"),
        ]
    )
    func sequenceFiltersIterateStringsAndMappings(template: String, expected: String) throws {
        #expect(try Template(template).render([:]) == expected)
    }

    // Expected strings were rendered with jinja2 3.1.6, where `default_value` defaults to ''.
    @Test(
        "default with no argument gives an empty string",
        arguments: [
            ("[{{ x|default }}]", "[]"),
            ("[{{ x|d }}]", "[]"),
            ("[{{ x|default() }}]", "[]"),
            ("[{{ ''|default(boolean=true) }}]", "[]"),
            ("[{{ 'a'|default }}]", "[a]"),
        ]
    )
    func defaultFilterWithoutArgument(template: String, expected: String) throws {
        #expect(try Template(template).render([:]) == expected)
    }

    @Test("map filter with default")
    func mapFilterWithDefault() throws {
        let items: [Value] = [
            .object(["name": .string("a")]),
            .object(["other": .string("b")]),
        ]
        let result = try Filters.map(
            [.array(items)],
            kwargs: ["attribute": .string("name"), "default": .string("n/a")],
            env: env
        )
        #expect(result == .array([.string("a"), .string("n/a")]))
    }

    // Expected strings were rendered with jinja2 3.1.6,
    // which leaves a missing attribute undefined unless the default is not none.
    @Test(
        "map and groupby leave a missing attribute undefined without a default",
        arguments: [
            ("{{ items|map(attribute='x')|join(',') }}", "1,"),
            ("{{ items|map(attribute='x', default=none)|join(',') }}", "1,"),
            ("{{ items|map(attribute='x', default='d')|join(',') }}", "1,d"),
            ("{% for g in [{'y': 1}]|groupby('x') %}[{{ g.grouper }}]{% endfor %}", "[]"),
        ]
    )
    func mapAndGroupbyMissingAttribute(template: String, expected: String) throws {
        let context: Context = ["items": [["x": 1], [:]]]
        #expect(try Template(template).render(context) == expected)
    }

    // Expected strings were rendered with jinja2 3.1.6,
    // which looks up an integer attribute as a subscript.
    @Test(
        "map and join look up an integer attribute as a subscript",
        arguments: [
            ("{{ ['za', 'ab']|map(attribute=0)|join(',') }}", "z,a"),
            ("{{ [['a', 'b'], ['c']]|map(attribute=-1)|join(',') }}", "b,c"),
            ("{{ [{'1': 'b'}, {1: 'c'}]|map(attribute=1)|join(',') }}", ",c"),
            ("{{ ['za', 'ab']|join(',', attribute=-1) }}", "a,b"),
        ]
    )
    func integerAttributeSubscript(template: String, expected: String) throws {
        #expect(try Template(template).render([:]) == expected)
    }

    // Expected strings were rendered with jinja2 3.1.6,
    // which reads the attribute `'0'` as the index 0.
    @Test(
        "Filters read a numeric attribute as an index",
        arguments: [
            ("{{ ['ab', 'ba']|join(attribute='0') }}", "ab"),
            ("{{ ['ab', 'ba']|join('-', '0') }}", "a-b"),
            ("{{ ['ab', 'ba']|map(attribute='0')|join('-') }}", "a-b"),
            ("{{ ['ab', 'aa', 'ba', 'bb']|min(attribute='0') }}", "ab"),
            ("{{ ['ab', 'aa', 'ba', 'bb']|max(attribute='0') }}", "ba"),
            ("{{ ['ab', 'aa', 'ba', 'bb']|max(false, '0') }}", "ba"),
            ("{{ ['ab', 'aa', 'ba', 'bb']|min(false, '0') }}", "ab"),
            ("{{ [[1, 5], [2, 6]]|sum(attribute='0') }}", "3"),
            ("{{ [[1, 5], [2, 6]]|sum('0', 10) }}", "13"),
            ("{{ ['ab', 'Ac', 'b']|unique(attribute='0')|join('-') }}", "ab-b"),
            ("{{ ['ab', 'Ac', 'b']|unique(true, '0')|join('-') }}", "ab-Ac-b"),
            (
                "{% for g in ['ba', 'ab', 'bc']|groupby('0') %}{{ g.grouper }}={{ g.list|join('+') }};{% endfor %}",
                "a=ab;b=ba+bc;"
            ),
            (
                "{% for g in ['ba', 'ab', 'bc']|groupby(attribute='0') %}{{ g.grouper }}={{ g.list|join('+') }};{% endfor %}",
                "a=ab;b=ba+bc;"
            ),
            ("{{ [[0, 'x'], [1, 'y']]|selectattr('0')|list }}", "[[1, 'y']]"),
            ("{{ [[0, 'x'], [1, 'y']]|rejectattr('0')|list }}", "[[0, 'x']]"),
            ("{{ [[0, 'x'], [1, 'y']]|selectattr('0', 'equalto', 0)|list }}", "[[0, 'x']]"),
            ("{{ [[0, 'x'], [1, 'y']]|rejectattr('0', 'equalto', 0)|list }}", "[[1, 'y']]"),
            ("{{ ['a', 'b']|rejectattr('0')|list }}", "[]"),
            ("{{ ['a']|selectattr('0')|list }}", "['a']"),
            ("{{ ['ba', 'ab']|sort(attribute='0')|join('-') }}", "ab-ba"),
            ("{{ ['x']|map(attribute='0', default='d')|join }}", "x"),
            ("{{ ['', 'b']|map(attribute='0', default='d')|join }}", "db"),
            ("{{ ['ab', 'ba']|join(attribute=0) }}", "ab"),
            ("{{ ['ab', 'ba']|join('-', 0) }}", "a-b"),
            ("{{ ['ab', 'ba']|map(attribute=0)|join('-') }}", "a-b"),
            ("{{ ['ab', 'aa', 'ba', 'bb']|min(attribute=0) }}", "ab"),
            ("{{ ['ab', 'aa', 'ba', 'bb']|max(attribute=0) }}", "ba"),
            ("{{ ['ab', 'aa', 'ba', 'bb']|max(false, 0) }}", "ba"),
            ("{{ ['ab', 'aa', 'ba', 'bb']|min(false, 0) }}", "ab"),
            ("{{ [[1, 5], [2, 6]]|sum(attribute=0) }}", "3"),
            ("{{ [[1, 5], [2, 6]]|sum(0, 10) }}", "13"),
            ("{{ ['ab', 'Ac', 'b']|unique(attribute=0)|join('-') }}", "ab-b"),
            ("{{ ['ab', 'Ac', 'b']|unique(true, 0)|join('-') }}", "ab-Ac-b"),
            (
                "{% for g in ['ba', 'ab', 'bc']|groupby(0) %}{{ g.grouper }}={{ g.list|join('+') }};{% endfor %}",
                "a=ab;b=ba+bc;"
            ),
            (
                "{% for g in ['ba', 'ab', 'bc']|groupby(attribute=0) %}{{ g.grouper }}={{ g.list|join('+') }};{% endfor %}",
                "a=ab;b=ba+bc;"
            ),
            ("{{ [[0, 'x'], [1, 'y']]|selectattr(0)|list }}", "[[1, 'y']]"),
            ("{{ [[0, 'x'], [1, 'y']]|rejectattr(0)|list }}", "[[0, 'x']]"),
            ("{{ [[0, 'x'], [1, 'y']]|selectattr(0, 'equalto', 0)|list }}", "[[0, 'x']]"),
            ("{{ [[0, 'x'], [1, 'y']]|rejectattr(0, 'equalto', 0)|list }}", "[[1, 'y']]"),
            ("{{ ['a', 'b']|rejectattr(0)|list }}", "[]"),
            ("{{ ['a']|selectattr(0)|list }}", "['a']"),
            ("{{ ['ba', 'ab']|sort(attribute=0)|join('-') }}", "ab-ba"),
            ("{{ ['x']|map(attribute=0, default='d')|join }}", "x"),
            ("{{ ['', 'b']|map(attribute=0, default='d')|join }}", "db"),
        ]
    )
    func numericAttributes(template: String, expected: String) throws {
        #expect(try Template(template).render([:]) == expected)
    }

    // Expected strings were rendered with jinja2 3.1.6,
    // which splits an attribute at its dots, and only `sort` splits it at commas.
    @Test(
        "Filters split an attribute at its dots",
        arguments: [
            ("{{ dicts|join('-', attribute='a.b') }}", "2-1"),
            ("{{ dicts|map(attribute='a.b')|join('-') }}", "2-1"),
            ("{{ (dicts|min(attribute='a.b')).i }}", "2"),
            ("{{ (dicts|max(attribute='a.b')).i }}", "1"),
            ("{{ dicts|sum(attribute='a.b') }}", "3"),
            ("{{ (dicts + dicts)|unique(attribute='a.b')|map(attribute='i')|join('-') }}", "1-2"),
            (
                "{% for g in dicts|groupby('a.b') %}{{ g.grouper }}={{ g.list|map(attribute='i')|join }};{% endfor %}",
                "1=2;2=1;"
            ),
            ("{{ dicts|selectattr('a.b', 'gt', 1)|map(attribute='i')|join }}", "1"),
            ("{{ dicts|rejectattr('a.b', 'gt', 1)|map(attribute='i')|join }}", "2"),
            ("{{ dicts|rejectattr('a.b')|list|length }}", "0"),
            ("{{ dicts|sort(attribute='a.b')|map(attribute='i')|join }}", "21"),
            ("{{ lists|join('-', attribute='a.0') }}", "2-1"),
            ("{{ lists|map(attribute='a.0')|join('-') }}", "2-1"),
            ("{{ (lists|min(attribute='a.0')).i }}", "2"),
            ("{{ (lists|max(attribute='a.0')).i }}", "1"),
            ("{{ lists|sum(attribute='a.0') }}", "3"),
            ("{{ (lists + lists)|unique(attribute='a.0')|map(attribute='i')|join('-') }}", "1-2"),
            (
                "{% for g in lists|groupby('a.0') %}{{ g.grouper }}={{ g.list|map(attribute='i')|join }};{% endfor %}",
                "1=2;2=1;"
            ),
            ("{{ lists|selectattr('a.0', 'gt', 1)|map(attribute='i')|join }}", "1"),
            ("{{ lists|rejectattr('a.0', 'gt', 1)|map(attribute='i')|join }}", "2"),
            ("{{ lists|rejectattr('a.0')|list|length }}", "0"),
            ("{{ lists|sort(attribute='a.0')|map(attribute='i')|join }}", "21"),
            ("{{ [{'a': {}}, {}]|map(attribute='a.b', default='d')|join('-') }}", "d-d"),
            ("{{ [{'a': {}}]|map(attribute='a.b')|join('-') }}", ""),
            ("{{ [{}]|map(attribute='a.b', default={'b': 'x'})|join('-') }}", "x"),
            (
                "{% for g in [{'a': {'b': 1}}, {'a': {}}]|groupby('a.b', default=0) %}{{ g.grouper }};{% endfor %}",
                "0;1;"
            ),
            ("{{ [{'a.b': 1, 'a': {'b': 2}}]|map(attribute='a.b')|join }}", "2"),
            ("{{ [{'0': 1}]|map(attribute='0')|join }}", ""),
            ("{{ [{0: 1}]|map(attribute='0')|join }}", "1"),
            ("{{ [{0: 1, '0': 2}]|join(attribute='0') }}", "1"),
            ("{{ [{'0': 1}]|selectattr('0')|list }}", "[]"),
            ("{{ [{'a,b': 1, 'a': 2, 'b': 3}]|map(attribute='a,b')|join }}", "1"),
            ("{{ [{'a,b': 1, 'a': 2, 'b': 3}]|join(attribute='a,b') }}", "1"),
            ("{{ [{'a,b': 1}, {'a,b': 2}]|sum(attribute='a,b') }}", "3"),
            ("{{ [['a']]|map(attribute='٠')|join }}", "a"),
            ("{{ ['ab']|map(attribute=-1)|join }}", "b"),
            ("{{ ['ab']|map(attribute='-1')|join }}", ""),
            ("{{ ['ab']|min(attribute=-1) }}", "ab"),
            ("{{ [['a']]|join(attribute='99999999999999999999') }}", ""),
            ("{{ [['a']]|join(attribute='0.0') }}", "a"),
            ("{{ ['a']|join(attribute='') }}", ""),
            ("{{ ['a', '']|selectattr(none)|list }}", "['a']"),
            ("{{ ['a', '']|rejectattr(none)|list }}", "['']"),
            ("{% for g in ['a']|groupby(none) %}{{ g.grouper }}{% endfor %}", "a"),
            ("{{ ['a']|join(attribute=none) }}", "a"),
            ("{{ [1, 2]|sum(attribute=none) }}", "3"),
            ("{{ ['b', 'a']|min(attribute=none) }}", "a"),
            ("{{ [{}]|min(attribute='a') }}", "{}"),
            ("{{ 'ab'|attr('0') }}", ""),
            ("{{ [{'a': 1}, {'a': 1}]|max(attribute='a') }}", "{'a': 1}"),
            ("{{ [{'a': 'B', 'i': 1}, {'a': 'a', 'i': 2}]|min(attribute='a') }}", "{'a': 'a', 'i': 2}"),
            ("{{ [{'a': 'B', 'i': 1}, {'a': 'a', 'i': 2}]|min(true, 'a') }}", "{'a': 'B', 'i': 1}"),
            ("{{ [{'a': {'items': 3}}]|map(attribute='a.items')|join }}", "3"),
        ]
    )
    func dottedAttributes(template: String, expected: String) throws {
        let context: Context = [
            "dicts": [["a": ["b": 2], "i": 1], ["a": ["b": 1], "i": 2]],
            "lists": [["a": [2, 5], "i": 1], ["a": [1, 6], "i": 2]],
        ]
        #expect(try Template(template).render(context) == expected)
    }

    // jinja2 3.1.6 raises an error for each of these.
    @Test(
        "Filters throw for an attribute of an undefined value or an invalid index",
        arguments: [
            "{{ [{}]|map(attribute='a.b')|join('-') }}",
            "{% for g in [{}]|groupby('a.b') %}{{ g.grouper }};{% endfor %}",
            "{{ [{}]|selectattr('a.b')|list }}",
            "{{ [{}]|rejectattr('a.b')|list }}",
            "{{ [{}]|unique(attribute='a.b')|list }}",
            "{{ [{}]|min(attribute='a.b') }}",
            "{{ [{}]|max(attribute='a.b') }}",
            "{{ [{}]|sum(attribute='a.b') }}",
            "{{ [{}]|join(attribute='a.b') }}",
            "{{ [missing]|map(attribute='a')|join }}",
            "{{ [missing]|selectattr('a')|list }}",
            "{{ [missing]|rejectattr('a')|list }}",
            "{{ [missing]|join(attribute='a') }}",
            "{{ [missing]|map(attribute='a', default='d')|join }}",
            "{{ [{'a.b': 1}]|map(attribute='a.b')|join }}",
            "{{ [{'a': 1}]|map(attribute='²')|join }}",
            "{{ [{'a': 1}, {}]|min(attribute='a') }}",
        ]
    )
    func undefinedAttributePaths(template: String) throws {
        let template = try Template(template)
        #expect(throws: JinjaError.self) {
            try template.render([:])
        }
    }

    /// Checks that a template renders as expected, or throws when `expected` is `nil`.
    private func expectRendering(
        _ template: String,
        _ expected: String?,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let template = try Template(template)
        if let expected {
            #expect(try template.render([:]) == expected, sourceLocation: sourceLocation)
        } else {
            #expect(throws: JinjaError.self, sourceLocation: sourceLocation) { try template.render([:]) }
        }
    }

    // Expected strings were rendered with jinja2 3.1.6.
    // `nil` marks a template for which it raises an error.
    @Test(
        "groupby throws for keys that Python can't order",
        arguments: [
            ("{% for g in [[],[1]]|groupby(0) %}{{ g.grouper }}={{ g.list }};{% endfor %}", nil),
            ("{% for g in [{'x':1},{}]|groupby('x') %}{{ g.grouper }}={{ g.list }};{% endfor %}", nil),
            ("{% for g in [{},{}]|groupby('x') %}{{ g.grouper }}={{ g.list }};{% endfor %}", nil),
            ("{% for g in [{}]|groupby('x') %}{{ g.grouper }}={{ g.list }};{% endfor %}", "=[{}];"),
            (
                "{% for g in [{'x':1},{}]|groupby('x', default=0) %}{{ g.grouper }}={{ g.list }};{% endfor %}",
                "0=[{}];1=[{'x': 1}];"
            ),
            ("{% for g in [{'x':1},{}]|groupby('x', default='a') %}{{ g.grouper }}={{ g.list }};{% endfor %}", nil),
            ("{% for g in [{'x':none},{'x':none}]|groupby('x') %}{{ g.grouper }}={{ g.list }};{% endfor %}", nil),
            ("{% for g in [{'x':1},{'x':'a'}]|groupby('x') %}{{ g.grouper }}={{ g.list }};{% endfor %}", nil),
            ("{% for g in [{'x':{}},{'x':{}}]|groupby('x') %}{{ g.grouper }}={{ g.list }};{% endfor %}", nil),
            (
                "{% for g in [{'x':[2]},{'x':[1]},{'x':[2]}]|groupby('x') %}{{ g.grouper }}={{ g.list }};{% endfor %}",
                "[1]=[{'x': [1]}];[2]=[{'x': [2]}, {'x': [2]}];"
            ),
            (
                "{% for g in [{'x':[none]},{'x':[none]}]|groupby('x') %}{{ g.grouper }}={{ g.list }};{% endfor %}",
                "[None]=[{'x': [None]}, {'x': [None]}];"
            ),
            ("{% for g in [{'x':[none]},{'x':[1]}]|groupby('x') %}{{ g.grouper }}={{ g.list }};{% endfor %}", nil),
            (
                "{% for g in [{'x':true},{'x':0},{'x':1.0}]|groupby('x') %}{{ g.grouper }}={{ g.list }};{% endfor %}",
                "0=[{'x': 0}];True=[{'x': True}, {'x': 1.0}];"
            ),
        ] as [(String, String?)]
    )
    func groupbyKeyOrder(template: String, expected: String?) throws {
        try expectRendering(template, expected)
    }

    // Expected strings were rendered with jinja2 3.1.6.
    // `nil` marks a template for which it raises an error.
    @Test(
        "min and max order values as Python does",
        arguments: [
            ("{{ [[[1]],[[2]]]|min(attribute=0) }}", "[[1]]"),
            ("{{ [{'x':[1]},{'x':[2]}]|min(attribute='x') }}", "{'x': [1]}"),
            ("{{ [[1],[2]]|min }}", "[1]"),
            ("{{ [[1,2],[1]]|min }}", "[1]"),
            ("{{ [['b'],['B']]|min }}", "['B']"),
            ("{{ ['b','B','a','A']|min }}", "a"),
            ("{{ ['b','B','a','A']|min(true) }}", "A"),
            ("{{ [1,1.0,true,0,false]|min }}", "0"),
            ("{{ [[none],[none]]|min }}", "[None]"),
            ("{{ [none]|min }}", "None"),
            ("{{ []|min }}", ""),
            ("{{ [1,'a']|min }}", nil),
            ("{{ [none,none]|min }}", nil),
            ("{{ [{},{}]|min }}", nil),
            ("{{ [missing,1]|min }}", nil),
            ("{{ [[1,'a'],[1,2]]|min }}", nil),
            ("{{ [{'x':1},{}]|min(attribute='x') }}", nil),
            ("{{ [[[1]],[[2]]]|max(attribute=0) }}", "[[2]]"),
            ("{{ [{'x':[1]},{'x':[2]}]|max(attribute='x') }}", "{'x': [2]}"),
            ("{{ [[1],[2]]|max }}", "[2]"),
            ("{{ [[1,2],[1]]|max }}", "[1, 2]"),
            ("{{ [['b'],['B']]|max }}", "['b']"),
            ("{{ ['b','B','a','A']|max }}", "b"),
            ("{{ ['b','B','a','A']|max(true) }}", "b"),
            ("{{ [1,1.0,true,0,false]|max }}", "1"),
            ("{{ [[none],[none]]|max }}", "[None]"),
            ("{{ [none]|max }}", "None"),
            ("{{ []|max }}", ""),
            ("{{ [1,'a']|max }}", nil),
            ("{{ [none,none]|max }}", nil),
            ("{{ [{},{}]|max }}", nil),
            ("{{ [missing,1]|max }}", nil),
            ("{{ [[1,'a'],[1,2]]|max }}", nil),
            ("{{ [{'x':1},{}]|max(attribute='x') }}", nil),
        ] as [(String, String?)]
    )
    func minMaxOrder(template: String, expected: String?) throws {
        try expectRendering(template, expected)
    }

    // Expected strings were rendered with jinja2 3.1.6, whose `sum` rejects strings.
    // `nil` marks a template for which it raises an error.
    @Test(
        "sum adds values as Python does",
        arguments: [
            ("{{ ['ab']|sum(attribute='0') }}", nil),
            ("{{ [{'x':'a'}]|sum(attribute='x') }}", nil),
            ("{{ ['a']|sum }}", nil),
            ("{{ [1,'a']|sum }}", nil),
            ("{{ ['a']|sum(start='') }}", nil),
            ("{{ []|sum(start='') }}", nil),
            ("{{ [1]|sum(start='x') }}", nil),
            ("{{ ['a']|sum(start=[]) }}", nil),
            ("{{ 'ab'|sum }}", nil),
            ("{{ [[1],[2]]|sum }}", nil),
            ("{{ [[1],[2]]|sum(start=[]) }}", "[1, 2]"),
            ("{{ [{'x':[1]},{'x':[2]}]|sum('x', [0]) }}", "[0, 1, 2]"),
            ("{{ [1]|sum(start=[]) }}", nil),
            ("{{ [1]|sum(start=none) }}", nil),
            ("{{ [none]|sum }}", nil),
            ("{{ [{'x':1},{}]|sum('x') }}", nil),
            ("{{ [true,true]|sum }}", "2"),
            ("{{ [1,2.5]|sum }}", "3.5"),
            ("{{ []|sum }}", "0"),
            ("{{ {1:2,3:4}|sum }}", "4"),
            ("{{ []|sum(start=[]) }}", "[]"),
        ] as [(String, String?)]
    )
    func sumTypes(template: String, expected: String?) throws {
        try expectRendering(template, expected)
    }

    // Expected strings were rendered with jinja2 3.1.6.
    @Test(
        "Filters read a Boolean attribute as the index 0 or 1",
        arguments: [
            ("{{ ['ba','ab']|join('-', attribute=false) }}", "b-a"),
            ("{{ ['ba','ab']|map(attribute=false)|join('-') }}", "b-a"),
            ("{{ ['ba','ab']|map(attribute=false, default='z')|join('-') }}", "b-a"),
            ("{{ ['ba','ab']|sort(attribute=false)|join('-') }}", "ab-ba"),
            ("{{ ['ba','ab']|min(attribute=false) }}", "ab"),
            ("{{ ['ba','ab']|max(attribute=false) }}", "ba"),
            ("{{ ['ba','ab']|unique(attribute=false)|join('-') }}", "ba-ab"),
            ("{{ ['ba','ab']|selectattr(false)|list }}", "['ba', 'ab']"),
            ("{{ ['ba','ab']|rejectattr(false)|list }}", "[]"),
            ("{{ ['ba','ab']|selectattr(false, 'equalto', 'b')|list }}", "['ba']"),
            ("{{ ['ba','ab']|rejectattr(false, 'equalto', 'b')|list }}", "['ab']"),
            ("{{ [[1,5],[2,6]]|sum(attribute=false) }}", "3"),
            ("{{ [{0:'z',1:'o'}]|map(attribute=false)|join }}", "z"),
            (
                "{% for g in ['ba','ab']|groupby(false) %}{{ g.grouper }}={{ g.list }};{% endfor %}",
                "a=['ab'];b=['ba'];"
            ),
            ("{{ ['ba','ab']|join('-', attribute=true) }}", "a-b"),
            ("{{ ['ba','ab']|map(attribute=true)|join('-') }}", "a-b"),
            ("{{ ['ba','ab']|map(attribute=true, default='z')|join('-') }}", "a-b"),
            ("{{ ['ba','ab']|sort(attribute=true)|join('-') }}", "ba-ab"),
            ("{{ ['ba','ab']|min(attribute=true) }}", "ba"),
            ("{{ ['ba','ab']|max(attribute=true) }}", "ab"),
            ("{{ ['ba','ab']|unique(attribute=true)|join('-') }}", "ba-ab"),
            ("{{ ['ba','ab']|selectattr(true)|list }}", "['ba', 'ab']"),
            ("{{ ['ba','ab']|rejectattr(true)|list }}", "[]"),
            ("{{ ['ba','ab']|selectattr(true, 'equalto', 'b')|list }}", "['ab']"),
            ("{{ ['ba','ab']|rejectattr(true, 'equalto', 'b')|list }}", "['ba']"),
            ("{{ [[1,5],[2,6]]|sum(attribute=true) }}", "11"),
            ("{{ [{0:'z',1:'o'}]|map(attribute=true)|join }}", "o"),
            ("{% for g in ['ba','ab']|groupby(true) %}{{ g.grouper }}={{ g.list }};{% endfor %}", "a=['ba'];b=['ab'];"),
        ]
    )
    func booleanAttributes(template: String, expected: String) throws {
        #expect(try Template(template).render([:]) == expected)
    }

    // Expected strings were rendered with jinja2 3.1.6.
    @Test(
        "unique treats equal numbers and Booleans as one key",
        arguments: [
            ("{{ [[0],[false]]|unique(attribute='0')|list }}", "[[0]]"),
            ("{{ [0,false]|unique|list }}", "[0]"),
            ("{{ [0,0.0,false]|unique|list }}", "[0]"),
            ("{{ [true,1,1.0]|unique|list }}", "[True]"),
            ("{{ [-0.0,0]|unique|list }}", "[-0.0]"),
            ("{{ [1.5,1.5,1]|unique|list }}", "[1.5, 1]"),
            ("{{ [0,none,false,'0']|unique|list }}", "[0, None, '0']"),
            ("{{ [0,false]|unique(case_sensitive=true)|list }}", "[0]"),
            ("{{ [(0,),(false,),(0.0,)]|unique|map('first')|list }}", "[0]"),
            ("{{ [((1,),'a'),((true,),'a'),((1,),'A')]|unique|map('last')|list }}", "['a', 'A']"),
        ]
    )
    func uniqueNumericKeys(template: String, expected: String) throws {
        #expect(try Template(template).render([:]) == expected)
    }

    // Expected strings were rendered with jinja2 3.1.6.
    // `nil` marks a template for which it raises an error.
    @Test(
        "Some filters don't read the attribute of an empty input",
        arguments: [
            ("{{ []|map(attribute='²')|list }}", "[]"),
            ("{{ []|selectattr('²')|list }}", "[]"),
            ("{{ []|rejectattr('²')|list }}", "[]"),
            ("{{ []|min(attribute='²') }}", ""),
            ("{{ []|max(attribute='²') }}", ""),
            ("{{ []|join(attribute='²') }}", nil),
            ("{{ []|sum(attribute='²') }}", nil),
            ("{{ []|unique(attribute='²')|list }}", nil),
            ("{{ []|groupby('²')|list }}", nil),
            ("{{ []|sort(attribute='²') }}", nil),
            ("{{ ''|map(attribute='²')|list }}", "[]"),
            ("{{ ''|selectattr('²')|list }}", "[]"),
            ("{{ ''|rejectattr('²')|list }}", "[]"),
            ("{{ ''|min(attribute='²') }}", ""),
            ("{{ ''|max(attribute='²') }}", ""),
            ("{{ ''|join(attribute='²') }}", nil),
            ("{{ ''|sum(attribute='²') }}", nil),
            ("{{ ''|unique(attribute='²')|list }}", nil),
            ("{{ ''|groupby('²')|list }}", nil),
            ("{{ ''|sort(attribute='²') }}", nil),
            ("{{ {}|map(attribute='²')|list }}", "[]"),
            ("{{ {}|selectattr('²')|list }}", "[]"),
            ("{{ {}|rejectattr('²')|list }}", "[]"),
            ("{{ {}|min(attribute='²') }}", ""),
            ("{{ {}|max(attribute='²') }}", ""),
            ("{{ {}|join(attribute='²') }}", nil),
            ("{{ {}|sum(attribute='²') }}", nil),
            ("{{ {}|unique(attribute='²')|list }}", nil),
            ("{{ {}|groupby('²')|list }}", nil),
            ("{{ {}|sort(attribute='²') }}", nil),
            ("{{ []|map(foo=1)|list }}", "[]"),
            ("{{ []|selectattr()|list }}", "[]"),
            ("{{ []|rejectattr()|list }}", "[]"),
            ("{{ []|min(foo=1) }}", nil),
        ] as [(String, String?)]
    )
    func emptyInputAttributes(template: String, expected: String?) throws {
        try expectRendering(template, expected)
    }

    // Expected strings were rendered with jinja2 3.1.6.
    @Test(
        "map passes the remaining arguments on to the mapped filter",
        arguments: [
            ("{{ [1.234, 5.678]|map('round', 1)|list }}", "[1.2, 5.7]"),
            ("{{ [[1, 2], [3]]|map('join', '-')|list }}", "['1-2', '3']"),
            ("{{ ['a b', 'c d']|map('replace', ' ', '_')|join(',') }}", "a_b,c_d"),
            ("{{ ['ff', '10']|map('int', base=16)|list }}", "[255, 16]"),
            ("{{ [1.5, 2.5]|map('round', method='floor')|list }}", "[1.0, 2.0]"),
            ("{{ ['a', 'b']|map('upper')|join }}", "AB"),
        ]
    )
    func mapFilterPassesArguments(template: String, expected: String) throws {
        #expect(try Template(template).render([:]) == expected)
    }

    @Test("map filter with integer attribute")
    func mapFilterWithIntegerAttribute() throws {
        let items: [Value] = [
            .array([.string("a"), .string("b")]),
            .array([.string("c"), .string("d")]),
        ]
        let result = try Filters.map(
            [.array(items)],
            kwargs: ["attribute": .int(0)],
            env: env
        )
        #expect(result == .array([.string("a"), .string("c")]))
    }

    @Test("max/min filter with case sensitivity")
    func maxMinFilterWithCaseSensitivity() throws {
        let values = [Value.string("a"), .string("B")]
        let maxValue = try Filters.max([.array(values), .boolean(false)], kwargs: [:], env: env)
        let minValue = try Filters.min([.array(values), .boolean(false)], kwargs: [:], env: env)
        #expect(maxValue == .string("B"))
        #expect(minValue == .string("a"))
    }

    @Test("sort filter with attribute list")
    func sortFilterWithAttributeList() throws {
        let items: [Value] = [
            .object(["age": .int(2), "name": .string("b")]),
            .object(["age": .int(1), "name": .string("c")]),
            .object(["age": .int(1), "name": .string("a")]),
        ]
        let result = try Filters.sort(
            [.array(items), .boolean(false), .boolean(false), .string("age,name")],
            kwargs: [:],
            env: env
        )
        guard case let .array(sorted) = result else {
            Issue.record("Expected array result")
            return
        }
        let names = try sorted.map { value in
            let name = try PropertyMembers.evaluate(value, "name")
            return name
        }
        #expect(names == [.string("a"), .string("c"), .string("b")])
    }

    @Test("truncate filter with leeway")
    func truncateFilterWithLeeway() throws {
        let result = try Filters.truncate(
            [.string("abcdefghij"), .int(8), .boolean(false), .string("..."), .int(3)],
            kwargs: [:],
            env: env
        )
        #expect(result == .string("abcdefghij"))
    }

    @Test("wordwrap filter with wrapstring")
    func wordwrapFilterWithWrapstring() throws {
        let result = try Filters.wordwrap(
            [.string("one two three"), .int(5), .boolean(true), .string("|"), .boolean(true)],
            kwargs: [:],
            env: env
        )
        #expect(result == .string("one|two|three"))
    }

    @Test("dictsort filter")
    func dictsortFilter() throws {
        let dict = Value.object(["c": .int(3), "a": .int(1), "b": .int(2)])
        let result = try Filters.dictsort([dict], kwargs: [:], env: env)
        let expected = Value.array([
            .array([.string("a"), .int(1)]),
            .array([.string("b"), .int(2)]),
            .array([.string("c"), .int(3)]),
        ])
        #expect(result == expected)
    }

    @Test("dictsort filter with integer keys")
    func dictsortFilterWithIntegerKeys() throws {
        let dict = Value.object([
            1024: .int(256),
            0: .int(0),
            512: .int(128),
        ])
        let result = try Filters.dictsort([dict], kwargs: [:], env: env)
        let expected = Value.array([
            .array([.int(0), .int(0)]),
            .array([.int(512), .int(128)]),
            .array([.int(1024), .int(256)]),
        ])
        #expect(result == expected)
    }

    @Test("dictsort filter with reverse")
    func dictsortFilterWithReverse() throws {
        let dict = Value.object(["b": .int(2), "a": .int(1)])
        let result = try Filters.dictsort(
            [dict, .boolean(false), .string("key"), .boolean(true)],
            kwargs: [:],
            env: env
        )
        let expected = Value.array([
            .array([.string("b"), .int(2)]),
            .array([.string("a"), .int(1)]),
        ])
        #expect(result == expected)
    }

    // Expected strings were rendered with jinja2 3.1.6,
    // which sorts values with Python's ordering, not by their string forms.
    @Test(
        "dictsort filter sorts by value with Python ordering",
        arguments: [
            (
                "{{ d|dictsort(by='value')|map('first')|join(',') }}", ["10": 255, "name": 3.0, "Alpha": 100],
                "name,Alpha,10"
            ),
            ("{{ d|dictsort(by='value')|map('first')|join(',') }}", ["Alpha": -2.5, "role": -1], "Alpha,role"),
            ("{{ d|dictsort(by='value')|map('first')|join(',') }}", ["a": "b", "b": "A", "c": "C"], "b,a,c"),
            ("{{ d|dictsort(true, 'value')|map('first')|join(',') }}", ["a": "b", "b": "A", "c": "C"], "b,c,a"),
            ("{{ d|dictsort(by='value', reverse=true)|map('first')|join(',') }}", ["a": 1, "b": 2, "c": 1], "b,a,c"),
            ("{{ d|dictsort(by='value')|map('first')|join(',') }}", ["a": true, "b": 0.5, "c": false], "c,b,a"),
            ("{{ d|dictsort(by='value')|map('first')|join(',') }}", ["a": [2], "b": [1]], "b,a"),
            ("{{ d|dictsort(by='value')|map('first')|join(',') }}", ["a": [1, 2], "b": [1]], "b,a"),
            ("{{ d|dictsort(by='value')|map('first')|join(',') }}", ["a": [.null], "b": [.null]], "a,b"),
            (
                "{{ d|dictsort(by='value')|map('first')|join(',') }}",
                ["a": 9_007_199_254_740_993, "b": 9_007_199_254_740_992.0], "b,a"
            ),
        ] as [(String, Value, String)]
    )
    func dictsortByValue(template: String, dict: Value, expected: String) throws {
        #expect(try Template(template).render(["d": dict]) == expected)
    }

    @Test(
        "dictsort filter raises for unorderable values and an invalid by",
        arguments: [
            ("{{ d|dictsort(by='value') }}", ["a": "x", "b": 1]),
            ("{{ d|dictsort(by='value') }}", ["a": .null, "b": .null]),
            ("{{ d|dictsort(by='value') }}", ["a": [1], "b": 2]),
            ("{{ d|dictsort(by='other') }}", ["a": 1]),
            ("{{ d|dictsort(by=1) }}", ["a": 1]),
        ] as [(String, Value)]
    )
    func dictsortErrors(template: String, dict: Value) throws {
        #expect(throws: JinjaError.self) {
            try Template(template).render(["d": dict])
        }
    }

    @Test("pprint filter")
    func pprintFilter() throws {
        let dict = Value.object(["name": .string("test"), "value": .int(42)])
        let result = try Filters.pprint([dict], kwargs: [:], env: env)
        // Just check it's a string (exact format may vary)
        if case .string(let str) = result {
            #expect(str.contains("name"))
            #expect(str.contains("test"))
            #expect(str.contains("value"))
            #expect(str.contains("42"))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("urlize filter")
    func urlizeFilter() throws {
        let text = "Visit https://example.com for more info"
        let result = try Filters.urlize([.string(text)], kwargs: [:], env: env)
        if case .string(let str) = result {
            #expect(str.contains("<a href=\"https://example.com\" rel=\"noopener\">"))
            #expect(str.contains("</a>"))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("urlize filter with extra schemes and emails")
    func urlizeFilterWithExtraSchemesAndEmails() throws {
        let text = "Use ftp://example.com or contact me@example.com"
        let result = try Filters.urlize(
            [.string(text)],
            kwargs: ["extra_schemes": .array([.string("ftp:")])],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("<a href=\"ftp://example.com\" rel=\"noopener\">"))
            #expect(str.contains("<a href=\"mailto:me@example.com\">"))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("urlencode filter for string and mapping")
    func urlencodeFilterForStringAndMapping() throws {
        let stringResult = try Filters.urlencode([.string("/path with space")], kwargs: [:], env: env)
        #expect(stringResult == .string("/path%20with%20space"))

        let dict = Value.object(["a": .string("b c")])
        let dictResult = try Filters.urlencode([dict], kwargs: [:], env: env)
        #expect(dictResult == .string("a=b+c"))
    }

    @Test("sum filter with attribute")
    func sumFilterWithAttribute() throws {
        let items = Value.array([
            .object(["price": .double(10.5)]),
            .object(["price": .double(20.0)]),
            .object(["price": .double(15.5)]),
        ])
        let result = try Filters.sum([items, .string("price")], kwargs: [:], env: env)
        #expect(result == .double(46.0))
    }

    @Test("indent filter")
    func indentFilter() throws {
        let text = "line1\nline2\nline3"
        let result = try Filters.indent([.string(text), .int(2)], kwargs: [:], env: env)
        if case .string(let str) = result {
            // First line is NOT indented by default
            #expect(str.hasPrefix("line1"))
            #expect(str.contains("  line2"))
            #expect(str.contains("  line3"))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("indent filter with first")
    func indentFilterWithFirst() throws {
        let text = "line1\nline2\nline3"
        let result = try Filters.indent(
            [.string(text), .int(2), .boolean(true)],
            kwargs: [:],
            env: env
        )
        if case .string(let str) = result {
            // All lines should be indented when first=true
            #expect(str.contains("  line1"))
            #expect(str.contains("  line2"))
            #expect(str.contains("  line3"))
        } else {
            Issue.record("Expected string result")
        }
    }

    // MARK: - tojson filter tests

    @Test("tojson filter with ASCII string")
    func tojsonFilterWithASCIIString() throws {
        let result = try Filters.tojson([.string("hello")], kwargs: [:], env: env)
        #expect(result == .string("\"hello\""))
    }

    @Test("tojson filter with integer")
    func tojsonFilterWithInteger() throws {
        let result = try Filters.tojson([.int(42)], kwargs: [:], env: env)
        #expect(result == .string("42"))
    }

    @Test("tojson filter with boolean")
    func tojsonFilterWithBoolean() throws {
        let result = try Filters.tojson([.boolean(true)], kwargs: [:], env: env)
        #expect(result == .string("true"))
    }

    @Test("tojson filter with null")
    func tojsonFilterWithNull() throws {
        let result = try Filters.tojson([.null], kwargs: [:], env: env)
        #expect(result == .string("null"))
    }

    @Test("tojson filter with array")
    func tojsonFilterWithArray() throws {
        let result = try Filters.tojson([.array([.int(1), .int(2), .int(3)])], kwargs: [:], env: env)
        #expect(result == .string("[1, 2, 3]"))
    }

    // MARK: tojson policies

    @Test("tojson filter matches transformers by default")
    func tojsonFilterMatchesTransformersByDefault() throws {
        // transformers replaces Jinja2's tojson with
        // json.dumps(ensure_ascii=False, sort_keys=False):
        // insertion order, a space after "," and ":", and non-ASCII kept as is.
        let value: Value = ["path": "</style> a/b — c 🏳️", "z": 1]
        let result = try Filters.tojson([value], kwargs: [:], env: env)
        #expect(result == .string(#"{"path": "</style> a/b — c 🏳️", "z": 1}"#))
    }

    @Test("tojson filter honors json.dumps_kwargs policy")
    func tojsonFilterHonorsDumpsKwargsPolicy() throws {
        let env = Environment()
        env.policies.jsonDumpsOptions = .init(sortKeys: true)
        let value: Value = ["z": "—", "a": 1]
        let result = try Filters.tojson([value], kwargs: [:], env: env)
        // Jinja2's default policy: sorted keys, and json.dumps' own
        // ensure_ascii=True default applies.
        #expect(result == .string("{\"a\": 1, \"z\": \"\\u2014\"}"))
    }

    @Test("tojson filter arguments override json.dumps_kwargs policy")
    func tojsonFilterArgumentsOverridePolicy() throws {
        let env = Environment()
        env.policies.jsonDumpsOptions = .init(ensureASCII: true, sortKeys: true, indent: 4)
        let value: Value = ["b": "—", "a": 1]
        let result = try Filters.tojson(
            [value],
            kwargs: ["indent": 2, "ensure_ascii": false],
            env: env
        )
        #expect(result == .string("{\n  \"a\": 1,\n  \"b\": \"—\"\n}"))
    }

    @Test("tojson filter honors json.dumps_function policy")
    func tojsonFilterHonorsDumpsFunctionPolicy() throws {
        let env = Environment()
        env.policies.jsonDumpsOptions.sortKeys = true
        env.policies.jsonSerializer = .custom { value, options in
            #expect(value == .int(1))
            #expect(options.sortKeys)
            #expect(!options.ensureASCII)
            #expect(options.indent == 2)
            return "custom JSON"
        }
        let template = try Template("{{ value | tojson(indent=2) }}")
        let result = try template.render(["value": 1], environment: env)
        #expect(result == "custom JSON")
        #expect(env.policies.jsonDumpsOptions.indent == nil)
    }

    @Test("tojson filter can be made HTML-safe like Jinja2")
    func tojsonFilterHTMLSafePolicy() throws {
        let env = Environment()
        env.policies.jsonSerializer = .htmlSafe
        let result = try Filters.tojson([.string("<script>")], kwargs: [:], env: env)
        #expect(result == .string("\"\\u003cscript\\u003e\""))
    }

    @Test("tojson filter reads policies from parent environments")
    func tojsonFilterReadsPoliciesFromParent() throws {
        let parent = Environment()
        parent.policies.jsonDumpsOptions.sortKeys = true
        let child = Environment(parent: parent)
        let value: Value = ["b": 1, "a": 2]
        let result = try Filters.tojson([value], kwargs: [:], env: child)
        #expect(result == .string(#"{"a": 2, "b": 1}"#))
    }

    @Test("tojson filter rejects invalid template indentation")
    func tojsonFilterRejectsInvalidIndent() throws {
        #expect(throws: JinjaError.self) {
            try Filters.tojson([.int(1)], kwargs: ["indent": 1.5], env: env)
        }
    }

    @Test("tojson filter normalizes negative template indentation")
    func tojsonFilterNegativeIndent() throws {
        #expect(
            try Filters.tojson([[1]], kwargs: ["indent": -1], env: env)
                == .string("[\n1\n]")
        )
    }

    // Expected values are Jinja2 3.1.6 output with transformers' tojson,
    // json.dumps(x, ensure_ascii=False, indent=None, separators=None, sort_keys=False).

    @Test("tojson filter accepts separators as a tuple or list")
    func tojsonFilterSeparators() throws {
        let context: Context = ["x": ["b": 1, "a": [1, ["d": nil, "c": "é"]]]]
        let compact = #"{"b":1,"a":[1,{"d":null,"c":"é"}]}"#
        for source in [
            "{{ x | tojson(separators=(',', ':')) }}",
            "{{ x | tojson(separators=[',', ':']) }}",
        ] {
            #expect(try Template(source).render(context) == compact)
        }
        #expect(
            try Template("{{ x | tojson(separators=(';', '=')) }}").render(context)
                == #"{"b"=1;"a"=[1;{"d"=null;"c"="é"}]}"#
        )
        #expect(
            try Template("{{ x | tojson(separators=none) }}").render(context)
                == #"{"b": 1, "a": [1, {"d": null, "c": "é"}]}"#
        )
    }

    @Test("tojson filter separators apply with indentation")
    func tojsonFilterSeparatorsWithIndent() throws {
        let context: Context = ["x": ["b": 1, "a": [1]]]
        #expect(
            try Template("{{ x | tojson(indent=2, separators=(',', ':')) }}").render(context)
                == "{\n  \"b\":1,\n  \"a\":[\n    1\n  ]\n}"
        )
        #expect(
            try Template("{{ x | tojson(indent=2, separators=(', ', ': ')) }}").render(context)
                == "{\n  \"b\": 1, \n  \"a\": [\n    1\n  ]\n}"
        )
    }

    @Test("tojson filter rejects separators that are not a pair of strings")
    func tojsonFilterRejectsInvalidSeparators() throws {
        for source in [
            "{{ 1 | tojson(separators=(',',)) }}",
            "{{ 1 | tojson(separators=(',', ':', ';')) }}",
            "{{ 1 | tojson(separators=(1, 2)) }}",
            "{{ 1 | tojson(separators=1) }}",
            "{{ 1 | tojson(separators=missing) }}",
        ] {
            #expect(throws: JinjaError.self, "\(source)") {
                try Template(source).render([:])
            }
        }
    }

    @Test("tojson filter accepts sort_keys")
    func tojsonFilterSortKeys() throws {
        let context: Context = ["x": ["b": 1, "a": [1, ["d": nil, "c": "é"]]]]
        let sorted = #"{"a": [1, {"c": "é", "d": null}], "b": 1}"#
        let unsorted = #"{"b": 1, "a": [1, {"d": null, "c": "é"}]}"#
        #expect(try Template("{{ x | tojson(sort_keys=true) }}").render(context) == sorted)
        #expect(try Template("{{ x | tojson(sort_keys=1) }}").render(context) == sorted)
        #expect(try Template("{{ x | tojson(sort_keys=false) }}").render(context) == unsorted)
        #expect(try Template("{{ x | tojson(sort_keys=none) }}").render(context) == unsorted)
        #expect(
            try Template(
                "{{ x | tojson(sort_keys=true, separators=(',', ':'), ensure_ascii=true) }}"
            ).render(context) == #"{"a":[1,{"c":"\u00e9","d":null}],"b":1}"#
        )
    }

    @Test("tojson filter separators and sort_keys override json.dumps_kwargs policy")
    func tojsonFilterSeparatorsAndSortKeysOverridePolicy() throws {
        let env = Environment()
        env.policies.jsonDumpsOptions = .init(sortKeys: true, separators: (item: ",", key: ":"))
        let value: Value = ["b": 1, "a": 2]
        #expect(try Filters.tojson([value], kwargs: [:], env: env) == .string(#"{"a":2,"b":1}"#))
        #expect(
            try Filters.tojson([value], kwargs: ["separators": .null, "sort_keys": .null], env: env)
                == .string(#"{"a":2,"b":1}"#)
        )
        #expect(
            try Filters.tojson(
                [value],
                kwargs: ["separators": [", ", ": "], "sort_keys": false],
                env: env
            ) == .string(#"{"b": 1, "a": 2}"#)
        )
    }

    @Test("tojson filter propagates custom serializer errors")
    func tojsonFilterCustomError() throws {
        let environment = Environment()
        environment.policies.jsonSerializer = .custom { _, _ in
            throw JinjaError.runtime("custom serializer failed")
        }
        do {
            _ = try Filters.tojson([1], env: environment)
            Issue.record("Expected custom serializer to throw")
        } catch JinjaError.runtime(let message) {
            #expect(message == "custom serializer failed")
        }
    }

    @Test("JSON policy presets apply when rendering templates")
    func tojsonPolicyPresets() throws {
        let environment = Environment()
        let template = try Template("{{ value | tojson }}")
        let context: Context = ["value": ["z": "—</script>&'", "a": 1]]
        let plain = #"{"z": "—</script>&'", "a": 1}"#
        #expect(try template.render(context, environment: environment) == plain)
        environment.policies = .jinja2
        #expect(
            try template.render(context, environment: environment)
                == #"{"a": 1, "z": "\u2014\u003c/script\u003e\u0026\u0027"}"#
        )
        environment.policies = .transformers
        #expect(try template.render(context, environment: environment) == plain)
    }

    @Test("JSON policy presets reject missing template values but serialize null")
    func tojsonPolicyPresetsRejectUndefined() throws {
        let policies: [Environment.Policies] = [.transformers, .jinja2]
        for policy in policies {
            let environment = Environment()
            environment.policies = policy
            for source in [
                "{{ missing | tojson }}",
                "{{ [missing] | tojson }}",
                "{{ {'key': missing} | tojson }}",
            ] {
                let template = try Template(source)
                #expect(throws: JinjaError.self) {
                    try template.render([:], environment: environment)
                }
            }
            #expect(try Template("{{ none | tojson }}").render([:], environment: environment) == "null")
        }
    }

    @Test("Child JSON policy overrides retain inherited settings and isolate mutations")
    func tojsonPolicyInheritance() throws {
        let parent = Environment()
        let child = Environment(parent: parent)
        parent.policies = .jinja2
        let template = try Template("{{ value | tojson }}")
        let context: Context = ["value": ["z": "—<", "a": 1]]
        #expect(
            try template.render(context, environment: child)
                == #"{"a": 1, "z": "\u2014\u003c"}"#
        )
        child.policies.jsonDumpsOptions.ensureASCII = false
        #expect(parent.policies.jsonDumpsOptions.ensureASCII)
        parent.policies = .transformers
        #expect(
            try template.render(context, environment: child)
                == #"{"a": 1, "z": "—\u003c"}"#
        )
        #expect(
            try template.render(context, environment: parent)
                == #"{"z": "—<", "a": 1}"#
        )
    }

    // Expected strings were rendered with transformers 5.27.1's chat template environment
    // and jinja2 3.1.6.
    @Test(
        "tojson reads positional arguments in transformers' order by default",
        arguments: [
            (#"{{ 'é'|tojson(false) }}"#, #""é""#),
            (#"{{ 'é'|tojson(true) }}"#, #""\u00e9""#),
            (#"{{ ['é']|tojson(2) }}"#, #"["\u00e9"]"#),
            (#"{{ [1]|tojson(none) }}"#, "[1]"),
            (#"{{ [1]|tojson(false, 2) }}"#, "[\n  1\n]"),
            (#"{{ [1]|tojson(true, indent=2) }}"#, "[\n  1\n]"),
            (#"{{ [1, 2]|tojson(false, none, (',', ':')) }}"#, "[1,2]"),
            (#"{{ {'b': 1, 'a': 'é'}|tojson(true, none, (',', ':'), true) }}"#, #"{"a":"\u00e9","b":1}"#),
            (#"{{ [1]|tojson(indent=2) }}"#, "[\n  1\n]"),
            (#"{{ 'é'|tojson(ensure_ascii=true) }}"#, #""\u00e9""#),
            (#"{{ [1, 2]|tojson(separators=(',', ':')) }}"#, "[1,2]"),
            (#"{{ {'b': 1, 'a': 2}|tojson(sort_keys=true) }}"#, #"{"a": 2, "b": 1}"#),
            ("{{ [1]|tojson(0, false) }}", "[\n1\n]"),
            ("{{ [1]|tojson(false, false) }}", "[\n1\n]"),
            ("{{ [1]|tojson(false, true) }}", "[\n 1\n]"),
            ("{{ [1]|tojson(indent=false) }}", "[\n1\n]"),
            ("{{ {'a': [1]}|tojson(indent=true) }}", "{\n \"a\": [\n  1\n ]\n}"),
            ("{{ [1, 2]|tojson(indent=false, separators=(',', ':')) }}", "[\n1,\n2\n]"),
            (#"{{ ['é']|map('tojson', false)|join }}"#, #""é""#),
            (#"{{ ['é']|map('tojson', true)|join }}"#, #""\u00e9""#),
            (#"{{ [[1]]|map('tojson', false, 2)|join }}"#, "[\n  1\n]"),
            (#"{{ ['é']|map('tojson', ensure_ascii=true)|join }}"#, #""\u00e9""#),
            (#"{{ [[1]]|map('tojson', indent=2)|join }}"#, "[\n  1\n]"),
        ]
    )
    func tojsonTransformersArguments(template: String, expected: String) throws {
        #expect(try Template(template).render([:]) == expected)
    }

    // Expected strings were rendered with jinja2 3.1.6.
    @Test(
        "tojson reads positional arguments in Jinja2's order with the Jinja2 policies",
        arguments: [
            (#"{{ ['é']|tojson(2) }}"#, "[\n  \"\\u00e9\"\n]"),
            (#"{{ 'é<'|tojson(none) }}"#, #""\u00e9\u003c""#),
            (#"{{ [1]|tojson(indent=2) }}"#, "[\n  1\n]"),
            ("{{ [1]|tojson(false) }}", "[\n1\n]"),
            ("{{ [1]|tojson(true) }}", "[\n 1\n]"),
            ("{{ [1]|tojson(indent=false) }}", "[\n1\n]"),
            (#"{{ [[1]]|map('tojson', 2)|join }}"#, "[\n  1\n]"),
            (#"{{ [[1]]|map('tojson', indent=2)|join }}"#, "[\n  1\n]"),
        ]
    )
    func tojsonJinja2Arguments(template: String, expected: String) throws {
        let environment = Environment()
        environment.policies = .jinja2
        #expect(try Template(template).render([:], environment: environment) == expected)
    }

    @Test("Changing the serializer keeps the order of tojson's positional arguments")
    func tojsonArgumentOrderWithChangedSerializer() throws {
        let template = try Template("{{ [1]|tojson(2) }}")
        let environment = Environment()
        environment.policies.jsonSerializer = .htmlSafe
        #expect(try template.render([:], environment: environment) == "[1]")
        environment.policies = .jinja2
        environment.policies.jsonSerializer = .custom { try JSON.dumps($0, options: $1) }
        #expect(try template.render([:], environment: Environment(parent: environment)) == "[\n  1\n]")
    }

    @Test("tojson filter does not escape slashes")
    func tojsonFilterDoesNotEscapeSlashes() throws {
        let result = try Filters.tojson([.string("</style> a/b")], kwargs: [:], env: env)
        #expect(result == .string("\"</style> a/b\""))
    }

    @Test("tojson filter does not escape slashes when pretty printed")
    func tojsonFilterDoesNotEscapeSlashesWhenPrettyPrinted() throws {
        let result = try Filters.tojson(
            [.object(["path": .string("a/b")])],
            kwargs: ["indent": .int(2)],
            env: env
        )
        #expect(result == .string("{\n  \"path\": \"a/b\"\n}"))
    }

    @Test("tojson filter preserves object key order")
    func tojsonFilterPreservesObjectKeyOrder() throws {
        let tool = Value.object([
            "type": .string("function"),
            "function": .object([
                "parameters": .object([
                    "type": .string("object"),
                    "required": .array([.string("state")]),
                    "properties": .object([
                        "state": .object([
                            "type": .string("string"),
                            "description": .string(
                                "The 2 digit code for the USA state. Example: \"CA\" for California."
                            ),
                        ])
                    ]),
                ]),
                "name": .string("state_weather"),
                "description": .string(
                    "Returns the current temperature in degrees Fahrenheit for the provided USA state"
                ),
            ]),
        ])

        let result = try Filters.tojson([tool], kwargs: [:], env: env)
        #expect(
            result
                == .string(
                    "{\"type\": \"function\", \"function\": {\"parameters\": {\"type\": \"object\", \"required\": [\"state\"], \"properties\": {\"state\": {\"type\": \"string\", \"description\": \"The 2 digit code for the USA state. Example: \\\"CA\\\" for California.\"}}}, \"name\": \"state_weather\", \"description\": \"Returns the current temperature in degrees Fahrenheit for the provided USA state\"}}"
                )
        )
    }

    @Test("tojson filter keeps non-ASCII by default")
    func tojsonFilterKeepsNonASCIIByDefault() throws {
        // The default Transformers policy sets ensureASCII to false,
        // as transformers does, so "你好" is written as is.
        let result = try Filters.tojson([.string("你好")], kwargs: [:], env: env)
        #expect(result == .string("\"你好\""))
    }

    @Test("tojson filter with ensure_ascii=true")
    func tojsonFilterWithEnsureASCIITrue() throws {
        let result = try Filters.tojson(
            [.string("你好")],
            kwargs: ["ensure_ascii": .boolean(true)],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("\\u4f60"))
            #expect(str.contains("\\u597d"))
            #expect(!str.contains("你"))
            #expect(!str.contains("好"))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("tojson filter with ensure_ascii=true escapes emoji")
    func tojsonFilterWithEnsureASCIITrueEscapesEmoji() throws {
        let result = try Filters.tojson(
            [.string("Hello 😀")],
            kwargs: ["ensure_ascii": .boolean(true)],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("Hello"))
            #expect(str.contains("\\ud83d\\ude00"))
            #expect(!str.contains("😀"))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("tojson filter with ensure_ascii=false preserves Unicode")
    func tojsonFilterWithEnsureASCIIFalse() throws {
        // When ensure_ascii=false, Unicode characters should be preserved
        let result = try Filters.tojson(
            [.string("你好")],
            kwargs: ["ensure_ascii": .boolean(false)],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("你"))
            #expect(str.contains("好"))
            #expect(!str.contains("\\u4f60"))
            #expect(!str.contains("\\u597d"))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("tojson filter with ensure_ascii=false in object")
    func tojsonFilterWithEnsureASCIIFalseInObject() throws {
        // Test object with Chinese characters and ensure_ascii=false
        let obj = Value.object(["name": .string("测试"), "value": .int(123)])
        let result = try Filters.tojson(
            [obj],
            kwargs: ["ensure_ascii": .boolean(false)],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("测试"))
            #expect(str.contains("123"))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("tojson filter with indent and ensure_ascii=false")
    func tojsonFilterWithIndentAndEnsureASCIIFalse() throws {
        // Test combining indent and ensure_ascii parameters
        let obj = Value.object(["name": .string("你好")])
        let result = try Filters.tojson(
            [obj],
            kwargs: ["indent": .int(2), "ensure_ascii": .boolean(false)],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("你好"))
            #expect(str.contains("\n"))  // Pretty printed should have newlines
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("tojson filter with mixed ASCII and non-ASCII")
    func tojsonFilterWithMixedContent() throws {
        let result = try Filters.tojson(
            [.string("Hello 世界!")],
            kwargs: ["ensure_ascii": .boolean(true)],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("Hello"))
            #expect(str.contains("!"))
            #expect(str.contains("\\u4e16"))  // 世
            #expect(str.contains("\\u754c"))  // 界
            #expect(!str.contains("世"))
            #expect(!str.contains("界"))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("tojson filter GLM template use case")
    func tojsonFilterGLMTemplateUseCase() throws {
        // Simulate the GLM model template use case with tool containing Chinese
        let tool = Value.object([
            "type": .string("function"),
            "function": .object([
                "name": .string("search"),
                "description": .string("搜索信息"),
            ]),
        ])
        let result = try Filters.tojson(
            [tool],
            kwargs: ["ensure_ascii": .boolean(false)],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("搜索信息"))
            #expect(str.contains("function"))
            #expect(str.contains("search"))
        } else {
            Issue.record("Expected string result")
        }
    }

    // MARK: - Error/Edge Case Coverage

    @Test("upper filter coerces a non-string (like Jinja2) rather than throwing")
    func upperFilterNonString() throws {
        #expect(try Filters.upper([.int(42)], kwargs: [:], env: env) == .string("42"))
    }

    @Test("lower filter coerces a non-string (like Jinja2) rather than throwing")
    func lowerFilterNonString() throws {
        #expect(try Filters.lower([.int(42)], kwargs: [:], env: env) == .string("42"))
    }

    @Test("length filter for objects")
    func lengthFilterObject() throws {
        let result = try Filters.length([.object(["a": .int(1), "b": .int(2)])], kwargs: [:], env: env)
        #expect(result == .int(2))
    }

    @Test("length filter for non-supported type throws")
    func lengthFilterNonSupported() throws {
        #expect(throws: JinjaError.self) {
            try Filters.length([.int(42)], kwargs: [:], env: env)
        }
    }

    @Test("join filter with non-array throws")
    func joinFilterNonArray() throws {
        #expect(throws: JinjaError.self) {
            try Filters.join([.int(42), .string(",")], kwargs: [:], env: env)
        }
    }

    @Test("join filter coerces a non-string separator (like Jinja2) rather than throwing")
    func joinFilterNonStringSeparator() throws {
        #expect(
            try Filters.join([.array([.int(1), .int(2)]), .int(42)], kwargs: [:], env: env)
                == .string("1422")
        )
    }

    @Test("default filter with boolean mode")
    func defaultFilterBooleanMode() throws {
        let result = try Filters.default(
            [.boolean(false), .string("fallback")],
            kwargs: ["boolean": .boolean(true)],
            env: env
        )
        #expect(result == .string("fallback"))
    }

    // Expected values match Jinja2 3.1.6, which returns the default
    // for any input where `not value` is true.
    @Test(
        "default filter with boolean mode returns the default for falsy input",
        arguments: [
            Value.boolean(false), .string(""), .int(0), .double(0.0), .double(-0.0),
            .null, .array([]), .object([:]),
        ]
    )
    func defaultFilterBooleanModeFalsy(input: Value) throws {
        let result = try Filters.default(
            [input, .string("fallback"), .boolean(true)],
            kwargs: [:],
            env: env
        )
        #expect(result == .string("fallback"))
    }

    @Test(
        "default filter with boolean mode keeps truthy input",
        arguments: [
            Value.boolean(true), .string(" "), .string("x"), .int(1), .int(-1), .double(0.5),
            .array([.int(0)]), .array([.null]), .object(["a": .int(0)]),
        ]
    )
    func defaultFilterBooleanModeTruthy(input: Value) throws {
        let result = try Filters.default(
            [input, .string("fallback"), .boolean(true)],
            kwargs: [:],
            env: env
        )
        #expect(result == input)
    }

    @Test(
        "default filter without boolean mode keeps falsy input",
        arguments: [Value.boolean(false), .string(""), .int(0), .null, .array([]), .object([:])]
    )
    func defaultFilterWithoutBooleanModeKeepsFalsy(input: Value) throws {
        let result = try Filters.default([input, .string("fallback")], kwargs: [:], env: env)
        #expect(result == input)
    }

    @Test("first filter with no args")
    func firstFilterNoArgs() throws {
        let result = try Filters.first([], kwargs: [:], env: env)
        #expect(result == .undefined)
    }

    @Test("first filter with empty array")
    func firstFilterEmptyArray() throws {
        let result = try Filters.first([.array([])], kwargs: [:], env: env)
        #expect(result == .undefined)
    }

    @Test("first filter with string")
    func firstFilterString() throws {
        let result = try Filters.first([.string("abc")], kwargs: [:], env: env)
        #expect(result == .string("a"))
    }

    @Test("first filter with empty string")
    func firstFilterEmptyString() throws {
        let result = try Filters.first([.string("")], kwargs: [:], env: env)
        #expect(result == .undefined)
    }

    @Test("first filter with non-array/string throws")
    func firstFilterNonArrayString() throws {
        #expect(throws: JinjaError.self) {
            try Filters.first([.int(42)], kwargs: [:], env: env)
        }
    }

    @Test("last filter with no args")
    func lastFilterNoArgs() throws {
        let result = try Filters.last([], kwargs: [:], env: env)
        #expect(result == .undefined)
    }

    @Test("last filter with empty array")
    func lastFilterEmptyArray() throws {
        let result = try Filters.last([.array([])], kwargs: [:], env: env)
        #expect(result == .undefined)
    }

    @Test("last filter with string")
    func lastFilterString() throws {
        let result = try Filters.last([.string("abc")], kwargs: [:], env: env)
        #expect(result == .string("c"))
    }

    @Test("last filter with empty string")
    func lastFilterEmptyString() throws {
        let result = try Filters.last([.string("")], kwargs: [:], env: env)
        #expect(result == .undefined)
    }

    @Test("last filter with non-array/string throws")
    func lastFilterNonArrayString() throws {
        #expect(throws: JinjaError.self) {
            try Filters.last([.int(42)], kwargs: [:], env: env)
        }
    }

    @Test("random filter with no args")
    func randomFilterNoArgs() throws {
        let result = try Filters.random([], kwargs: [:], env: env)
        #expect(result == .undefined)
    }

    @Test("random filter with array")
    func randomFilterArray() throws {
        let result = try Filters.random([.array([.int(42)])], kwargs: [:], env: env)
        #expect(result == .int(42))
    }

    @Test("random filter with string")
    func randomFilterString() throws {
        let result = try Filters.random([.string("a")], kwargs: [:], env: env)
        #expect(result == .string("a"))
    }

    @Test("random filter with empty string")
    func randomFilterEmptyString() throws {
        let result = try Filters.random([.string("")], kwargs: [:], env: env)
        #expect(result == .undefined)
    }

    @Test("random filter with object")
    func randomFilterObject() throws {
        let result = try Filters.random([.object(["a": .int(1)])], kwargs: [:], env: env)
        #expect(result == .string("a"))
    }

    @Test("random filter with empty object")
    func randomFilterEmptyObject() throws {
        let result = try Filters.random([.object([:])], kwargs: [:], env: env)
        #expect(result == .undefined)
    }

    @Test("random filter with non-iterable")
    func randomFilterNonIterable() throws {
        let result = try Filters.random([.int(42)], kwargs: [:], env: env)
        #expect(result == .undefined)
    }

    @Test("reverse filter with no args")
    func reverseFilterNoArgs() throws {
        let result = try Filters.reverse([], kwargs: [:], env: env)
        #expect(result == .undefined)
    }

    @Test("reverse filter with string")
    func reverseFilterString() throws {
        let result = try Filters.reverse([.string("abc")], kwargs: [:], env: env)
        #expect(result == .string("cba"))
    }

    @Test("reverse filter with non-array/string throws")
    func reverseFilterNonArrayString() throws {
        #expect(throws: JinjaError.self) {
            try Filters.reverse([.int(42)], kwargs: [:], env: env)
        }
    }

    @Test("sort filter with non-array returns empty")
    func sortFilterNonArray() throws {
        let result = try Filters.sort([.int(42)], kwargs: [:], env: env)
        #expect(result == .array([]))
    }

    @Test("sort filter reversed")
    func sortFilterReversed() throws {
        let result = try Filters.sort(
            [.array([.int(1), .int(3), .int(2)]), .boolean(true)],
            kwargs: [:],
            env: env
        )
        #expect(result == .array([.int(3), .int(2), .int(1)]))
    }

    // Jinja2 looks up the empty attribute, so every key is undefined and equal.
    @Test("sort filter with empty attribute keeps the order")
    func sortFilterEmptyAttribute() throws {
        let result = try Filters.sort(
            [.array([.int(3), .int(1), .int(2)]), .boolean(false), .boolean(false), .string("")],
            kwargs: [:],
            env: env
        )
        #expect(result == .array([.int(3), .int(1), .int(2)]))
    }

    // Expected strings were rendered with jinja2 3.1.6.
    // Its sort keys are lists, which compare equal values with == before <.
    @Test(
        "sort filter matches Jinja2's attribute keys and ordering",
        arguments: [
            ("{{ l|sort(attribute='') }}", [3, 1, 2], "[3, 1, 2]"),
            ("{{ l|sort(attribute='') }}", [[:], nil], "[{}, None]"),
            ("{% for x in l|sort(attribute='') %}{{ x }},{% endfor %}", [[], 1], "[],1,"),
            (
                "{{ l|sort(attribute='a.b')|map(attribute='i')|join }}",
                [["a": ["b": 2], "i": 1], ["a": ["b": 1], "i": 2]], "21"
            ),
            ("{{ l|sort(attribute='1')|map('first')|join }}", [["x", 2], ["y", 1]], "yx"),
            ("{{ l|sort(attribute=1)|map('first')|join }}", [["x", 2], ["y", 1]], "yx"),
            (
                "{{ l|sort(attribute='a, b')|map(attribute='i')|join }}",
                [["a": 1, "b": 2, " b": 1, "i": 1], ["a": 1, "b": 1, " b": 2, "i": 2]], "12"
            ),
            (
                "{{ l|sort(reverse=true, attribute='a')|map(attribute='i')|join }}",
                [["a": 1, "i": 1], ["a": 1, "i": 2], ["a": 0, "i": 3]], "123"
            ),
            ("{{ l|sort(attribute='x')|map(attribute='i')|join }}", [["i": 1], ["i": 2]], "12"),
            ("{{ l|sort }}", [nil, nil], "[None, None]"),
            ("{{ l|sort }}", [[1, 2], [1, 1], [1]], "[[1], [1, 1], [1, 2]]"),
            ("{{ l|sort }}", [[:], [:]], "[{}, {}]"),
            ("{{ l|sort }}", [["B"], ["a"]], "[['B'], ['a']]"),
            ("{{ l|sort }}", [true, 0.5, 0], "[0, 0.5, True]"),
            ("{{ l|sort(attribute=0)|join(',') }}", ["za", "ab"], "ab,za"),
            ("{{ l|sort(attribute=-1)|join(',') }}", ["ab", "za"], "za,ab"),
            ("{{ l|sort(attribute='-1')|join(',') }}", ["ab", "za"], "ab,za"),
            ("{{ l|sort(attribute='1')|map(attribute='i')|join }}", [["1": "b", "i": 1], ["1": "a", "i": 2]], "12"),
            ("{{ l|sort(attribute=1)|map(attribute='i')|join }}", [["1": "b", "i": 1], ["1": "a", "i": 2]], "12"),
            (
                "{% for d in [{1: 'b', '1': 'a'}, {1: 'a', '1': 'b'}]|sort(attribute='1') %}{{ d[1] }}{% endfor %}",
                [], "ab"
            ),
            ("{{ l|sort(attribute='٠')|join(',') }}", [["b"], ["a"]], "['a'],['b']"),
            ("{{ l|sort(attribute='١')|join(',') }}", [["x", "b"], ["y", "a"]], "['y', 'a'],['x', 'b']"),
            (
                "{{ l|sort(attribute='99999999999999999999')|map(attribute='i')|join }}",
                [["99999999999999999999": "b", "i": 1], ["99999999999999999999": "a", "i": 2]], "12"
            ),
        ] as [(String, Value, String)]
    )
    func sortMatchesJinja2(template: String, items: Value, expected: String) throws {
        #expect(try Template(template).render(["l": items]) == expected)
    }

    @Test(
        "sort filter raises when Jinja2 can't order the keys",
        arguments: [
            ("{{ l|sort(attribute='x') }}", [["i": 1], ["x": 2]]),
            ("{{ l|sort }}", [["a": 1], [:]]),
            // Python's `str.isdigit()` accepts `²`, but `int()` rejects it.
            ("{{ l|sort(attribute='²') }}", []),
        ] as [(String, Value)]
    )
    func sortErrors(template: String, items: Value) throws {
        #expect(throws: JinjaError.self) {
            try Template(template).render(["l": items])
        }
    }

    // Jinja2 computes the key of every item, even when there is nothing to compare,
    // so a single item with a missing intermediate attribute raises UndefinedError.
    @Test("sort filter raises when a path reads an attribute of an undefined value")
    func sortUndefinedIntermediateAttribute() throws {
        do {
            _ = try Template("{{ l|sort(attribute='x.y') }}").render(["l": [["i": 1]]])
            Issue.record("Expected a runtime error")
        } catch JinjaError.runtime(let message) {
            #expect(message == "Cannot read y of an undefined value")
        }
    }

    @Test("groupby filter with non-array")
    func groupbyFilterNonArray() throws {
        let result = try Filters.groupby([.int(42), .string("x")], kwargs: [:], env: env)
        #expect(result == .array([]))
    }

    @Test("groupby filter missing attribute throws")
    func groupbyFilterMissingAttribute() throws {
        #expect(throws: JinjaError.self) {
            try Filters.groupby([.array([.int(1)])], kwargs: [:], env: env)
        }
    }

    @Test("groupby filter case sensitive")
    func groupbyFilterCaseSensitive() throws {
        let items: [Value] = [
            .object(["city": .string("NY")]),
            .object(["city": .string("ny")]),
        ]
        let result = try Filters.groupby(
            [.array(items), .string("city")],
            kwargs: ["case_sensitive": .boolean(true)],
            env: env
        )
        guard case let .array(groups) = result else {
            Issue.record("Expected array result")
            return
        }
        #expect(groups.count == 2)
    }

    @Test("slice filter with non-array")
    func sliceFilterNonArray() throws {
        let result = try Filters.slice([.int(42), .int(2)], kwargs: [:], env: env)
        #expect(result == .array([]))
    }

    @Test("slice filter with non-int numSlices throws")
    func sliceFilterNonIntNumSlices() throws {
        #expect(throws: JinjaError.self) {
            try Filters.slice([.array([.int(1)]), .string("x")], kwargs: [:], env: env)
        }
    }

    @Test("slice filter with fill_with")
    func sliceFilterWithFillWith() throws {
        let result = try Filters.slice(
            [.array([.int(1), .int(2), .int(3)]), .int(2), .int(0)],
            kwargs: [:],
            env: env
        )
        guard case let .array(slices) = result else {
            Issue.record("Expected array result")
            return
        }
        #expect(slices.count == 2)
    }

    // Expected strings were rendered with jinja2 3.1.6,
    // which puts consecutive items in each slice,
    // gives the first slices one extra item each,
    // and adds `fill_with` only to the other slices, and only when it isn't none.
    @Test(
        "slice filter distributes and fills like Jinja2",
        arguments: [
            ("{{ ['x']|slice(3)|list }}", "[['x'], [], []]"),
            ("{{ []|slice(2)|list }}", "[[], []]"),
            ("{{ []|slice(2, '')|list }}", "[[''], ['']]"),
            ("{{ [1, 2]|slice(4, false)|list }}", "[[1], [2], [False], [False]]"),
            ("{{ [1, 2, 3]|slice(2)|list }}", "[[1, 2], [3]]"),
            ("{{ [1, 2, 3]|slice(2, 'x')|list }}", "[[1, 2], [3, 'x']]"),
            ("{{ [1, 2, 3, 4]|slice(2, 'x')|list }}", "[[1, 2, 'x'], [3, 4, 'x']]"),
            ("{{ [1, 2, 3, 4]|slice(3, none)|list }}", "[[1, 2], [3], [4]]"),
            ("{{ [1, 2, 3, 4, 5, 6, 7]|slice(3)|list }}", "[[1, 2, 3], [4, 5], [6, 7]]"),
            ("{{ [1, 2, 3, 4, 5, 6, 7]|slice(5, 0)|list }}", "[[1, 2], [3, 4], [5, 0], [6, 0], [7, 0]]"),
        ]
    )
    func sliceFilterMatchesJinja2(template: String, expected: String) throws {
        #expect(try Template(template).render([:]) == expected)
    }

    @Test("slice filter with zero slices throws")
    func sliceFilterZeroSlices() throws {
        // Jinja2 raises ZeroDivisionError.
        #expect(throws: JinjaError.self) {
            try Template("{{ [1, 2, 3]|slice(0)|list }}").render([:])
        }
    }

    @Test("map filter with non-array")
    func mapFilterNonArray() throws {
        let result = try Filters.map([.int(42)], kwargs: [:], env: env)
        #expect(result == .array([]))
    }

    @Test("map filter with filterName")
    func mapFilterWithFilterName() throws {
        let items: [Value] = [.string("hello"), .string("world")]
        let result = try Filters.map(
            [.array(items), .string("upper")],
            kwargs: [:],
            env: env
        )
        #expect(result == .array([.string("HELLO"), .string("WORLD")]))
    }

    @Test("map filter with no attribute or filterName")
    func mapFilterNoAttributeOrFilter() throws {
        #expect(throws: JinjaError.self) { try Filters.map([.array([.int(1)])], kwargs: [:], env: env) }
    }

    @Test("select filter with non-array")
    func selectFilterNonArray() throws {
        let result = try Filters.select([.int(42)], kwargs: [:], env: env)
        #expect(result == .array([]))
    }

    @Test("select filter with testname")
    func selectFilterWithTestname() throws {
        let items: [Value] = [.int(1), .int(2), .int(3), .int(4)]
        let result = try Filters.select(
            [.array(items), .string("odd")],
            kwargs: [:],
            env: env
        )
        #expect(result == .array([.int(1), .int(3)]))
    }

    @Test("select filter without testname filters by truthiness")
    func selectFilterWithoutTestname() throws {
        let items: [Value] = [.int(0), .int(1), .string(""), .string("hi"), .null]
        let result = try Filters.select([.array(items)], kwargs: [:], env: env)
        #expect(result == .array([.int(1), .string("hi")]))
    }

    @Test("reject filter with non-array")
    func rejectFilterNonArray() throws {
        let result = try Filters.reject([.int(42)], kwargs: [:], env: env)
        #expect(result == .array([]))
    }

    @Test("reject filter with testname")
    func rejectFilterWithTestname() throws {
        let items: [Value] = [.int(1), .int(2), .int(3), .int(4)]
        let result = try Filters.reject(
            [.array(items), .string("odd")],
            kwargs: [:],
            env: env
        )
        #expect(result == .array([.int(2), .int(4)]))
    }

    @Test("reject filter without testname rejects truthy")
    func rejectFilterWithoutTestname() throws {
        let items: [Value] = [.int(0), .int(1), .string(""), .string("hi"), .null]
        let result = try Filters.reject([.array(items)], kwargs: [:], env: env)
        #expect(result == .array([.int(0), .string(""), .null]))
    }

    @Test("selectattr filter with non-array")
    func selectattrFilterNonArray() throws {
        let result = try Filters.selectattr([.int(42), .string("x")], kwargs: [:], env: env)
        #expect(result == .array([]))
    }

    @Test("selectattr filter missing attribute throws")
    func selectattrFilterMissingAttribute() throws {
        #expect(throws: JinjaError.self) {
            try Filters.selectattr([.array([.int(1)])], kwargs: [:], env: env)
        }
    }

    @Test("selectattr filter truthiness mode")
    func selectattrFilterTruthiness() throws {
        let items: [Value] = [
            .object(["active": .boolean(true)]),
            .object(["active": .boolean(false)]),
        ]
        let result = try Filters.selectattr(
            [.array(items), .string("active")],
            kwargs: [:],
            env: env
        )
        #expect(result == .array([items[0]]))
    }

    @Test("rejectattr filter with non-array")
    func rejectattrFilterNonArray() throws {
        let result = try Filters.rejectattr([.int(42), .string("x")], kwargs: [:], env: env)
        #expect(result == .array([]))
    }

    @Test("rejectattr filter missing attribute throws")
    func rejectattrFilterMissingAttribute() throws {
        #expect(throws: JinjaError.self) {
            try Filters.rejectattr([.array([.int(1)])], kwargs: [:], env: env)
        }
    }

    @Test("rejectattr filter truthiness mode")
    func rejectattrFilterTruthiness() throws {
        let items: [Value] = [
            .object(["active": .boolean(true)]),
            .object(["active": .boolean(false)]),
        ]
        let result = try Filters.rejectattr(
            [.array(items), .string("active")],
            kwargs: [:],
            env: env
        )
        #expect(result == .array([items[1]]))
    }

    @Test("rejectattr filter with test")
    func rejectattrFilterWithTest() throws {
        let items: [Value] = [
            .object(["val": .int(2)]),
            .object(["val": .int(3)]),
            .object(["val": .int(4)]),
        ]
        let result = try Filters.rejectattr(
            [.array(items), .string("val"), .string("odd")],
            kwargs: [:],
            env: env
        )
        #expect(result == .array([items[0], items[2]]))
    }

    @Test("attr filter with no args")
    func attrFilterNoArgs() throws {
        let result = try Filters.attr([], kwargs: [:], env: env)
        #expect(result == .undefined)
    }

    @Test("attr filter missing attribute throws")
    func attrFilterMissingAttribute() throws {
        #expect(throws: JinjaError.self) {
            try Filters.attr([.object(["a": .int(1)])], kwargs: [:], env: env)
        }
    }

    @Test("attr filter with attribute")
    func attrFilterWithAttribute() throws {
        let result = try Filters.attr(
            [Namespace(attributes: ["name": .string("test")]).value, .string("name")],
            kwargs: [:],
            env: env
        )
        #expect(result == .string("test"))
        // Like Python's `getattr`, the filter doesn't read a dictionary's keys.
        let key = try Filters.attr([.object(["name": .string("test")]), .string("name")], env: env)
        #expect(key == .undefined)
    }

    @Test("dictsort filter with non-object")
    func dictsortFilterNonObject() throws {
        let result = try Filters.dictsort([.int(42)], kwargs: [:], env: env)
        #expect(result == .array([]))
    }

    @Test("dictsort filter by value")
    func dictsortFilterByValue() throws {
        let dict = Value.object(["b": .int(1), "a": .int(2)])
        let result = try Filters.dictsort(
            [dict, .boolean(false), .string("value")],
            kwargs: [:],
            env: env
        )
        let expected = Value.array([
            .array([.string("b"), .int(1)]),
            .array([.string("a"), .int(2)]),
        ])
        #expect(result == expected)
    }

    @Test("dictsort filter case sensitive")
    func dictsortFilterCaseSensitive() throws {
        let dict = Value.object(["B": .int(1), "a": .int(2)])
        let result = try Filters.dictsort(
            [dict, .boolean(true)],
            kwargs: [:],
            env: env
        )
        guard case let .array(pairs) = result else {
            Issue.record("Expected array result")
            return
        }
        // Case-sensitive: 'B' < 'a' in ASCII
        if case let .array(first) = pairs[0] {
            #expect(first[0] == .string("B"))
        }
    }

    // Expected output was rendered with Jinja2 3.1.6.
    @Test("escape filters convert a non-string to a string", arguments: ["e", "escape", "forceescape"])
    func escapeFiltersNonString(filter: String) throws {
        let template = try Template(
            "{{ 42|F }}|{{ 1.5|F }}|{{ none|F }}|{{ true|F }}|{{ missing|F }}|{{ ['<']|F }}|{{ {'a': 1}|F }}"
                .replacingOccurrences(of: "|F", with: "|\(filter)")
        )
        #expect(
            try template.render([:])
                == "42|1.5|None|True||[&#39;&lt;&#39;]|{&#39;a&#39;: 1}"
        )
    }

    @Test("escape filter gives a non-string the length of its escaped string")
    func escapeFilterNonStringLength() throws {
        let template = try Template("{{ '3.5'.split('\\n')|e|length }}")
        #expect(try template.render([:]) == "15")
    }

    @Test("safe filter returns input")
    func safeFilterReturnsInput() throws {
        let result = try Filters.safe([.string("<b>bold</b>")], kwargs: [:], env: env)
        #expect(result == .string("<b>bold</b>"))
    }

    @Test("safe filter with no args")
    func safeFilterNoArgs() throws {
        let result = try Filters.safe([], kwargs: [:], env: env)
        #expect(result == .string(""))
    }

    @Test("striptags filter decodes character references")
    func striptagsFilterDecodesReferences() throws {
        let cases: [(String, String)] = [
            ("<b>&amp;</b>", "&"),
            ("Main &raquo;\t<em>About</em>", "Main \u{BB} About"),
            ("&lt;b&gt; &#60;&#x3C;&#X3c", "<b> <<<"),
            ("&notit; &amp &ampx", "\u{AC}it; & &x"),
            ("&#0;&#128;&#x110000;&#1;", "\u{FFFD}\u{20AC}\u{FFFD}"),
            ("&#; &x; & x", "&#; &x; & x"),
        ]
        for (input, expected) in cases {
            let result = try Filters.striptags([.string(input)], kwargs: [:], env: env)
            #expect(result == .string(expected), "\(input)")
        }
    }

    @Test("striptags matches HTML entity names by code point")
    func striptagsEntityNames() throws {
        let template = try Template("{{ text | striptags }}")
        let output = try template.render(["text": "<b>&Kappa; &\u{212A}appa; &amp\u{212A}</b>"])
        #expect(output.utf8.elementsEqual("Κ &\u{212A}appa; &\u{212A}".utf8))
    }

    @Test("striptags filter removes comments and stops at an unclosed tag")
    func striptagsFilterCommentsAndUnclosedTags() throws {
        let cases: [(String, String)] = [
            ("a <!-- x > y --> b", "a b"),
            ("x<>y", "xy"),
            ("<a>1</a> <b", "1 <b"),
            ("a <!-- unclosed", "a <!-- unclosed"),
            ("a\u{2028}b\u{1C}c\u{A0}d", "a b c d"),
        ]
        for (input, expected) in cases {
            let result = try Filters.striptags([.string(input)], kwargs: [:], env: env)
            #expect(result == .string(expected), "\(input)")
        }
    }

    // MarkupSafe 3.0.4 looks for `-->` after `<!--`, and stops at a comment that isn't closed.
    // MarkupSafe 3.0.3 instead removed "<!-- unclosed >" through the next `>`,
    // and treated `<!-->` and `<!--->` as closed comments.
    @Test("striptags filter matches MarkupSafe 3.0.4 for unclosed and empty comments")
    func striptagsFilterMarkupSafeComments() throws {
        let cases: [(String, String)] = [
            ("a <!-- unclosed > b", "a <!-- unclosed > b"),
            ("a <!--> b", "a <!--> b"),
            ("a <!---> b", "a <!---> b"),
            ("a <!--> b --> c", "a c"),
        ]
        for (input, expected) in cases {
            let result = try Filters.striptags([.string(input)], kwargs: [:], env: env)
            #expect(result == .string(expected), "\(input)")
        }
    }

    // Expected output was rendered with Jinja2 3.1.6.
    @Test("striptags filter converts a non-string to a string")
    func striptagsFilterNonString() throws {
        let template = try Template(
            "{{ (0|striptags).split() }}|{{ 42|striptags }}|{{ none|striptags }}|{{ 1.5|striptags }}"
                + "|{{ true|striptags }}|{{ [1, '<b>']|striptags }}|{{ missing|striptags }}"
        )
        #expect(try template.render([:]) == "['0']|42|None|1.5|True|[1, '']|")
    }

    @Test("format filter with %s specifiers")
    func formatFilterWithSpecifiers() throws {
        let result = try Filters.format(
            [.string("Hello %s, you are %s"), .string("world"), .string("great")],
            kwargs: [:],
            env: env
        )
        #expect(result == .string("Hello world, you are great"))
    }

    @Test("format filter with an integer specifier")
    func formatFilterWithIntegerSpecifier() throws {
        let result = try Filters.format(
            [.string("Value: %d"), .int(42)],
            kwargs: [:],
            env: env
        )
        #expect(result == .string("Value: 42"))
    }

    @Test("format filter rejects an incomplete format and an extreme width")
    func formatFilterInvalidFormat() throws {
        #expect(throws: JinjaError.self) {
            try Filters.format([.string("100%"), .int(1)], kwargs: [:], env: env)
        }
        #expect(throws: JinjaError.self) {
            try Filters.format([.string("%*d"), .int(.min), .int(1)], kwargs: [:], env: env)
        }
    }

    @Test("format filter with single arg returns input")
    func formatFilterSingleArg() throws {
        let result = try Filters.format([.string("hello")], kwargs: [:], env: env)
        #expect(result == .string("hello"))
    }

    @Test("wordwrap filter with non-string")
    func wordwrapFilterNonString() throws {
        let result = try Filters.wordwrap([.int(42)], kwargs: [:], env: env)
        #expect(result == .string(""))
    }

    @Test("wordwrap filter breaks long words")
    func wordwrapFilterBreaksLongWords() throws {
        let result = try Filters.wordwrap(
            [.string("abcdefghij"), .int(5)],
            kwargs: [:],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("\n"))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("wordwrap filter breaks on hyphens")
    func wordwrapFilterBreaksOnHyphens() throws {
        let result = try Filters.wordwrap(
            [.string("very-long-hyphenated-word"), .int(5)],
            kwargs: [:],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("\n"))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("filesizeformat filter with non-numeric")
    func filesizeformatFilterNonNumeric() throws {
        #expect(throws: JinjaError.self) { try Filters.filesizeformat([.string("abc")], kwargs: [:], env: env) }
    }

    @Test("filesizeformat filter with no args")
    func filesizeformatFilterNoArgs() throws {
        #expect(throws: JinjaError.self) { try Filters.filesizeformat([], kwargs: [:], env: env) }
    }

    @Test("filesizeformat filter with binary mode")
    func filesizeformatFilterBinary() throws {
        let result = try Filters.filesizeformat(
            [.int(1048576)],
            kwargs: ["binary": .boolean(true)],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("iB"))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("filesizeformat filter with double input")
    func filesizeformatFilterDouble() throws {
        let result = try Filters.filesizeformat([.double(1500.0)], kwargs: [:], env: env)
        if case .string(let str) = result {
            #expect(str.contains("kB") || str.contains("Bytes"))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("filesizeformat filter with small value")
    func filesizeformatFilterSmall() throws {
        let result = try Filters.filesizeformat([.int(500)], kwargs: [:], env: env)
        #expect(result == .string("500 Bytes"))
    }

    @Test("xmlattr filter with non-object")
    func xmlattrFilterNonObject() throws {
        let result = try Filters.xmlattr([.int(42)], kwargs: [:], env: env)
        #expect(result == .string(""))
    }

    @Test("xmlattr filter skips null and undefined")
    func xmlattrFilterSkipsNullUndefined() throws {
        let result = try Filters.xmlattr(
            [.object(["a": .string("1"), "b": .null, "c": .undefined])],
            kwargs: [:],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("a=\"1\""))
            #expect(!str.contains("b="))
            #expect(!str.contains("c="))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("xmlattr filter invalid key throws")
    func xmlattrFilterInvalidKey() throws {
        #expect(throws: JinjaError.self) {
            try Filters.xmlattr([.object(["a b": .string("1")])], kwargs: [:], env: env)
        }
    }

    @Test("xmlattr filter autospace false")
    func xmlattrFilterAutospaceOff() throws {
        let result = try Filters.xmlattr(
            [.object(["a": .string("1")])],
            kwargs: ["autospace": .boolean(false)],
            env: env
        )
        if case .string(let str) = result {
            #expect(!str.hasPrefix(" "))
            #expect(str == "a=\"1\"")
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("string filter with no args")
    func stringFilterNoArgs() throws {
        let result = try Filters.string([], kwargs: [:], env: env)
        #expect(result == .string(""))
    }

    @Test("trim filter coerces a non-string (like Jinja2) rather than emptying")
    func trimFilterNonString() throws {
        let result = try Filters.trim([.int(42)], kwargs: [:], env: env)
        #expect(result == .string("42"))
    }

    @Test("tojson filter with no args")
    func tojsonFilterNoArgs() throws {
        let result = try Filters.tojson([], kwargs: [:], env: env)
        #expect(result == .string("null"))
    }

    @Test("tojson filter rejects a function, like json.dumps")
    func tojsonFilterFunction() throws {
        let fn = Value.function { _, _, _ in .null }
        #expect(throws: JinjaError.self) {
            try Filters.tojson([fn], kwargs: [:], env: env)
        }
    }

    @Test("abs filter with no args")
    func absFilterNoArgs() throws {
        let result = try Filters.abs([], kwargs: [:], env: env)
        #expect(result == .int(0))
    }

    @Test("abs filter with non-numeric throws")
    func absFilterNonNumeric() throws {
        #expect(throws: JinjaError.self) {
            try Filters.abs([.string("abc")], kwargs: [:], env: env)
        }
    }

    @Test("capitalize filter coerces a non-string (like Jinja2) rather than emptying")
    func capitalizeFilterNonString() throws {
        let result = try Filters.capitalize([.int(42)], kwargs: [:], env: env)
        #expect(result == .string("42"))
    }

    @Test("center filter coerces a non-string (like Jinja2) rather than returning input")
    func centerFilterNonString() throws {
        let result = try Filters.center([.int(42), .int(6)], kwargs: [:], env: env)
        #expect(result == .string("  42  "))
    }

    @Test("center filter missing width throws")
    func centerFilterMissingWidth() throws {
        #expect(throws: JinjaError.self) {
            try Filters.center([.string("hi")], kwargs: [:], env: env)
        }
    }

    @Test("center filter string wider than width")
    func centerFilterStringWiderThanWidth() throws {
        let result = try Filters.center([.string("hello"), .int(3)], kwargs: [:], env: env)
        #expect(result == .string("hello"))
    }

    @Test("float filter with no args")
    func floatFilterNoArgs() throws {
        let result = try Filters.float([], kwargs: [:], env: env)
        #expect(result == .double(0.0))
    }

    @Test("float filter with non-numeric string")
    func floatFilterNonNumericString() throws {
        let result = try Filters.float([.string("abc")], kwargs: [:], env: env)
        #expect(result == .double(0.0))
    }

    @Test("float filter with double passthrough")
    func floatFilterDoublePassthrough() throws {
        let result = try Filters.float([.double(3.14)], kwargs: [:], env: env)
        #expect(result == .double(3.14))
    }

    @Test("float filter with string number")
    func floatFilterStringNumber() throws {
        let result = try Filters.float([.string("3.14")], kwargs: [:], env: env)
        #expect(result == .double(3.14))
    }

    @Test("float filter accepts only Python float syntax")
    func floatFilterPythonSyntax() throws {
        let cases: [(String, Double)] = [
            (" 12 ", 12), ("\u{3000}2.5\u{2028}", 2.5), ("1_0.5", 10.5), (".5", 0.5), ("5.", 5), ("1e3", 1000),
            ("0x10", 7.5), ("0x1p2", 7.5), ("1__0", 7.5), ("\u{200B}1", 7.5),
            ("\u{1C}1", 7.5), ("", 7.5), ("abc", 7.5),
        ]
        for (input, expected) in cases {
            let result = try Filters.float([.string(input), .double(7.5)], kwargs: [:], env: env)
            #expect(result == .double(expected), "\(input.debugDescription)")
        }
        let infinity = try Filters.float([.string("-Infinity")], kwargs: [:], env: env)
        #expect(infinity == .double(-.infinity))
        guard case let .double(nan) = try Filters.float([.string("+NaN")], kwargs: [:], env: env) else {
            Issue.record("Expected a double")
            return
        }
        #expect(nan.isNaN)
    }

    @Test("float filter with non-convertible returns default")
    func floatFilterNonConvertible() throws {
        let result = try Filters.float([.null], kwargs: [:], env: env)
        #expect(result == .double(0.0))
    }

    @Test("float filter converts booleans to 1 and 0")
    func floatFilterBoolean() throws {
        #expect(try Filters.float([.boolean(true)], kwargs: [:], env: env) == .double(1.0))
        #expect(try Filters.float([.boolean(false)], kwargs: [:], env: env) == .double(0.0))
    }

    @Test("int filter with no args")
    func intFilterNoArgs() throws {
        let result = try Filters.int([], kwargs: [:], env: env)
        #expect(result == .int(0))
    }

    @Test("int filter with 0b prefix")
    func intFilterBinaryPrefix() throws {
        #expect(try Filters.int([.string("0b1010")], kwargs: [:], env: env) == .int(0))
        #expect(try Filters.int([.string("0b1010")], kwargs: ["base": .int(2)], env: env) == .int(10))
    }

    @Test("int filter with 0o prefix")
    func intFilterOctalPrefix() throws {
        #expect(try Filters.int([.string("0o17")], kwargs: [:], env: env) == .int(0))
        #expect(try Filters.int([.string("0o17")], kwargs: ["base": .int(8)], env: env) == .int(15))
    }

    @Test("int filter follows Python's int(value, base)")
    func intFilterPythonBase() throws {
        let cases: [(String, Value, Int)] = [
            ("0x_1f", .int(16), 31), ("0x__1", .int(16), 7), ("0x1_", .int(16), 7), ("0x", .int(16), 7),
            ("-0x10", .int(0), -16), ("+0b1", .int(0), 1), ("010", .int(0), 10), ("0_0", .int(0), 0),
            ("010", .int(10), 10), ("zz", .int(36), 1295), ("z", .int(35), 7),
            // An invalid base or a base that isn't an integer falls back to `int(float(value))`.
            ("12", .int(1), 12), ("12", .int(37), 12), ("12", .string("x"), 12), ("ff", .double(16), 7),
            ("2.5", .int(16), 2), ("\u{3000}12\u{3000}", .int(10), 12),
        ]
        for (input, base, expected) in cases {
            let result = try Filters.int([.string(input), .int(7), base], kwargs: [:], env: env)
            #expect(result == .int(expected), "\(input.debugDescription) base \(base)")
        }
    }

    @Test("int filter with invalid binary")
    func intFilterInvalidBinary() throws {
        let result = try Filters.int([.string("0b999")], kwargs: [:], env: env)
        #expect(result == .int(0))
    }

    @Test("int filter with invalid octal")
    func intFilterInvalidOctal() throws {
        let result = try Filters.int([.string("0o999")], kwargs: [:], env: env)
        #expect(result == .int(0))
    }

    @Test("int filter with invalid hex")
    func intFilterInvalidHex() throws {
        let result = try Filters.int([.string("0xZZZ")], kwargs: [:], env: env)
        #expect(result == .int(0))
    }

    @Test("int filter converts true to one")
    func intFilterBoolean() throws {
        let result = try Filters.int([.boolean(true)], kwargs: [:], env: env)
        #expect(result == .int(1))
    }

    @Test("int filter int passthrough")
    func intFilterIntPassthrough() throws {
        let result = try Filters.int([.int(42)], kwargs: [:], env: env)
        #expect(result == .int(42))
    }

    @Test("int filter truncates float strings")
    func intFilterFloatString() throws {
        #expect(try Filters.int([.string("3.5")], kwargs: [:], env: env) == .int(3))
        #expect(try Filters.int([.string(" -2.9 ")], kwargs: [:], env: env) == .int(-2))
        #expect(try Filters.int([.string("1e3")], kwargs: [:], env: env) == .int(1000))
        #expect(try Filters.int([.string("nan"), .int(7)], kwargs: [:], env: env) == .int(7))
        #expect(try Filters.int([.string("inf"), .int(7)], kwargs: [:], env: env) == .int(7))
    }

    @Test("int filter accepts only Python float syntax")
    func intFilterPythonFloatSyntax() throws {
        let cases: [(String, Int)] = [
            ("-0x1p2", 7), ("+0x1p2", 7), ("0x1p2", 7), ("1__0", 7), ("_1", 7), ("1_.5", 7), (".", 7), ("1e", 7),
            ("1_0.5", 10), ("1e1_0", 10_000_000_000), (".5e1", 5), ("1.", 1), ("-2.5", -2), ("+2.5", 2),
        ]
        for (input, expected) in cases {
            let result = try Filters.int([.string(input), .int(7)], kwargs: [:], env: env)
            #expect(result == .int(expected), "\(input)")
        }
    }

    @Test("int filter strips only Python whitespace")
    func intFilterPythonWhitespace() throws {
        let cases: [(String, Int)] = [
            ("\u{200B}2.5\u{200B}", 7), ("\u{200B}2", 7), ("2\u{200B}", 7), ("\u{200B}0x10", 7),
            (" 12 ", 12), ("\u{A0}12\u{3000}", 12), ("\u{1C}12\u{1F}", 7), ("\u{85}2.5\u{2028}", 2),
        ]
        for (input, expected) in cases {
            let result = try Filters.int([.string(input), .int(7)], kwargs: [:], env: env)
            #expect(result == .int(expected), "\(input.debugDescription)")
        }
    }

    @Test("int filter non-parseable string returns default")
    func intFilterNonParseableString() throws {
        let result = try Filters.int([.string("abc")], kwargs: [:], env: env)
        #expect(result == .int(0))
    }

    @Test("list filter with no args")
    func listFilterNoArgs() throws {
        let result = try Filters.list([], kwargs: [:], env: env)
        #expect(result == .array([]))
    }

    @Test("list filter with string")
    func listFilterString() throws {
        let result = try Filters.list([.string("abc")], kwargs: [:], env: env)
        #expect(result == .array([.string("a"), .string("b"), .string("c")]))
    }

    @Test("list filter with object")
    func listFilterObject() throws {
        let result = try Filters.list([.object(["a": .int(1), "b": .int(2)])], kwargs: [:], env: env)
        guard case let .array(values) = result else {
            Issue.record("Expected array")
            return
        }
        #expect(values == [.string("a"), .string("b")])
    }

    @Test("Dictionary list filter preserves key types and order")
    func dictionaryListKeys() throws {
        let result = try Template("{{ {'a': 10, 2: 20}|list }}|{{ {}|list }}").render([:])
        #expect(result == "['a', 2]|[]")
    }

    @Test("list filter with non-string/array/object")
    func listFilterNonSupported() throws {
        let result = try Filters.list([.int(42)], kwargs: [:], env: env)
        #expect(result == .array([]))
    }

    @Test("max filter with attribute")
    func maxFilterWithAttribute() throws {
        let items: [Value] = [
            .object(["val": .int(1)]),
            .object(["val": .int(3)]),
            .object(["val": .int(2)]),
        ]
        let result = try Filters.max(
            [.array(items)],
            kwargs: ["attribute": .string("val")],
            env: env
        )
        #expect(result == .object(["val": .int(3)]))
    }

    @Test("min filter with attribute")
    func minFilterWithAttribute() throws {
        let items: [Value] = [
            .object(["val": .int(3)]),
            .object(["val": .int(1)]),
            .object(["val": .int(2)]),
        ]
        let result = try Filters.min(
            [.array(items)],
            kwargs: ["attribute": .string("val")],
            env: env
        )
        #expect(result == .object(["val": .int(1)]))
    }

    @Test("round filter with no args")
    func roundFilterNoArgs() throws {
        let result = try Filters.round([], kwargs: [:], env: env)
        #expect(result == .double(0.0))
    }

    @Test("round filter with int input")
    func roundFilterIntInput() throws {
        let result = try Filters.round([.int(3)], kwargs: [:], env: env)
        #expect(result == .int(3))
    }

    // Expected output was rendered with Jinja2 3.1.6.
    @Test(
        "round filter rounds as Python does",
        arguments: [
            // A tie goes to the even digit.
            ("0.5|round", "0.0"),
            ("1.5|round", "2.0"),
            ("2.5|round", "2.0"),
            ("(-2.5)|round", "-2.0"),
            ("(-0.5)|round", "-0.0"),
            ("0.125|round(2)", "0.12"),
            ("0.375|round(2)", "0.38"),
            // The exact value of the number decides, so these aren't ties.
            ("2.675|round(2)", "2.67"),
            ("0.15|round(1)", "0.1"),
            ("1.2345|round(2)", "1.23"),
            ("2.5|round(400)", "2.5"),
            ("5.0|round(-1)", "0.0"),
            ("(-5.0)|round(-1)", "-0.0"),
            ("15.0|round(-1)", "20.0"),
            ("50.1|round(-2)", "100.0"),
            ("1234.5|round(-2)", "1200.0"),
            ("1234.5|round(-400)", "0.0"),
            // An integer stays an integer.
            ("3|round", "3"),
            ("3|round(2)", "3"),
            ("true|round", "1"),
            ("25|round(-1)", "20"),
            ("35|round(-1)", "40"),
            ("(-25)|round(-1)", "-20"),
            ("(-60)|round(-2)", "-100"),
            ("9007199254740993|round", "9007199254740993"),
            ("(-9223372036854775807 - 1)|round", "-9223372036854775808"),
            ("4999999999999999999|round(-19)", "0"),
            ("9223372036854775807|round(-400)", "0"),
            // The other methods always give a floating-point number.
            ("3|round(0, 'ceil')", "3.0"),
            ("2.5|round(0, 'floor')", "2.0"),
            ("(-0.5)|round(0, 'ceil')", "0.0"),
            ("(-0.0)|round(1, 'floor')", "0.0"),
        ]
    )
    func roundFilterMatchesPython(expression: String, expected: String) throws {
        let template = try Template("{{ \(expression) }}")
        #expect(try template.render([:]) == expected)
    }

    // The closest `Double` to a decimal midpoint can be above it, below it, or equal to it.
    // Expected output was rendered with Jinja2 3.1.6.
    @Test(
        "round filter compares a number with the exact midpoint",
        arguments: [
            (5e22, -23, "0.0"),
            (5e23, -24, "0.0"),
            (5e23.nextUp, -24, "1e+24"),
            (5e26, -27, "1e+27"),
            (5e26.nextDown, -27, "0.0"),
            (5e26, -28, "0.0"),
            (50.0, -2, "0.0"),
            (50.0.nextUp, -2, "100.0"),
        ]
    )
    func roundFilterExactMidpoint(number: Double, precision: Int, expected: String) throws {
        let template = try Template("{{ x|round(precision) }}")
        for (x, output) in [(number, expected), (-number, "-" + expected)] {
            let rendered = try template.render(["x": .double(x), "precision": .int(precision)])
            #expect(rendered == output)
        }
    }

    @Test(
        "round filter throws when the result is too large",
        arguments: [
            // Jinja2 gives 9223372036854775810.
            (Value.int(.max), -1, "Integer overflow in round(9223372036854775807, -1)"),
            // Jinja2 raises OverflowError.
            (Value.double(1.7e308), -308, "Rounded value is too large in round(1.7e+308, -308)"),
            (Value.double(-1.7e308), -308, "Rounded value is too large in round(-1.7e+308, -308)"),
        ]
    )
    func roundFilterOverflow(number: Value, precision: Int, expected: String) throws {
        // The lexer doesn't accept 1.7e308, so pass the numbers in the context.
        let template = try Template("{{ x|round(precision) }}")
        do {
            let rendered = try template.render(["x": number, "precision": .int(precision)])
            Issue.record("Expected a runtime error; rendered \(rendered)")
        } catch JinjaError.runtime(let message) {
            #expect(message == expected)
        }
    }

    // Jinja2 doesn't evaluate the right operand, because 0.5 rounds to 0.0.
    @Test("round filter result short-circuits a condition")
    func roundFilterShortCircuit() throws {
        let template = try Template("{{ 0.5|round and ['a'][0].keys()|list }}")
        #expect(try template.render([:]) == "0.0")
    }

    @Test("round filter with non-numeric returns value")
    func roundFilterNonNumeric() throws {
        let result = try Filters.round([.string("abc")], kwargs: [:], env: env)
        #expect(result == .string("abc"))
    }

    @Test("round filter ceil method")
    func roundFilterCeil() throws {
        let result = try Filters.round(
            [.double(2.3), .int(0), .string("ceil")],
            kwargs: [:],
            env: env
        )
        #expect(result == .double(3.0))
    }

    @Test("round filter floor method")
    func roundFilterFloor() throws {
        let result = try Filters.round(
            [.double(2.7), .int(0), .string("floor")],
            kwargs: [:],
            env: env
        )
        #expect(result == .double(2.0))
    }

    @Test("round filter unknown method")
    func roundFilterUnknownMethod() throws {
        #expect(throws: JinjaError.self) {
            try Filters.round([.double(2.5), .int(0), .string("unknown")], kwargs: [:], env: env)
        }
    }

    @Test("title filter coerces a non-string (like Jinja2) rather than emptying")
    func titleFilterNonString() throws {
        let result = try Filters.title([.int(42)], kwargs: [:], env: env)
        #expect(result == .string("42"))
    }

    @Test("wordcount filter coerces a non-string (like Jinja2) rather than returning zero")
    func wordcountFilterNonString() throws {
        let result = try Filters.wordcount([.int(42)], kwargs: [:], env: env)
        #expect(result == .int(1))
    }

    @Test("replace filter coerces a non-string (like Jinja2) rather than returning input")
    func replaceFilterNonString() throws {
        let result = try Filters.replace([.int(42), .string("4"), .string("x")], kwargs: [:], env: env)
        #expect(result == .string("x2"))
    }

    @Test("replace filter with empty old string")
    func replaceFilterEmptyOld() throws {
        let result = try Filters.replace(
            [.string("ab"), .string(""), .string("_")],
            kwargs: [:],
            env: env
        )
        #expect(result == .string("_a_b_"))
    }

    @Test("replace filter with count")
    func replaceFilterWithCount() throws {
        let result = try Filters.replace(
            [.string("aaa"), .string("a"), .string("b"), .int(2)],
            kwargs: [:],
            env: env
        )
        #expect(result == .string("bba"))
    }

    @Test("replace filter with empty old and count")
    func replaceFilterEmptyOldWithCount() throws {
        let result = try Filters.replace(
            [.string("ab"), .string(""), .string("_"), .int(2)],
            kwargs: [:],
            env: env
        )
        #expect(result == .string("_a_b"))
    }

    @Test("urlencode filter with no args")
    func urlencodeFilterNoArgs() throws {
        let result = try Filters.urlencode([], kwargs: [:], env: env)
        #expect(result == .string(""))
    }

    @Test("urlencode filter with non-string/object")
    func urlencodeFilterNonStringObject() throws {
        let result = try Filters.urlencode([.int(42)], kwargs: [:], env: env)
        #expect(result == .string("42"))
    }

    @Test("batch filter with non-array")
    func batchFilterNonArray() throws {
        let result = try Filters.batch([.int(42), .int(2)], kwargs: [:], env: env)
        #expect(result == .array([]))
    }

    @Test("batch filter missing batchSize throws")
    func batchFilterMissingBatchSize() throws {
        #expect(throws: JinjaError.self) {
            try Filters.batch([.array([.int(1)])], kwargs: [:], env: env)
        }
    }

    @Test("batch filter with fill_with")
    func batchFilterWithFillWith() throws {
        let result = try Filters.batch(
            [.array([.int(1), .int(2), .int(3)]), .int(2), .int(0)],
            kwargs: [:],
            env: env
        )
        let expected = Value.array([
            .array([.int(1), .int(2)]),
            .array([.int(3), .int(0)]),
        ])
        #expect(result == expected)
    }

    @Test("sum filter with non-array")
    func sumFilterNonArray() throws {
        let result = try Filters.sum([.int(42)], kwargs: [:], env: env)
        #expect(result == .int(0))
    }

    // Expected output was rendered with Jinja2 3.1.6.
    @Test("truncate filter returns a short list or dictionary unchanged")
    func truncateFilterShortCollection() throws {
        let template = try Template(
            "{{ ['a']|truncate(16) }}|{{ {'a': 1}|truncate }}|{{ [[]]|truncate(3)|length }}"
                + "|{{ missing|truncate }}|{{ missing|truncate is undefined }}"
                + "|{{ [1, 2, 3]|truncate(3, leeway=0) }}"
                + "|{% if not s.split('\\n')|truncate(16) %}{{ [][0].values() }}{% endif %}"
        )
        #expect(
            try template.render(["s": "😀"])
                == "['a']|{'a': 1}|1||True|[1, 2, 3]|"
        )
    }

    // Jinja2 raises an error for each of these.
    @Test(
        "truncate filter throws for a value it can't measure or shorten",
        arguments: [
            "42|truncate",
            "1.5|truncate",
            "none|truncate",
            "true|truncate",
            "namespace(a=1)|truncate",
            "[1, 2, 3, 4]|truncate(3, leeway=0)",
            "[1, 2, 3, 4]|truncate(3, true, leeway=0)",
            "{'a': 1, 'b': 2}|truncate(0, end='', leeway=0)",
        ]
    )
    func truncateFilterRejectsNonString(expression: String) throws {
        let template = try Template("{{ \(expression) }}")
        #expect(throws: JinjaError.self) { try template.render([:]) }
    }

    @Test("truncate filter killwords")
    func truncateFilterKillwords() throws {
        let result = try Filters.truncate(
            [.string("hello beautiful world"), .int(10), .boolean(true)],
            kwargs: [:],
            env: env
        )
        if case .string(let str) = result {
            #expect(str == "hello b...")
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("truncate filter word boundary no space")
    func truncateFilterWordBoundaryNoSpace() throws {
        let result = try Filters.truncate(
            [.string("verylongwordwithoutspaces"), .int(10), .boolean(false), .string("..."), .int(0)],
            kwargs: [:],
            env: env
        )
        if case .string(let str) = result {
            #expect(str == "verylon...")
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("unique filter case sensitive")
    func uniqueFilterCaseSensitive() throws {
        let values = [Value.string("A"), .string("a")]
        let result = try Filters.unique(
            [.array(values)],
            kwargs: ["case_sensitive": .boolean(true)],
            env: env
        )
        #expect(result == .array([.string("A"), .string("a")]))
    }

    @Test("unique filter non-array")
    func uniqueFilterNonArray() throws {
        let result = try Filters.unique([.int(42)], kwargs: [:], env: env)
        #expect(result == .array([]))
    }

    @Test("indent filter with non-string")
    func indentFilterNonString() throws {
        let result = try Filters.indent([.int(42)], kwargs: [:], env: env)
        #expect(result == .string(""))
    }

    @Test("indent filter with string width")
    func indentFilterStringWidth() throws {
        let result = try Filters.indent(
            [.string("line1\nline2")],
            kwargs: ["width": .string("\t"), "first": .boolean(true)],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("\tline1"))
            #expect(str.contains("\tline2"))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("indent filter with blank lines")
    func indentFilterBlankLines() throws {
        let result = try Filters.indent(
            [.string("line1\n\nline3"), .int(2)],
            kwargs: ["blank": .boolean(true)],
            env: env
        )
        if case .string(let str) = result {
            // blank=true means empty lines are also indented
            let lines = str.split(separator: "\n", omittingEmptySubsequences: false)
            #expect(lines[1] == "  ")
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("indent filter matches Jinja2 for empty strings and line endings")
    func indentFilterEdgeCases() throws {
        let cases: [(String, [String: Value], String)] = [
            ("", ["first": .boolean(true)], "  "),
            ("", ["first": .boolean(true), "blank": .boolean(true)], "  "),
            ("\n", ["first": .boolean(true)], "  \n"),
            ("a\n", ["blank": .boolean(true)], "a\n  "),
            ("a\r\nb", [:], "a\n  b"),
            ("a\u{2028}b", [:], "a\n  b"),
        ]
        for (input, kwargs, expected) in cases {
            let result = try Filters.indent([.string(input), .int(2)], kwargs: kwargs, env: env)
            #expect(result == .string(expected), "\(input.debugDescription) \(kwargs)")
        }
    }

    @Test("items filter with no args")
    func itemsFilterNoArgs() throws {
        let result = try Filters.items([], kwargs: [:], env: env)
        #expect(result == .array([]))
    }

    @Test("items filter with non-object")
    func itemsFilterNonObject() throws {
        let result = try Filters.items([.int(42)], kwargs: [:], env: env)
        #expect(result == .array([]))
    }

    @Test("pprint filter with no args")
    func pprintFilterNoArgs() throws {
        let result = try Filters.pprint([], kwargs: [:], env: env)
        #expect(result == .string(""))
    }

    @Test("pprint filter with array")
    func pprintFilterArray() throws {
        let result = try Filters.pprint([.array([.int(1), .int(2)])], kwargs: [:], env: env)
        if case .string(let str) = result {
            #expect(str.contains("["))
            #expect(str.contains("]"))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("pprint filter with empty array")
    func pprintFilterEmptyArray() throws {
        let result = try Filters.pprint([.array([])], kwargs: [:], env: env)
        #expect(result == .string("[]"))
    }

    @Test("pprint filter with empty object")
    func pprintFilterEmptyObject() throws {
        let result = try Filters.pprint([.object([:])], kwargs: [:], env: env)
        #expect(result == .string("{}"))
    }

    @Test("pprint filter with string")
    func pprintFilterString() throws {
        let result = try Filters.pprint([.string("hello")], kwargs: [:], env: env)
        #expect(result == .string("'hello'"))
    }

    @Test("pprint filter with number")
    func pprintFilterNumber() throws {
        let result = try Filters.pprint([.int(42)], kwargs: [:], env: env)
        #expect(result == .string("42"))
    }

    @Test("urlize filter with non-string")
    func urlizeFilterNonString() throws {
        let result = try Filters.urlize([.int(42)], kwargs: [:], env: env)
        #expect(result == .string("42"))
    }

    @Test("urlize filter with trim_url_limit")
    func urlizeFilterTrimUrlLimit() throws {
        let result = try Filters.urlize(
            [.string("Visit https://very-long-example.com/path/to/page")],
            kwargs: ["trim_url_limit": .int(10)],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("..."))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("urlize filter with nofollow")
    func urlizeFilterNofollow() throws {
        let result = try Filters.urlize(
            [.string("https://example.com")],
            kwargs: ["nofollow": .boolean(true)],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("rel=\"nofollow noopener\""))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("urlize filter with target")
    func urlizeFilterTarget() throws {
        let result = try Filters.urlize(
            [.string("https://example.com")],
            kwargs: ["target": .string("_blank")],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("target=\"_blank\""))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("urlize filter with rel")
    func urlizeFilterRel() throws {
        let result = try Filters.urlize(
            [.string("https://example.com")],
            kwargs: ["rel": .string("noopener")],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("rel=\"noopener\""))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("urlize filter with www prefix")
    func urlizeFilterWww() throws {
        let result = try Filters.urlize([.string("www.example.com")], kwargs: [:], env: env)
        if case .string(let str) = result {
            #expect(str.contains("href=\"https://www.example.com\""))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("urlize filter with trailing text")
    func urlizeFilterTrailingText() throws {
        let result = try Filters.urlize(
            [.string("Go to https://example.com now!")],
            kwargs: [:],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("now!"))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("urlize filter with leading punctuation")
    func urlizeFilterLeadingPunctuation() throws {
        let result = try Filters.urlize(
            [.string("(https://example.com)")],
            kwargs: [:],
            env: env
        )
        if case .string(let str) = result {
            #expect(str.contains("("))
            #expect(str.contains(")"))
            #expect(str.contains("href=\"https://example.com\""))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("escape alias e")
    func escapeAliasE() throws {
        guard let fn = Filters.builtIn["e"] else {
            Issue.record("Expected escape alias 'e' to be registered")
            return
        }
        let result = try fn([.string("<b>hi</b>")], [:], env)
        if case .string(let str) = result {
            #expect(str.contains("&lt;"))
            #expect(str.contains("&gt;"))
        } else {
            Issue.record("Expected string result")
        }
    }

    @Test("count alias for length")
    func countAliasForLength() throws {
        guard let fn = Filters.builtIn["count"] else {
            Issue.record("Expected count alias to be registered")
            return
        }
        let result = try fn([.array([.int(1), .int(2)])], [:], env)
        #expect(result == .int(2))
    }
}
