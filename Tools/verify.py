#!/usr/bin/env python3
"""Single local verification wrapper for ToonAge.

Modes:
    --full     (default) Full merge-bar run: all checks + full Tools/score_rubric.py.
    --changed  Fast mid-edit check on git-changed files only. NEVER merge evidence.

Optional:
    --ledger   Opt-in only: append a row to Docs/RELEASE_RECORD.md with blank
               Owner Approval field.

Usage:
    python Tools/verify.py --full
    python Tools/verify.py --changed
    python Tools/verify.py --full --ledger
"""
import argparse
import datetime
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOOLS = ROOT / "Tools"
LEDGER = ROOT / "Docs" / "RELEASE_RECORD.md"

FLAVOR_PATTERNS = [
    ("Forever (16001)", ("Forever/", "ToonAge_Camelot.toc")),
    ("Retail (120107)", ("Retail/", "ToonAge_Mainline.toc", "Modules/Gear/", "Modules/Character/Talents")),
    ("Anniversary TBC (20506)", ("TBC/", "ToonAge_TBC.toc")),
    ("Mists Classic (50504)", ("Mists/", "ToonAge_Mists.toc")),
    ("Classic Era/HC/SoD (11509)", ("Vanilla/", "ToonAge_Vanilla.toc")),
]


def _git_out(args, root=ROOT):
    try:
        return subprocess.check_output(
            ["git", "-C", str(root)] + list(args),
            text=True,
            stderr=subprocess.DEVNULL,
        ).strip()
    except Exception:
        return ""


def changed_files(root=ROOT):
    """Collect modified, staged, and untracked files relative to HEAD."""
    seen = set()
    for cmd in (
        ["diff", "--name-only", "HEAD"],
        ["diff", "--cached", "--name-only"],
        ["ls-files", "--others", "--exclude-standard"],
    ):
        for ln in _git_out(cmd, root=root).splitlines():
            p = ln.strip().replace("\\", "/")
            if p:
                seen.add(p)
    return sorted(seen)


def touched_flavors(paths):
    """Return human-readable flavor labels impacted by changed paths."""
    if any(p.startswith("Core/") or p == "Bindings.xml" for p in paths):
        return [label for label, _ in FLAVOR_PATTERNS]
    hits = []
    for label, markers in FLAVOR_PATTERNS:
        if any(any(m in p for m in markers) for p in paths):
            hits.append(label)
    return hits


def _run_py(rel_script, extra_args=None, root=ROOT):
    cmd = [sys.executable, str(root / rel_script)] + list(extra_args or [])
    res = subprocess.run(cmd, cwd=str(root), capture_output=True, text=True)
    return res.returncode == 0, (res.stdout + res.stderr).strip()


def _extract_score(rubric_output):
    m = re.search(r"Weighted Overall\s*:\s*([0-9.]+\s*/\s*10\.0)", rubric_output)
    return m.group(1).strip() if m else "unscored"


def _extract_suite_count(rubric_output):
    m = re.search(r"(\d+/\d+)\s+test suites green", rubric_output)
    return m.group(1) if m else "see output"


def format_ledger_row(sha, branch, score, mode_label, suite_count):
    today = datetime.date.today().isoformat()
    return (
        f"| `{today}` | `{sha}` | `{branch}` | `{score}` | `{mode_label}` ({suite_count}) "
        "| pending `/ta test` | pending auditor | |\n"
    )


def append_ledger(ledger_path, row):
    path = Path(ledger_path)
    if not path.exists():
        header = (
            "# ToonAge Release Record (Script-Appended Ledger)\n\n"
            "| Date | SHA | Branch | Score | Tests | `/ta test` | Auditor Verdict | Owner Approval |\n"
            "|---|---|---|---|---|---|---|---|\n"
        )
        path.write_text(header + row, encoding="utf-8", newline="\n")
        return
    text = path.read_text(encoding="utf-8")
    if text and not text.endswith("\n"):
        text += "\n"
    path.write_text(text + row, encoding="utf-8", newline="\n")


