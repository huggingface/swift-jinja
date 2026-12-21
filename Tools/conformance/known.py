"""Known differences and grouping for the differential fuzzer.

label() returns the key of the first rule that matches a case, or None.
Rules mirror the causes in Tools/conformance/known-differences.json
plus causes that this fuzzer found at 434e18e.  Each rule is a predicate over
the case (template, context, mode, options) and both results.  `fuzz.py check`
fails on a differing case that no rule matches, so add a rule here when a
difference is accepted, and remove the rule when the difference is fixed.

shape() abstracts a minimized template (literals, generated names) so that
reproducers of one cause group together.
"""

from __future__ import annotations

import html
import json
import re

STR = r"(?:'(?:[^'\\]|\\.)*'|\"(?:[^\"\\]|\\.)*\")"


def shape(case):
    t = case["template"]
    t = re.sub(STR, "S", t)
    t = re.sub(r"(?<![\w.])-?\d+\.\d+(?:e[-+]?\d+)?", "F", t)
    t = re.sub(r"(?<![\w.])-?\d+", "I", t)
    t = re.sub(r"\b(v|k|m|x|ch|ns|blk|p)\d+\b", r"\1", t)
    return t


def _j(jr):
    return jr.get("output") if jr.get("ok") else None


def _s(sr):
    return sr.get("output") if sr.get("ok") else None


# Each rule: (key, description, harness_group or "new", predicate(case, jr, sr, cls)).
RULES: list = []


PRECISE = {
    "crash", "timeout", "plus-ws", "concat-nonstr", "bool-arith", "float-mod", "bigint",
    "format-spec", "lenient-undefined", "lenient-str-plus", "ns-attr", "loopctl-outside", "condexpr-in-tag",
    "filter-on-undefined", "slice-nonseq", "chained-condexpr", "lenient-filter-types",
    "lenient-other", "markup-repr", "callable-repr", "tuple-subscript", "namespace-order", "loop-repr",
}


def rule(key, desc, origin):
    def deco(fn):
        RULES.append((key, desc, origin, fn))
        return fn

    return deco


def label(case, jr, sr, cls, precise_only=False):
    """Label a case.  precise_only restricts to rules that key on error messages
    or output artifacts, which stay reliable on large unminimized templates."""
    for key, _desc, _origin, fn in RULES:
        if precise_only and key not in PRECISE:
            continue
        try:
            if fn(case, jr, sr, cls):
                return key
        except Exception:  # noqa: BLE001 - a broken rule must not stop a run
            continue
    return None


def describe():
    return [(k, d, o) for k, d, o, _ in RULES]


# ---------------------------------------------------------------------------
# Rules.  Origin "harness:<group>" means the conformance corpus at 434e18e
# already shows the cause (the group is a cause in known-differences.json);
# "new" means this fuzzer found it.
# ---------------------------------------------------------------------------

def T(case):
    return case["template"]


def SE(sr):
    return "" if sr.get("ok") else str(sr.get("error", ""))


def JE(jr):
    return "" if jr.get("ok") else str(jr.get("error", ""))


@rule("crash", "swift-jinja process trapped", "new")
def _(case, jr, sr, cls):
    return cls == "crash"


@rule("timeout", "swift-jinja did not answer within the timeout", "new")
def _(case, jr, sr, cls):
    return cls == "timeout"


def TEXT(case):
    """Template text outside tags."""
    return re.sub(r"\{%.*?%\}|\{\{.*?\}\}|\{#.*?#\}", "", T(case), flags=re.S)


def CODE(text, literal=lambda m: "S"):
    """The `{{ }}` and `{% %}` tags in a template, with each string literal replaced
    by S or by what `literal` returns for its match,
    so that a pattern matches expressions and not plain text or strings."""
    tags = re.findall(r"\{\{.*?\}\}|\{%.*?%\}", text, flags=re.S)
    return " ".join(re.sub(STR, literal, tag) for tag in tags)


def JO(jr):
    return jr.get("output") if jr.get("ok") else None


def SO(sr):
    return sr.get("output") if sr.get("ok") else None


