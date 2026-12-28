"""Checks for the fuzzer's labels.

Most of these render each template with Jinja2 and swift-jinja, so build jinja-render first:
  swift build -c release --package-path Tools/conformance/jinja-render
  uv run Tools/conformance/test_known.py
"""

import unittest

import fuzz
import known
import oracle


class LabelTests(unittest.TestCase):
    """Labels of recorded results."""

    def label(self, cls, jinja, swift):
        return known.label({}, jinja, swift, cls)

    def test_an_output_without_standins_is_unlabeled(self):
        self.assertIsNone(self.label("a", {"ok": True, "output": "(1, 2)"}, {"ok": True, "output": "[1, 2]"}))

    def test_an_unknown_error_is_unlabeled(self):
        self.assertIsNone(self.label("b", {"ok": True, "output": ""},
                                     {"ok": False, "error": 'JinjaError: runtime("Unrelated failure")'}))
        self.assertIsNone(self.label("c", {"ok": False, "error": "KeyError: 'a'", "relaxed_error": "KeyError: 'a'"},
                                     {"ok": True, "output": ""}))

    def test_a_lenient_template_with_another_result_is_unlabeled(self):
        # Jinja2 renders the template with every stand-in, but its output still differs.
        self.assertIsNone(self.label("c", {"ok": False, "error": "UndefinedError: 'a' is undefined"},
                                     {"ok": True, "output": "1"}))

    def test_crashes_and_timeouts(self):
        for cls in ("crash", "timeout"):
            self.assertEqual(self.label(cls, {"ok": True, "output": ""}, {"ok": False, "error": ""}), cls)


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
            ("{% if (d|items)[0] %}{{ 1|list }}{% endif %}", "branch+filter-value"),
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
        self.assertLabel("{% if not []|map('upper') %}{{ 1.a.b() }}{% endif %}", ("b", "generator"))

    def test_lenient_templates(self):
        for template, label in [
            ("{{ missing.a.b }}", "undefined"),
            ("{{ [].a|int(3) }}", "undefined"),
            ("{{ 'a' + 1 }}", "str-add"),
            ("{{ 1 in 'a1' }}", "in"),
            ("{{ [1] in {} }}", "in"),
            ("{{ 1 in 'a' == false }}", "in"),
            ("{{ 1|items|list }}", "items"),
            ("{% set x = {} %}{% set x.a = 1 %}", "ns-attr"),
            ("{% if false %}{% break %}{% endif %}", "loopctl-outside"),
            ("{% if 1 if 2 %}{% endif %}", "condexpr-in-tag"),
            ("{{ missing|int }}", "undefined"),
            ("{{ missing|xmlattr }}", "undefined-use"),
            ("{{ 1 is gt 'a' }}", "test"),
            ("{{ [] is even }}", "test"),
            ("{{ 'a%C' is odd }}", "test"),
            ("{{ [{}]|unique|list }}", "unique"),
            ("{{ 1|list }}", "filter-value"),
            ("{{ 1|xmlattr }}", "filter-value"),
            ("{{ 1.5|round('ceil') }}", "round"),
            ("{% macro m() %}{% endmacro %}{% call m() %}{% endcall %}", "unused-caller"),
        ]:
            self.assertLabel(template, ("c", label))

    def test_constant_folding(self):
        for template, label in [
            ("{% set x = 'inf'|float %}{{ x }}", "folding"),
            ("{% if 'nan'|float %}{% endif %}", "folding"),
        ]:
            self.assertLabel(template, ("c", label))
        for template in ["{{ 5[1:] is undefined }}", "{{ none[1:] }}", "{{ {'a': 1}[1:] }}", "{{ [1, 2]['a':] }}"]:
            self.assertLabel(template, ("b", "folding"))
        # The variable isn't a constant, so both engines refuse the slice.
        self.assertLabel("{{ x[1:] }}", ("d", None), {"x": 5})

    def test_large_integers(self):
        self.assertLabel("{{ x|int }}", ("b", "bigint"), {"x": 1e22})
        self.assertLabel("{{ x + 1 }}", ("b", "bigint"), {"x": 9223372036854775807})

    def test_other_differences_beside_a_known_one_are_unlabeled(self):
        # random never gives the same result in both engines for a string this long.
        long = "|".join(str(i) for i in range(5000))
        for template in ["{{ (1, 2) }}{{ s.split('|')|random }}", "{{ missing.a }}{{ s.split('|')|random }}"]:
            case = {"template": template, "context": {"s": long}, "mode": "default", "options": {}}
            with self.subTest(template=template):
                self.assertIsNone(self.engines.labeled(case)[3])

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