def print_live_checklist(paths):
    flavors = touched_flavors(paths)
    print("\n== Live-Test Checklist ==")
    if not flavors:
        print("  - Docs/tooling change only; no in-game /ta test required.")
        return
    for label in flavors:
        print(f"  - [ ] {label}: run /ta test + verify touched tabs (0 new Lua errors)")


def run_changed(root=ROOT, run_tests=True):
    print("MODE: changed-only (mid-edit only -- NOT merge evidence)")
    paths = changed_files(root=root)
    print(f"Changed files detected: {len(paths)}")
    ok_all = True

    abs_existing = [str(root / p) for p in paths if (root / p).is_file()]
    if abs_existing:
        ok, out = _run_py("Tools/check_pii_hygiene.py", ["--paths"] + abs_existing, root=root)
        print(out)
        ok_all = ok_all and ok

    lua_existing = [str(root / p) for p in paths if p.endswith(".lua") and (root / p).is_file()]
    if lua_existing:
        ok, out = _run_py("Tools/check_lua.py", lua_existing, root=root)
        print(out)
        ok_all = ok_all and ok

    ok, out = _run_py("Tools/gen_event_routes.py", ["--check"], root=root)
    print(out)
    ok_all = ok_all and ok

    ok, out = _run_py("Tools/check_doc_counts.py", ["--check"], root=root)
    print(out)
    ok_all = ok_all and ok

    matched_suites = []
    if run_tests:
        for p in paths:
            if p.startswith("Tools/test_") and p.endswith(".py") and (root / p).is_file():
                matched_suites.append(p)
        matched_suites = sorted(set(matched_suites))
        for suite in matched_suites:
            ok, out = _run_py(suite, root=root)
            print(f"[{'OK' if ok else 'FAIL'}] {suite}")
            if not ok:
                print(out)
            ok_all = ok_all and ok

    print_live_checklist(paths)
    return ok_all, "changed-only", f"{len(matched_suites)} matched", "n/a (changed-only)"


def run_full(root=ROOT):
    print("MODE: full (merge-bar verification)")
    paths = changed_files(root=root)
    ok_all = True

    for script, args in (
        ("Tools/check_pii_hygiene.py", []),
        ("Tools/gen_event_routes.py", ["--check"]),
        ("Tools/check_doc_counts.py", ["--check"]),
    ):
        ok, out = _run_py(script, args, root=root)
        print(out)
        ok_all = ok_all and ok

    ok, out = _run_py("Tools/score_rubric.py", [], root=root)
    print(out)
    ok_all = ok_all and ok
    score = _extract_score(out)
    suite_count = _extract_suite_count(out)

    print_live_checklist(paths)
    return ok_all, "full", suite_count, score


def main(argv=None):
    parser = argparse.ArgumentParser(description="ToonAge single verification wrapper")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--full", action="store_true", help="Full merge-bar verification (default)")
    group.add_argument("--changed", action="store_true", help="Fast mid-edit check only (NOT merge evidence)")
    parser.add_argument("--no-tests", action="store_true", help="Skip test_*.py execution in --changed mode")
    parser.add_argument("--ledger", action="store_true", help="Append summary row to Docs/RELEASE_RECORD.md")
    args = parser.parse_args(argv)

    if args.changed:
        ok, mode_label, suite_count, score = run_changed(ROOT, run_tests=not args.no_tests)
    else:
        ok, mode_label, suite_count, score = run_full(ROOT)

    if args.ledger:
        sha = _git_out(["rev-parse", "--short", "HEAD"], root=ROOT) or "unknown"
        branch = _git_out(["rev-parse", "--abbrev-ref", "HEAD"], root=ROOT) or "unknown"
        row = format_ledger_row(sha, branch, score, mode_label, suite_count)
        append_ledger(LEDGER, row)
        print(f"\n[OK] Appended ledger row to Docs/RELEASE_RECORD.md ({sha}, {mode_label}).")

    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
