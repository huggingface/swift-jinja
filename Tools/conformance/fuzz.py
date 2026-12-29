# /// script
# requires-python = ">=3.10"
# ///
"""Differential (oracle) fuzzer: swift-jinja against Jinja2.

Usage:
  uv run fuzz.py run --seed-start N --minutes M --out DIR [--avoid a,b] [--max-reduce K]
  uv run fuzz.py check DIR                               # fail on new causes, crashes, hangs
  uv run fuzz.py replay DIR/diffs.jsonl                  # re-render minimized cases
  uv run fuzz.py one '<template>' [context-json] [mode]  # render one template both ways

Build the swift-jinja renderer first:
  swift build -c release --package-path Tools/conformance/jinja-render

Each seed generates one template, one JSON context, a mode ("transformers" or
"default"), and whitespace options (gen.py).  The case is rendered by a
persistent Jinja2 process (jinja2_server.py, run with `uv run`, which pins
the Jinja2 version) and a persistent swift-jinja process (jinja-render/),
each with a per-case timeout.  Results are classified by oracle.classify:

  match  same output, or both fail (d)
  a      both render, different output
  b      swift-jinja fails where Jinja2 renders
  c      swift-jinja renders where Jinja2 fails
  crash  swift-jinja process died; timeout: swift-jinja did not answer in time

Each a/b/c case is rendered again in Jinja2 with stand-ins for the types
that swift-jinja doesn't have (standins.py), and labeled with known.py.
Some cases of each label, and of crashes and timeouts, are minimized on their
syntax tree and context (reduce.py) while the signature and label stay the same.

`check` reads a run's diffs.jsonl, writes reproducers.jsonl (every minimized
case) and failures.jsonl, and exits with status 1 if any case crashed,
timed out, has no label, or has an unfinished search.  It also exits with status 1 if
the run did not finish, compared no template with Jinja2, or had the Jinja2
process crash or hang on more than 1% of renders, because a case that Jinja2
can't render is skipped.  `run` stops at once if either engine can't render
a simple template.
"""

from __future__ import annotations

import argparse
import collections
import json
import re
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import errors  # noqa: E402
import gen  # noqa: E402
import known  # noqa: E402
import oracle  # noqa: E402
import reduce as reducer  # noqa: E402
from oracle import classify  # noqa: E402


def norm_swift_error(err):
    m = re.match(r"(\w+): (\w+)\(\"(.*)\"\)\s*$", err, re.S)
    if not m:
        return err.split(":", 1)[0]
    typ, kind, msg = m.groups()
    msg = re.sub(r"\\?'[^']*'|\\?\"[^\"]*\"", "Q", msg)
    msg = re.sub(r"\([^()]*\)", "", msg)
    msg = re.sub(r"\d+", "N", msg)
    words = msg.split()[:5]
    return f"{kind}:{' '.join(words)}"


def signature(cls, jr, sr):
    if cls == "b":
        return ("b", norm_swift_error(sr["error"]))
    if cls == "c":
        return ("c", jr["error"].split(":", 1)[0])
    return (cls,)


def diff_fingerprint(jr, sr):
    """A coarse key for a class-a difference: the differing segments, abstracted."""
    a, b = jr["output"], sr["output"]
    i = 0
    while i < min(len(a), len(b)) and a[i] == b[i]:
        i += 1
    j = 0
    while j < min(len(a), len(b)) - i and a[-1 - j] == b[-1 - j]:
        j += 1
    da, db = a[i:len(a) - j], b[i:len(b) - j]
    ab = lambda t: re.sub(r"[A-Za-z]+", "w", re.sub(r"\d+", "0", t))[:16]  # noqa: E731
    return (ab(da), ab(db))




# The most renders in the search for the cause of one case.
# It is more than the search needs now, and the search doesn't depend on the speed of the machine.
SEARCH_RENDERS = 160

# A guard against a search that hangs, which a label must not depend on: a render takes about a millisecond.
SEARCH_SECONDS = 120


class Unfinished(Exception):
    """The search for the cause of a case stopped before it had an answer."""


