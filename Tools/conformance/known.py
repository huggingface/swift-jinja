"""Known differences for the differential fuzzer.

label() returns the cause of a difference that swift-jinja accepts, or None.
`fuzz.py check` fails on a differing case without a label.

A label is a claim that can be checked, not a guess from the template:
a stand-in is the cause if Jinja2 gives swift-jinja's result with it, which is the same output,
or an error with the same cause (SAME_ERRORS).  fuzz.py renders the case again
with the stand-ins in standins.py, and records the ones that it needs in the Jinja2 result.

To accept a new difference, add a stand-in that gives swift-jinja's exact result.
Don't add a rule that looks only at the template or at Jinja2's error: it would hide other differences.

shape() abstracts a minimized template (literals, generated names) so that
reproducers of one cause group together.
"""

from __future__ import annotations

import re

import oracle

STR = r"(?:'(?:[^'\\]|\\.)*'|\"(?:[^\"\\]|\\.)*\")"


def shape(case):
    t = case["template"]
    t = re.sub(STR, "S", t)
    t = re.sub(r"(?<![\w.])-?\d+\.\d+(?:e[-+]?\d+)?", "F", t)
    t = re.sub(r"(?<![\w.])-?\d+", "I", t)
    t = re.sub(r"\b(v|k|m|x|ch|ns|blk|p)\d+\b", r"\1", t)
    return t


# The label of a case that a stand-in explains is the names of the stand-ins, joined by "+".
STANDINS = {
    "tuple": "a tuple is an array, and a groupby group is a dictionary",
    "range": "a range is an array",
    "view": "dict.items(), dict.keys(), and dict.values() are arrays",
    "generator": "a filter that is lazy in Jinja2 gives an array",
    "markup": "Markup is a string",
    "callable": "a function, class, or method prints as [Function]",
    "loop": "`loop` prints as a dictionary",
    "identity": "sameas compares values of the same type",
    "nan": "every NaN is the same value for sameas and `in`",
    "complex": "a power that is a complex number is NaN",
    "bigint": "an integer is outside the range of Int",
    "limit": "a repeated string or list is larger than swift-jinja's limit",
    "fraction": "the urlize filter refuses a float as the limit of a link",
    "group": "a dictionary with exactly the keys `grouper` and `list` unpacks as a groupby group",
    "key-undefined": "a dictionary leaves out an entry with an undefined key",
    "key-none": "a dictionary leaves out an entry with the key none",
    "key-fraction": "a dictionary leaves out an entry whose key is a float that isn't an integer",
    "key-function": "a dictionary leaves out an entry whose key is a macro, a function, or a namespace",
    "key-number": "a Boolean key, or a float key such as 1.0, is an integer",
    "key-tuple": "a dictionary key can't be a tuple or a range, which are arrays",
    "key-object": "a dictionary key can't be an object such as `loop`",
    "folding": "Jinja2 evaluates a constant when it compiles the template: "
               "it fails for infinity and NaN, and an invalid slice is undefined",
    "undefined": "an attribute or item of an undefined value is undefined, not an error",
    "str-add": "`+` between a string and another value joins them",
    "in": "`in` is false if the container can't hold the value",
    "test": "a test such as `odd` or `gt` is false for a value that it can't take",
    "items": "the items filter gives nothing for a value that isn't a mapping",
    "unique": "the unique filter takes lists and dictionaries",
    "round": "the round filter ignores a precision that isn't an integer",
    "test-keywords": "a test after `is` ignores its keyword arguments",
    "filter-value": "a filter gives an empty result, or the value itself, for a value of a type that it can't take",
    "filter-argument": "a filter uses its default for an argument of a type that it can't take",
    "ns-attr": "`set x.attr` does nothing if `x` isn't a namespace",
    "unused-caller": "a `call` block calls a macro that doesn't use `caller`",
    "loopctl-outside": "`break` and `continue` outside a loop",
    "condexpr-in-tag": "`{% if a if b %}`, an inline if without parentheses in a statement",
}
assert set(STANDINS) == {*oracle.STANDIN_TYPES, oracle.STANDIN_FOLDING, *oracle.STANDIN_LENIENCIES}

# The label of a case if the search for its cause stopped before it had an answer.
UNFINISHED = "unfinished-search"

# Errors of both engines that have the same cause: (pattern of Jinja2's error, pattern of swift-jinja's error).
# Jinja2 raises its error with a stand-in.  Any other pair of errors is a difference,
# unless the two messages are the same.
SAME_ERRORS = [
    (r"OverflowError: an integer is outside the range of Int",
     r'JinjaError: runtime\("(Cannot convert \S+ to an integer|Integer overflow in )'
     r"|JinjaError: parser\(\"Integer literal .* is too large"),
    (r"MemoryError: a repeated value is too large", r'JinjaError: runtime\("Repeating a (string|value) \d+ times'),
    (r"TypeError: a tuple can't be a key", r'JinjaError: runtime\("Object key can\\*\'t be an array'),
    (r"TypeError: an object can't be a key", r'JinjaError: runtime\("Object key can\\*\'t be an object'),
    (r"TypeError: ('\w+' object is not subscriptable|slice indices must be integers)|KeyError: slice\(",
     r'JinjaError: runtime\("Slice (requires|bounds)'),
    (r"TypeError: a fraction can't limit a link", r'JinjaError: runtime\("urlize filter requires an integer'),
    (r"TypeError: object of type '\w+' has no len\(\)", r'JinjaError: runtime\("length filter requires'),
    (r"TypeError: '[<>]=?' not supported between instances of",
     r'JinjaError: runtime\("Cannot compare values of different types'),
    (r"TypeError: '\w+' object is not callable", r'JinjaError: runtime\("Cannot call non-function value'),
    (r"TypeError: '\w+' object is not iterable", r'JinjaError: runtime\("\w+ filter requires an iterable value'),
    (r"TypeError: argument of type '\w+' is not iterable", r'JinjaError: runtime\("\\*\'in\\*\' operator requires iterable'),
]


def same_cause(jinja_error, swift_error):
    """Whether an error of Jinja2 and an error of swift-jinja are known to have the same cause."""
    # Many messages are Python's own, such as "expected length >= 3, got 0".
    message = re.fullmatch(r'JinjaError: \w+\("(.*)"\)', swift_error, re.S)
    if message and re.sub(r"\\(.)", r"\1", message[1]) == jinja_error.partition(": ")[2]:
        return True
    return any(re.match(jinja, jinja_error) and re.match(swift, swift_error) for jinja, swift in SAME_ERRORS)


def label(case, jr, sr, cls):
    """The cause of a difference, or None if it isn't known."""
    if cls in ("crash", "timeout"):
        return cls
    if jr.get("standins"):
        return "+".join(jr["standins"])
    if jr.get("unfinished"):
        return UNFINISHED
    return None


def describe():
    """The description of each part of a label."""
    return {**STANDINS, UNFINISHED: "fuzz.py stopped before it knew whether the difference has a known cause"}
