#!/usr/bin/env python3
"""Static guardrail invariants derived from the 5-flavor Wave 7 audit.

Catches regressions across all 5 flavors without launching WoW:
  1. Unregistered TA:GetModule("...") names (e.g. typoed module lookups).
  2. Bare removed Retail 12.x item globals (GetItemInfo, GetItemInfoInstant,
     GetDetailedItemLevelInfo) inside Retail-only ToonAge_Mainline.toc files.
  3. Missing Media\\... asset files referenced from Lua strings.
  4. Sparse ipairs({ ... }) over GetProfessions() return slots.
  5. Direct SetScript() on Blizzard global frames (must use HookScript).
"""

from __future__ import annotations

import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

SKIP_DIRS = {
    ".git",
    "Libs",
    "Tools",
    "Docs",
    "node_modules",
    "__pycache__",
}


def iter_lua_files() -> list[Path]:
    out: list[Path] = []
    for dirpath, dirnames, filenames in os.walk(ROOT):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
        for fn in filenames:
            if fn.endswith(".lua"):
                out.append(Path(dirpath) / fn)
    return sorted(out)


def parse_toc_files(toc_name: str) -> list[Path]:
    toc = ROOT / toc_name
    if not toc.exists():
        return []
    files: list[Path] = []
    for raw in toc.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        p = ROOT / line.replace("\\", "/")
        if p.exists() and p.suffix == ".lua":
            files.append(p)
    return files


def strip_lua_comment(line: str) -> str:
    """Strip trailing -- comment outside quotes (best-effort single-line)."""
    in_sq = False
    in_dq = False
    i = 0
    n = len(line)
    while i < n:
        ch = line[i]
        if ch == "\\" and (in_sq or in_dq):
            i += 2
            continue
        if ch == "'" and not in_dq:
            in_sq = not in_sq
        elif ch == '"' and not in_sq:
            in_dq = not in_dq
        elif ch == "-" and not in_sq and not in_dq and i + 1 < n and line[i + 1] == "-":
            return line[:i]
        i += 1
    return line


