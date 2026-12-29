import Foundation
import Testing

@testable import Jinja

@Suite("Tests Tests")
struct TestsTests {
    let env = Environment()

    // MARK: - Basic Tests

    @Test("defined test with defined value")
    func definedWithDefinedValue() throws {
        let result = try Tests.defined([.string("hello")], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("defined test with undefined value")
    func definedWithUndefinedValue() throws {
        let result = try Tests.defined([.undefined], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("defined test with empty values")
    func definedWithEmptyValues() throws {
        #expect(throws: JinjaError.self) {
            try Tests.defined([], kwargs: [:], env: env)
        }
    }

    @Test("undefined test with undefined value")
    func undefinedWithUndefinedValue() throws {
        let result = try Tests.undefined([.undefined], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("undefined test with defined value")
    func undefinedWithDefinedValue() throws {
        let result = try Tests.undefined([.string("hello")], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("undefined test with empty values")
    func undefinedWithEmptyValues() throws {
        #expect(throws: JinjaError.self) {
            try Tests.undefined([], kwargs: [:], env: env)
        }
    }

    @Test("none test with null value")
    func noneWithNullValue() throws {
        let result = try Tests.none([.null], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("none test with non-null value")
    func noneWithNonNullValue() throws {
        let result = try Tests.none([.string("hello")], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("none test with empty values")
    func noneWithEmptyValues() throws {
        #expect(throws: JinjaError.self) {
            try Tests.none([], kwargs: [:], env: env)
        }
    }

    @Test("string test with string value")
    func stringWithStringValue() throws {
        let result = try Tests.string([.string("hello")], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("string test with non-string value")
    func stringWithNonStringValue() throws {
        let result = try Tests.string([.int(42)], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("string test with empty values")
    func stringWithEmptyValues() throws {
        #expect(throws: JinjaError.self) {
            try Tests.string([], kwargs: [:], env: env)
        }
    }

    @Test("number test with integer value")
    func numberWithIntegerValue() throws {
        let result = try Tests.number([.int(42)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("number test with float value")
    func numberWithFloatValue() throws {
        let result = try Tests.number([.double(3.14)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("number test with Boolean value")
    func numberWithBooleanValue() throws {
        #expect(try Tests.number([.boolean(true)], kwargs: [:], env: env))
        #expect(try Tests.number([.boolean(false)], kwargs: [:], env: env))
    }

    @Test("number test with non-number value")
    func numberWithNonNumberValue() throws {
        let result = try Tests.number([.string("hello")], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("number test with empty values")
    func numberWithEmptyValues() throws {
        #expect(throws: JinjaError.self) {
            try Tests.number([], kwargs: [:], env: env)
        }
    }

    @Test("boolean test with true value")
    func booleanWithTrueValue() throws {
        let result = try Tests.boolean([.boolean(true)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("boolean test with false value")
    func booleanWithFalseValue() throws {
        let result = try Tests.boolean([.boolean(false)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("boolean test with non-boolean value")
    func booleanWithNonBooleanValue() throws {
        let result = try Tests.boolean([.string("true")], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("boolean test with empty values")
    func booleanWithEmptyValues() throws {
        #expect(throws: JinjaError.self) {
            try Tests.boolean([], kwargs: [:], env: env)
        }
    }

    @Test("iterable test with array value")
    func iterableWithArrayValue() throws {
        let result = try Tests.iterable(
            [.array([.string("a"), .string("b")])],
            kwargs: [:],
            env: env
        )
        #expect(result == true)
    }

    @Test("iterable test with object value")
    func iterableWithObjectValue() throws {
        let result = try Tests.iterable(
            [.object(["key": .string("value")])],
            kwargs: [:],
            env: env
        )
        #expect(result == true)
    }

    @Test("iterable test with string value")
    func iterableWithStringValue() throws {
        let result = try Tests.iterable([.string("hello")], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("iterable test with non-iterable value")
    func iterableWithNonIterableValue() throws {
        let result = try Tests.iterable([.int(42)], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("iterable test with undefined value")
    func iterableWithUndefinedValue() throws {
        let result = try Tests.iterable([.undefined], kwargs: [:], env: env)
        #expect(result == true)
        #expect(try Tests.iterable([.null], kwargs: [:], env: env) == false)
    }

    @Test("iterable test with empty values")
    func iterableWithEmptyValues() throws {
        #expect(throws: JinjaError.self) {
            try Tests.iterable([], kwargs: [:], env: env)
        }
    }

    // MARK: - Numeric Tests

    @Test("even test with even integer")
    func evenWithEvenInteger() throws {
        let result = try Tests.even([.int(4)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("even test with odd integer")
    func evenWithOddInteger() throws {
        let result = try Tests.even([.int(5)], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("even test with even float")
    func evenWithEvenFloat() throws {
        let result = try Tests.even([.double(4.0)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("even test with odd float")
    func evenWithOddFloat() throws {
        let result = try Tests.even([.double(5.0)], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("even test with non-number value")
    func evenWithNonNumberValue() throws {
        let result = try Tests.even([.string("4")], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("even test with zero")
    func evenWithZero() throws {
        let result = try Tests.even([.int(0)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("even test with empty values")
    func evenWithEmptyValues() throws {
        #expect(throws: JinjaError.self) {
            try Tests.even([], kwargs: [:], env: env)
        }
    }

    @Test("even test with fractional numbers")
    func evenWithFractionalNumbers() throws {
        let result1 = try Tests.even([.double(4.5)], kwargs: [:], env: env)
        #expect(result1 == false)

        let result2 = try Tests.even([.double(3.7)], kwargs: [:], env: env)
        #expect(result2 == false)

        let result3 = try Tests.even([.double(0.1)], kwargs: [:], env: env)
        #expect(result3 == false)
    }

    @Test("odd test with odd integer")
    func oddWithOddInteger() throws {
        let result = try Tests.odd([.int(3)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("odd test with even integer")
    func oddWithEvenInteger() throws {
        let result = try Tests.odd([.int(4)], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("odd test with odd float")
    func oddWithOddFloat() throws {
        let result = try Tests.odd([.double(3.0)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("odd test with even float")
    func oddWithEvenFloat() throws {
        let result = try Tests.odd([.double(4.0)], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("odd test with non-number value")
    func oddWithNonNumberValue() throws {
        let result = try Tests.odd([.string("3")], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("odd test with empty values")
    func oddWithEmptyValues() throws {
        #expect(throws: JinjaError.self) {
            try Tests.odd([], kwargs: [:], env: env)
        }
    }

    @Test("odd test with fractional numbers")
    func oddWithFractionalNumbers() throws {
        let result1 = try Tests.odd([.double(4.5)], kwargs: [:], env: env)
        #expect(result1 == false)

        let result2 = try Tests.odd([.double(3.7)], kwargs: [:], env: env)
        #expect(result2 == false)

        let result3 = try Tests.odd([.double(0.1)], kwargs: [:], env: env)
        #expect(result3 == false)
    }

    @Test("even, odd, and divisibleby tests treat Booleans as 1 and 0")
    func numericTestsWithBooleans() throws {
        #expect(try Tests.odd([.boolean(true)], kwargs: [:], env: env))
        #expect(try !Tests.odd([.boolean(false)], kwargs: [:], env: env))
        #expect(try Tests.even([.boolean(false)], kwargs: [:], env: env))
        #expect(try !Tests.even([.boolean(true)], kwargs: [:], env: env))
        #expect(try Tests.divisibleby([.boolean(true), .int(1)], kwargs: [:], env: env))
        #expect(try Tests.divisibleby([.int(4), .boolean(true)], kwargs: [:], env: env))
        #expect(try Tests.divisibleby([.boolean(false), .double(2.0)], kwargs: [:], env: env))
        #expect(try Tests.divisibleby([.double(2.0), .boolean(true)], kwargs: [:], env: env))
        #expect(try !Tests.divisibleby([.boolean(true), .double(2.0)], kwargs: [:], env: env))
        #expect(throws: JinjaError.self) {
            try Tests.divisibleby([.int(4), .boolean(false)], kwargs: [:], env: env)
        }
    }

    @Test("divisibleby test with divisible integers")
    func divisiblebyWithDivisibleIntegers() throws {
        let result = try Tests.divisibleby([.int(10), .int(2)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("divisibleby test with non-divisible integers")
    func divisiblebyWithNonDivisibleIntegers() throws {
        let result = try Tests.divisibleby([.int(10), .int(3)], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("divisibleby test with divisible floats")
    func divisiblebyWithDivisibleFloats() throws {
        let result = try Tests.divisibleby(
            [.double(10.0), .double(2.0)],
            kwargs: [:],
            env: env
        )
        #expect(result == true)
    }

    @Test("divisibleby test with non-divisible floats")
    func divisiblebyWithNonDivisibleFloats() throws {
        let result = try Tests.divisibleby(
            [.double(10.0), .double(3.0)],
            kwargs: [:],
            env: env
        )
        #expect(result == false)
    }

    @Test("divisibleby test with zero divisor throws")
    func divisiblebyWithZeroDivisor() throws {
        #expect(throws: JinjaError.self) {
            try Tests.divisibleby([.int(10), .int(0)], kwargs: [:], env: env)
        }
    }

    @Test("divisibleby test with non-number values")
    func divisiblebyWithNonNumberValues() throws {
        let result = try Tests.divisibleby(
            [.string("10"), .string("2")],
            kwargs: [:],
            env: env
        )
        #expect(result == false)
    }

    @Test("divisibleby test with insufficient arguments")
    func divisiblebyWithInsufficientArguments() throws {
        #expect(throws: JinjaError.self) {
            try Tests.divisibleby([.int(10)], kwargs: [:], env: env)
        }
    }

    @Test("divisibleby test with empty values")
    func divisiblebyWithEmptyValues() throws {
        #expect(throws: JinjaError.self) {
            try Tests.divisibleby([], kwargs: [:], env: env)
        }
    }

    @Test("divisibleby test with mixed types - int divisible by double")
    func divisiblebyWithIntAndDouble() throws {
        let result = try Tests.divisibleby([.int(10), .double(2.0)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("divisibleby test with mixed types - double divisible by int")
    func divisiblebyWithDoubleAndInt() throws {
        let result = try Tests.divisibleby([.double(10.0), .int(2)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("divisibleby test with mixed types - non-divisible")
    func divisiblebyWithMixedTypesNonDivisible() throws {
        let result = try Tests.divisibleby([.int(10), .double(3.0)], kwargs: [:], env: env)
        #expect(result == false)
    }

    // MARK: - Comparison Tests

    @Test("equalto test with equal integers")
    func equaltoWithEqualIntegers() throws {
        let result = try Tests.eq([.int(42), .int(42)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("equalto test with different integers")
    func equaltoWithDifferentIntegers() throws {
        let result = try Tests.eq([.int(42), .int(43)], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("equalto test with equal strings")
    func equaltoWithEqualStrings() throws {
        let result = try Tests.eq(
            [.string("hello"), .string("hello")],
            kwargs: [:],
            env: env
        )
        #expect(result == true)
    }

    @Test("equalto test with different strings")
    func equaltoWithDifferentStrings() throws {
        let result = try Tests.eq(
            [.string("hello"), .string("world")],
            kwargs: [:],
            env: env
        )
        #expect(result == false)
    }

    @Test("equalto test with equal booleans")
    func equaltoWithEqualBooleans() throws {
        let result = try Tests.eq([.boolean(true), .boolean(true)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("equalto test with different booleans")
    func equaltoWithDifferentBooleans() throws {
        let result = try Tests.eq(
            [.boolean(true), .boolean(false)],
            kwargs: [:],
            env: env
        )
        #expect(result == false)
    }

    @Test("equalto test with equal null values")
    func equaltoWithEqualNullValues() throws {
        let result = try Tests.eq([.null, .null], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("equalto test with equal undefined values")
    func equaltoWithEqualUndefinedValues() throws {
        let result = try Tests.eq([.undefined, .undefined], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("equalto test with different types")
    func equaltoWithDifferentTypes() throws {
        let result = try Tests.eq([.int(42), .string("42")], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("equalto test with insufficient arguments")
    func equaltoWithInsufficientArguments() throws {
        #expect(throws: JinjaError.self) {
            try Tests.eq([.int(42)], kwargs: [:], env: env)
        }
    }

    @Test("equalto test with empty values")
    func equaltoWithEmptyValues() throws {
        #expect(throws: JinjaError.self) {
            try Tests.eq([], kwargs: [:], env: env)
        }
    }

    // MARK: - Edge Cases

    @Test("Tests with null values")
    func testsWithNullValues() throws {
        let definedResult = try Tests.defined([.null], kwargs: [:], env: env)
        #expect(definedResult == true)  // null is defined, just null

        let undefinedResult = try Tests.undefined([.null], kwargs: [:], env: env)
        #expect(undefinedResult == false)  // null is not undefined

        let noneResult = try Tests.none([.null], kwargs: [:], env: env)
        #expect(noneResult == true)  // null is none
    }

    @Test("Tests with empty arrays and objects")
    func testsWithEmptyArraysAndObjects() throws {
        let emptyArray = Value.array([])
        let emptyObject = Value.object([:])

        // Empty array should be defined but falsy
        let definedResult = try Tests.defined([emptyArray], kwargs: [:], env: env)
        #expect(definedResult == true)

        // Empty array should be iterable
        let iterableResult = try Tests.iterable([emptyArray], kwargs: [:], env: env)
        #expect(iterableResult == true)

        // Empty object should be defined but falsy
        let definedObjectResult = try Tests.defined([emptyObject], kwargs: [:], env: env)
        #expect(definedObjectResult == true)

        // Empty object should be iterable
        let iterableObjectResult = try Tests.iterable([emptyObject], kwargs: [:], env: env)
        #expect(iterableObjectResult == true)
    }

    @Test("Tests with negative numbers")
    func testsWithNegativeNumbers() throws {
        // Negative even number
        let evenResult = try Tests.even([.int(-4)], kwargs: [:], env: env)
        #expect(evenResult == true)

        // Negative odd number
        let oddResult = try Tests.odd([.int(-3)], kwargs: [:], env: env)
        #expect(oddResult == true)

        // Divisibility with negative numbers
        let divisibleResult = try Tests.divisibleby(
            [.int(-10), .int(2)],
            kwargs: [:],
            env: env
        )
        #expect(divisibleResult == true)
    }

    @Test("Tests with floating point precision")
    func testsWithFloatingPointPrecision() throws {
        // Test even with floating point that should be even
        let evenResult = try Tests.even([.double(4.0)], kwargs: [:], env: env)
        #expect(evenResult == true)

        // Test even with floating point that should be odd
        let oddResult = try Tests.odd([.double(3.0)], kwargs: [:], env: env)
        #expect(oddResult == true)

        // Test divisibility with floating point
        let divisibleResult = try Tests.divisibleby(
            [.double(10.0), .double(2.0)],
            kwargs: [:],
            env: env
        )
        #expect(divisibleResult == true)
    }

    // MARK: - New Tests

    @Test("float test with number value")
    func floatWithNumberValue() throws {
        let result = try Tests.float([.double(3.14)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("float test with integer value")
    func floatWithIntegerValue() throws {
        let result = try Tests.float([.int(42)], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("sequence test with array")
    func sequenceWithArray() throws {
        let result = try Tests.sequence(
            [.array([.string("a"), .string("b")])],
            kwargs: [:],
            env: env
        )
        #expect(result == true)
    }

    @Test("sequence test with string")
    func sequenceWithString() throws {
        let result = try Tests.sequence([.string("hello")], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("sequence test with object")
    func sequenceWithObject() throws {
        let result = try Tests.sequence(
            [.object(["key": .string("value")])],
            kwargs: [:],
            env: env
        )
        #expect(result == true)
    }

    @Test("escaped test")
    func escaped() throws {
        // Basic implementation always returns false
        let result = try Tests.escaped([.string("hello")], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("filter test with existing filter")
    func filterWithExistingFilter() throws {
        let result = try Tests.filter([.string("upper")], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("filter test with non-existing filter")
    func filterWithNonExistingFilter() throws {
        let result = try Tests.filter([.string("nonexistent")], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("test test with existing test")
    func testWithExistingTest() throws {
        let result = try Tests.test([.string("defined")], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("test test with non-existing test")
    func testWithNonExistingTest() throws {
        let result = try Tests.test([.string("nonexistent")], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("sameas test with equal values")
    func sameasWithEqualValues() throws {
        let result = try Tests.sameas([.int(42), .int(42)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("sameas test with different values")
    func sameasWithDifferentValues() throws {
        let result = try Tests.sameas([.int(42), .int(43)], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("in test with value in array")
    func inWithValueInArray() throws {
        let array = Value.array([.string("a"), .string("b"), .string("c")])
        let result = try Tests.`in`([.string("b"), array], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("in test with value not in array")
    func inWithValueNotInArray() throws {
        let array = Value.array([.string("a"), .string("b"), .string("c")])
        let result = try Tests.`in`([.string("d"), array], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("in test with substring in string")
    func inWithSubstringInString() throws {
        let result = try Tests.`in`([.string("ell"), .string("hello")], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("in test with key in object")
    func inWithKeyInObject() throws {
        let obj = Value.object(["name": .string("test"), "age": .int(25)])
        let result = try Tests.`in`([.string("name"), obj], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("comparison tests")
    func comparisonTests() throws {
        // gt test
        let gtResult = try Tests.gt([.int(5), .int(3)], kwargs: [:], env: env)
        #expect(gtResult == true)

        // lt test
        let ltResult = try Tests.lt([.int(3), .int(5)], kwargs: [:], env: env)
        #expect(ltResult == true)

        // ge test
        let geResult = try Tests.ge([.int(5), .int(5)], kwargs: [:], env: env)
        #expect(geResult == true)

        // le test
        let leResult = try Tests.le([.int(3), .int(5)], kwargs: [:], env: env)
        #expect(leResult == true)

        // ne test
        let neResult = try Tests.ne([.int(3), .int(5)], kwargs: [:], env: env)
        #expect(neResult == true)

        // eq test
        let eqResult = try Tests.eq([.int(5), .int(5)], kwargs: [:], env: env)
        #expect(eqResult == true)
    }

    // MARK: - Comparison with incomparable types

    @Test("gt with incomparable types returns false")
    func gtIncomparable() throws {
        let result = try Tests.gt([.int(5), .string("a")], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("ge with incomparable types returns false")
    func geIncomparable() throws {
        let result = try Tests.ge([.int(5), .string("a")], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("lt with incomparable types returns false")
    func ltIncomparable() throws {
        let result = try Tests.lt([.int(5), .string("a")], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("le with incomparable types returns false")
    func leIncomparable() throws {
        let result = try Tests.le([.int(5), .string("a")], kwargs: [:], env: env)
        #expect(result == false)
    }

    // MARK: - mapping test

    @Test("mapping test with object")
    func mappingWithObject() throws {
        let result = try Tests.mapping(
            [.object(["key": .string("value")])],
            kwargs: [:],
            env: env
        )
        #expect(result == true)
    }

    @Test("mapping test with non-object")
    func mappingWithNonObject() throws {
        let result = try Tests.mapping([.array([.int(1)])], kwargs: [:], env: env)
        #expect(result == false)
    }

    // MARK: - callable test

    @Test("callable with function")
    func callableWithFunction() throws {
        let fn = Value.function { _, _, _ in .null }
        let result = try Tests.callable([fn], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("callable with macro")
    func callableWithMacro() throws {
        let m = Macro(name: "test", parameters: [], defaults: [:], body: [])
        let result = try Tests.callable([.macro(m)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("callable with undefined")
    func callableWithUndefined() throws {
        let result = try Tests.callable([.undefined], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("callable with non-callable")
    func callableWithNonCallable() throws {
        let result = try Tests.callable([.int(42)], kwargs: [:], env: env)
        #expect(result == false)
    }

    // MARK: - integer test

    @Test("integer test with int")
    func integerWithInt() throws {
        let result = try Tests.integer([.int(42)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("integer test with non-int")
    func integerWithNonInt() throws {
        let result = try Tests.integer([.double(3.14)], kwargs: [:], env: env)
        #expect(result == false)
    }

    // MARK: - lower test

    @Test("lower test with lowercase string")
    func lowerWithLowercase() throws {
        let result = try Tests.lower([.string("hello")], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("lower test with mixed case")
    func lowerWithMixedCase() throws {
        let result = try Tests.lower([.string("Hello")], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("lower test with non-string")
    func lowerWithNonString() throws {
        let result = try Tests.lower([.int(42)], kwargs: [:], env: env)
        #expect(result == false)
    }

    // MARK: - upper test

    @Test("upper test with uppercase string")
    func upperWithUppercase() throws {
        let result = try Tests.upper([.string("HELLO")], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("upper test with mixed case")
    func upperWithMixedCase() throws {
        let result = try Tests.upper([.string("Hello")], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("upper test with non-string")
    func upperWithNonString() throws {
        let result = try Tests.upper([.int(42)], kwargs: [:], env: env)
        #expect(result == false)
    }

    // MARK: - true/false tests

    @Test("true test with true")
    func trueWithTrue() throws {
        let result = try Tests.`true`([.boolean(true)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("true test with false")
    func trueWithFalse() throws {
        let result = try Tests.`true`([.boolean(false)], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("false test with false")
    func falseWithFalse() throws {
        let result = try Tests.`false`([.boolean(false)], kwargs: [:], env: env)
        #expect(result == true)
    }

    @Test("false test with true")
    func falseWithTrue() throws {
        let result = try Tests.`false`([.boolean(true)], kwargs: [:], env: env)
        #expect(result == false)
    }

    // MARK: - filter test with non-string

    @Test("filter test with non-string returns false")
    func filterWithNonString() throws {
        let result = try Tests.filter([.int(42)], kwargs: [:], env: env)
        #expect(result == false)
    }

    // MARK: - test test with non-string

    @Test("test test with non-string returns false")
    func testWithNonString() throws {
        let result = try Tests.test([.int(42)], kwargs: [:], env: env)
        #expect(result == false)
    }

    // MARK: - in test edge cases

    @Test("in test with non-string in string returns false")
    func inNonStringInString() throws {
        let result = try Tests.`in`([.int(1), .string("hello")], kwargs: [:], env: env)
        #expect(result == false)
    }

    @Test("in test with non-string key in object returns false")
    func inNonStringKeyInObject() throws {
        let result = try Tests.`in`(
            [.int(1), .object(["key": .string("value")])],
            kwargs: [:],
            env: env
        )
        #expect(result == false)
    }

    @Test("in test with unsupported container throws")
    func inWithUnsupportedContainer() throws {
        #expect(throws: JinjaError.self) {
            try Tests.in([.string("a"), .int(42)], kwargs: [:], env: env)
        }
    }

    @Test("sameas compares booleans and none by identity")
    func sameasSingletons() throws {
        #expect(try Tests.sameas([.boolean(false), .boolean(false)], kwargs: [:], env: env))
        #expect(try Tests.sameas([.null, .null], kwargs: [:], env: env))
        #expect(try !Tests.sameas([.int(1), .boolean(true)], kwargs: [:], env: env))
        #expect(try !Tests.sameas([.int(0), .boolean(false)], kwargs: [:], env: env))
    }

    // MARK: - sameas with incomparable

    @Test("sameas with incomparable types")
    func sameasIncomparable() throws {
        #expect(try !Tests.sameas([.int(1), .string("a")], kwargs: [:], env: env))
    }

    // MARK: - ne with insufficient args

    @Test("ne with insufficient args throws")
    func neInsufficientArgs() throws {
        #expect(throws: JinjaError.self) {
            try Tests.ne([.int(1)], kwargs: [:], env: env)
        }
    }
}
