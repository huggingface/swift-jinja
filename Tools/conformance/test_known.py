"""Checks for the fuzzer's labels.

Most of these render each template with Jinja2 and swift-jinja, so build jinja-render first:
  swift build -c release --package-path Tools/conformance/jinja-render
  uv run Tools/conformance/test_known.py
"""

import re
import unittest
import unittest.mock

import errors
import fuzz
import known
import oracle


# Swift source text: an interpolation, whose parentheses nest once, a string on one line, and a comment.
INTERPOLATION = r"\\\((?:[^()]|\([^()]*\))*\)"
STRING = rf'"(?:[^"\\\n]|{INTERPOLATION}|\\.)*"'
RAW_STRING = r'(#+)".*?"\2|"""(?:[^\\]|\\.)*?"""'
COMMENT = r"//[^\n]*|/\*.*?\*/"


def thrown_messages(source):
    """The messages of the runtime errors that Swift source text throws,
    and the throw statements whose messages this function can't find."""
    source = re.sub(rf"({RAW_STRING})|({STRING})|{COMMENT}",
                    lambda match: "RAW_STRING" if match[1] else match[3] or "", source, flags=re.S)
    # A function that only makes an error from its argument, such as `func error(_ message: String) -> JinjaError`.
    helper = r"func (\w+)\(_ (\w+): String\) -> JinjaError \{ (?:JinjaError)?\.runtime\(\2\) \}"
    names = "|".join([r"JinjaError\.runtime", *(match[1] for match in re.finditer(helper, source))])
    source = re.sub(helper, "", source)
    messages, unknown = set(), []
    for match in re.finditer(rf"\bthrow\b\s*|(?<!case )(?:\bJinjaError)?\.runtime\(", source):
        call = re.compile(rf"(?:{names})\(((?:{STRING}|[^()\"]|\([^()\"]*\))*)\)").match(source, match.end())
        if not match[0].startswith("throw"):
            # An error that isn't thrown where it is made, such as `let error = JinjaError.runtime("a")`.
            if not re.search(r"\bthrow\s*\Z", source[:match.start()]):
                unknown.append(source[match.start():match.end() + 60])
        elif call and (strings := [string[0][1:-1] for string in re.finditer(STRING, call[1])]):
            messages.update(strings)
        elif not re.compile(r"JinjaError\.(lexer|parser)\(|ControlFlow\.|TemplateException\(|(En|De)codingError\.").match(source, match.end()):
            unknown.append(source[match.start():match.end() + 60])
    return messages, unknown


class LabelTests(unittest.TestCase):
    """Labels of recorded results."""

    def label(self, cls, jinja, swift):
        return known.label({}, jinja, swift, cls)

    def test_an_output_without_standins_is_unlabeled(self):
        self.assertIsNone(self.label("a", {"ok": True, "output": "(1, 2)"}, {"ok": True, "output": "[1, 2]"}))

    def test_an_unknown_error_is_unlabeled(self):
        self.assertIsNone(self.label("b", {"ok": True, "output": ""},
                                     {"ok": False, "error": 'JinjaError: runtime("Unrelated failure")'}))
        self.assertIsNone(self.label("b", {"ok": True, "output": "2"},
                                     {"ok": False, "error": 'JinjaError: runtime("Integer overflow in 1 + 1")'}))
        self.assertIsNone(self.label("c", {"ok": False, "error": "UndefinedError: 'a' is undefined"},
                                     {"ok": True, "output": "1"}))

    def test_a_template_that_hangs_both_engines_is_skipped(self):
        hang = {"ok": False, "error": "TIMEOUT"}
        self.assertEqual(oracle.classify(hang, hang), "skip")
        self.assertEqual(oracle.classify({"ok": True, "output": ""}, hang), "timeout")

    def test_crashes_and_timeouts(self):
        for cls in ("crash", "timeout"):
            self.assertEqual(self.label(cls, {"ok": True, "output": ""}, {"ok": False, "error": ""}), cls)

    def test_messages_in_swift_sources(self):
        messages, unknown = thrown_messages(r'''
            // throw JinjaError.runtime("a comment")
            let url = "http://a.com"; throw JinjaError.runtime("a \(b(c)) \"d\"")
            throw JinjaError.runtime(
                x == f(0) ? "first" : "second \(x)"  // throw JinjaError.runtime("another comment")
            )
            func error(_ message: String) -> JinjaError { .runtime(message) }
            guard x else { throw error("from a helper") }
            /* throw JinjaError.runtime("a long comment") */
            throw JinjaError.parser("not a runtime error")
        ''')
        self.assertEqual(messages, {r"a \(b(c)) \"d\"", "first", r"second \(x)", "from a helper"})
        self.assertEqual(unknown, [])
        for source in ["throw JinjaError.runtime(message)", "throw makeError()", "let error = JinjaError.runtime(\"a\")",
                       "return .runtime(\"a\")", 'throw JinjaError.runtime(#"a"#)']:
            self.assertEqual(len(thrown_messages(source)[1]), 1, source)


