"""Errors of Jinja2 and swift-jinja that have the same cause.

If a missing type sends only swift-jinja into a branch, an error there is swift-jinja's result.
With a stand-in, Jinja2 runs the branch too, and its error must have the same cause.
A pair of errors that isn't here is a difference that the fuzzer reports.

TEMPLATES has a template for each error that swift-jinja throws, and test_known.py renders it with both engines.
The test fails if the Swift sources throw an error without a template,
so a new error needs a template, and usually a pair.
Errors of the lexer and the parser don't need one, because they don't depend on the branch that runs.
"""

import re

# A message of each engine: the type and the text of Jinja2's error, and the text of swift-jinja's.
NOT_ITERABLE = r"TypeError: ('[\w.]+' object is not (iterable|reversible)|cannot unpack non-iterable )"
NOT_ORDERED = r"TypeError: '[<>]=?' not supported between instances of "
MIXED_KEYS = r"TypeError: '<' not supported between instances of '(str' and '(int|float|bool)|(int|float|bool)' and 'str)'"
NOT_INTEGER = r"TypeError: '\w+' object cannot be interpreted as an integer"
BAD_SLICE = r"TypeError: slice indices must be integers or None"
NO_REPEAT = r"TypeError: can't multiply sequence by non-int of type "
NO_LENGTH = r"TypeError: object of type '\w+' has no len\(\)"
WRONG_COUNT = r"ValueError: (too many|not enough) values to unpack"
NO_ITEMS = r"(AttributeError: items|TypeError: '\w+' object is not callable)"
UNDEFINED = r"(UndefinedError: |TypeError: an undefined value is not a number)"

