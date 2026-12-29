"""Jinja2 with stand-ins for the Python types that swift-jinja doesn't have.

swift-jinja represents a tuple, a range, and a dictionary view as an array,
Markup as a string, and the result of a lazy filter as an array that it computes at once.
An output that differs only because of such a type is an accepted difference.
To find out whether that is the cause of a difference, instead of guessing from the template,
fuzz.py renders the case again with these stand-ins in Jinja2:
if the result then agrees with swift-jinja, the replaced types are the cause.

Each stand-in has a name, so that a case can be rendered with only some of them:

  tuple      tuples are lists, and a groupby group is a dictionary with `grouper` and `list`
  range      range() returns a list
  view       dict.items(), dict.keys(), and dict.values() return lists
  generator  filters such as map, select, items, and batch return lists, and so run at once
  markup     Markup is str, so nothing is escaped again or left unescaped
  callable   a function, class, or method prints as [Function]
  loop       `loop` prints as a dictionary of its attributes
  identity   sameas compares values of the same type, because they have no identity
  nan        every NaN is the same value, so sameas and `in` find it
  complex    a power that is a complex number is NaN
  bigint     an integer outside the range of Int is an error, or a float if it comes from the context
  group      a dictionary with exactly the keys `grouper` and `list` unpacks as a groupby group
  limit      a string or a list that is larger than swift-jinja's limit when it is repeated is an error
  fraction   the urlize filter refuses a float as the limit of a link, also if the link is shorter

An object in swift-jinja has fewer types of keys than a dictionary in Python.
These stand-ins change the keys of a dictionary literal:

  key-undefined  an entry with an undefined key is left out
  key-none       an entry with the key none is left out
  key-fraction   an entry is left out if its key is a float that isn't an integer in the range of Int
  key-function   an entry is left out if its key is a macro, a function, or a namespace
  key-number     a Boolean key, or a float key such as 1.0, is an integer
  key-tuple      a key that is a tuple or a range is an error
  key-object     a key that is `loop` is an error

Any stand-in also keeps Jinja2 from evaluating constants when it compiles a template.
The name "folding" does only that.
The compiler writes `'inf'|float` as the name `inf`, which isn't defined when the template renders.

More stand-ins describe where swift-jinja accepts a template that Jinja2 rejects:

  undefined  an attribute or item of an undefined value is undefined, not an error,
             the int and float filters give their default for an undefined value,
             and a call of one is an error of its type, as for a number
  str-add    `+` between a string and another value joins their strings,
             but not if the string is `a ~ b` of two values that aren't strings
  in         `in` is false if the container can't hold the value,
             such as a number in a string, or a list in a dictionary
  test       a test is false for a value that it can't take, such as `'a' is odd`
  items      the items filter gives nothing for a value that isn't a mapping
  unique     the unique filter takes lists and dictionaries
  round      the round filter ignores a precision that isn't an integer, such as `1.5|round('ceil')`
  test-keywords    a test after `is` ignores its keyword arguments
  filter-value     a filter gives an empty result, or the value itself, for a value of a type that it can't take
  filter-argument  a filter uses its default for an argument of a type that it can't take
  ns-attr          `set x.attr` does nothing if `x` isn't a namespace
  unused-caller    a `call` block can call a macro that doesn't use `caller`
  loopctl-outside  `break` or `continue` outside a loop is an error only when it runs,
                   and in a macro it ends the loop or the iteration that calls the macro
  condexpr-in-tag  `{% if a if b %}` is valid without parentheses
"""

import collections.abc
import contextlib
import inspect
import json
import re

import jinja2
from jinja2 import filters, nodes, parser, runtime
from jinja2.compiler import CodeGenerator
from jinja2.filters import _GroupTuple, do_round, ignore_case
from markupsafe import Markup

VIEWS = (collections.abc.ItemsView, collections.abc.KeysView, collections.abc.ValuesView)
CALLABLE_OBJECTS = (runtime.Undefined, runtime.Macro, runtime.LoopContext, jinja2.utils.Namespace,
                    jinja2.utils.Cycler, jinja2.utils.Joiner)


class Function:
    """A callable that prints as swift-jinja prints a function."""

    def __init__(self, function):
        self.function = function

    def __call__(self, *args, **kwargs):
        return self.function(*args, **kwargs)

    def __repr__(self):
        return "[Function]"


class Tuple(list):
    """A list in place of a tuple, which can still be a dictionary key and an item of a set."""

    def __hash__(self):
        return hash(tuple(self))


