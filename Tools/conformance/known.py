"""Known differences for the differential fuzzer.

label() returns the cause of a difference that swift-jinja accepts, or None.
`fuzz.py check` fails on a differing case without a label.

A label is a claim that can be checked, not a guess from the template:

- A missing type is the cause if Jinja2 gives swift-jinja's result
  when that type is replaced.  fuzz.py renders the case again with the stand-ins
  in standins.py, and records the ones that it needs in the Jinja2 result.
- A template that only swift-jinja accepts (class "c") is known by the error
  that Jinja2 raises with every stand-in.  If Jinja2 then gives another result instead,
  the difference isn't known.

To accept a new difference, add a stand-in, or a rule for one error.
Don't add a rule that looks only at the template: it would hide other differences.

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
    "group": "a dictionary with exactly the keys `grouper` and `list` unpacks as a groupby group",
    "key-undefined": "a dictionary leaves out an entry with an undefined key",
    "key-none": "a dictionary leaves out an entry with the key none",
    "key-fraction": "a dictionary leaves out an entry whose key is a float that isn't an integer",
    "key-function": "a dictionary leaves out an entry whose key is a macro, a function, or a namespace",
    "key-number": "a Boolean key, or a float key such as 1.0, is an integer",
    "folding": "Jinja2 evaluates a constant when it compiles the template: "
               "it fails for infinity and NaN, and an invalid slice is undefined",
    "undefined": "an attribute or item of an undefined value is undefined, not an error",
    "str-add": "`+` between a string and another value joins them",
    "in": "`in` is false if the container can't hold the value",
    "test": "a test such as `odd` or `gt` is false for a value that it can't take",
    "items": "the items filter gives nothing for a value that isn't a mapping",
    "unique": "the unique filter takes lists and dictionaries",
    "round": "the round filter ignores a method that it doesn't know, and a precision that isn't an integer",
}
assert set(STANDINS) == {*oracle.STANDIN_TYPES, oracle.STANDIN_FOLDING, *oracle.STANDIN_LENIENCIES}

# Errors for templates that swift-jinja accepts: (label, description, pattern of Jinja2's error).
# A stand-in for each of these would have to repeat swift-jinja's filters.
LENIENCIES = [
    ("undefined-use", "a filter or test takes an undefined value",
     r"UndefinedError: |TypeError: (type )?Undefined |TypeError: an undefined value is not a number"),
    ("filter-value", "a filter takes a value of a type that Jinja2 has no result for",
     r"AttributeError: '\w+' object has no attribute '(items|splitlines)'"
     r"|TypeError: '\w+' object is not (iterable|reversible|subscriptable)"
     r"|TypeError: type \w+ doesn't define __round__ method"
     r"|TypeError: must be real number, not "
     r"|TypeError: unsupported operand type\(s\) for \+=: "
     r"|ValueError: could not convert string to float: "),
    ("unused-caller", "a `call` block calls a macro that doesn't use `caller`",
     r"TypeError: macro '\w+' was invoked with two values for the special caller argument"),
    ("ns-attr", "`set x.attr` on a value that isn't a namespace",
     r"TemplateRuntimeError: cannot assign attribute on non-namespace object"),
    ("loopctl-outside", "`break` and `continue` outside a loop",
     r"SyntaxError: '(break|continue)' (outside|not properly in) loop"),
    ("condexpr-in-tag", "`{% if a if b %}`, an inline if without parentheses in a statement",
     r"TemplateSyntaxError: expected token 'end of statement block', got 'if'"),
]


# Errors where swift-jinja has no value to give: (label, description, pattern of its error).
FAILURES = [
    ("bigint", "an integer is outside the range of Int",
     r'JinjaError: runtime\("(Cannot convert -?\d\S* to an integer|Integer overflow)'),
    # Jinja2 refuses a list or a dictionary as a key too, so its key is another type here.
    ("key-tuple", "a dictionary key can't be a tuple or a range, which are arrays",
     r'JinjaError: runtime\("Object key can\\*\'t be an array'),
    ("key-object", "a dictionary key can't be an object such as `loop`",
     r'JinjaError: runtime\("Object key can\\*\'t be an object'),
]


def label(case, jr, sr, cls):
    """The cause of a difference, or None if it isn't known."""
    if cls in ("crash", "timeout"):
        return cls
    if jr.get("standins"):
        return "+".join(jr["standins"])
    if cls == "b":
        for key, _description, pattern in FAILURES:
            if re.match(pattern, sr["error"]):
                return key
    if "relaxed_error" in jr:
        for key, _description, pattern in LENIENCIES:
            if re.match(pattern, jr["relaxed_error"]):
                # If Jinja2 renders the template without stand-ins,
                # a missing type leads to a branch that only swift-jinja accepts.
                return key if cls == "c" else f"branch+{key}"
    return None


def describe():
    """The description of each part of a label."""
    return {**STANDINS, "branch": "a missing type leads to a branch that Jinja2 rejects", **{key: description for key, description, _pattern in LENIENCIES + FAILURES}}