SAME_ERRORS = [
    # Limits of swift-jinja: standins.py raises Jinja2's error.
    (r"OverflowError: an integer is outside the range of Int",
     r"Cannot convert \S+ to an integer|Integer overflow in |Integer literal .* is too large|Rounded value is too large"),
    (r"OverflowError: cannot convert float infinity to integer|ValueError: cannot convert float NaN to integer",
     r"Cannot convert \S+ to an integer"),
    (r"MemoryError: a repeated value is too large", r"Repeating a (string|value) \d+ times"),
    (r"TypeError: a tuple can't be a key|TypeError: unhashable type: 'list'", r"Object key can't be an array"),
    (r"TypeError: an object can't be a key|TypeError: unhashable type: 'dict'", r"Object key can't be an object"),
    (r"TypeError: a fraction can't limit a link", r"urlize filter requires an integer"),
    (r"RecursionError: ", r"Maximum recursion depth of "),
    (r"OverflowError: ", r"Rounded value is too large in round"),

    # Operators.  swift-jinja prints an undefined operand as nothing, or in a list as Undefined.
    (UNDEFINED, r"(Cannot|Modulo) [\w -]+ \(( and .*|.* and |.*\bUndefined\b.*)\)\Z"),
    (UNDEFINED, r"sum filter can't add strings"),
    (UNDEFINED, r"Cannot (negate|apply unary plus to) non-numeric value"),
    (NOT_ORDERED, r"Cannot compare values of different types"),
    (r"TypeError: (unsupported operand type\(s\) for \+: |can only concatenate )", r"Cannot add values|sum filter can't add strings"),
    (r"TypeError: unsupported operand type\(s\) for -: ", r"Cannot subtract "),
    (rf"TypeError: unsupported operand type\(s\) for \*: |{NO_REPEAT}", r"Cannot multiply "),
    (r"TypeError: unsupported operand type\(s\) for /: ", r"Cannot divide "),
    (r"TypeError: unsupported operand type\(s\) for //: ", r"Cannot floor divide |slice filter requires nonzero integer"),
    (r"TypeError: unsupported operand type\(s\) for %: ", r"Modulo operation requires numbers"),
    (r"TypeError: unsupported operand type\(s\) for \*\* or pow\(\): ", r"Cannot raise non-numeric values"),
    (r"TypeError: bad operand type for unary -", r"Cannot negate "),
    (r"TypeError: bad operand type for unary \+", r"Cannot apply unary plus "),
    (r"TypeError: bad operand type for abs\(\)", r"abs filter requires number"),
    (r"TypeError: argument of type '\w+' is not iterable", r"'in' operator requires iterable"),
    (r"ZeroDivisionError: ", r"Division by zero|Modulo by zero|Zero can't be raised|slice filter requires nonzero|Cannot round "),
    (r"OverflowError: ", r"Cannot round "),
    (r"OverflowError: \(\d+, ", r"The result of .* is too large"),

    # Items, slices, and loops.
    (r"UndefinedError: ", r"Cannot read .* of an undefined value|Slice requires array or string, not undefined"),
    (rf"TypeError: '\w+' object is not subscriptable|KeyError: slice\(|{BAD_SLICE}",
     r"Slice (requires array or string|bounds must be integers)"),
    (r"ValueError: slice step cannot be zero", r"Slice step cannot be zero"),
    (NOT_ITERABLE, r"\w+ filter requires (an iterable value|array\Z)|Cannot (iterate over|unpack) non-|Cannot unpack \w+ into "
                   r"|(Namespace|Cycler) is not |Namespace items must be iterable"),
    (WRONG_COUNT, r"Cannot unpack array of \d+ values|Tuple assignment mismatch"),
    (r"Break: |Continue: ", r"ControlFlow: (break|continue)"),

    # Calls.
    (r"TypeError: '\w+' object is not callable", r"Cannot call non-function value"),
    (r"TypeError: ([\w.<>]+\(\) takes .*given\)?|\w+ expected (at most )?\d+ arguments?, got [2-9])",
     r"Expected at most \d+ arguments, got |\w+\(\) takes (at most|exactly) .*given|strftime_now takes exactly 1"),
    (r"TypeError: ([\w.<>]+\(\) missing \d+ required |[\w.]+\(\) takes at least |\w+ expected (at least )?\d+ arguments?, got [01])",
     r"Missing required argument |startswith\(\) requires|endswith\(\) requires|strftime_now takes exactly 1"),
    (r"TypeError: ([\w.<>]+\(\) got an unexpected keyword argument|[\w.]+\(\) takes no keyword arguments|'\w+' is an invalid keyword)"
     r"|FilterArgumentError: (Unexpected keyword argument|map requires a filter argument)",
     r"Unexpected keyword argument |\w+\(\) takes no keyword arguments|An operator test takes no keyword arguments"),
    (r"TypeError: [\w.<>]+\(\) got multiple values for argument", r"Argument .* passed both positionally|Got multiple values for argument"),
    (r"TypeError: Value after \* must be an iterable", r"Cannot unpack non-array value"),
    (r"Template(Assertion|Runtime)Error: No filter named ", r"Unknown filter: |map requires a filter argument"),
    (r"Template(Assertion|Runtime)Error: No test named ", r"Unknown test: |No test named "),
    (r"TypeError: range expected |TypeError: range\(\) takes no keyword arguments", r"range\(\) takes 1 to 3 arguments"),
    (NOT_INTEGER, r"range\(\) (stop argument|arguments) must be|Invalid arguments for lipsum"),
    (r"ValueError: range\(\) arg 3 must not be zero", r"range\(\) step argument must not be zero"),
    (r"RuntimeError: at least one item has to be provided", r"cycler\(\) requires at least one argument"),

    # Methods of strings.
    (r"TypeError: (starts|ends)with first arg must be ", r"(starts|ends)with\(\) requires a string"),
    (BAD_SLICE, r"slice indices must be integers"),
    (r"TypeError: \w*strip arg must be None or str", r"\w*strip\(\) chars argument must be|trim filter requires a string"),
    (r"TypeError: must be str or None, not |ValueError: empty separator", r"split\(\) requires a nonempty string"),
    (NOT_INTEGER, r"split\(\) requires an integer for maxsplit|replace(\(\)| filter) requires an integer"),
    (r"TypeError: replace\(\) argument \d must be str", r"replace\(\) requires 'old' and 'new'"),
    (r"TypeError: can only join an iterable", r"join\(\) can only join an iterable"),
    (r"TypeError: sequence item \d+: expected str instance", r"join\(\) sequence item \d+: expected a string"),

    # Formats.
    (r"TypeError: (%\w format: an? [\w ]+ is required|must be real number)|TypeError: an undefined value is not a number",
     r"%\w format: a number is required"),
    (r"TypeError: unsupported format string passed to ", r"Unsupported format string for a value"),
    (r"KeyError: ['\"]", r"format is missing the key|format\(\) is missing keyword argument"),
    (r"ValueError: (Sign|'=' alignment|Alternate form|Negative zero coercion \(z\)|Cannot specify).* string format specifier",
     r"Format specifier isn't allowed for a string"),
    (r"ValueError: .* not allowed with integer format specifier 'c'|OverflowError: %c arg not in range", r"Integer can't be formatted as a character"),
    (r"ValueError: Single '\{' encountered|ValueError: unmatched '\{' in format spec", r"expected '\}' before end|format\(\) field .* is missing a conversion"),
    (r"ValueError: Unknown conversion specifier ", r"Unknown conversion specifier "),
    (r"ValueError: precision too big", r"width too big"),

    # Arguments and values of filters.
    (NO_LENGTH, r"length filter requires|truncate filter requires a value with a length|Namespace is not a mapping"),
    (r"TypeError: Can only get item pairs from a mapping", r"Namespace is not a mapping"),
    (NO_ITEMS, r"Namespace items attribute must be callable"),
    (r"IndexError: ", r"dictsort entry has no component"),
    (rf"{WRONG_COUNT}|{NOT_ITERABLE}", r"xmlattr items must unpack|urlencode filter requires pairs|tojson separators must be a pair"),
    (r"TypeError: expected string or bytes-like object", r"xmlattr keys must be strings|.* is not a valid URI scheme"),
    (r"ValueError: Invalid character in attribute name", r"Invalid character in XML attribute key"),
    (r"FilterArgumentError: .* is not a valid URI scheme", r".* is not a valid URI scheme"),
    (r"FilterArgumentError: You can only sort by", r"dictsort requires by to be key or value"),
    (r"FilterArgumentError: argument must be iterable", r"reverse filter requires an iterable value"),
    (r"TypeError: float\(\) argument must be |TypeError: an undefined value is not a number", r"filesizeformat filter requires a number"),
    (r"TypeError: attribute name must be string", r"attr filter requires a string name"),
    (NOT_INTEGER, r"center filter requires width|slice filter requires nonzero integer"),
    (rf"{NO_REPEAT}|{NOT_ORDERED}", r"batch filter requires an integer linecount"),
    (rf"{NOT_ORDERED}|{BAD_SLICE}", r"urlize filter requires an integer"),
    (NOT_ORDERED, r"truncate filter requires an integer"),
    (rf"{BAD_SLICE}|AttributeError: '\w+' object has no attribute 'rsplit'", r"truncate filter can only shorten a string"),
    (r"TypeError: sum\(\) can't sum strings", r"sum filter can't add strings"),
    (NO_REPEAT, r"tojson indent must be"),
    (MIXED_KEYS, r"json.dumps cannot sort mixed"),
    (r"TypeError: make_encoder\(\) argument \d must be str", r"tojson separators must be a pair of strings"),
    (r"TypeError: Object of type \w+ is not JSON serializable", r"Object of type \w+ is not JSON serializable|Namespace is not a mapping"),
]