class Group(dict):
    """A dictionary in place of a groupby group, which can still be unpacked."""

    def __iter__(self):
        return iter(self.values())

    def __getitem__(self, key):
        return list(self.values())[key] if isinstance(key, (int, slice)) else super().__getitem__(key)


NAN = float("nan")


def is_int(value):
    """Whether an integer is in the range of swift-jinja's Int."""
    return -2**63 <= value < 2**63


def checked(value):
    if type(value) is int and not is_int(value):
        raise OverflowError("an integer is outside the range of Int")
    return value


def repeated(left, right):
    """`*` with swift-jinja's limit of 256 MiB, where an item of a list takes 112 bytes."""
    for value, count in ((left, right), (right, left)):
        if isinstance(value, (str, list, tuple)) and isinstance(count, int):
            size = len(value.encode()) if isinstance(value, str) else 112 * len(value)
            if size * count > 1 << 28:
                raise MemoryError("a repeated value is too large")
    return left * right


def context(values, names):
    """A case's context, whose integers outside the range of Int are floats in swift-jinja."""
    if "bigint" not in names:
        return values
    return json.loads(json.dumps(values), parse_int=lambda text: int(text) if is_int(int(text)) else float(text))


def is_group(value):
    return type(value) is dict and list(value) == ["grouper", "list"]


def power(left, right):
    result = left ** right
    return NAN if isinstance(result, complex) else result


def object_key(key, names):
    """The keys, one or none, that swift-jinja stores for a key of a dictionary literal."""
    if isinstance(key, (tuple, range, Tuple)) and "key-tuple" in names:
        raise TypeError("a tuple can't be a key")
    if isinstance(key, runtime.LoopContext) and "key-object" in names:
        raise TypeError("an object can't be a key")
    if isinstance(key, runtime.Undefined):
        return [] if "key-undefined" in names else [key]
    if key is None:
        return [] if "key-none" in names else [key]
    if isinstance(key, float) and not (key.is_integer() and -2**63 <= key < 2**63):
        return [] if "key-fraction" in names else [key]
    if isinstance(key, (bool, float)):
        return [int(key)] if "key-number" in names else [key]
    if callable(key) or isinstance(key, jinja2.utils.Namespace):
        return [] if "key-function" in names else [key]
    return [key]


class Undefined(jinja2.ChainableUndefined):
    def _reject(self):
        raise TypeError("an undefined value is not a number")

    # The int and float filters give their default after a TypeError.
    __int__ = __float__ = _reject

    def __call__(self, *args, **kwargs):
        raise TypeError("'Undefined' object is not callable")

    def __getitem__(self, item):
        if isinstance(item, slice):
            raise TypeError("'Undefined' object is not subscriptable")
        return self

    __slots__ = ()

    @property
    def __html__(self):
        # ChainableUndefined has this method, so it would pass the `escaped` test.
        raise AttributeError("__html__")


class Converter:
    """Replaces values of the named types, also inside lists and dictionaries."""

    def __init__(self, names):
        self.names = names

    def __call__(self, value):
        names = self.names
        if type(value) is float and value != value:
            return NAN if "nan" in names else value
        if type(value) is int and "bigint" in names:
            return checked(value)
        if value is None or type(value) in (str, int, float, bool):
            return value
        if "group" in names and is_group(value):
            return Group({key: self(item) for key, item in value.items()})
        if isinstance(value, Markup):
            return str.__str__(value) if "markup" in names else value
        if isinstance(value, _GroupTuple):
            items = self(value.list)
            return Group(grouper=self(value.grouper), list=items) if "tuple" in names else value
        if isinstance(value, tuple):
            items = [self(item) for item in value]
            return Tuple(items) if "tuple" in names else tuple(items)
        if isinstance(value, range):
            return Tuple(value) if "range" in names else value
        if isinstance(value, VIEWS):
            return [self(item) for item in value] if "view" in names else value
        if isinstance(value, collections.abc.Iterator) and not isinstance(value, runtime.LoopContext):
            return [self(item) for item in value] if "generator" in names else value
        if type(value) in (list, Tuple):
            items = [self(item) for item in value]
            return type(value)(items) if any(a is not b for a, b in zip(items, value)) else value
        if type(value) is dict:
            items = {key: self(item) for key, item in value.items()}
            return items if any(items[key] is not item for key, item in value.items()) else value
        if callable(value) and "callable" in names and not isinstance(value, (Function, *CALLABLE_OBJECTS)):
            return Function(value)
        return value


