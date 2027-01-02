#!/usr/bin/env python3
"""Compare two saved /ta test logs and report count, memory, and per-tab medians.

Usage:
    python Tools/diff_tatest.py <before.txt> <after.txt> [--fail-on-regression]
"""
import argparse
import re
import sys
from pathlib import Path

HEADER_RE = re.compile(r"flavor=(\S+)\s+client\s+([0-9.]+\s*\(\d+\))", re.I)
SUMMARY_RE = re.compile(
    r"(?P<pass>\d+)\s+pass\b.*?(?P<fail>\d+)\s+fail\b.*?(?P<warn>\d+)\s+warn\b"
    r"(?:.*?(?P<skip>\d+)\s+skip\b)?(?:.*?(?P<errors>\d+)\s+errors?\b)?",
    re.I,
)
MEM_RE = re.compile(r"(\d+(?:\.\d+)?)\s*->\s*(\d+(?:\.\d+)?)\s*KB", re.I)
TAB_RE = re.compile(
    r"\[(?P<tab>[a-zA-Z0-9_-]+)\]\s+(?P<ms>\d+(?:\.\d+)?)\s*ms(?:\s*(?:avg|/)?\s*[/,]?\s*(?P<leaks>\d+(?:\.\d+)?)\s*leaks?)?",
    re.I,
)


def parse_tatest(text):
    """Extract structured metrics from a /ta test output log."""
    data = {
        "flavor": "unknown",
        "client": "unknown",
        "pass": 0,
        "fail": 0,
        "warn": 0,
        "skip": 0,
        "errors": 0,
        "mem_start_kb": None,
        "mem_end_kb": None,
        "mem_delta_kb": None,
        "tabs": {},
    }

    hm = HEADER_RE.search(text)
    if hm:
        data["flavor"] = hm.group(1).strip()
        data["client"] = hm.group(2).strip()

    sm = SUMMARY_RE.search(text)
    if sm:
        data["pass"] = int(sm.group("pass"))
        data["fail"] = int(sm.group("fail"))
        data["warn"] = int(sm.group("warn"))
        data["skip"] = int(sm.group("skip") or 0)
        data["errors"] = int(sm.group("errors") or 0)

    mm = MEM_RE.search(text)
    if mm:
        start = float(mm.group(1))
        end = float(mm.group(2))
        data["mem_start_kb"] = start
        data["mem_end_kb"] = end
        data["mem_delta_kb"] = round(end - start, 1)

    for tm in TAB_RE.finditer(text):
        tab = tm.group("tab").lower()
        ms = float(tm.group("ms"))
        leaks = float(tm.group("leaks")) if tm.group("leaks") is not None else None
        data["tabs"][tab] = {"ms": ms, "leaks": leaks}

    return data


def diff_runs(before, after, latency_threshold=0.25):
    """Return structured deltas and regression warnings between two parsed logs."""
    counts = {}
    for key in ("pass", "fail", "warn", "skip", "errors"):
        counts[key] = {
            "before": before[key],
            "after": after[key],
            "delta": after[key] - before[key],
        }

    mem = None
    if before["mem_end_kb"] is not None and after["mem_end_kb"] is not None:
        mem = {
            "before_end_kb": before["mem_end_kb"],
            "after_end_kb": after["mem_end_kb"],
            "delta_end_kb": round(after["mem_end_kb"] - before["mem_end_kb"], 1),
            "before_delta_kb": before["mem_delta_kb"],
            "after_delta_kb": after["mem_delta_kb"],
        }

    regressions = []
    if after["fail"] > before["fail"]:
        regressions.append(f"New test failure(s): {before['fail']} -> {after['fail']}")
    if after["errors"] > before["errors"]:
        regressions.append(f"New Lua error(s): {before['errors']} -> {after['errors']}")

    all_tabs = sorted(set(before["tabs"]) | set(after["tabs"]))
    tab_diffs = []
    for tab in all_tabs:
        b = before["tabs"].get(tab)
        a = after["tabs"].get(tab)
        if b and a:
            d_ms = round(a["ms"] - b["ms"], 2)
            d_leaks = (
                round(a["leaks"] - b["leaks"], 2)
                if b["leaks"] is not None and a["leaks"] is not None
                else None
            )
            tab_diffs.append({
                "tab": tab,
                "before_ms": b["ms"],
                "after_ms": a["ms"],
                "delta_ms": d_ms,
                "before_leaks": b["leaks"],
                "after_leaks": a["leaks"],
                "delta_leaks": d_leaks,
            })
            if b["ms"] > 0 and (a["ms"] - b["ms"]) / b["ms"] > latency_threshold:
                pct = ((a["ms"] - b["ms"]) / b["ms"]) * 100.0
                regressions.append(
                    f"Tab [{tab}] latency regression: {b['ms']:.1f} -> {a['ms']:.1f} ms (+{pct:.0f}%)"
                )
            if d_leaks is not None and d_leaks > 0:
                regressions.append(
                    f"Tab [{tab}] leak regression: {b['leaks']:.1f} -> {a['leaks']:.1f}"
                )
        else:
            tab_diffs.append({
                "tab": tab,
                "before_ms": b["ms"] if b else None,
                "after_ms": a["ms"] if a else None,
                "delta_ms": None,
                "before_leaks": b["leaks"] if b else None,
                "after_leaks": a["leaks"] if a else None,
                "delta_leaks": None,
            })

    return {
        "counts": counts,
        "memory": mem,
        "tabs": tab_diffs,
        "regressions": regressions,
    }