def same_cause(jinja_error, swift_error):
    """Whether an error of Jinja2 and an error of swift-jinja are known to have the same cause."""
    raised = re.fullmatch(r'TemplateException: TemplateException\(message: (?:Optional\("(.*)"\)|nil)\)', swift_error, re.S)
    if raised:
        return jinja_error == f"TemplateError: {unescaped(raised[1] or '')}"
    match = re.fullmatch(r'JinjaError: \w+\("(.*)"\)', swift_error, re.S)
    message = unescaped(match[1]) if match else swift_error
    # Many messages are Python's own, such as "expected length >= 3, got 0".  Some have more text at the end.
    text = jinja_error.partition(": ")[2]
    if message and re.match(re.escape(message) + r"($|\.$| \(| for object of type )", text):
        return True
    return any(re.match(jinja, jinja_error) and re.match(swift, message, re.S) for jinja, swift in SAME_ERRORS)


def unescaped(text):
    return re.sub(r"\\(.)", lambda match: {"n": "\n", "t": "\t", "r": "\r", "0": "\0"}.get(match[1], match[1]), text)


# A template for each error that swift-jinja throws, one on each line.  Jinja2 raises an error for it too.
TEMPLATES = r"""
{{ ''.lower('') }}
{{ none.endswith() }}
{{ ''.values() }}
{{ 1() }}
{{ ''.join([0]) }}
{{ 'a'|sum }}
{{ [{'a': 1}, {'a': 'b'}]|groupby('a') }}
{{ [1, 'a']|sort }}
{{ [1, 'a']|max }}
{{ 1 < 'a' }}
{{ {} < {} }}
{{ '%d'|format('a') }}
{{ '%f'|format('a') }}
{{ '%x'|format('a') }}
{{ '%x'|format(1.5) }}
{{ '%c'|format(1114112) }}
{{ '%c'|format('ab') }}
{{ '%*d'|format('a', 1) }}
{{ 1 is eq(1, 2) }}
{{ [1]|select('eq', b=1)|list }}
{{ 'a'|replace('a', 'b', old='c') }}
{{ [1] + 1 }}
{{ 1 + [1] }}
{{ 1 + none }}
{{ {} + 1 }}
{{ +'a' }}
{{ -'a' }}
{{ ('inf'|float)|int }}
{{ 1 / 'a' }}
{{ 'a' / 1 }}
{{ 1 // 'a' }}
{{ 1 - 'a' }}
{{ [1] - 1 }}
{{ 'a' * 'b' }}
{{ [1] * 1.5 }}
{{ none * 2 }}
{{ 1 ** 'a' }}
{{ 1 % 'a' }}
{{ [1] % 2 }}
{% for x in 1 %}{% endfor %}
{% for x in none %}{% endfor %}
{% for x in range %}{% endfor %}
{% for x in namespace() %}{% endfor %}
{{ [{}]|map(attribute='a.b')|list }}
{{ missing + 1 }}
{{ missing < 1 }}
{{ -missing }}
{{ +missing }}
{{ missing * 2 }}
{{ missing[1:] }}
{{ x|round(400, 'ceil') }}
{{ x|round(-400, 'floor') }}
{{ '{:,_}'.format(1) }}
{% set a, b = 1 %}
{% set a, b = [1] %}
{% set a, b = [1, 2, 3] %}
{% for a, b in [1] %}{% endfor %}
{% for a, b in [[1]] %}{% endfor %}
{% for a, b in ['abc'] %}{% endfor %}
{{ cycler(1)|list }}
{{ cycler(1)|first }}
{% for x in cycler(1) %}{% endfor %}
{{ 1 is divisibleby(0) }}
{{ 1.5 is divisibleby(0) }}
{{ 1 / 0 }}
{{ 1.5 / 0 }}
{{ 1 // 0 }}
{{ 1.5 // 0 }}
{{ 1 % 0 }}
{{ 1.5 % 0 }}
{{ 0 ** -1 }}
{{ 0.0 ** -1 }}
{{ 10.0 ** 400 }}
{{ '%.f'.format() }}{{ '{:.}'.format(1.5) }}
{{ [1]|map('upper', value=1)|list }}
{{ [1]|select('odd', value=1)|list }}
{{ [1]|map('upper', context=1)|list }}
{{ 'a'|format(value=1) }}
{{ lipsum(n='a') }}
{{ lipsum(foo=1) }}
{{ {'a b': 1}|xmlattr }}
{{ {'a>': 1}|xmlattr }}
{{ '{:q}'.format(1) }}
{{ '{:q}'.format(1.5) }}
{{ '{:s}'.format(1) }}
{{ '{:d}'.format('a') }}
{{ '{:+}'.format('a') }}
{{ '{:=5}'.format('a') }}
{{ '{:.2d}'.format(1) }}
{{ '{:zd}'.format(1) }}
{{ '{:,n}'.format(1) }}
{{ '{:,n}'.format(1.5) }}
{{ '{:,x}'.format(1) }}
{{ '{:+c}'.format(1) }}
{{ '{:c}'.format(-1) }}
{{ '{:5x5}'.format(1) }}
{{ '{:{:{}}}'.format(1, 2, 3) }}
{{ [1]|selectattr()|list }}
{{ 'a'|replace }}
{{ 'a'|replace('a') }}
{{ 'a'|center(foo=1) }}
{{ 'a'|upper(1) }}
{{ 'a'|upper(a=1) }}
{{ [1]|join('a', 'b', 'c') }}
{{ [1]|groupby }}
{{ [1]|batch }}
{{ [1]|slice }}
{{ namespace()|length }}
{{ namespace()|list }}
{{ namespace()|items|list }}
{{ namespace()|first }}
{{ namespace(items=1)|dictsort }}
{{ namespace()|dictsort }}
{{ namespace()|xmlattr }}
{{ namespace()|tojson }}
{{ namespace(items=range)|dictsort }}
{{ [1]|select(5)|list }}
{{ [1]|select(none)|list }}
{{ {[1]: 1} }}
{{ missing|tojson }}
{{ range|tojson }}
{{ 1|tojson(indent=[]) }}
{{ {1: 1, 'a': 2}|tojson }}
{% macro m() %}{% endmacro %}{{ m|tojson }}
{{ x|round(1, 'foo') }}
{{ '}'.format() }}
{{ '{'.format() }}
{{ '{0'.format(1) }}
{{ '{0!}'.format(1) }}
{{ '{0!x}'.format(1) }}
{{ '{0!r5}'.format(1) }}
{{ '{a}'.format(1) }}
{{ '{1}'.format(1) }}
{{ '{}{0}'.format(1) }}
{{ '{:99999999999999999999}'.format(1) }}
{{ '{:.99999999999999999999}'.format(1.5) }}
{{ '{:5}'.format([1]) }}
{{ '{:5}'.format(none) }}
{{ [1, 2]['a':] }}
{{ x['a':] }}
{{ y[::0] }}
{{ y['a':] }}
{{ x[1:] }}
{{ z[1:] }}
{{ 1|foo }}
{{ [1]|map('foo')|list }}
{{ [1]|select('foo')|list }}
{{ 1 is foo }}
{{ ''.startswith(1) }}
{{ ''.endswith([]) }}
{{ ''.startswith() }}
{{ ''.startswith('a', 'b') }}
{{ ''.startswith('a', start=1) }}
{{ ''.upper(1) }}
{{ ''.upper(a=1) }}
{{ ''.strip(1) }}
{{ ''.split(1) }}
{{ ''.split('') }}
{{ ''.split('a', 'b') }}
{{ ''.split('a', 1, 2) }}
{{ ''.split(foo=1) }}
{{ ''.replace('a') }}
{{ ''.replace(1, 2) }}
{{ ''.replace('a', 'b', 'c') }}
{{ ''.join() }}
{{ ''.join(1) }}
{{ ''.join(a=1) }}
{{ {}.get() }}
{{ {}.get(1, 2, 3) }}
{{ {}.items(1) }}
{{ {}.keys(1) }}
{{ {}.values(a=1) }}
{{ 'a'|urlize(extra_schemes=['a']) }}
{{ 'a'|urlize(extra_schemes=[1]) }}
{{ 'http://a.com'|urlize('a') }}
{{ 'http://a.com'|urlize(1.5) }}
{{ 'a'|abs }}
{{ none|abs }}
{{ missing|abs }}
{{ 1|attr(1) }}
{{ 1|attr }}
{{ [1]|batch(1.5, 0)|list }}
{{ [1]|batch('a', 0)|list }}
{{ '%s'|format(1, a=2) }}
{{ 'a'|center('a') }}
{{ 'a'|center(1.5) }}
{{ 'a'|filesizeformat }}
{{ none|filesizeformat }}
{{ missing|filesizeformat }}
{{ []|filesizeformat }}
{{ cycler() }}
{{ {}|dictsort(by='a') }}
{{ {}|dictsort(by=1) }}
{{ {'a': 1, 'b': 'c'}|dictsort(by='value') }}
{{ lipsum(min=5, max=1) }}
{{ 'a'|truncate(5, leeway=-1) }}
{{ 'a'|truncate(1) }}
{{ 'a'|truncate('a') }}
{{ 'a'|truncate(none) }}
{{ 'a'|truncate(5, leeway='a') }}
{{ 1|truncate(5) }}
{{ none|truncate }}
{{ ([1]*300)|truncate }}
{{ ('a'*300)|truncate(5.5) }}
{{ 1|first }}
{{ none|last }}
{{ 1|reverse }}
{{ true|reverse }}
{{ 1|join }}
{{ none|join }}
{{ 1|length }}
{{ none|length }}
{{ '%(a)s'|format(b=1) }}
{{ '%(a)s'|format(1) }}
{{ '%(a'|format(b=1) }}
{{ '%'|format }}
{{ '%'|format(1) }}
{{ '%s'|format }}
{{ '%s %s'|format(1) }}
{{ '%s'|format(1, 2) }}
{{ 'a'|format(1) }}
{{ '%y'|format(1) }}
{{ '%99999999999999999999d'|format(1) }}
{{ '%.99999999999999999999f'|format(1) }}
{{ [{}]|map(attribute='²')|list }}
{{ 'a'|wordwrap(0) }}
{{ 'a'|wordwrap(-1) }}
{{ joiner(1, 2) }}
{{ [1]|map|list }}
{{ [1]|map(1)|list }}
{{ [1]|map(foo=1)|list }}
{{ [1]|map(attribute='a', foo=1)|list }}
{{ range() }}
{{ range('a') }}
{{ range(1, 'a') }}
{{ range(1, 2, 0) }}
{{ range(1, 2, 3, 4) }}
{{ range(1.5) }}
{{ range(a=1) }}
{{ 'a'|replace('a', 'b', 'c') }}
{{ 'a'|replace('a', 'b', 1.5) }}
{{ [1]|slice(0)|list }}
{{ [1]|slice('a')|list }}
{{ [1]|slice(1.5)|list }}
{{ [1]|sum(start='a') }}
{{ ['a']|sum(start='b') }}
{{ [[1]]|sum }}
{{ [none]|sum }}
{{ 'a'|trim(1) }}
{{ [1]|urlencode }}
{{ ['a']|urlencode }}
{{ [[1, 2, 3]]|urlencode }}
{{ 1 in 5 }}
{{ 1 in none }}
{{ 1 is in(5) }}
{% macro m() %}{{ m() }}{% endmacro %}{{ m() }}
{% macro m() %}{% endmacro %}{{ m(*5) }}
{{ range(*1) }}
{% break %}
{{ [1]|unique(attribute='a.b')|list }}
{{ [1]|max(attribute='a.b') }}
{{ [{}]|sum(attribute='a') }}
{{ [{}, {'a': 1}]|sort(attribute='a') }}
{{ [{}, {'a': 1}]|max(attribute='a') }}
{{ 1|int(1, 2, 3) }}
{{ 1|round(1, 2, 3) }}
{{ 1|d(1, 2, 3) }}
{{ 1|round(method=1) }}
{{ 1|random(1) }}
{{ 'a' ~ 1 + 1 - 1 }}
{{ 'a'|escape(1) }}
{{ 'a'|tojson(1, 2, 3, 4, 5, 6) }}
{{ 'a'|tojson(foo=1) }}
{{ 'a'|items(1) }}
{{ 'a' is string(1) }}
{{ 1 is defined(1) }}
{{ 1 is sameas }}
{{ 1 is divisibleby }}
{{ 1 is divisibleby(1, 2) }}
{{ 1 is in }}
{{ 1 is gt }}
{{ 9223372036854775807 + 1 }}
{{ -9223372036854775807 - 2 }}
{{ (-9223372036854775807 - 1)|abs }}
{{ 9223372036854775807|round(-1) }}
{{ large|int }}
{{ { {}: 1} }}
{{ 'a'.strip('a', 'b') }}
{{ 'a'.lstrip(1) }}
{{ 'a'.rstrip(1) }}
{{ 'a'.lstrip('a', 'b') }}
{{ 'a'.rstrip('a', 'b') }}
{{ '{0}{}'.format(1) }}
{{ ('a' * 300000000)|length }}
{{ ([1] * 9999999)|length }}
{{ large|round(-308) }}
{{ namespace(items=cycler(1).next)|dictsort }}
{{ namespace(items=cycler(['a']).next)|dictsort(by='value') }}
{{ namespace(items=cycler(['a']).next)|xmlattr }}
{{ namespace(items=cycler([[1, 2]]).next)|xmlattr }}
"""

