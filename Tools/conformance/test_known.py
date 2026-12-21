"""Focused checks for known-difference classification."""

import unittest

import known


class FixedDifferenceTests(unittest.TestCase):
    def label(self, template, jinja, swift, context=None, cls="a"):
        case = {"template": template, "context": context or {}, "mode": "default", "options": {}}
        return known.label(case, {"ok": True, "output": jinja},
                           {"ok": True, "output": swift} if cls == "a"
                           else {"ok": False, "error": swift}, cls)

    def matches(self, key, template, jinja, swift, context=None):
        """Whether one rule matches a class "a" case, whichever rule comes first."""
        case = {"template": template, "context": context or {}, "mode": "default", "options": {}}
        rule = next(fn for k, _desc, _origin, fn in known.RULES if k == key)
        return rule(case, {"ok": True, "output": jinja}, {"ok": True, "output": swift}, "a")

    def test_dictionary_list_regression_is_unlabeled(self):
        self.assertIsNone(self.label("{{ {'a': 10}|list }}", "['a']", "[10]"))
        self.assertIsNone(self.label("{{ {'a': 10}|list }}", "['a']",
                                    'JinjaError: runtime("Unrelated failure")', cls="b"))

    def test_sort_of_equal_missing_values_is_unlabeled(self):
        error = 'JinjaError: runtime("Cannot compare values of different types ( and )")'
        self.assertIsNone(self.label("{{ {'a': 1, 'b': 2}|list|sort(attribute='k') }}",
                                     "['a', 'b']", error, cls="b"))
        self.assertIsNone(self.label("{{ [missing, missing]|sort }}",
                                     "[Undefined, Undefined]", error, cls="b"))
        self.assertIsNone(self.label("{{ [none, none]|sort }}", "[None, None]",
                                     'JinjaError: runtime("Cannot compare values of different types (None and None)")',
                                     cls="b"))

    def test_other_fixed_differences_are_unlabeled(self):
        self.assertIsNone(self.label("{{ true|int }}", "1", "0"))
        self.assertIsNone(self.label("{{ true|float }}", "1.0", "0.0"))
        self.assertIsNone(self.label("{{ (1 > 0) is number }}", "True", "False"))
        self.assertIsNone(self.label("{{ 0 == false }}", "True", "False"))
        self.assertIsNone(self.label("{{ 1|filesizeformat }}", "1 Byte", "1 Bytes"))
        self.assertIsNone(self.label("{{ 1 < 2 == true }}", "False", "True"))
        self.assertIsNone(self.label("{{ missing is sequence }}", "True", "False"))
        self.assertIsNone(self.label("{{ 2 in ['a', 2] }}", "True",
                                    'JinjaError: runtime("Cannot compare values of different types (a and 2)")', cls="b"))
        self.assertIsNone(self.label("{{ 5|striptags }}", "5", ""))
        self.assertIsNone(self.label("{{ 5|e }}", "5", ""))
        self.assertIsNone(self.label("{{ [5]|e|length }}", "3", "0"))
        self.assertIsNone(self.label("{{ 2.5|round }}", "2.0", "3.0"))
        self.assertIsNone(self.label("{{ 3|round }}", "3", "3.0"))
        self.assertFalse(self.matches("str-filter-coercion", "{{ [1]|truncate }}", "[1]", ""))

    def test_flag_length_after_a_rule_trigger_is_unlabeled(self):
        # Only the flag's length differs: Jinja2 counts two code points, swift-jinja one character.
        # Each prefix looks like the cause of another rule, but the outputs show that it isn't.
        for prefix, jinja, swift in [
            ("range ", "range ", "range "),
            ("<LoopContext 1/1>", "<LoopContext 1/1>", "<LoopContext 1/1>"),
            ("{% if 1 == range(2) %}A{% endif %}", "", ""),
            ("{{ ('a'|e + 'b')|length }}", "2", "2"),
            ("{% for i in [1] %}v{% endfor %}{% set v=1 %}", "v", "v"),
        ]:
            template = prefix + "{{ '\U0001F1FA\U0001F1F8'|length }}"
            with self.subTest(template=template):
                self.assertIsNone(self.label(template, jinja + "2", swift + "1", {"v": 0}))

    def test_loop_body_assignment_scope_is_fixed(self):
        self.assertIsNone(self.label("{% for i in [1, 2] %}{% set x = x ~ i %}{{ x }}{% endfor %}",
                                     "a1a2", "a1a12", {"x": "a"}))
        self.assertIsNone(self.label("{% for m5 in messages %}{{ f1 }}{% set f1 = 1 %}{% endfor %}",
                                     "", "1", {"messages": [{}, {}]}))

    def test_undefined_membership_operator_is_fixed(self):
        error = 'JinjaError: runtime("Cannot compare values of different types (1 and )")'
        self.assertIsNone(self.label("{{ missing in [1] }}", "False", error, cls="b"))
        self.assertEqual(self.label("{{ missing is in([1]) }}", "False", error, cls="b"),
                         "in-undefined")

    def test_namespace_regressions_are_unlabeled(self):
        for expression, jinja, swift in [
            ("n is sequence", "False", "True"),
            ("n is mapping", "False", "True"),
            ("n is iterable", "False", "True"),
            ("n is not iterable", "True", "False"),
            ("n.items is callable", "False", "True"),
            ("n.items is not callable", "True", "False"),
            ("n.items", "[]", "[Function]"),
        ]:
            expression = expression.replace("n.", "namespace(items=[]).").replace("n is", "namespace(items=[]) is")
            template = "{{ " + expression + " }}"
            with self.subTest(expression=expression):
                self.assertIsNone(self.label(template, jinja, swift))

    def test_undefined_iterability_is_fixed(self):
        self.assertIsNone(self.label("{{ missing is iterable }}", "True", "False"))
        self.assertIsNone(self.label("{{ missing is not iterable }}", "False", "True"))
        self.assertIsNone(self.label("{{ d.missing is iterable }}", "True", "False"))
        self.assertIsNone(self.label("{{ missing is callable }}", "False", "True"))

    def test_generator_subscripts_are_labeled(self):
        self.assertEqual(self.label("{{ (l1|slice(1))[0] }}", "", "[]", {"l1": []}),
                         "iterator-subscript")
        self.assertEqual(self.label("{{ (l1|batch(1))[0] }}", "", "[1]", {"l1": [1, 2]}),
                         "iterator-subscript")
        self.assertEqual(self.label("{{ (d|items)[0] }}", "", "('a', 1)", {"d": {"a": 1}}),
                         "iterator-subscript")
        error = 'JinjaError: runtime("Cannot call non-function value")'
        for template in [
            "a b{% if ({\"Alpha\": tools}|items)[0] %}{% set ns1 = namespace(items=[][0].keys()|list) -%}{%- endif %} \n",
            "{% if false %}{% elif not (d1|items)[1] %}{% else %}{{ m2(1, 2) }}{%- endif %}",
            "{%- if (l1|slice(2))[0] %}{{ [][0].keys() }}{% endif %}",
        ]:
            with self.subTest(template=template):
                self.assertEqual(self.label(template, "", error, cls="b"), "iterator-subscript")

    def test_other_slice_and_batch_differences_are_unlabeled(self):
        self.assertIsNone(self.label("{{ [1, 2, 3]|slice(2)|list }}", "[[1, 2], [3]]", "[[1, 2, 3]]"))
        self.assertIsNone(self.label("{{ [1, 2, 3]|batch(2)|list }}", "[[1, 2], [3]]", "[[1], [2], [3]]"))
        self.assertIsNone(self.label("{{ (l1|slice(1)|list)[0] }}", "[]", "", {"l1": []}))
        error = 'JinjaError: runtime("Cannot call non-function value")'
        self.assertIsNone(self.label("{{ (l1|slice(1))[0] }}{{ [][0].keys() }}", "", error, cls="b"))

    def test_plus_on_markup_is_labeled(self):
        for template, jinja, swift in [
            ('{{ ((eos_token ~ "x").lower() + bos_token|escape) }}',
             "&lt;/s&gt;x&lt;|begin_of_text|&gt;", "</s>x&lt;|begin_of_text|&gt;"),
            ('{{ "a<" + "b"|escape }}', "a&lt;b", "a<b"),
            ('{{ "b"|escape + "a<" }}', "ba&lt;", "ba<"),
            ('{{ ("b"|e).lower() + "<" }}', "b&lt;", "b<"),
            ('{% set y = "b"|e %}{{ "<" + y }}', "&lt;b", "<b"),
            ('{{ "<"|safe + "<" }}', "<&lt;", "<<"),
            ('{{ "&lt;"|safe + "&lt;" }}', "&lt;&amp;lt;", "&lt;&lt;"),
            ("{{ ('<'|e + '</s>').title() }}", "&Lt;&Lt;/S&Gt;", "&Lt;</S>"),
            ("{% for c in (''|tojson + '<') %}{{ c }},{% endfor %}", '",",&,l,t,;,', '",",<,'),
            ("{% for c in tools|tojson + s.rstrip('ab') %}a{% endfor %}", "aaaaa", "aaa"),
            ("{{ ('<'|e + '<')|length }}", "8", "5"),
            ("{{ ('<' + y|e)[2] }}", "t", ""),
        ]:
            with self.subTest(template=template):
                self.assertTrue(self.matches("markup-concat", template, jinja, swift))

    def test_escaped_markup_is_labeled(self):
        for template, jinja, swift in [
            ("{{ ''|tojson|e }}", '""', "&#34;&#34;"),
            ("{{ l1|tojson(indent=2)|escape }}", '["a"]', "[&#34;a&#34;]"),
            ("{{ (s1|tojson)[:2]|e }}", '"a', "&#34;a"),
            ("{{ '<'|e|e }}", "&lt;", "&amp;lt;"),
            ("{{ '<'|forceescape|e }}", "&lt;", "&amp;lt;"),
            ("{{ '<' | e | e }}", "&lt;", "&amp;lt;"),
            ("{{ ('<'|e).strip()|e }}", "&lt;", "&amp;lt;"),
            ("{{ ('<'|e|upper).split(x)[0]|e }}", "&LT;", "&amp;LT;"),
            ("{% set y = x ~ ('<'|e)|e %}{{ y }}", "&lt;", "&amp;lt;"),
        ]:
            with self.subTest(template=template):
                self.assertEqual(self.label(template, jinja, swift), "markup-escape")

    def test_other_escaping_differences_are_unlabeled(self):
        for template, jinja, swift in [
            ("{{ ''|tojson }}", '""', "&#34;&#34;"),
            ("{{ ''|tojson|forceescape }}", '""', "&#34;&#34;"),
            ("{{ 1|tojson }}{{ '\"'|e }}", '1"', "1&#34;"),
            ("{{ '|tojson' }}{{ '\"'|e }}", '|tojson"', "|tojson&#34;"),
            ("{{ ''|tojson|e }}", '""', "&#34;a&#34;"),
            ("{{ '<'|e|e }}", "&amp;lt;", "&lt;"),
            # The outer escape takes a string that isn't the first filter's result.
            ("{{ ('<' if '\U0001F1FA\U0001F1F8'|e|length == 2 else '&lt;')|e }}", "&lt;", "&amp;lt;"),
            ("{{ l1['\U0001F1FA\U0001F1F8'|e|length]|e }}", "&lt;", "&amp;lt;"),
            ("{{ f('a'|e)|e }}", "&lt;", "&amp;lt;"),
            ("{{ (x ~ 'a'|e)|e }}", "&lt;", "&amp;lt;"),
            ("{{ ('a'|e|length)|e ~ y }}", "1&lt;", "1&amp;lt;"),
            ("{{ 'a'|e ~ y|e }}", "a&lt;", "a&amp;lt;"),
            ("{{ 'a'|e|striptags|e }}", "&lt;", "&amp;lt;"),
        ]:
            with self.subTest(template=template):
                self.assertIsNone(self.label(template, jinja, swift))
        case = {"template": "{{ ''|tojson|e }}", "context": {}, "mode": "transformers", "options": {}}
        self.assertIsNone(known.label(case, {"ok": True, "output": '""'},
                                      {"ok": True, "output": "&#34;&#34;"}, "a"))

    def test_tojson_sum_in_transformers_mode_is_unlabeled(self):
        case = {"template": "{% for c in (''|tojson + '<') %}{{ c }},{% endfor %}",
                "context": {}, "mode": "transformers", "options": {}}
        self.assertIsNone(known.label(case, {"ok": True, "output": '",",&,l,t,;,'},
                                      {"ok": True, "output": '",",<,'}, "a"))

    def test_other_escape_differences_are_unlabeled(self):
        for template, jinja, swift in [
            ("{{ s|escape }}|{{ t }}", "&lt;|&lt;", "&lt;|<"),
            ("a + b {{ s|escape }}|{{ t }}", "a + b &lt;|&lt;", "a + b &lt;|<"),
            ('{{ "<"|e + "a" }}', "&lt;a", "&lt;b"),
            ('{{ "<" + "b" }}|{{ s }}', "<b|&lt;", "<b|<"),
            ("{{ ('<'|e).title() }}", "&Lt;", "&LT;"),
            ("{{ ('a'|e + 'b')|length }}{{ x }}", "2a", "2b"),
            ("{{ ('b' + 'a'|e)|length }}{{ x }}", "2a", "2b"),
            ("(a|e + '<')|length {{ x }}", "(a|e + '<')|length a", "(a|e + '<')|length b"),
            ("{% for c in s|e %}{{ c }}{% endfor %}{{ a + b }}", "xx", "x"),
            ("{{ (s|e)|length }}{{ a + b }}", "4", "1"),
        ]:
            with self.subTest(template=template):
                self.assertFalse(self.matches("markup-concat", template, jinja, swift))
                self.assertIsNone(self.label(template, jinja, swift))

    def test_counted_tuple_strings_are_labeled(self):
        context = {"s1": "True", "n2": 10}
        self.assertEqual(self.label("{{ (s1 ~ (n2,))|count }}", "9", "8", context), "tuple-repr")
        self.assertEqual(self.label("{{ ((1,)|string ~ (2,)|string)|length }}", "8", "6"), "tuple-repr")

    def test_range_values_are_labeled(self):
        for template, jinja, swift in [
            ("{{ range(-2)|string|upper }}x", "RANGE(0, -2)x", "[]x"),
            ("{{ range(3)|string|title }}", "Range(0, 3)", "[0, 1, 2]"),
            ("{% set l1 = d1|dictsort|sort %}{{ l1 != range(-2) }}", "True", "False"),
            ("{{ range(2) == [0, 1] }}", "False", "True"),
            ("{{ [0, 1] != range(2) }}", "True", "False"),
        ]:
            with self.subTest(template=template):
                self.assertEqual(self.label(template, jinja, swift, {"d1": {}}), "tuple-repr")

    def test_range_string_lengths_are_labeled(self):
        for template, jinja, swift in [
            ("{% for ch1 in '{}'.format(range(0)) %}{{ 1 }}{% endfor %}", "1" * 11, "11"),
            ("{{ range(0)|string|count }}", "11", "2"),
            ("{{ (range(2) ~ '')|length }}", "11", "6"),
            ("{% for c in range(1, 3)|string %}ab{% endfor %}", "ab" * 11, "ab" * 6),
        ]:
            with self.subTest(template=template):
                self.assertEqual(self.label(template, jinja, swift), "tuple-repr")

    def test_other_range_string_length_differences_are_unlabeled(self):
        for template, jinja, swift in [
            ("{{ range(0)|string|count }}", "11", "3"),
            ("{{ range(0)|count }}{{ x|string }}", "11", "2"),
            ("{% for c in range(0)|string %}1{% endfor %}", "1" * 11, "1"),
            ("{% for c in range(0)|string %}1{% endfor %}x", "1" * 11 + "x", "11y"),
            ("{{ range(0, 3, 0)|string|count }}", "11", "2"),
        ]:
            with self.subTest(template=template):
                self.assertIsNone(self.label(template, jinja, swift))

    def test_other_range_differences_are_unlabeled(self):
        for template, jinja, swift in [
            ("{{ range(3)|join }}", "012", "01"),
            ("{{ x == y }}{{ range(2)|list }}", "True[0, 1]", "False[0, 1]"),
            ("{{ 'range(0, 3)'|upper }}", "RANGE(0, 3)", "x"),
            ("{{ x.range(1) == 1 }}", "True", "False"),
            ("{{ 1 == range(2) }}{{ x }}", "Falsea", "Falseb"),
            ("{{ range(2) != 'a' }}{{ x }}", "Truea", "Trueb"),
            ("x == range(2) {{ x }}", "x == range(2) a", "x == range(2) b"),
        ]:
            with self.subTest(template=template):
                self.assertIsNone(self.label(template, jinja, swift))

    def test_printed_loop_is_labeled(self):
        self.assertEqual(self.label("{% for ch2 in 'a' %}{{ loop }}{% endfor %}", "<LoopContext 1/1>",
                                    "{'index': 1, 'index0': 0, 'first': True}"), "loop-repr")
        self.assertIsNone(self.label("{% for ch2 in 'ab' %}{{ loop.index }}{% endfor %}", "12", "11"))
        self.assertIsNone(self.label("{% for ch2 in 'a' %}{{ loop }}{% endfor %}{{ x }}", "<LoopContext 1/1>a",
                                     "{'index': 1, 'index0': 0, 'first': True}b"))

    def test_case_changed_markup_repr_is_labeled(self):
        for template, jinja, swift in [
            ("{% filter lower %}{{ ['a']|map('tojson')|list }}{% endfilter %}",
             "[markup('\"a\"')]", "['\"a\"']"),
            ("{{ (['a']|map('tojson')|list)|upper }}", "[MARKUP('\"A\"')]", "['\"A\"']"),
        ]:
            with self.subTest(template=template):
                self.assertEqual(self.label(template, jinja, swift), "markup-repr")

    def test_other_case_changed_markup_differences_are_unlabeled(self):
        for template, jinja, swift in [
            ("{% filter lower %}{{ ['a']|map('tojson')|list }}{{ x }}{% endfilter %}",
             "[markup('\"a\"')]a", "['\"a\"']b"),
            ("{{ 'markup(\"a\")'|lower }}{{ x }}", "markup(\"a\")a", "markup(\"a\")b"),
        ]:
            with self.subTest(template=template):
                self.assertIsNone(self.label(template, jinja, swift))

    def test_other_counted_differences_are_unlabeled(self):
        context = {"s1": "True", "n2": 10}
        self.assertIsNone(self.label("{{ (s1 ~ (n2,))|count }}", "9", "7", context))
        self.assertIsNone(self.label("{{ (s1 ~ (n2,))|count }}", "8", "9", context))
        self.assertIsNone(self.label("{{ (s1 ~ (n2, 1))|count }}", "11", "10", context))
        self.assertIsNone(self.label("{{ (s1 ~ n2)|count }}", "6", "5", context))
        self.assertIsNone(self.label("{{ [(n2,)]|count }}", "2", "1", context))

    def test_whitespace_split_is_fixed(self):
        self.assertIsNone(self.label("{{ s.split() }}", "['a', 'b']", "['a\\u3000b']",
                                     context={"s": "a\u3000b"}))
        self.assertIsNone(self.label("{{ s.split()[1] }}", "b",
                                     'JinjaError: runtime("Index out of range")',
                                     context={"s": "a\nb"}, cls="b"))

    def test_namespace_order_is_labeled(self):
        self.assertEqual(self.label("{% set ns1 = namespace(n=n1, found=false) %}{{ ns1 }}{{ l1 }}",
                                    "<Namespace {'n': 2, 'found': False}>[]",
                                    "<Namespace {'found': False, 'n': 2}>[]", {"n1": 2, "l1": []}),
                         "namespace-order")
        self.assertEqual(self.label("{{ [namespace(b={'y': 1}, a=2)] }}",
                                    "[<Namespace {'b': {'y': 1}, 'a': 2}>]",
                                    "[<Namespace {'a': 2, 'b': {'y': 1}}>]"),
                         "namespace-order")
        self.assertEqual(self.label("{{ namespace(b='x, y', a=1) }}",
                                    "<Namespace {'b': 'x, y', 'a': 1}>",
                                    "<Namespace {'a': 1, 'b': 'x, y'}>"),
                         "namespace-order")

    def test_other_namespace_differences_are_unlabeled(self):
        for template, jinja, swift in [
            ("{{ namespace(b=2, a=3) }}", "<Namespace {'b': 2, 'a': 3}>", "<Namespace {'a': 3, 'b': 1}>"),
            ("{{ namespace({'z': 1}, a=3) }}", "<Namespace {'z': 1, 'a': 3}>", "<Namespace {'a': 3}>"),
            ("{{ namespace(a=1) }}{{ x }}", "<Namespace {'a': 1}>ab", "<Namespace {'a': 1}>ba"),
            ("{{ namespace(a='\U0001F1FA\U0001F1F8'|reverse) }}",
             "<Namespace {'a': '\U0001F1F8\U0001F1FA'}>", "<Namespace {'a': '\U0001F1FA\U0001F1F8'}>"),
            ("{{ namespace(b=1, a=2) }}", "<Namespace {'b': 1, 'a': 2}>", "<Namespace {'a': 1, 'b': 2}>"),
        ]:
            with self.subTest(template=template):
                self.assertIsNone(self.label(template, jinja, swift))

    def test_global_function_strings_are_labeled(self):
        for template, jinja, swift in [
            ("{% set v3 = range %}{{ v3|string|count }}", "36", "10"),
            ("{% set blk2 %}{{ range }}{% endset %}{{ blk2.lstrip().replace('', 'a') }}",
             "a<afauanacataiaoana asaaafaea_araaanagaea aaata a0axa1a0a3a8abaca5a4a0a>a",
             "a[aFauanacataiaoana]a"),
            ("{{ (namespace ~ 'x')|length }}", "39", "11"),
        ]:
            with self.subTest(template=template):
                self.assertEqual(self.label(template, jinja, swift), "callable-str")

    def test_called_global_functions_are_unlabeled(self):
        for template, jinja, swift in [
            ("{{ range(3)|list }}", "[0, 1, 2]", "[0, 1]"),
            ("{{ namespace(a=1).a }}", "1", "2"),
            ("{{ 'range'|length }}{{ x.range }}", "5a", "5b"),
            ("{% for range in [1] %}{{ range }}{% endfor %}", "1", "2"),
            ("{% macro m(dict) %}{{ dict }}{% endmacro %}{{ m(1) }}", "1", "2"),
            ("range {{ x }}", "range a", "range b"),
            ("{{ 'namespace' }}{{ x }}", "namespacea", "namespaceb"),
        ]:
            with self.subTest(template=template):
                self.assertIsNone(self.label(template, jinja, swift))

    def test_name_set_after_a_block_that_reads_it_is_labeled(self):
        context = {"f1": 0.5}
        self.assertEqual(self.label("{% for x1 in 'a' %}{{ f1 }}{% endfor %}{% set f1 = '' %}",
                                    "", "0.5", context), "late-set-scope")
        self.assertEqual(self.label("{% macro m() %}{{ f1 }}{% endmacro %}{{ m() }}{% set f1 = 1 %}",
                                    "", "0.5", context), "late-set-scope")
        for template in [
            "{% filter lower %}{{ f1 }}{% endfilter %}{% set f1 = '' %}",
            "{% generation %}{{ f1 }}{% endgeneration %}{% set f1 = '' %}",
            "{% call m() %}{{ f1 }}{% endcall %}{% set f1 = '' %}",
            "{% set b %}{{ f1 }}{% endset %}{{ b }}{% set f1 = '' %}",
        ]:
            with self.subTest(template=template):
                self.assertEqual(self.label(template, "", "0.5", context), "late-set-scope")

    def test_late_set_without_a_context_value_is_unlabeled(self):
        self.assertIsNone(self.label("{% for x1 in 'a' %}{{ f2 }}{% endfor %}{% set f2 = '' %}",
                                     "", "0.5", {"f1": 0.5}))

    def test_other_set_scope_differences_are_unlabeled(self):
        context = {"f1": 0.5}
        for template in [
            "{% set f1 = 2 %}{% for x1 in 'a' %}{{ f1 }}{% endfor %}{% set f1 = 1 %}",
            "{% if true %}{{ f1 }}{% endif %}{% set f1 = '' %}",
            "{% for x1 in 'a' %}{{ ns.f1 }}{{ 'f1' }}{% endfor %}{% set f1 = '' %}",
            "{% for x1 in 'a' %}{{ f1 }}{% endfor %}{% set f2 = '' %}",
            "{% generation %}{{ f1 }}{% set f1 = '' %}{% endgeneration %}",
            "{% set b = 1 %}{{ f1 }}{% set f1 %}x{% endset %}",
            "{% set b = f1 %}{% set c %}x{% endset %}{% set f1 = '' %}",
            "{% for x1 in 'a' %}f1{% endfor %}{% set f1 = '' %}",
            "{% for x1 in 'a' %}{{ 'f1' }}{% endfor %}{% set f1 = '' %}",
        ]:
            with self.subTest(template=template):
                self.assertIsNone(self.label(template, "", "0.5", context))

    def test_non_namespace_assignment_remains_labeled(self):
        case = {"template": "{% set x = {} %}{% set x.a = 1 %}{{ x.a }}",
                "context": {}, "mode": "default", "options": {}}
        jinja = {"ok": False, "error": "TemplateRuntimeError: cannot assign attribute on non-namespace object"}
        self.assertEqual(known.label(case, jinja, {"ok": True, "output": "1"}, "c"),
                         "ns-attr")

    def test_in_test_difference_remains_labeled(self):
        self.assertEqual(self.label("{{ 2 is in(['a', 2]) }}", "True",
                                    'JinjaError: runtime("Cannot compare values of different types (a and 2)")', cls="b"),
                         "in-mixed-types")


if __name__ == "__main__":
    unittest.main()