def _fmt_delta(val):
    if val is None:
        return "n/a"
    sign = "+" if val > 0 else ""
    return f"{sign}{val}"


def format_diff_markdown(before, after, diff):
    """Format a readable Markdown diff table for PR descriptions."""
    lines = [
        f"### `/ta test` Diff (`{before['flavor']}` {before['client']} -> `{after['flavor']}` {after['client']})",
        "",
        "| Metric | Before | After | Delta |",
        "|---|---:|---:|---:|",
    ]
    for key in ("pass", "fail", "warn", "skip", "errors"):
        c = diff["counts"][key]
        lines.append(f"| {key} | {c['before']} | {c['after']} | {_fmt_delta(c['delta'])} |")

    if diff["memory"]:
        m = diff["memory"]
        lines.append(
            f"| Memory end (KB) | {m['before_end_kb']:.0f} | {m['after_end_kb']:.0f} | {_fmt_delta(m['delta_end_kb'])} |"
        )

    if diff["tabs"]:
        lines.extend([
            "",
            "| Tab | Before ms | After ms | Delta ms | Before leaks | After leaks |",
            "|---|---:|---:|---:|---:|---:|",
        ])
        for t in diff["tabs"]:
            b_ms = f"{t['before_ms']:.1f}" if t["before_ms"] is not None else "n/a"
            a_ms = f"{t['after_ms']:.1f}" if t["after_ms"] is not None else "n/a"
            d_ms = _fmt_delta(t["delta_ms"])
            b_lk = f"{t['before_leaks']:.1f}" if t["before_leaks"] is not None else "n/a"
            a_lk = f"{t['after_leaks']:.1f}" if t["after_leaks"] is not None else "n/a"
            lines.append(f"| `[{t['tab']}]` | {b_ms} | {a_ms} | {d_ms} | {b_lk} | {a_lk} |")

    if diff["regressions"]:
        lines.append("")
        lines.append("**Regressions detected:**")
        for r in diff["regressions"]:
            lines.append(f"- {r}")
    else:
        lines.append("")
        lines.append("**Regressions detected:** None")
    return "\n".join(lines)


def main(argv=None):
    parser = argparse.ArgumentParser(description="Diff two saved /ta test logs")
    parser.add_argument("before", help="Baseline /ta test log path")
    parser.add_argument("after", help="Candidate /ta test log path")
    parser.add_argument(
        "--fail-on-regression",
        action="store_true",
        help="Exit 1 if new failures, errors, leaks, or >25% tab latency regression appear",
    )
    args = parser.parse_args(argv)

    before = parse_tatest(Path(args.before).read_text(encoding="utf-8", errors="ignore"))
    after = parse_tatest(Path(args.after).read_text(encoding="utf-8", errors="ignore"))
    diff = diff_runs(before, after)
    print(format_diff_markdown(before, after, diff))
    if args.fail_on_regression and diff["regressions"]:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