def check_registered_modules(lua_files: list[Path]) -> list[str]:
    """Every TA:GetModule('X') must match a TA:RegisterModule('X', ...) declaration."""
    reg_re = re.compile(r"""TA\s*:\s*RegisterModule\s*\(\s*["']([^"']+)["']""")
    get_re = re.compile(r"""TA\s*:\s*GetModule\s*\(\s*["']([^"']+)["']""")

    registered: set[str] = set()
    for p in lua_files:
        text = p.read_text(encoding="utf-8", errors="replace")
        for m in reg_re.finditer(text):
            registered.add(m.group(1))

    # Optional / legacy aliases or cross-flavor modules intentionally probed
    # with nil guards (keep empty unless a verified cross-flavor module exists).
    errors: list[str] = []
    for p in lua_files:
        rel = p.relative_to(ROOT).as_posix()
        for lineno, raw in enumerate(p.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            code = strip_lua_comment(raw)
            for m in get_re.finditer(code):
                name = m.group(1)
                if name not in registered:
                    errors.append(f"{rel}:{lineno}: TA:GetModule({name!r}) has no matching TA:RegisterModule")
    return errors


def check_retail_removed_item_globals() -> list[str]:
    """Retail-only modules in ToonAge_Mainline.toc must not call bare removed 12.x item globals."""
    mainline = set(parse_toc_files("ToonAge_Mainline.toc"))
    other_tocs = [
        "ToonAge_Camelot.toc",
        "ToonAge_TBC.toc",
        "ToonAge_Vanilla.toc",
        "ToonAge_Mists.toc",
    ]
    shared: set[Path] = set()
    for t in other_tocs:
        shared.update(parse_toc_files(t))

    retail_only = sorted(p for p in mainline if p not in shared and p.relative_to(ROOT).parts[0] == "Modules")

    bare_re = re.compile(r"(?<![A-Za-z0-9_.:])(GetItemInfo|GetItemInfoInstant|GetDetailedItemLevelInfo)\s*\(")
    errors: list[str] = []
    for p in retail_only:
        rel = p.relative_to(ROOT).as_posix()
        lines = p.read_text(encoding="utf-8", errors="replace").splitlines()
        for lineno, raw in enumerate(lines, 1):
            code = strip_lua_comment(raw)
            if not code.strip():
                continue
            prev = strip_lua_comment(lines[lineno - 2]) if lineno >= 2 else ""
            for m in bare_re.finditer(code):
                # Allow guarded fallback expressions on the same or immediately preceding line:
                # e.g. `GetDetailedItemLevelInfo and GetDetailedItemLevelInfo(link)`,
                # `type(GetItemInfo) == "function"`, or `elseif GetItemInfoInstant then`
                fn = m.group(1)
                if (
                    f"{fn} and" in code
                    or f"type({fn})" in code
                    or f"C_Item.{fn}" in code
                    or f"local {fn}" in code
                    or f"function {fn}" in code
                    or re.search(rf"\b(if|elseif)\s+{fn}\s+then\b", prev)
                ):
                    continue
                errors.append(f"{rel}:{lineno}: bare Retail 12.x removed global {fn}()")
    return errors


def check_media_assets(lua_files: list[Path]) -> list[str]:
    """Every literal Interface\\\\AddOns\\\\ToonAge\\\\Media\\\\<file> must exist on disk."""
    media_re = re.compile(r"""Interface\\\\AddOns\\\\ToonAge\\\\Media\\\\([^"'\s{}]+)""")
    errors: list[str] = []
    for p in lua_files:
        rel = p.relative_to(ROOT).as_posix()
        for lineno, raw in enumerate(p.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            code = strip_lua_comment(raw)
            for m in media_re.finditer(code):
                asset = m.group(1).split(":", 1)[0]
                # Ignore concatenated prefixes ending in a directory separator or placeholder
                if asset.endswith("\\\\") or asset.endswith("\\") or "%" in asset:
                    continue
                disk_path = ROOT / "Media" / asset.replace("\\\\", "/").replace("\\", "/")
                if not disk_path.exists():
                    errors.append(f"{rel}:{lineno}: missing Media asset {asset}")
    return errors


def check_sparse_getprofessions_ipairs(lua_files: list[Path]) -> list[str]:
    """ipairs({ GetProfessions() }) or ipairs({ p1, p2, ... }) truncates after the first nil slot."""
    direct_re = re.compile(r"ipairs\s*\(\s*\{\s*GetProfessions\s*\(")
    assign_re = re.compile(r"local\s+([A-Za-z0-9_]+)\s*,.*=\s*GetProfessions\s*\(")
    errors: list[str] = []
    for p in lua_files:
        rel = p.relative_to(ROOT).as_posix()
        lines = p.read_text(encoding="utf-8", errors="replace").splitlines()
        for idx, raw in enumerate(lines):
            code = strip_lua_comment(raw)
            if direct_re.search(code):
                errors.append(f"{rel}:{idx + 1}: sparse ipairs({{ GetProfessions() }}) truncates on nil slot")
            m = assign_re.search(code)
            if m:
                first_var = m.group(1)
                window = "\n".join(strip_lua_comment(l) for l in lines[idx + 1 : idx + 5])
                if re.search(rf"ipairs\s*\(\s*\{{\s*{re.escape(first_var)}\s*,", window):
                    errors.append(f"{rel}:{idx + 1}: sparse ipairs over GetProfessions() variables truncates on nil")
    return errors


def check_blizzard_frame_setscript(lua_files: list[Path]) -> list[str]:
    """Never overwrite Blizzard global frame scripts with :SetScript — use :HookScript."""
    blizz_frames = (
        "GameTooltip",
        "ItemRefTooltip",
        "QuestFrame",
        "WatchFrame",
        "ObjectiveTrackerFrame",
        "WorldMapFrame",
        "Minimap",
        "PlayerFrame",
        "TargetFrame",
        "ChatFrame1",
        "ChatFrame2",
    )
    pat = re.compile(r"(?<![A-Za-z0-9_.])(" + "|".join(blizz_frames) + r")\s*:\s*SetScript\s*\(")
    errors: list[str] = []
    for p in lua_files:
        rel = p.relative_to(ROOT).as_posix()
        for lineno, raw in enumerate(p.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            code = strip_lua_comment(raw)
            m = pat.search(code)
            if m:
                errors.append(f"{rel}:{lineno}: direct {m.group(1)}:SetScript() clobbers Blizzard handler; use HookScript")
    return errors


def main() -> int:
    lua_files = iter_lua_files()
    checks = [
        ("registered-modules", check_registered_modules(lua_files)),
        ("retail-removed-item-globals", check_retail_removed_item_globals()),
        ("media-assets", check_media_assets(lua_files)),
        ("sparse-getprofessions-ipairs", check_sparse_getprofessions_ipairs(lua_files)),
        ("blizzard-frame-setscript", check_blizzard_frame_setscript(lua_files)),
    ]

    total_errors = 0
    for name, errs in checks:
        if errs:
            print(f"FAIL [{name}] ({len(errs)} issue(s)):")
            for e in errs:
                print(f"  - {e}")
            total_errors += len(errs)
        else:
            print(f"PASS [{name}]")

    if total_errors:
        print(f"\nAudit invariants FAILED with {total_errors} issue(s).")
        return 1
    print(f"\nAll {len(checks)} audit invariant checks passed across {len(lua_files)} Lua files.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