def add(left, right):
    """`+` as swift-jinja evaluates it when one operand is a string."""
    if isinstance(left, str) != isinstance(right, str):
        return str(left) + str(right)
    return left + right


def join(operator, operands):
    """A tree of `+` and `~` as swift-jinja evaluates it.

    An operand is a value, and whether it joins two values that aren't strings, as `1 ~ 2` does.
    `+` can add only a string to such a value.
    """
    (value, strict), *rest = operands
    for other, other_strict in rest:
        strings = isinstance(value, str), isinstance(other, str)
        strict = strict or other_strict
        if operator == "~":
            value, strict = str(value) + str(other), strict or not any(strings)
        else:
            value = value + other if strict else add(value, other)
    return value, strict


def contains(value, container):
    """`in` as swift-jinja evaluates it."""
    try:
        return value in container
    except TypeError:
        if isinstance(container, (str, dict)):
            return False
        raise


@jinja2.pass_environment
def unique(environment, value, case_sensitive=False, attribute=None):
    """The unique filter, which finds equal items without their hashes."""
    getter = filters.make_attrgetter(environment, attribute, postprocess=None if case_sensitive else ignore_case)
    seen, items = [], []
    for item in value:
        key = getter(item)
        if key not in seen:
            seen.append(key)
            items.append(item)
    return items


def round_filter(value, precision=0, method="common"):
    if not isinstance(precision, int) and not (precision is None and method == "common"):
        precision = 0
    return do_round(value, precision, method)


def same_contents(value, other):
    """Whether two values have the same types and contents, in the same order."""
    if isinstance(value, dict) and isinstance(other, dict):
        value, other = list(value.items()), list(other.items())
    for sequence in (list, tuple):
        if isinstance(value, sequence) and isinstance(other, sequence):
            return len(value) == len(other) and all(map(same_contents, value, other))
    return type(value) is type(other) and value == other


def sameas(value, other):
    """The sameas test for values without an identity, which compares their types and contents."""
    return value is other or not isinstance(value, runtime.Undefined) and same_contents(value, other)


class FilterItems:
    """The environment for the attributes that a filter reads, which raises an error for an undefined value."""

    def __init__(self, environment):
        self.environment = environment

    def getitem(self, value, argument):
        if isinstance(value, runtime.Undefined):
            raise jinja2.UndefinedError(f"Cannot read {argument} of an undefined value")
        return self.environment.getitem(value, argument)


def no_items(value):
    others = (jinja2.utils.Namespace, jinja2.utils.Cycler, jinja2.utils.Joiner)
    return not hasattr(value, "__iter__") and not isinstance(value, others)


def no_mapping(value):
    return no_items(value) or isinstance(value, (str, list, tuple, range, runtime.Undefined))


def no_string(value):
    return not isinstance(value, str)


def no_number(value):
    return not isinstance(value, (int, float))


# What a filter gives for a value that it can't take: (whether it can't, a function of the environment and the value).
FILTER_VALUES = {
    **dict.fromkeys(("list", "sort", "groupby", "slice", "batch", "unique", "map",
                     "select", "reject", "selectattr", "rejectattr"), (no_items, lambda env, value: [])),
    **dict.fromkeys(("max", "min", "random"), (no_items, lambda env, value: env.undefined())),
    "sum": (no_items, lambda env, value: 0),
    "dictsort": (no_mapping, lambda env, value: []),
    "xmlattr": (no_mapping, lambda env, value: ""),
    "indent": (no_string, lambda env, value: ""),
    "wordwrap": (no_string, lambda env, value: ""),
    "round": (no_number, lambda env, value: value),
}

# The types that a filter takes for an argument, and the default that it uses for any other type.
FILTER_ARGUMENTS = {
    "truncate": {"end": ((str,), "...")},
    "indent": {"width": ((int, str), 4)},
    "wordwrap": {"width": ((int,), 79), "wrapstring": ((str,), None)},
    "urlize": {"rel": ((str,), None), "target": ((str,), None)},
}


def with_filter_value(name, function, env):
    refuses, result = FILTER_VALUES[name]
    # A filter can take the context, the environment, or the evaluation context before the value.
    index = 1 if hasattr(function, "jinja_pass_arg") else 0

    def filter(*args, **kwargs):
        value = args[index]
        return result(env, value) if refuses(value) else function(*args, **kwargs)

    filter.__dict__.update(getattr(function, "__dict__", {}))
    return filter


