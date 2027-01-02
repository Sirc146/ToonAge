#!/usr/bin/env python3
"""Tracked pre-commit hook for ToonAge.

Runs PII/hygiene scanning on staged files and Lua syntax parsing on staged
.lua files (plus TOC load-list checks when a ToonAge*.toc file is staged).
"""
import subprocess
import sys
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parent.parent


def _repo_root():
    out = subprocess.check_output(
        ["git", "rev-parse", "--show-toplevel"],
        text=True,
        stderr=subprocess.DEVNULL,
    ).strip()
    return Path(out)


def _staged_files(repo_root):
    out = subprocess.check_output(
        ["git", "diff", "--cached", "--name-only", "--diff-filter=ACMR"],
        cwd=str(repo_root),
        text=True,
    )
    return [line.strip() for line in out.splitlines() if line.strip()]


def run_pre_commit(repo_root=None, tools_dir=TOOLS_DIR):
    root = Path(repo_root) if repo_root is not None else _repo_root()
    staged = _staged_files(root)
    if not staged:
        return 0

    abs_paths = [str(root / rel) for rel in staged if (root / rel).is_file()]
    if not abs_paths:
        return 0

    # 1. PII / secret / personal-path / emoji hygiene on staged files
    pii_cmd = [sys.executable, str(tools_dir / "check_pii_hygiene.py"), "--paths"] + abs_paths
    pii_res = subprocess.run(pii_cmd, cwd=str(root), capture_output=True, text=True)
    if pii_res.returncode != 0:
        sys.stderr.write(pii_res.stdout + pii_res.stderr)
        sys.stderr.write("[BLOCKED] pre-commit: PII/hygiene check failed.\n")
        return 1

    # 2. Lua syntax check on staged .lua files
    lua_paths = [p for p in abs_paths if p.lower().endswith(".lua")]
    if lua_paths:
        lua_cmd = [sys.executable, str(tools_dir / "check_lua.py")] + lua_paths
        lua_res = subprocess.run(lua_cmd, cwd=str(root), capture_output=True, text=True)
        if lua_res.returncode != 0:
            sys.stderr.write(lua_res.stdout + lua_res.stderr)
            sys.stderr.write("[BLOCKED] pre-commit: Lua syntax check failed.\n")
            return 1

    # 3. Full TOC check when any ToonAge*.toc file is staged
    toc_names = [
        Path(rel).name
        for rel in staged
        if Path(rel).parent == Path(".") and Path(rel).name.startswith("ToonAge") and rel.endswith(".toc")
    ]
    for toc_name in toc_names:
        toc_cmd = [sys.executable, str(tools_dir / "check_lua.py"), "--toc", toc_name]
        toc_res = subprocess.run(toc_cmd, cwd=str(root), capture_output=True, text=True)
        if toc_res.returncode != 0:
            sys.stderr.write(toc_res.stdout + toc_res.stderr)
            sys.stderr.write(f"[BLOCKED] pre-commit: Lua check failed for {toc_name}.\n")
            return 1

    print(f"[OK] pre-commit checks passed ({len(abs_paths)} staged file(s)).")
    return 0


def main():
    return run_pre_commit()


if __name__ == "__main__":
    sys.exit(main())
