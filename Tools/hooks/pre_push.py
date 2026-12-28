#!/usr/bin/env python3
"""Tracked pre-push hook for ToonAge.

Blocks direct pushes to main/test, v* tags, and non-fast-forward force-pushes
unless TOONAGE_OWNER_APPROVE=1 is set manually by the repository owner.
Runs check_lua.py, check_pii_hygiene.py, and gen_event_routes.py --check on
allowed pushes.
"""
import os
import subprocess
import sys
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parent.parent
REPO_ROOT = TOOLS_DIR.parent
ZERO_SHA = "0" * 40
PROTECTED_BRANCHES = ("refs/heads/main", "refs/heads/test")


def _is_ancestor(repo_root, old_sha, new_sha):
    res = subprocess.run(
        ["git", "merge-base", "--is-ancestor", old_sha, new_sha],
        cwd=str(repo_root),
        capture_output=True,
    )
    return res.returncode == 0


def evaluate_updates(lines, repo_root=None, env=None, run_checks=True, tools_dir=TOOLS_DIR):
    """Evaluate pre-push stdin lines; return (exit_code, messages)."""
    root = Path(repo_root) if repo_root is not None else REPO_ROOT
    environ = os.environ if env is None else env
    owner_override = environ.get("TOONAGE_OWNER_APPROVE") == "1"

    blocked = []
    has_non_delete = False

    for raw in lines:
        line = raw.strip()
        if not line:
            continue
        parts = line.split()
        if len(parts) != 4:
            continue
        _local_ref, local_sha, remote_ref, remote_sha = parts

        if local_sha != ZERO_SHA:
            has_non_delete = True

        if remote_ref in PROTECTED_BRANCHES and not owner_override:
            blocked.append(
                f"[BLOCKED] Direct push to {remote_ref} is not allowed. "
                "Open a pull request instead (owner override requires TOONAGE_OWNER_APPROVE=1)."
            )
            continue

        if remote_ref.startswith("refs/tags/v") and not owner_override:
            blocked.append(
                f"[BLOCKED] Pushing version tag {remote_ref} is blocked "
                "(owner override requires TOONAGE_OWNER_APPROVE=1)."
            )
            continue

        if local_sha != ZERO_SHA and remote_sha != ZERO_SHA and not owner_override:
            if not _is_ancestor(root, remote_sha, local_sha):
                blocked.append(
                    f"[BLOCKED] Force-push (non-fast-forward) to {remote_ref} is blocked "
                    "(owner override requires TOONAGE_OWNER_APPROVE=1)."
                )

    if blocked:
        return 1, blocked

    if run_checks and has_non_delete:
        msgs = []
        tocs = sorted(root.glob("ToonAge*.toc"))
        for toc in tocs:
            res = subprocess.run(
                [sys.executable, str(tools_dir / "check_lua.py"), "--toc", toc.name],
                cwd=str(root),
                capture_output=True,
                text=True,
            )
            if res.returncode != 0:
                msgs.append(res.stdout + res.stderr)
                msgs.append(f"[BLOCKED] pre-push: check_lua.py failed for {toc.name}.")
                return 1, msgs

        for script, args, label in (
            ("check_pii_hygiene.py", [], "check_pii_hygiene.py"),
            ("gen_event_routes.py", ["--check"], "gen_event_routes.py --check"),
        ):
            res = subprocess.run(
                [sys.executable, str(tools_dir / script)] + args,
                cwd=str(root),
                capture_output=True,
                text=True,
            )
            if res.returncode != 0:
                msgs.append(res.stdout + res.stderr)
                msgs.append(f"[BLOCKED] pre-push: {label} failed.")
                return 1, msgs

        return 0, [f"[OK] pre-push checks passed ({len(tocs)} TOC(s), PII hygiene, event routes)."]

    return 0, ["[OK] pre-push policy check passed."]


def main(argv=None):
    args = sys.argv[1:] if argv is None else list(argv)
    run_checks = "--no-checks" not in args
    repo_root = Path.cwd()
    try:
        top = subprocess.check_output(
            ["git", "rev-parse", "--show-toplevel"],
            text=True,
            stderr=subprocess.DEVNULL,
        ).strip()
        if top:
            repo_root = Path(top)
    except Exception:
        pass

    lines = sys.stdin.read().splitlines()
    code, msgs = evaluate_updates(lines, repo_root=repo_root, run_checks=run_checks)
    stream = sys.stderr if code != 0 else sys.stdout
    for m in msgs:
        stream.write(m.rstrip("\n") + "\n")
    return code


if __name__ == "__main__":
    sys.exit(main())