class Oracle:
    def __init__(self, log_path=None, swift_bin=oracle.RENDER_BIN):
        self.j, self.s = oracle.make_servers(swift_bin)
        self.renders = 0
        self.log_path = log_path

    def run(self, case):
        self.renders += 1
        jr = self.j.render(case)
        sr = self.s.render(case)
        cls = classify(jr, sr)
        if self.log_path and (cls in ("crash", "timeout") or str(jr.get("error", "")).startswith(("TIMEOUT", "CRASH"))):
            # Record every crash or hang, including candidates tried during reduction.
            with open(self.log_path, "a") as fh:
                fh.write(json.dumps({"class": cls, "case": case, "jinja2": jr, "swift": sr}, ensure_ascii=False) + "\n")
        return jr, sr, cls

    def explain(self, case, jr, sr, cls):
        """Record in jr["standins"] the stand-ins that make Jinja2 agree with swift-jinja.

        See standins.py.  Two errors agree only if errors.py says that they have the same cause.
        jr["unfinished"] says why the search stopped before it had an answer.
        """
        if cls not in ("a", "b", "c"):
            return jr
        try:
            names = self.find_standins(case, sr)
        except Unfinished as reason:
            return {**jr, "unfinished": str(reason)}
        if not names:
            return jr
        # The compiler writes the constant infinity as the name `inf`, and NaN as `nan`.
        if re.fullmatch(r"NameError: name '(inf|nan)' is not defined", jr.get("error") or ""):
            names = (oracle.STANDIN_FOLDING, *(name for name in names if name != oracle.STANDIN_FOLDING))
        return {**jr, "standins": list(names)}

    def find_standins(self, case, sr):
        """The stand-ins that make Jinja2 agree with a result of swift-jinja, or None."""
        renders = {}
        deadline = time.monotonic() + SEARCH_SECONDS

        def agrees(names):
            if names not in renders:
                if len(renders) == SEARCH_RENDERS:
                    raise Unfinished(f"no answer after {SEARCH_RENDERS} renders")
                renders[names] = self.j.render({**case, "standins": names})
                if renders[names].get("error") == "TIMEOUT" or time.monotonic() > deadline:
                    raise Unfinished("Jinja2 is too slow")
            result = renders[names]
            both = classify(result, sr)
            return both == "match" or both == "d" and errors.same_cause(result["error"], sr["error"])

        if agrees((oracle.STANDIN_FOLDING,)):
            return (oracle.STANDIN_FOLDING,)
        every = oracle.STANDIN_TYPES + oracle.STANDIN_LENIENCIES
        # A stand-in can also change a part of the template that both engines render alike,
        # so try each group without one stand-in, and each stand-in alone.
        groups = [oracle.STANDIN_TYPES, every]
        groups += [tuple(n for n in group if n != name) for group in groups for name in group]
        names = next(filter(agrees, groups + [(name,) for name in every]), None)
        # Leave out the stand-ins that the case doesn't need: first half of them at once, and then fewer.
        size = len(names or ()) // 2
        while size:
            start = 0
            while start < len(names):
                rest = names[:start] + names[start + size:]
                if rest and agrees(rest):
                    names = rest
                else:
                    start += size
            size //= 2
        return names

    def labeled(self, case):
        """Run a case, and also return its known.py label, or None if its cause isn't known."""
        return self.with_label(case, *self.run(case))

    def with_label(self, case, jr, sr, cls):
        jr = self.explain(case, jr, sr, cls)
        return jr, sr, cls, known.label(case, jr, sr, cls)

    def close(self):
        self.j.close()
        self.s.close()


class SameCause:
    """The engines for reducer.minimize, which must not drift from one cause to another.

    A minimized case keeps its signature and its label,
    so a case with an unknown cause can't turn into one with a known cause.
    """

    def __init__(self, engines):
        self.engines = engines

    def run(self, case):
        jr, sr, cls, label = self.engines.labeled(case)
        return {**jr, "label": label}, sr, cls

    @staticmethod
    def signature(cls, jr, sr):
        return (*signature(cls, jr, sr), jr["label"])


# ---------------------------------------------------------------------------
# Commands
# ---------------------------------------------------------------------------

PROBE = {"template": "{{ 1 }}", "context": {}, "mode": "default", "options": {}}

# check fails if the Jinja2 process crashed or hung on more than this share of renders.
# A Jinja2 failure makes a case "skip", so persistent failures would otherwise hide every case.
MAX_JINJA2_RESTART_SHARE = 0.01


def check_engines(engines):
    """Exit unless both engines render a simple template, so that a run can't skip every case."""
    for name, server in (("Jinja2", engines.j), ("swift-jinja", engines.s)):
        result = server.render(PROBE)
        if not (result.get("ok") and result.get("output") == "1"):
            engines.close()
            raise SystemExit(f"fuzz.py: {name} did not render {PROBE['template']!r}: {result}")