def with_filter_arguments(name, function, signature):
    def filter(*args, **kwargs):
        try:
            bound = signature.bind(*args, **kwargs)
        except TypeError:
            return function(*args, **kwargs)
        for argument, (types, default) in FILTER_ARGUMENTS[name].items():
            if argument in bound.arguments and type(bound.arguments[argument]) not in types:
                bound.arguments[argument] = default
        return function(*bound.args, **bound.kwargs)

    filter.__dict__.update(getattr(function, "__dict__", {}))
    return filter


def lenient(test):
    """A test that is false where Jinja2 raises an error for the type of a value."""
    def result(*args, **kwargs):
        try:
            return test(*args, **kwargs)
        except (TypeError, ValueError, jinja2.UndefinedError) as error:
            # A wrong number or name of arguments isn't a wrong value.
            if re.search(r"\(\) (got|missing|takes) |expected \d+ arguments", str(error)):
                raise
            return False

    result.__dict__.update(getattr(test, "__dict__", {}))
    return result


class Break(Exception):
    """`break` outside a loop."""


class Continue(Exception):
    """`continue` outside a loop."""


class Parser(parser.Parser):
    def parse_tuple(self, simplified=False, with_condexpr=True, extra_end_rules=None, *args, **kwargs):
        # Only `if` and `elif` turn off the inline if without an end rule.
        with_condexpr = with_condexpr or not extra_end_rules and "condexpr-in-tag" in self.environment.standins
        return super().parse_tuple(simplified, with_condexpr, extra_end_rules, *args, **kwargs)


def checking(name):
    """A visitor of an operator whose result can be outside the range of Int."""
    def visit(self, node, frame):
        self.write("environment.standin_checked(")
        getattr(super(Generator, self), name)(node, frame)
        self.write(")")

    return visit


class Generator(CodeGenerator):
    # Whether the current statement is in a loop of the same Python function.
    in_loop = False
    # The body of the loop that is about to be visited.
    loop_body = None

    def writeline(self, x, node=None, extra=0):
        if x == "cond_expr_undefined = Undefined" and "undefined" in self.environment.standins:
            x = "cond_expr_undefined = undefined"
        super().writeline(x, node, extra)

    def visit_For(self, node, frame):
        self.loop_body = node.body
        super().visit_For(node, frame)

    @contextlib.contextmanager
    def looping(self, in_loop):
        outer, self.in_loop = self.in_loop, in_loop
        yield
        self.in_loop = outer

    def blockvisit(self, body, frame):
        with self.looping(self.in_loop or frame.loop_frame):
            if body is not self.loop_body or "loopctl-outside" not in self.environment.standins:
                return super().blockvisit(body, frame)
            self.writeline("try:")
            self.indent()
            super().blockvisit(body, frame)
            self.outdent()
            for statement in ("break", "continue"):
                self.writeline(f"except environment.standin_{statement}:")
                self.indent()
                self.writeline(statement)
                self.outdent()

    def macro_body(self, node, frame):
        with self.looping(False):
            return super().macro_body(node, frame)

    def visit_Break(self, node, frame):
        if self.in_loop or "loopctl-outside" not in self.environment.standins:
            super().visit_Break(node, frame)
        else:
            self.writeline("raise environment.standin_break", node)

    def visit_Continue(self, node, frame):
        if self.in_loop or "loopctl-outside" not in self.environment.standins:
            super().visit_Continue(node, frame)
        else:
            self.writeline("raise environment.standin_continue", node)

    def visit_Assign(self, node, frame):
        if "ns-attr" not in self.environment.standins or not isinstance(node.target, nodes.NSRef):
            return super().visit_Assign(node, frame)
        self.newline(node)
        self.write(f"environment.standin_set({frame.symbols.ref(node.target.name)}, {node.target.attr!r}, ")
        self.visit(node.node, frame)
        self.write(")")

    def visit_Test(self, node, frame):
        if "test-keywords" in self.environment.standins:
            node.kwargs = []
        super().visit_Test(node, frame)

    def visit_Const(self, node, frame):
        if "bigint" in self.environment.standins:
            checked(node.value)
        super().visit_Const(node, frame)

    visit_Sub, visit_FloorDiv, visit_Neg = map(checking, ("visit_Sub", "visit_FloorDiv", "visit_Neg"))

    def visit_Mul(self, node, frame):
        if "limit" not in self.environment.standins:
            return checking("visit_Mul")(self, node, frame)
        self.write("environment.standin_mul(")
        self.visit(node.left, frame)
        self.write(", ")
        self.visit(node.right, frame)
        self.write(")")

    def visit_Tuple(self, node, frame):
        if node.ctx == "load" and "tuple" in self.environment.standins:
            self.write("environment.standin_tuple(")
            self.visit_List(node, frame)
            self.write(")")
        else:
            super().visit_Tuple(node, frame)

    def visit_Dict(self, node, frame):
        self.write("environment.standin_dict([")
        for item in node.items:
            self.write("(")
            self.visit(item.key, frame)
            self.write(", ")
            self.visit(item.value, frame)
            self.write("), ")
        self.write("])")

    def visit_Pow(self, node, frame):
        if "complex" not in self.environment.standins:
            return checking("visit_Pow")(self, node, frame)
        self.write("environment.standin_pow(")
        self.visit(node.left, frame)
        self.write(", ")
        self.visit(node.right, frame)
        self.write(")")

    def visit_Compare(self, node, frame):
        if "in" not in self.environment.standins or not {op.op for op in node.ops} & {"in", "notin"}:
            return super().visit_Compare(node, frame)
        # `a in b == c` is `a in b and b == c`.
        self.write("(")
        left = node.expr
        for index, operand in enumerate(node.ops):
            self.write(" and " if index else "")
            if operand.op in ("in", "notin"):
                self.write("(not " if operand.op == "notin" else "(")
                self.write("environment.standin_in(")
                self.visit(left, frame)
                self.write(", ")
                self.visit(operand.expr, frame)
                self.write("))")
            else:
                super().visit_Compare(nodes.Compare(left, [operand]), frame)
            left = operand.expr
        self.write(")")

    def visit_Add(self, node, frame):
        if "str-add" not in self.environment.standins:
            return checking("visit_Add")(self, node, frame)
        self.write("environment.standin_checked(")
        self.write_join(node, frame)
        self.write("[0])")

    def write_join(self, node, frame):
        """Write the arguments of a tree of `+` and `~`."""
        operands = {nodes.Add: lambda: [node.left, node.right], nodes.Concat: lambda: node.nodes}.get(type(node))
        if operands is None:
            self.write("(")
            self.visit(node, frame)
            self.write(", False)")
            return
        self.write(f"environment.standin_join({'+' if type(node) is nodes.Add else '~'!r}, [")
        for operand in operands():
            self.write_join(operand, frame)
            self.write(", ")
        self.write("])")