@unittest.skipUnless(oracle.RENDER_BIN.exists(), "jinja-render is not built")
class RenderedLabelTests(unittest.TestCase):
    """Labels of templates, rendered with both engines."""

    @classmethod
    def setUpClass(cls):
        cls.engines = fuzz.Oracle()

    @classmethod
    def tearDownClass(cls):
        cls.engines.close()

    def assertLabel(self, template, expected, context=None, mode="default"):
        case = {"template": template, "context": context or {}, "mode": mode, "options": {}}
        with self.subTest(template=template):
            jr, sr, cls, label = self.engines.labeled(case)
            self.assertEqual((cls, label), expected, (jr, sr))

    def test_missing_types(self):
        for template, label in [
            ("{{ (1, 2) }}", "tuple"),
            ("{{ (1,)|string|length }}", "tuple"),
            ("{{ (1, 2) == [1, 2] }}", "tuple"),
            ("{{ d|dictsort|unique|list }}", "tuple"),
            ("{{ [{'k': 1}]|groupby('k') }}", "tuple"),
            ("{{ range(3) }}", "range"),
            ("{{ range(2) == [0, 1] }}", "range"),
            ("{{ [range(0)]|unique|list }}", "range"),
            ("{{ range(0)|string|count }}", "range"),
            ("{{ d.values() }}", "view"),
            ("{% if []|map('upper') %}a{% endif %}", "generator"),
            ("{{ ([1, 2]|batch(1))[0] }}", "generator"),
            ("{{ '<'|e + '<' }}", "markup"),
            ("{{ '<'|e|e }}", "markup"),
            ("{{ ['a'|e] }}", "markup"),
            ("{{ 'a'|e is escaped }}", "markup"),
            ("{{ range }}", "callable"),
            ("{{ (namespace ~ 'x')|length }}", "callable"),
            ("{% for x in [1] %}{{ loop }}{% endfor %}", "loop"),
            ("{% for g in [{'a': 1}]|groupby('a') %}{{ g[:1] }}{% endfor %}", "tuple"),
            ("{% for k, v in [{'a': 1}]|groupby('a') %}{{ (k, v) }}{% endfor %}", "tuple"),
            ("{{ ([{'a': 1}]|groupby('a'))[0][1][0] }}{{ () }}", "tuple"),
            ("{{ x is sameas y }}", "identity"),
            ("{% if (d|items)[0] %}{{ 1|list }}{% endif %}", "generator+filter-value"),
            ("{{ (1, range(2)) }}", "tuple+range"),
        ]:
            self.assertLabel(template, ("a", label), {"d": {"a": 1}, "x": [], "y": []})

    def test_dictionary_keys(self):
        for template, label in [
            ("{{ {missing: 1, 'a': 2} }}", "key-undefined"),
            ("{{ {none: 1}[none] }}", "key-none"),
            ("{{ {none: 1}|length }}", "key-none"),
            ("{{ {1.5: 1, 'a': 2}|list }}", "key-fraction"),
            ("{{ {x: 1}|length }}", "key-fraction"),
            ("{% macro m() %}{% endmacro %}{{ {m: 1}|length }}", "key-function"),
            ("{{ {range: 1}|length }}", "key-function"),
            ("{{ {namespace(): 1}|length }}", "key-function"),
            ("{{ {1.0: 1, true: 2} }}", "key-number"),
            ("{{ {none: 1, 1.5: 2, missing: 3} }}", "key-undefined+key-none+key-fraction"),
            ("{{ {none: (1, 2)} }}{{ (1, 2) }}", "tuple+key-none"),
        ]:
            self.assertLabel(template, ("a", label), {"x": 1e300})
        for template, label in [
            ("{{ {(1, 2): 1}|length }}", "key-tuple"),
            ("{{ {range(2): 1}|length }}", "key-tuple"),
            ("{% for x in [1] %}{{ {loop: 1}|length }}{% endfor %}", "key-object"),
        ]:
            self.assertLabel(template, ("b", label))
        # Both engines refuse a list and a dictionary.
        self.assertLabel("{{ {[1]: 1} }}", ("d", None))
        self.assertLabel("{{ {{}: 1} }}", ("d", None))
        self.assertLabel("{% if ''.tool_calls[''] in none %}{% endif %}", ("d", None))
        self.assertLabel("{{ {none: 1, 1.5: 2}['a'] }}{{ {'a': 1, 2: 3} }}", ("match", None))

    def test_dictionary_in_the_form_of_a_group(self):
        for template in ["{% set a, b = {'grouper': 1, 'list': 2} %}{{ a }}", "{{ {'grouper': 1, 'list': 2}|list }}"]:
            self.assertLabel(template, ("a", "group"))
        self.assertLabel("{{ {'list': 1, 'grouper': 2}|list }}", ("match", None))

    def test_numbers(self):
        for test in ["is sameas y", "in [y]"]:
            self.assertLabel("{% set x = s|float %}{% set y = s|float %}{{ x " + test + " }}", ("a", "nan"), {"s": "nan"})
        self.assertLabel("{{ (-8) ** 0.5 }}", ("a", "complex"))

    def test_failure_from_a_missing_type(self):
        # A generator is true in Jinja2 even if it has no items.
        self.assertLabel("{% if not []|map('upper') %}{{ x|int }}{% endif %}", ("b", "generator+bigint"), {"x": 1e22})

    def test_lenient_templates(self):
        for template, label in [
            ("{{ missing.a.b }}", "undefined"),
            ("{{ [].a|int(3) }}", "undefined"),
            ("{{ 'a' + 1 }}", "str-add"),
            ("{{ [1] + 'a' + 1 }}{{ 'a' ~ 1 + 1 }}", "str-add"),
            ("{{ 1 in 'a1' }}", "in"),
            ("{{ [1] in {} }}", "in"),
            ("{{ 1 in 'a' == false }}", "in"),
            ("{{ 1|items|list }}", "items"),
            ("{% set x = 5 %}{% set x.a = 1 %}{{ x }}", "ns-attr"),
            ("{% set missing.a = 1 %}{{ missing }}", "ns-attr"),
            ("{% if false %}{% break %}{% endif %}", "loopctl-outside"),
            ("{% if 1 if 2 %}{% endif %}", "condexpr-in-tag"),
            ("{{ missing|int }}", "undefined"),
            ("{{ missing|xmlattr }}", "filter-value"),
            ("{{ 1 is gt 'a' }}", "test"),
            ("{{ [] is even }}", "test"),
            ("{{ missing is lt 1 }}", "test"),
            ("{{ (1 if false)|int }}", "undefined"),
            ("{{ 'a%C' is odd }}", "test"),
            ("{{ [{}]|unique|list }}", "unique"),
            ("{{ 1|list }}", "filter-value"),
            ("{{ 1|xmlattr }}", "filter-value"),
            ("{{ ''|dictsort }}{{ 1|indent }}{{ [1]|wordwrap(5) }}{{ 1|unique }}{{ none|sum }}{{ none|max }}", "filter-value"),
            ("{{ missing|round(1) }}{{ 'a'|round(1, 'ceil') }}{{ 1|select('odd') }}{{ 1|map('upper') }}", "filter-value"),
            ("{{ 'a\nb'|indent(1.5) }}{{ 'a b'|wordwrap('x') }}", "filter-argument"),
            ("{{ 1.5|round('ceil') }}", "round"),
            ("{{ missing|attr('role') }}", "undefined"),
            ("{{ 1 is sameas(1, other=0) }}", "test-keywords"),
            ("{{ range(3)|tojson('') }}", "range"),
            ("{% for x in [1] %}{{ x }}{% else %}{% break %}{% endfor %}", "loopctl-outside"),
            ("{% if 1 if 0 else 1 %}a{% elif 1 if 1 %}b{% endif %}", "condexpr-in-tag"),
            ("{% macro m() %}{% endmacro %}{% call m() %}{% endcall %}", "unused-caller"),
            ("{% macro m() %}{% break %}{% endmacro %}{% for x in [1, 2] %}{{ x }}{{ m() }}{% endfor %}", "loopctl-outside"),
            ("{% macro m() %}{% continue %}{% endmacro %}{% for x in [1, 2] %}{{ x }}{{ m() }}a{% endfor %}", "loopctl-outside"),
        ]:
            self.assertLabel(template, ("c", label))

    def test_constant_folding(self):
        for template, label in [
            ("{% set x = 'inf'|float %}{{ x }}", "folding"),
            ("{% if 'nan'|float %}{% endif %}", "folding"),
            ("{% set x = 'inf'|float|round('') %}{{ x }}", "folding+round"),
            ("{% set x = 'nan'|float|round('') %}{{ x }}{{ missing.a.b }}", "folding+undefined+round"),
        ]:
            self.assertLabel(template, ("c", label))
        for template in ["{{ 5[1:] is undefined }}", "{{ none[1:] }}", "{{ {'a': 1}[1:] }}", "{{ [1, 2]['a':] }}"]:
            self.assertLabel(template, ("b", "folding"))
        # The variable isn't a constant, so both engines refuse the slice.
        self.assertLabel("{{ x[1:] }}", ("d", None), {"x": 5})
        # The variable isn't a constant, so the filter raises the error.
        self.assertLabel("{{ x|round('') }}", ("c", "round"), {"x": 1.5})

    def test_large_integers(self):
        self.assertLabel("{{ x|int }}", ("b", "bigint"), {"x": 1e22})
        for template in ["{{ x + 1 }}", "{{ x * 2 }}", "{{ 2 ** 70 }}", "{{ [x, 1]|sum }}", "{{ 9223372036854775808 }}",
                         "{{ '99999999999999999999'|int(3) }}"]:
            self.assertLabel(template, ("b", "bigint"), {"x": 9223372036854775807})
        self.assertLabel("{{ x|filesizeformat }}", ("b", "bigint"), {"x": -1e22})
        self.assertLabel("{{ x }}{{ x|abs }}", ("a", "bigint"), {"x": 99999999999999999999})

    def test_errors_with_the_same_cause(self):
        for template in [
            "{% if (d|items)[0] %}{{ missing|tojson }}{% endif %}",
            "{% if (d|items)[0] %}{{ 'a'|truncate(0) }}{% endif %}",
            "{% if (d|items)[0] %}{{ 1() }}{% endif %}",
            "{% if (d|items)[0] %}{{ 1|first }}{% endif %}",
            "{% if (d|items)[0] %}{{ 1|length }}{% endif %}",
            "{% if (d|items)[0] %}{{ 'a'|sum }}{% endif %}",
            "{% if (d|items)[0] %}{{ 1 - missing }}{% endif %}",
            "{% if (d|items)[0] %}{{ [missing] < [1] }}{% endif %}",
            "{% if (d|items)[0] %}{{ missing[1:] }}{% endif %}",
            "{% if (d|items)[0] %}{{ [d]|map(attribute='b.c')|list }}{% endif %}",
            "{% if (d|items)[0] %}{{ 1 is eq(1, 2) }}{% endif %}",
            "{% if (d|items)[0] %}{{ '%d'|format('a') }}{% endif %}",
            "{% if (d|items)[0] %}{{ [1]|slice(0)|list }}{% endif %}",
        ]:
            self.assertLabel(template, ("b", "generator"), {"d": {"a": 1}})
        for mode in ("default", "transformers"):
            self.assertLabel("{% if ''|items %}{% elif ''[0]() %}{% endif %}", ("b", "undefined+items"), mode=mode)

    def test_every_error_of_swift_jinja(self):
        messages = []
        groups = [tuple(oracle.STANDIN_TYPES), tuple(oracle.STANDIN_TYPES + oracle.STANDIN_LENIENCIES)]
        for mode, templates in (("default", errors.TEMPLATES), ("transformers", errors.TRANSFORMERS_TEMPLATES)):
            for template in templates.strip().split("\n"):
                case = {"template": template, "context": errors.CONTEXT, "mode": mode, "options": {}}
                with self.subTest(template=template):
                    swift = self.engines.s.render(case)
                    self.assertFalse(swift["ok"], swift)
                    messages.append(errors.unescaped(swift["error"]))
                    results = [self.engines.j.render({**case, "standins": names}) for names in groups]
                    self.assertTrue(any(errors.same_cause(jinja.get("error", ""), swift["error"]) for jinja in results),
                                    (results, swift))
        # Each message in the Swift sources, whose interpolations can be any text.
        found = set()
        for path in (oracle.ROOT / "Sources" / "Jinja").glob("*.swift"):
            thrown, unknown = thrown_messages(path.read_text())
            self.assertEqual(unknown, [], f"thrown_messages in test_known.py can't read the errors in {path.name}")
            found |= thrown
        self.assertGreater(len(found), 100)
        for message in found - errors.WITHOUT_TEMPLATE:
            pattern = ".*".join(re.escape(errors.unescaped(part)) for part in re.split(INTERPOLATION, message))
            self.assertTrue(any(re.search(pattern, text, re.S) for text in messages),
                            f"No template in errors.py gives the error {message!r}. "
                            "Add a template to TEMPLATES, and a pair to SAME_ERRORS if Jinja2's message is different. "
                            "If no template can give the error, or Jinja2 renders the template, "
                            "add the message to WITHOUT_TEMPLATE.")

    def test_different_errors_have_different_causes(self):
        for jinja, swift in [
            ("TypeError: 'int' object is not iterable", "Cannot call non-function value"),
            ("TypeError: str.lower() takes no arguments (1 given)", "Cannot call non-function value"),
            ("TypeError: unsupported operand type(s) for +: 'int' and 'str'", "Integer overflow in 1 + 1"),
            ("TypeError: unsupported operand type(s) for /: 'int' and 'str'", "Division by zero"),
            ("UndefinedError: 'a' is undefined", "Cannot add values of different types (1 and 2)"),
            ("ZeroDivisionError: division by zero", "Integer overflow in 1 + 1"),
            ("KeyError: 'a'", ""),
            ("KeyError: slice(None, None, None)", "format is missing the key 'a'"),
            ("TypeError: '<' not supported between instances of 'dict' and 'dict'", "json.dumps cannot sort mixed key types"),
            ("TypeError: '<' not supported between instances of 'int' and 'NoneType'", "json.dumps cannot sort mixed key types"),
        ]:
            self.assertFalse(errors.same_cause(jinja, f'JinjaError: runtime("{swift}")'), (jinja, swift))
        self.assertTrue(errors.same_cause("TemplateError: a", 'TemplateException: TemplateException(message: Optional("a"))'))
        self.assertFalse(errors.same_cause("TemplateError: b", 'TemplateException: TemplateException(message: Optional("a"))'))

    def test_a_value_that_both_engines_refuse(self):
        # A stand-in must not accept more than swift-jinja does.
        for template in ["{{ missing.a[1:] }}", "{{ [d]|map(attribute='b.c')|list }}", "{{ [d]|sort(attribute='b.c') }}",
                         "{{ [1] ~ 0 + 1 }}"]:
            jr = self.engines.j.render({"template": template, "context": {"d": {"a": 1}},
                                        "standins": ["undefined", "str-add"]})
            self.assertFalse(jr["ok"], (template, jr))

    def test_the_limit_of_a_repeated_value(self):
        self.assertLabel("{{ ([1] * 9999999)|length }}", ("b", "limit"))
        self.assertLabel("{{ ('a' * 300000000)|length }}", ("b", "limit"))

    def test_fractions(self):
        context = {"s": "http://a.com"}
        self.assertLabel("{{ s|urlize(50.5) }}", ("b", "fraction"), context)
        self.assertLabel("{{ s|truncate(end=1.5) }}", ("c", "filter-argument"), context)
        self.assertLabel("{{ s|urlize(rel=1.5) }}", ("c", "filter-argument"), context)
        # Both engines refuse to cut a string at a fraction.
        self.assertLabel("{{ s|truncate(5.5) }}{{ s|urlize(5.5) }}", ("d", None), context)

    def test_a_label_does_not_depend_on_an_earlier_case(self):
        case = {"template": "{{ s|random }}{{ missing|xmlattr }}", "context": {"s": "a" * 9}, "mode": "default", "options": {}}
        self.assertEqual([self.engines.labeled(case)[3] for _ in range(3)], ["filter-value"] * 3)
        case = {**case, "template": "{{ s|random }}", "context": {"s": [*range(1000)]}}
        self.assertEqual(len({self.engines.j.render(case)["output"] for _ in range(5)}), 1)

    def test_a_search_that_stops_has_its_own_category(self):
        case = {"template": "{{ (1,) }}", "context": {}, "mode": "default", "options": {}}
        with unittest.mock.patch.object(fuzz, "SEARCH_RENDERS", 3):
            self.assertEqual(self.engines.labeled(case)[3], known.UNFINISHED)
        # A search without an answer ends before the limit.
        jr = self.engines.j.render(case)
        wrong = {"ok": True, "output": "wrong"}
        self.assertIsNone(self.engines.with_label(case, jr, wrong, "a")[3])

    def test_some_stand_ins_explain_a_case_that_all_of_them_do_not(self):
        for template, label in [
            ("{{ (1,) }}{{ [1] is sameas [true] }}", "tuple"),
            ("{{ (1,) is sameas [1] }}", "tuple+identity"),
            ("{{ [1, [2]] is sameas [1, [2]] }}", "identity"),
        ]:
            self.assertLabel(template, ("a", label))
        for template in ["{{ [1] is sameas [true] }}", "{{ {'a': 1} is sameas {'a': 1.0} }}"]:
            self.assertLabel(template, ("match", None))

    def assertFault(self, template, wrong, right=None, context=None):
        """Check that a wrong result of swift-jinja has no label, and that the right one has the label `right`.

        A string is an output, and an exception holds the message of an error.
        """
        case = {"template": template, "context": context or {}, "mode": "default", "options": {}}
        with self.subTest(template=template):
            jr = self.engines.j.render(case)
            sr = ({"ok": True, "output": wrong} if isinstance(wrong, str)
                  else {"ok": False, "error": f'JinjaError: runtime("{wrong}")'})
            cls = oracle.classify(jr, sr)
            self.assertIn(cls, ("a", "b", "c"))
            self.assertIsNone(self.engines.with_label(case, jr, sr, cls)[3])
            self.assertEqual(self.engines.labeled(case)[3], right)

    def test_a_wrong_result_beside_a_known_difference_is_unlabeled(self):
        error = RuntimeError
        for template, wrong, right in [
            # A wrong output before the error that Jinja2 raises.
            ("{{ 1 / 2 }}{{ missing|xmlattr }}", "0.0", "filter-value"),
            ("{{ 1 / 2 }}{{ 1|list }}", "0.0[]", "filter-value"),
            ("{{ (1,) }}{{ 1 / 2 }}{{ 1|list }}", "[1]0.0[]", "tuple+filter-value"),
            ("{% if (d|items)[0] %}{{ 1 / 2 }}{{ 1|list }}{% endif %}", "0.0[]", "generator+filter-value"),
            # A wrong output after it.
            ("{{ 1|list }}{{ 'cat'|upper }}", "[]CAT!", "filter-value"),
            ("{{ 'cat'|upper }}{{ 1|list }}", "CAT![]", "filter-value"),
            ("{{ missing|dictsort }}{{ 1 / 2 }}", "[]0.0", "filter-value"),
            ("{% set missing.a = 1 %}{{ 1 / 2 }}", "0.0", "ns-attr"),
            ("{% macro m() %}{{ 1 / 2 }}{% endmacro %}{% call m() %}{% endcall %}", "0.0", "unused-caller"),
            ("{{ missing is odd }}{{ 1 / 2 }}", "False0.0", "test"),
            # A wrong error, where Jinja2 also fails with a stand-in.
            ("{{ 1 / 0.5 }}{{ 5[1:] }}", error("Division by zero"), "folding"),
            ("{{ 1 + 1 }}", error("Integer overflow in 1 + 1"), None),
            ("{{ 1 - 1 }}", error("Cannot subtract non-numeric values (1 and 1)"), None),
            ("{% if (d|items)[0] %}{{ 1 - missing }}{% endif %}", error("Cannot subtract non-numeric values (1 and 2)"), "generator"),
            ("{% if (d|items)[0] %}{{ 1|first }}{% endif %}", error("Cannot call non-function value"), "generator"),
            ("{{ [1] * 2 }}", error("Repeating a value 2 times exceeds the limit"), None),
            ("{{ {1: 2} }}", error("Object key can't be an array"), None),
            ("{{ {(1, 2): 1}|length }}", error("Unknown filter: length"), "key-tuple"),
            ("{{ 1 + 1 }}{{ 9223372036854775807 + 1 }}", error("Unexpected value"), "bigint"),
            # A wrong output that a stand-in must not give.
            ("{{ [1] is sameas [true] }}", "True", None),
            ("{{ 1 is sameas(1, false) }}", "True", None),
            ("{{ 1 is sameas(true, false) }}", "False", None),
            ("{{ {'a': 1} is sameas {'a': true} }}", "True", None),
            ("{{ (1, 2) }}{{ 1 / 2 }}", "[1, 2]0.0", "tuple"),
            ("{{ missing.a }}{{ 1 / 2 }}", "0.0", "undefined"),
            ("{% if 1 if 0 %}a{% endif %}{{ 1 / 2 }}", "0.0", "condexpr-in-tag"),
            ("{% if false %}{% break %}{% endif %}{{ 1 / 2 }}", "0.0", "loopctl-outside"),
            ("{{ 1 is sameas(1, other=0) }}", "False", "test-keywords"),
        ]:
            self.assertFault(template, wrong, right, {"d": {"a": 1}})

    def test_fixed_differences_agree(self):
        for template in [
            "{{ {'a': 1, 'b': 2} == {'b': 2, 'a': 1} }}",
            "{% for i in [1] if x %}{{ i }}{% endfor %}{% set x = 1 %}",
            "{{ '{:>5}|{:.2f}'.format(1, 2.5) }}{{ '%05d'|format(3) }}",
            "{{ 'it is'|title }}{{ 'a-b c'|wordcount }}{{ 'ab'|sort }}{{ {'a': 1}|pprint }}",
            "{{ namespace(b=1, a=2) }}{{ dict(b=1, a=2) }}",
            "{%+ if true +%}\n a{% endif %}\r\n",
            "{{ x|round(1, 'ceil') }}{{ 2.5|round(none) }}{{ '3'|filesizeformat }}{{ '%s' % x }}",
        ]:
            self.assertLabel(template, ("match", None), {"x": 5})


if __name__ == "__main__":
    unittest.main()