def cmd_run(args):
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    avoid = frozenset(a for a in (args.avoid or "").split(",") if a)
    engines = Oracle(log_path=out / "crashes.jsonl", swift_bin=args.swift_bin)
    check_engines(engines)
    counts = collections.Counter()
    seen_shapes = collections.Counter()
    deadline = time.monotonic() + args.minutes * 60
    t0 = time.monotonic()
    t_reduce = 0.0
    seed = args.seed_start
    diffs = open(out / "diffs.jsonl", "a")
    n = 0
    while time.monotonic() < deadline:
        meta, tree = gen.generate(seed, avoid=avoid)
        case = gen.case_json(meta, tree)
        jr, sr, cls, label = engines.labeled(case)
        counts[cls] += 1
        n += 1
        if cls in ("a", "b", "c", "crash", "timeout"):
            sig = signature(cls, jr, sr)
            key = (sig, label, diff_fingerprint(jr, sr) if cls == "a" and label is None else None)
            # Reduce at most max_reduce cases per (signature, label), and only
            # while reduction time stays within its share of the run.
            # The share is larger for an unlabeled case, which fails `check`.
            elapsed = time.monotonic() - t0
            can_reduce = seen_shapes[key] < args.max_reduce and (
                t_reduce <= (0.9 if label is None else args.reduce_share) * max(elapsed, 1.0))
            seen_shapes[key] += 1
            rec = {"seed": seed, "class": cls, "sig": list(sig), "case": case,
                   "jinja2": jr, "swift": sr, "label": label}
            if can_reduce:
                r0 = time.monotonic()
                mmeta, mtree, mjr, msr, tests = reducer.minimize(
                    SameCause(engines), meta, tree, (*sig, label), SameCause.signature, budget=args.reduce_budget)
                t_reduce += time.monotonic() - r0
                mcase = gen.case_json(mmeta, mtree)
                rec.update({
                    "min": mcase, "min_jinja2": mjr, "min_swift": msr, "reduce_tests": tests,
                    "shape": known.shape(mcase),
                })
            diffs.write(json.dumps(rec, ensure_ascii=False) + "\n")
            diffs.flush()
        seed += 1
    diffs.close()
    summary = {
        "seed_start": args.seed_start, "seed_end": seed - 1, "templates": n,
        "minutes": round((time.monotonic() - t0) / 60, 2), "reduce_minutes": round(t_reduce / 60, 2),
        "renders": engines.renders, "counts": dict(counts), "avoid": sorted(avoid),
        "jinja2_restarts": engines.j.restarts, "swift_restarts": engines.s.restarts,
    }
    (out / "summary.json").write_text(json.dumps(summary, indent=1))
    engines.close()
    print(json.dumps(summary))


def cmd_one(args):
    engines = Oracle(swift_bin=args.swift_bin)
    case = {"template": args.template, "context": json.loads(args.context or "{}"),
            "mode": args.mode, "options": json.loads(args.options or "{}")}
    jr, sr, cls, label = engines.labeled(case)
    print(cls, label or "")
    print("J", json.dumps(jr, ensure_ascii=False))
    print("S", json.dumps(sr, ensure_ascii=False))
    engines.close()


def cmd_replay(args):
    engines = Oracle(swift_bin=args.swift_bin)
    for line in open(args.path):
        rec = json.loads(line)
        case = rec.get("min") or rec["case"]
        jr, sr, cls = engines.run(case)
        print(cls, json.dumps(case["template"], ensure_ascii=False))
    engines.close()


def reproducer(rec, label):
    case, jr, sr = (rec["min"], rec["min_jinja2"], rec["min_swift"]) if "min" in rec else (
        rec["case"], rec["jinja2"], rec["swift"])
    return {
        "seed": rec.get("seed"), "class": rec["class"], "label": label, "minimized": "min" in rec,
        "template": case["template"], "context": case["context"], "mode": case["mode"],
        "options": {k: v for k, v in case["options"].items() if v},
        "jinja2": jr.get("output") if jr.get("ok") else "ERROR " + str(jr.get("error")),
        "swift": sr.get("output") if sr.get("ok") else "ERROR " + str(sr.get("error")),
    }


def run_problems(summary):
    """Reasons that a run's comparisons can't be trusted, from its summary."""
    problems = []
    skipped = summary.get("counts", {}).get("skip", 0)
    if summary.get("templates", 0) - skipped <= 0:
        problems.append("no template was compared with Jinja2")
    restarts, renders = summary.get("jinja2_restarts", 0), summary.get("renders", 0)
    if restarts > MAX_JINJA2_RESTART_SHARE * max(renders, 1):
        problems.append(f"the Jinja2 process crashed or hung {restarts} times in {renders} renders")
    return problems