@rule("callable-repr", "printing a function, class, or bound method (Python shows <class ...>/<bound method ...>)", "accepted artifact")
def _(case, jr, sr, cls):
    return cls == "a" and re.search(r"<(class|bound method|built-in|function|generator)\b", JO(jr) or "") is not None


LOOP_CONTEXT = r"<LoopContext \d+/\d+>"


@rule("loop-repr", "printing `loop` (Jinja2 shows <LoopContext 1/2>; swift-jinja shows a dict of the loop attributes)", "accepted artifact")
def _(case, jr, sr, cls):
    # The outputs must be the same apart from each printed loop.
    j, s = JO(jr) or "", SO(sr) or ""
    parts = re.split(LOOP_CONTEXT, j)
    return (cls == "a" and len(parts) > 1
            and re.fullmatch(r"\{.*?\}".join(map(re.escape, parts)), s, re.S) is not None)


def _namespace_items_sorted(text):
    """Text with the `key: value` items inside each `<Namespace {...}>` sorted."""
    out, i = [], 0
    while (start := text.find("<Namespace {", i)) >= 0:
        items, item, j, depth, quote = [], "", start + len("<Namespace {"), 1, None
        while j < len(text):
            c = text[j]
            j += 1
            if quote:
                if c == "\\" and j < len(text):
                    c += text[j]
                    j += 1
                elif c == quote:
                    quote = None
            elif c in "'\"":
                quote = c
            elif c in "([{<":
                depth += 1
            elif c in ")]}>":
                depth -= 1
                if depth == 0:
                    break
            elif c == "," and depth == 1:
                items.append(item.strip())
                item = ""
                continue
            item += c
        items.append(item.strip())
        out += [text[i:start], "<Namespace {", ", ".join(sorted(items)), "}"]
        i = j
    return "".join(out) + text[i:]


@rule("namespace-order", "a namespace keeps its keyword arguments sorted by name; Jinja2 keeps them in call order", "new (minor)")
def _(case, jr, sr, cls):
    j, s = JO(jr) or "", SO(sr) or ""
    return cls == "a" and "<Namespace {" in j and _namespace_items_sorted(j) == _namespace_items_sorted(s)


@rule("markup-repr", "repr of Markup strings inside lists and dicts (Markup('...'))", "accepted artifact")
def _(case, jr, sr, cls):
    j = JO(jr) or ""
    if cls != "a":
        return False
    if "Markup(" in j:
        return True
    # A filter such as lower or upper can change the case of the repr's class name.
    # Then the outputs must be the same apart from each Markup wrapper.
    unwrapped = re.sub(r"markup\((" + STR + r")\)", r"\1", j, flags=re.I)
    return unwrapped != j and unwrapped == SO(sr)


GENERATOR_SUBSCRIPT = r"\|(?:items|slice\([^()]*\)|batch\([^()]*\))\)\["


@rule("iterator-subscript", "subscripting the generator that |items, |slice, or |batch returns gives Undefined in Jinja2; in an if or elif condition, swift-jinja takes a branch that Jinja2 skips", "accepted artifact")
def _(case, jr, sr, cls):
    if cls == "a":
        return re.search(GENERATOR_SUBSCRIPT, T(case)) is not None
    return cls == "b" and re.search(r"\{%-?\s*(?:el)?if\b[^%]*" + GENERATOR_SUBSCRIPT, T(case)) is not None


@rule("newline-norm", "\\r and \\r\\n in template text are not normalized to \\n; lstrip_blocks rewrites \\r\\n, U+2028, U+2029, U+0085, \\v, \\f to \\n", "harness:ws-preprocess (CRLF cases); new for lone \\r and Unicode line separators")
def _(case, jr, sr, cls):
    return cls == "a" and re.search("[\r\u2028\u2029\x85\x0b\x0c]", T(case)) is not None


@rule("trim-regex-text", "trim_blocks removes a newline after a literal %} or #} in plain text", "harness:ws-preprocess")
def _(case, jr, sr, cls):
    trim = case["mode"] == "transformers" or case["options"].get("trim_blocks")
    return cls == "a" and trim and re.search(r"[%#]\}", TEXT(case)) is not None


@rule("plus-ws", "`+` whitespace markers ({%+, +%}, {{+, +#}) are not supported", "harness:ws-preprocess")
def _(case, jr, sr, cls):
    return re.search(r"\{[%#{]\+|\+[%#}]\}", T(case)) is not None