def _context_class(base, convert):
    class Context(base):
        # The first two are positional only, so that they can't collide with a template's keyword arguments.
        def call(self, obj, /, *args, **kwargs):
            return convert(super().call(obj, *args, **kwargs))

    return Context


def set_attribute(value, name, item):
    """`set value.name = item` as swift-jinja runs it."""
    if isinstance(value, jinja2.utils.Namespace):
        value[name] = item
    elif isinstance(value, dict):
        # swift-jinja changes the dictionary, which Jinja2 has no way to show.
        raise jinja2.TemplateRuntimeError("cannot assign attribute on a dictionary")


def _loop_repr(loop):
    names = ("index", "index0", "first", "last", "length", "revindex", "revindex0", "previtem", "nextitem")
    return repr({**{name: getattr(loop, name) for name in names}, "cycle": Function(loop.cycle)})


@jinja2.pass_context
def _finalize(_context, value):
    return value


def install(env, names):
    """Return a copy of an environment that uses the named stand-ins."""
    names = frozenset(names)
    convert = Converter(names)

    check = checked if "bigint" in names else lambda value: value

    class Environment(type(env)):
        code_generator_class = Generator
        standins = names
        standin_checked = staticmethod(check)
        standin_join = staticmethod(join)
        standin_mul = staticmethod(lambda left, right: check(repeated(left, right)))
        standin_in = staticmethod(contains)
        standin_set = staticmethod(set_attribute)
        standin_break, standin_continue = Break, Continue
        standin_tuple = Tuple
        standin_pow = staticmethod(lambda left, right: check(power(left, right)))

        @staticmethod
        def standin_dict(pairs):
            value = {}
            for key, item in pairs:
                hash(key)  # Raise the error for a list, also if its entry is left out.
                value.update({key: item for key in object_key(key, names)})
            return convert(value) if "group" in names else value

        def _parse(self, source, name, filename):
            return Parser(self, source, name, filename).parse()

        def getattr(self, obj, attribute):
            return convert(super().getattr(obj, attribute))

        def getitem(self, obj, argument):
            return convert(super().getitem(obj, argument))

    new = Environment(
        trim_blocks=env.trim_blocks,
        lstrip_blocks=env.lstrip_blocks,
        keep_trailing_newline=env.keep_trailing_newline,
        extensions=[type(extension) for extension in env.extensions.values()],
        # Without these, Jinja2 would evaluate a constant expression when it compiles it,
        # and not call the methods above.
        optimized=False,
        finalize=_finalize,
    )
    new.context_class = _context_class(new.context_class, convert)
    if "undefined" in names:
        new.undefined = Undefined
    new.cache = None

    def converted(function):
        def filter(*args, **kwargs):
            return convert(function(*args, **kwargs))

        # Keep the mark of a filter that takes the context, environment, or evaluation context.
        filter.__dict__.update(getattr(function, "__dict__", {}))
        return filter

    new.filters = {name: converted(function) for name, function in env.filters.items()}
    if "items" in names:
        items = new.filters["items"]
        new.filters["items"] = lambda value: items(value) if isinstance(value, (dict, runtime.Undefined)) else []
    if "unique" in names:
        new.filters["unique"] = converted(unique)
    if "filter-argument" in names:
        for name in FILTER_ARGUMENTS:
            signature = inspect.signature(env.filters[name])
            new.filters[name] = with_filter_arguments(name, new.filters[name], signature)
    if "round" in names:
        new.filters["round"] = converted(round_filter)
    if "bigint" in names:
        size = new.filters["filesizeformat"]

        def filesizeformat(*args, **kwargs):
            # The filter converts a negative size, or a small one, to an integer.
            result = size(*args, **kwargs)
            if result.endswith(" Bytes"):
                checked(int(result.removesuffix(" Bytes")))
            return result

        new.filters["filesizeformat"] = filesizeformat
    if "fraction" in names:
        link = new.filters["urlize"]

        # The arguments are the evaluation context, the text, and the filter's own.
        def urlize(*args, **kwargs):
            result = link(*args, **kwargs)
            limit = kwargs.get("trim_url_limit", args[2] if len(args) > 2 else None)
            if isinstance(limit, float) and "<a href" in result:
                raise TypeError("a fraction can't limit a link")
            return result

        urlize.__dict__.update(link.__dict__)
        new.filters["urlize"] = urlize
    if "filter-value" in names:
        for name in FILTER_VALUES:
            new.filters[name] = with_filter_value(name, new.filters[name], new)
    new.globals.update(env.globals)
    new.tests = dict(env.tests)
    if "identity" in names:
        new.tests["sameas"] = sameas
    if "in" in names:
        new.tests["in"] = contains
    if "test" in names:
        # `in` raises an error for a value that isn't a container.
        new.tests = {name: test if name == "in" else lenient(test) for name, test in new.tests.items()}
    if "callable" in names:
        new.globals = {name: Function(value) if callable(value) else value for name, value in new.globals.items()}
    return new