def cmd_check(args):
    out = Path(args.out)
    summary_path = out / "summary.json"
    if not summary_path.exists():
        print(f"{summary_path} not found; the run did not finish.")
        return 1
    summary_text = summary_path.read_text().strip()
    problems = run_problems(json.loads(summary_text))
    reproducers, failures = [], []
    causes = collections.Counter()
    for line in open(out / "diffs.jsonl"):
        rec = json.loads(line)
        label = known.label(rec["case"], rec["jinja2"], rec["swift"], rec["class"])
        causes[label or "UNLABELED"] += 1
        if "min" in rec:
            reproducers.append(reproducer(rec, label))
        if rec["class"] in ("crash", "timeout") or label in (None, known.UNFINISHED):
            failures.append(reproducer(rec, label))
    # The oracle logs every swift-jinja crash or hang, including reduction candidates
    # that never reach diffs.jsonl, so check that log too.
    # Its "skip" entries are Jinja2 crashes or hangs, which aren't swift-jinja failures.
    failed = {(f["class"], f["template"]) for f in failures}
    crash_log = out / "crashes.jsonl"
    if crash_log.exists():
        for line in open(crash_log):
            rec = json.loads(line)
            key = (rec["class"], rec["case"]["template"])
            if rec["class"] not in ("crash", "timeout") or key in failed:
                continue
            failed.add(key)
            failures.append(reproducer(rec, None))
    for name, rows in (("reproducers.jsonl", reproducers), ("failures.jsonl", failures)):
        with open(out / name, "w") as fh:
            for row in rows:
                fh.write(json.dumps(row, ensure_ascii=False) + "\n")
    print(summary_text)
    print("Differing cases by cause:")
    for label, count in causes.most_common():
        print(f"  {count:6d} {label}")
    kinds = collections.Counter(f["class"] if f["class"] in ("crash", "timeout") else f["label"] or "new cause"
                                for f in failures)
    print(f"{len(reproducers)} minimized reproducers in {out / 'reproducers.jsonl'}")
    for problem in problems:
        print(f"The run is not usable: {problem}.")
    if not failures:
        if problems:
            return 1
        print("No crashes, hangs, or new causes.")
        return 0
    print(f"{len(failures)} failing cases ({dict(kinds)}) in {out / 'failures.jsonl'}")
    seen = set()
    for f in sorted(failures, key=lambda f: (not f["minimized"], len(f["template"]))):
        key = (f["class"], f["template"])
        if key in seen or len(seen) >= 20:
            continue
        seen.add(key)
        print(f"  [{f['class']}] seed={f['seed']} {f['mode']} {json.dumps(f['options'])}")
        print(f"      T {json.dumps(f['template'], ensure_ascii=False)[:300]}")
        print(f"      J {json.dumps(f['jinja2'], ensure_ascii=False)[:200]}")
        print(f"      S {json.dumps(f['swift'], ensure_ascii=False)[:200]}")
    return 1


def main():
    p = argparse.ArgumentParser()
    sub = p.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("run")
    r.add_argument("--seed-start", type=int, default=0)
    r.add_argument("--minutes", type=float, default=1.0)
    r.add_argument("--out", required=True)
    r.add_argument("--avoid", default="")
    r.add_argument("--max-reduce", type=int, default=3)
    r.add_argument("--reduce-budget", type=int, default=1500)
    r.add_argument("--reduce-share", type=float, default=0.6)
    r.add_argument("--swift-bin", default=str(oracle.RENDER_BIN))
    r.set_defaults(fn=cmd_run)
    c = sub.add_parser("check")
    c.add_argument("out")
    c.set_defaults(fn=cmd_check)
    o = sub.add_parser("one")
    o.add_argument("template")
    o.add_argument("context", nargs="?")
    o.add_argument("mode", nargs="?", default="default")
    o.add_argument("options", nargs="?")
    o.add_argument("--swift-bin", default=str(oracle.RENDER_BIN))
    o.set_defaults(fn=cmd_one)
    rp = sub.add_parser("replay")
    rp.add_argument("path")
    rp.add_argument("--swift-bin", default=str(oracle.RENDER_BIN))
    rp.set_defaults(fn=cmd_replay)
    args = p.parse_args()
    sys.exit(args.fn(args) or 0)


if __name__ == "__main__":
    main()