@rule("concat-nonstr", "`~` fails unless one operand is a string (`1 ~ 2`, `none ~ 1`)", "new")
def _(case, jr, sr, cls):
    return cls == "b" and "Cannot concatenate values of different types" in SE(sr) and "~" in T(case)


@rule("bool-arith", "booleans are not numbers in arithmetic (`true + 1`)", "harness:operators")
def _(case, jr, sr, cls):
    return cls == "b" and re.search(r"Cannot (add|subtract|multiply|divide|compare|floor|apply|negate)[^(]*\((.* and )?(True|False)( and .*)?\)", SE(sr)) is not None


@rule("float-mod", "`%` on floats is refused", "harness:operators")
def _(case, jr, sr, cls):
    return "Modulo operation requires integers" in SE(sr)


@rule("bigint", "no arbitrary-precision integers (overflow errors, `|int` of a large float)", "harness:numlit/other")
def _(case, jr, sr, cls):
    return re.search(r"Integer overflow|to an integer|too large", SE(sr)) is not None


@rule("format-spec", "str.format() refuses format specs and conversions ({:>5}, {!r})", "new")
def _(case, jr, sr, cls):
    return "support the format spec" in SE(sr) or "conversion" in SE(sr) and ".format(" in T(case)


@rule("tuple-repr", "tuples, dict.items(), range() print as lists; a one-element tuple's string is one character shorter, which changes its |count or |length; range()'s string has another length, which changes its |count, |length, or a loop over it; range() equals a list", "harness:py-str")
def _(case, jr, sr, cls):
    if cls != "a":
        return False
    if _tuple_string_length(case, jr, sr) or _range_value(case, jr, sr) or _range_string_length(case, jr, sr):
        return True
    j = _j(jr)
    j2 = re.sub(r"dict_(items|keys|values)\((.*)\)", r"\2", j)
    j2 = re.sub(r"range\((-?\d+), (-?\d+)(?:, (-?\d+))?\)",
                lambda m: str(list(range(int(m.group(1)), int(m.group(2)), int(m.group(3) or 1)))), j2)
    j2 = j2.replace(",)", ")").replace("(", "[").replace(")", "]")
    return j2 == _s(sr).replace("(", "[").replace(")", "]") and j != _s(sr)


def _range_value(case, jr, sr):
    """range() returns a list, so it prints as a list, also after a case filter such as upper,
    and it equals a list in a comparison where Jinja2's range object doesn't."""
    code = CODE(T(case))
    if re.search(r"(?<![\w.])range\(", code) is None:
        return False
    if (re.search(r"range\(-?\d+, -?\d+(?:, -?\d+)?\)", JO(jr) or "", re.I) is not None
            and re.search(r"range\(", SO(sr) or "", re.I) is None):
        return True
    # A comparison with a number, string, none, or boolean literal is false in both engines,
    # so only an operand that can be a list explains a difference.
    scalar = r"-?\d+(?:\.\d+)?|S|none|None|true|True|false|False"
    operands = [m[1] for m in re.finditer(r"([\w.\])]+)\s*[!=]=\s*range\(", code)]
    operands += [m[1] for m in re.finditer(r"(?<![\w.])range\([^()]*\)\s*[!=]=\s*(-?[\w.]+|[\[(])", code)]
    return any(re.fullmatch(scalar, operand) is None for operand in operands)