# The same for the mode "transformers", which has other functions and another tojson filter.
TRANSFORMERS_TEMPLATES = r"""
{{ raise_exception('a') }}
{{ strftime_now() }}
{{ strftime_now('a', 'b') }}
{{ 1|tojson(indent=[]) }}
{{ missing|tojson }}
{{ range|tojson }}
{{ [1]|tojson(separators=[1, 2]) }}
{{ [1]|tojson(separators=['a']) }}
{{ {1: 1, 'a': 2}|tojson(sort_keys=true) }}
{% macro m() %}{% endmacro %}{{ m|tojson }}
{{ namespace()|tojson }}
{{ [1]|tojson(separators=5) }}
{{ 'a'|tojson(foo=1) }}
{{ 'a'|tojson(1, 2, 3, 4, 5, 6) }}
{{ 'a'|tojson(1, indent=5, ensure_ascii=true) }}
"""

CONTEXT = {"x": 1.5, "y": [1, 2], "z": None, "large": 1.7e308}

# Errors in the Swift sources that have no template.
WITHOUT_TEMPLATE = {
    # The parser refuses these templates, or the Swift API gives the value.
    "Caller parameter must be an identifier",
    r"Cannot convert value of type \(type(of: unwrapped)) to Jinja Value",
    "Computed property key must be a string or integer",
    r"Invalid target for assignment: \(target)",
    "Property access requires identifier",
    "Property assignment requires identifier",
    "Unpacking operator can only be used in function calls",
    "get() requires a 'key' argument",
    # Jinja2 renders these templates.
    "format() can't convert a function to a string",
    r"format() doesn't support attribute or item access in field '{\(name)}'",
    "joiner separator must be a string",
    "strftime_now format argument must be a string",
}