@contextlib.contextmanager
def printing(names):
    """Print `loop` and `caller`, call macros, and read attributes in filters
    as swift-jinja does while a case renders.
    """
    loop_repr, macro_repr, macro_call = runtime.LoopContext.__repr__, runtime.Macro.__repr__, runtime.Macro.__call__
    if "loop" in names:
        runtime.LoopContext.__repr__ = _loop_repr
    if "callable" in names:
        runtime.Macro.__repr__ = lambda macro: "[Function]" if macro.name is None else macro_repr(macro)
    getters = filters.make_attrgetter, filters.make_multi_attrgetter
    if "undefined" in names:
        filters.make_attrgetter, filters.make_multi_attrgetter = (
            lambda environment, *args, _getter=getter, **kwargs: _getter(FilterItems(environment), *args, **kwargs)
            for getter in getters)
    if "unused-caller" in names:
        def call(macro, *args, **kwargs):
            if not macro.caller and not macro.catch_kwargs and "caller" not in macro.arguments:
                kwargs.pop("caller", None)
            return macro_call(macro, *args, **kwargs)

        call.__dict__.update(macro_call.__dict__)
        runtime.Macro.__call__ = call
    try:
        yield
    finally:
        runtime.LoopContext.__repr__, runtime.Macro.__repr__ = loop_repr, macro_repr
        runtime.Macro.__call__ = macro_call
        filters.make_attrgetter, filters.make_multi_attrgetter = getters