def _range_string_length(case, jr, sr):
    """range() returns a list, so its string has the list's length, not the length of
    `range(a, b)`.  A |count or |length of the string differs by that many characters,
    and a loop over the string runs that many more or fewer times."""
    code = CODE(T(case))
    if re.search(r"\|\s*(count|length)\b|\{%-?\s*for\b", code) is None:
        return False
    lengths = []
    for m in re.finditer(r"(?<![\w.])range\(\s*(-?\d+)\s*(?:,\s*(-?\d+)\s*)?(?:,\s*(-?\d+)\s*)?\)", code):
        # Only a range that becomes a string: `|string`, `~`, or an argument of format().
        if (re.match(r"\s*(\|\s*string\b|~)", code[m.end():]) is None
                and re.search(r"(~|\.format\([^()]*)\s*$", code[:m.start()]) is None):
            continue
        args = [int(a) for a in m.groups() if a is not None]
        if (len(args) == 3 and args[2] == 0) or len(range(*args)) > 10000:
            continue
        lengths.append((len(repr(range(*args))), len(str(list(range(*args))))))
    j, s = _j(jr) or "", _s(sr) or ""
    for jn, sn in lengths:
        if re.fullmatch(r"\d+", j.strip()) and re.fullmatch(r"\d+", s.strip()):
            if int(j) - int(s) == jn - sn:
                return True
        if j and len(j) % jn == 0:
            unit = j[:len(j) // jn]
            if j == unit * jn and s == unit * sn:
                return True
    return False


def _tuple_string_length(case, jr, sr):
    """`(x,)` prints as `[x]`, one character shorter, so a count of the string is lower."""
    j, s = (_j(jr) or "").strip(), (_s(sr) or "").strip()
    if not (re.fullmatch(r"\d+", j) and re.fullmatch(r"\d+", s)):
        return False
    template = re.sub(STR, "S", T(case))
    singles = len(re.findall(r",\s*\)", template))
    return (singles > 0 and re.search(r"~|\|string\b", template) is not None
            and re.search(r"\|(count|length)\b", template) is not None
            and 1 <= int(j) - int(s) <= singles)


@rule("lenient-undefined", "swift-jinja renders where Jinja2 raises UndefinedError (attribute/item of undefined, missing index)", "harness:strict-undefined")
def _(case, jr, sr, cls):
    return cls == "c" and JE(jr).startswith("UndefinedError")


@rule("lenient-str-plus", "`+` between a string and a non-string concatenates instead of raising", "harness:strict-undefined")
def _(case, jr, sr, cls):
    return cls == "c" and "can only concatenate str" in JE(jr) or cls == "c" and "unsupported operand type(s) for +" in JE(jr) and "str" in JE(jr)


@rule("ns-attr", "`set x.attr` on a non-namespace is accepted", "harness:strict-undefined")
def _(case, jr, sr, cls):
    return cls == "c" and "cannot assign attribute on non-namespace object" in JE(jr)


@rule("loopctl-outside", "`break`/`continue` outside a loop are accepted", "new (minor)")
def _(case, jr, sr, cls):
    return cls == "c" and re.search(r"'(break|continue)' (outside|not properly in) loop", JE(jr)) is not None


@rule("condexpr-in-tag", "`{% if a if b %}` (an inline if without parentheses in a statement) is accepted", "new (minor)")
def _(case, jr, sr, cls):
    return cls == "c" and "expected token 'end of statement block', got 'if'" in JE(jr)


@rule("safe-nonstr", "`safe` returns a non-string unchanged instead of a Markup string", "new")
def _(case, jr, sr, cls):
    return cls in ("a", "b") and "|safe" in T(case)


@rule("filter-on-undefined", "filters such as first/last/join/list raise on an undefined value instead of passing it through", "new (harness:loop-other has `x|join`)")
def _(case, jr, sr, cls):
    return cls == "b" and re.search(r"(first|last|join|list|length|sort|unique|reverse|map|select\w*|reject\w*|sum|min|max|items|dictsort|batch|slice) filter requires", SE(sr)) is not None


@rule("lenient-filter-types", "filters accept inputs that Jinja2 rejects (`0|list`, `''|dictsort`, `1|wordwrap`)", "harness:filters (c cases)")
def _(case, jr, sr, cls):
    return cls == "c" and re.search(r"^(TypeError|AttributeError|ValueError)", JE(jr)) is not None and "|" in T(case)


@rule("lenient-other", "swift-jinja renders where Jinja2 raises (other)", "harness:strict-undefined")
def _(case, jr, sr, cls):
    return cls == "c"


@rule("slice-nonseq", "slicing a number raises instead of giving Undefined", "new (minor)")
def _(case, jr, sr, cls):
    return cls == "b" and "Slice requires array or string" in SE(sr)


@rule("chained-condexpr", "`a if b if c` (chained inline ifs without else) fails to parse", "new (minor)")
def _(case, jr, sr, cls):
    return cls == "b" and "Got \\'if\\' (if)" in SE(sr) or cls == "b" and "Got \'if\' (if)" in SE(sr)


@rule("str-filter-coercion", "string filters return '' for non-strings instead of filtering str(value) (urlencode, indent, wordwrap, center, safe)", "new")
def _(case, jr, sr, cls):
    return cls == "a" and SO(sr) == "" and JO(jr) != "" and re.search(r"\|(urlencode|indent|wordwrap|center|trim|capitalize|title|upper|lower|replace|safe)\b", T(case)) is not None


@rule("floordiv-float", "`//` with a float operand returns an int", "harness:operators")
def _(case, jr, sr, cls):
    return cls == "a" and "//" in T(case) and re.search(r"\.0\b", JO(jr) or "") is not None


@rule("str-iter-filters", "list filters on a string do not iterate its characters (sort, batch, slice, map, groupby, select, unique)", "new")
def _(case, jr, sr, cls):
    return cls == "a" and SO(sr) in ("[]", "") and re.search(r"(\'[^']*\'|\"[^\"]*\"|s\d|_token|ch\d+)\|(sort|batch|slice|map|groupby|select|reject|unique|reverse)", T(case)) is not None


@rule("float-repr", "a float between 2**53 and 1e16 prints in exponent form ({{ x }} uses Swift's description, not Python's repr)", "new")
def _(case, jr, sr, cls):
    return cls == "a" and re.search(r"\de\+1[0-5]\b", SO(sr) or "") is not None


@rule("pprint", "pprint uses JSON formatting", "harness:filters")
def _(case, jr, sr, cls):
    return "|pprint" in T(case)


@rule("neg-step-slice", "slices with a negative step and an explicit start or stop give wrong elements", "new")
def _(case, jr, sr, cls):
    return cls == "a" and re.search(r"\[[^\[\]]*:[^\[\]]*:\s*-\d+\]", T(case)) is not None


@rule("grapheme", "length and indexing count graphemes, not code points", "harness:unicode")
def _(case, jr, sr, cls):
    blob = T(case) + json.dumps(case["context"], ensure_ascii=False)
    return cls in ("a", "b") and re.search("[\u0300-\u036f]", blob) is not None


@rule("title-filter", "the title filter capitalizes after any non-letter; Jinja2 only after whitespace, -, (, {, [, <", "new")
def _(case, jr, sr, cls):
    return cls == "a" and "|title" in T(case)


@rule("cased-test", "`'' is lower` / `is upper` are true for strings without cased characters", "new (minor)")
def _(case, jr, sr, cls):
    return cls in ("a", "b") and re.search(r"is (not )?(lower|upper)\b", T(case)) is not None


@rule("wordwrap", "wordwrap strips leading whitespace and wraps differently", "new (minor)")
def _(case, jr, sr, cls):
    return cls == "a" and "|wordwrap" in T(case)


@rule("wordcount", "wordcount splits on whitespace; Jinja2 counts \\w+ runs", "new (minor)")
def _(case, jr, sr, cls):
    return cls in ("a", "b") and "|wordcount" in T(case)


@rule("xmlattr-escape", "xmlattr does not HTML-escape non-string values", "new (minor)")
def _(case, jr, sr, cls):
    return cls == "a" and "|xmlattr" in T(case)


@rule("center-pad", "center puts the odd padding space on the right; Python puts it on the left", "new (minor)")
def _(case, jr, sr, cls):
    return cls == "a" and "|center" in T(case)


@rule("urlencode", "urlencode leaves & and other reserved characters unescaped", "harness:filters")
def _(case, jr, sr, cls):
    return cls == "a" and "|urlencode" in T(case)


@rule("truncate", "truncate counts the ellipsis and leeway differently", "harness:filters")
def _(case, jr, sr, cls):
    return cls == "a" and "|truncate" in T(case)


@rule("markup-concat", "escape (and tojson in the default environment) return Markup, and Markup + str escapes the str", "accepted artifact")
def _(case, jr, sr, cls):
    filters = "tojson|e|escape|forceescape|safe" if case["mode"] == "default" else "e|escape|forceescape|safe"
    if cls != "a" or re.search(rf"\|({filters})\b", T(case)) is None:
        return False
    if re.search(ENTITY, JO(jr) or "") is not None and re.search(ENTITY, SO(sr) or "") is None:
        return True
    # With `+` on a Markup value, Jinja2 escapes the other operand,
    # so the outputs differ only in escaping, even when both have entities.
    if _has_plus(case) and JO(jr) != SO(sr) and _unescape(JO(jr)) == _unescape(SO(sr)):
        return True
    return _markup_sum_hidden(case, filters)


ENTITY = r"&(lt|gt|amp|#39|#34|quot);"


def _markup_sum_hidden(case, filters):
    """Whether a template iterates, measures, or subscripts a Markup sum,
    so that the output shows the escaped operand only as extra items or length.
    Escaping leaves a string literal without <, >, &, or quotes unchanged,
    so a sum with such a literal as its other operand doesn't count."""
    template = CODE(T(case), lambda m: "S" if re.search(r"[<>&'\"]", m[0][1:-1]) else "SAFE")
    plus = (rf"\|(?:{filters})\b(?:\([^()]*\))?\s*\+(?!\s*SAFE\b)"
            rf"|(?<!SAFE)(?<!SAFE )\+\s*[\w.]+(?:\([^()]*\))?\|(?:{filters})\b")
    iterables = [m[1] for m in re.finditer(r"\{%-?\s*for\b.*?\bin\b(.*?)-?%\}", template, re.S)]
    groups = [m[0] for m in re.finditer(r"\((?:[^()]|\([^()]*\))*\)\s*(?=\|(?:length|count|list)\b|\[)", template)]
    return any(re.search(plus, text) is not None for text in iterables + groups)


# Filters and string methods that return Markup when their input is Markup.
MARKUP_FILTERS = {"capitalize", "center", "d", "default", "indent", "last", "lower", "reverse", "string", "trim",
                  "truncate", "upper"}
MARKUP_METHODS = {"capitalize", "lower", "lstrip", "replace", "rstrip", "split", "strip", "title", "upper"}


def _opening(code, end):
    """The position of the bracket that the bracket at code[end - 1] closes, or -1."""
    depth = 0
    for i in range(end - 1, -1, -1):
        depth += (code[i] in ")]}") - (code[i] in "([{")
        if depth == 0:
            return i
    return -1


def _operand_start(code, end):
    """Where the operand that ends at `end` starts: a name, literal, or group
    with the filters, calls, attributes, and subscripts that follow it, such as `(a|f)[0].g(b)`."""
    i = end
    while i > 0:
        if code[i - 1] in ")]}":
            opening = _opening(code, i)
            if opening < 0:
                break
            i = opening
        elif re.match(r"[\w.|]", code[i - 1]):
            i -= 1
        else:
            break
    return i


def _is_markup(operand, sources):
    """Whether an operand's value is the result of one of the `sources` filters,
    passed on only through subscripts and through filters and methods that keep Markup."""
    while operand:
        head = operand
        if operand[-1] in ")]":
            head = operand[:max(_opening(operand, len(operand)), 0)]
        if operand[-1] == "]":
            operand = head
            continue
        if operand[-1] == ")" and not head:
            # A group passes on its value if it holds one operand, without an operator.
            operand = operand[1:-1].strip()
            if _operand_start(operand, len(operand)) > 0:
                return False
            continue
        last = re.search(r"([|.])(\w+)$", head)
        if last is None:
            return False
        kind, name = last.groups()
        if kind == "|" and name in sources:
            return True
        keeps = name in MARKUP_FILTERS if kind == "|" else name in MARKUP_METHODS and head != operand
        if not keeps:
            return False
        operand = head[:last.start()]
    return False


@rule("markup-escape", "escape leaves the Markup that another escape (or tojson in the default environment) returns unchanged; swift-jinja has no Markup type, so it escapes the string again", "accepted artifact")
def _(case, jr, sr, cls):
    # swift-jinja's output must differ only by more escaping.
    if cls != "a" or len(SO(sr)) <= len(JO(jr)) or _unescape(JO(jr)) != _unescape(SO(sr)):
        return False
    # An escape must take the Markup as its operand; forceescape escapes Markup in Jinja2 too.
    sources = {"e", "escape", "forceescape"} | ({"tojson"} if case["mode"] == "default" else set())
    code = re.sub(r"\s*\|\s*", "|", CODE(T(case)))
    return any(_is_markup(code[_operand_start(code, m.start()):m.start()], sources)
               for m in re.finditer(r"\|(?:e|escape)\b", code))


def _has_plus(case):
    tags = re.findall(r"\{\{.*?\}\}|\{%.*?%\}", T(case), flags=re.S)
    return any("+" in re.sub(STR, "", tag) for tag in tags)


def _unescape(text):
    # A case filter such as title changes `&lt;` to `&Lt;`, which html.unescape reads as another entity.
    text = re.sub(ENTITY, lambda m: m[0].lower(), text, flags=re.I)
    while True:
        unescaped = html.unescape(text)
        if unescaped == text:
            return text
        text = unescaped


@rule("list-compare", "lists (and dicts) cannot be compared, so sort fails on lists of pairs", "harness:operators")
def _(case, jr, sr, cls):
    return cls == "b" and re.search(r"Cannot compare values of different types \(\[", SE(sr)) is not None or cls == "b" and "Cannot compare values of different types ({" in SE(sr)


@rule("test-arg-literal", "a test argument without parentheses cannot be a list or dict literal (`x is eq []`)", "new (minor; harness:parser-names has `is sameas none`)")
def _(case, jr, sr, cls):
    return cls == "b" and re.search(r"Got \\?'[\[{]\\?' \((openBracket|openBrace)\)", SE(sr)) is not None and " is " in T(case)


@rule("block-filter", "`{% set x | f %}` and `{% filter f(args) %}` are not supported", "harness:filters")
def _(case, jr, sr, cls):
    return cls == "b" and ("Invalid target for assignment: filter(" in SE(sr) or "Invalid filter expression in filter statement" in SE(sr))


@rule("list-mul", "list * int is refused", "harness:operators")
def _(case, jr, sr, cls):
    return cls == "b" and re.search(r"Cannot multiply values of these types \(\[", SE(sr)) is not None


@rule("in-undefined", "the 'in' test with an undefined operand raises (selectattr(attr, 'in', [...]) on a missing attribute)", "new (minor)")
def _(case, jr, sr, cls):
    return cls == "b" and re.search(r"Cannot compare values of different types \((.* and )?\)", SE(sr)) is not None and re.search(r"is\s+(?:not\s+)?in\b|[\'\"]in[\'\"]", T(case)) is not None


@rule("bigint-div", "int / int converts to Double before dividing (precision for ints above 2**53)", "new (minor)")
def _(case, jr, sr, cls):
    return cls == "a" and "/" in T(case) and any(isinstance(v, int) and not isinstance(v, bool) and abs(v) > 2 ** 53 for v in case["context"].values())


@rule("tojson-positional", "a positional tojson argument is ensure_ascii in transformers' tojson but indent in swift-jinja", "new")
def _(case, jr, sr, cls):
    return cls == "a" and case["mode"] == "transformers" and re.search(r"\|tojson\((?!\s*\w+=)", T(case)) is not None


@rule("trailing-comma-call", "a trailing comma in an argument list or a one-element tuple argument fails to parse", "new (minor)")
def _(case, jr, sr, cls):
    return cls == "b" and "primary expression: closeParen" in SE(sr) and ",)" in T(case)


@rule("unicode-linebreaks", "Python splitlines() treats U+2028, U+2029, U+0085, \\v, \\f, \\x1c-\\x1e as line breaks (wordwrap)", "new (minor)")
def _(case, jr, sr, cls):
    blob = T(case) + json.dumps(case["context"], ensure_ascii=False)
    return cls == "a" and re.search("[\u2028\u2029\x85\x0b\x0c\x1c\x1d\x1e]", blob) is not None


@rule("markup-tests", "`x|escape is escaped` (Markup objects)", "accepted artifact")
def _(case, jr, sr, cls):
    return cls == "a" and "is escaped" in T(case)


@rule("generator-artifact", "|items, |map, |select return lazy generators in Jinja2 (always truthy, not subscriptable)", "accepted artifact")
def _(case, jr, sr, cls):
    return cls in ("a", "b") and re.search(r"\|(items|map|select|reject|selectattr|rejectattr)\b(?!\|list)", T(case)) is not None and "|list" not in T(case)


@rule("sameas", "`is sameas` compares with == and raises on mixed types", "harness:parser-names")
def _(case, jr, sr, cls):
    return "is sameas" in T(case) or "is not sameas" in T(case)


@rule("str-filter-coercion-b", "string filters on non-strings (e.g. width filters) behave differently", "new")
def _(case, jr, sr, cls):
    return cls in ("a", "b", "c") and re.search(r"\|(center|indent|truncate|wordwrap|batch|slice)\((-|0\b)", T(case)) is not None


@rule("in-mixed-types", "the 'in' test raises when the container holds values of other types (`2 is in(['a', 2])`)", "new")
def _(case, jr, sr, cls):
    return cls == "b" and "Cannot compare values of different types" in SE(sr) and re.search(r"is\s+(?:not\s+)?in\b|[\'\"]in[\'\"]", T(case)) is not None


@rule("dict-kwargs-order", "dict() with keyword arguments sorts its keys instead of keeping call order", "new")
def _(case, jr, sr, cls):
    return cls == "a" and re.search(r"\bdict\(\s*\w+\s*=", T(case)) is not None


@rule("groupby-repr", "groupby items print as {'grouper': ..., 'list': ...} instead of (grouper, list) tuples", "harness:filters")
def _(case, jr, sr, cls):
    return cls == "a" and "groupby" in T(case)


# ---------------------------------------------------------------------------
# Causes that the fuzzer found at the batch for 3.0.0 (#95, #96, #97, #98).
# Each predates the batch.  Most change a value in a condition,
# so swift-jinja takes another branch and fails in it (class "b").
@rule("tuple-subscript", "a subscript with a tuple key (`x[a, b]`) fails to parse", "new (minor)")
def _(case, jr, sr, cls):
    return cls == "b" and re.search(r"Expected \\?'\]\\?' after index\. Got \\?',\\?' \(comma\)", SE(sr)) is not None


GLOBAL_FUNCTIONS = r"range|lipsum|dict|cycler|joiner|namespace|raise_exception|strftime_now"


@rule("callable-str", "a global function used as a value converts to [Function]; Jinja2 converts it to its Python repr, which can include an address", "accepted artifact")
def _(case, jr, sr, cls):
    template = CODE(T(case))
    if cls != "a":
        return False
    for m in re.finditer(rf"(?<![\w.|])({GLOBAL_FUNCTIONS})\b(?!\s*[(=])", template):
        # Skip a name that the template binds, such as a loop variable or a macro argument.
        name = m[1]
        if not re.search(rf"\{{%-?\s*(?:(?:set|for)\s+(?:[\w\s,]*[\s,])?{name}\s*(?:,|=|in\b|-?%\}})"
                         rf"|macro\s+\w+\s*\([^)]*(?<![\w.]){name}\b)", template):
            return True
    return False


# Blocks with their own scope in Jinja2: an `if` block has none, and a `set` block
# is `{% set name %}`, which the pattern keeps apart from an inline `{% set name = ... %}`.
SCOPED_BLOCK = (r"\{%-?\s*(?:(for|macro|filter|generation|call)\b.*?|(set)\s+\w+\s*-?)%\}"
                r"(.*?)\{%-?\s*end(?:\1|\2)\s*-?%\}")


@rule("late-set-scope", "a name read in a for, macro, call, filter, generation, or set block and first set after the block is undefined in Jinja2's block; swift-jinja reads the context value", "new (minor)")
def _(case, jr, sr, cls):
    # The block must read the name in an expression, and the context must give it a value
    # for swift-jinja to read.
    template = T(case)
    first_set = {}
    for m in re.finditer(r"\{%-?\s*set\s+(\w+)\s*(?:=|-?%\})", template):
        if m[1] in case["context"]:
            first_set.setdefault(m[1], m.start())
    for block in re.finditer(SCOPED_BLOCK, template, re.S):
        for name, position in first_set.items():
            if block.end() <= position and re.search(rf"(?<![\w.]){name}\b", CODE(block[3])):
                return True
    return False
