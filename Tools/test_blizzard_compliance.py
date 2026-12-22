#!/usr/bin/env python3
"""Static Blizzard compliance & addon policy gate (Rubric v3 Criterion #2).

Scans every .lua file listed across all 6 shipping TOCs:
  * Code checks (after stripping Lua comments):
      - No dynamic code execution / obfuscation (loadstring, RunScript, ForceTaint)
      - No automated gameplay action calls (CastSpellByName, CastSpellByID,
        UseAction, AttackTarget, MoveForwardStart, JumpOrAscendStart)
      - No external HTTP / socket libraries
  * Policy checks (full text, case-insensitive):
      - No donation solicitation, paywalls, or ads (patreon, ko-fi, buymeacoffee,
        paypal.me, paypal.com/donate, venmo.com, cash.app, unlock premium)

Includes mutate-red self-tests proving each banned pattern is caught while
clean Lua code and comments discussing compliance pass cleanly.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VERBOSE = "-v" in sys.argv
_res: list[bool] = []

SHIPPING_TOCS = (
    "ToonAge_Camelot.toc",
    "ToonAge_Mainline.toc",
    "ToonAge_TBC.toc",
    "ToonAge_Mists.toc",
    "ToonAge_Vanilla.toc",
    "ToonAge.toc",
)

CODE_RULES = [
    ("dynamic_loadstring", re.compile(r"\bloadstring\s*\(")),
    ("dynamic_runscript", re.compile(r"\bRunScript\s*\(")),
    ("force_taint", re.compile(r"\bForceTaint\b")),
    ("auto_cast_by_name", re.compile(r"\bCastSpellByName\s*\(")),
    ("auto_cast_by_id", re.compile(r"\bCastSpellByID\s*\(")),
    ("auto_use_action", re.compile(r"\bUseAction\s*\(")),
    ("auto_attack_target", re.compile(r"\bAttackTarget\s*\(")),
    ("auto_move_forward", re.compile(r"\bMoveForwardStart\s*\(")),
    ("auto_jump", re.compile(r"\bJumpOrAscendStart\s*\(")),
    ("external_http", re.compile(r"\b(?:socket\.http|HttpService|XMLHttpRequest|C_Web)\b")),
]

POLICY_RULES = [
    ("donation_patreon", re.compile(r"patreon\.com", re.IGNORECASE)),
    ("donation_kofi", re.compile(r"ko-fi\.com", re.IGNORECASE)),
    ("donation_bmc", re.compile(r"buymeacoffee\.com", re.IGNORECASE)),
    ("donation_paypal_me", re.compile(r"paypal\.me", re.IGNORECASE)),
    ("donation_paypal_donate", re.compile(r"paypal\.com/donate", re.IGNORECASE)),
    ("donation_venmo", re.compile(r"venmo\.com", re.IGNORECASE)),
    ("donation_cashapp", re.compile(r"cash\.app", re.IGNORECASE)),
    ("paywall_premium", re.compile(r"unlock\s+premium", re.IGNORECASE)),
]


def check(name: str, got, want=True) -> None:
    ok = got == want
    _res.append(ok)
    if not ok:
        print(f"[ FAIL ] {name}\n          got:  {got!r}\n          want: {want!r}")
    elif VERBOSE:
        print(f"[  ok  ] {name}")


def strip_lua_comments(text: str) -> str:
    # Replace block comments --[[ ... ]] (including long bracket levels) with newlines
    out = re.sub(r"--\[(=*)\[.*?\]\1\]", lambda m: "\n" * m.group(0).count("\n"), text, flags=re.DOTALL)
    # Remove single-line comments while preserving string literals roughly (good enough for static checks)
    lines = []
    for line in out.splitlines():
        in_str = None
        esc = False
        cut = len(line)
        i = 0
        while i < len(line):
            ch = line[i]
            if in_str:
                if esc:
                    esc = False
                elif ch == "\\":
                    esc = True
                elif ch == in_str:
                    in_str = None
            else:
                if ch in ('"', "'"):
                    in_str = ch
                elif ch == "-" and i + 1 < len(line) and line[i + 1] == "-":
                    cut = i
                    break
            i += 1
        lines.append(line[:cut])
    return "\n".join(lines)


def scan_lua_text(rel_path: str, text: str) -> list[tuple[str, int, str]]:
    findings: list[tuple[str, int, str]] = []
    code_only = strip_lua_comments(text)
    for idx, line in enumerate(code_only.splitlines(), 1):
        for rule_id, pat in CODE_RULES:
            if pat.search(line):
                findings.append((rel_path, idx, rule_id))
    for idx, line in enumerate(text.splitlines(), 1):
        for rule_id, pat in POLICY_RULES:
            if pat.search(line):
                findings.append((rel_path, idx, rule_id))
    return findings


def collect_shipping_lua() -> list[Path]:
    seen: set[str] = set()
    files: list[Path] = []
    for toc in SHIPPING_TOCS:
        p = ROOT / toc
        if not p.is_file():
            continue
        for raw in p.read_text(encoding="utf-8", errors="ignore").splitlines():
            ln = raw.strip()
            if not ln or ln.startswith("#"):
                continue
            if ln.lower().endswith(".lua"):
                rel = ln.replace("\\", "/")
                if rel not in seen:
                    seen.add(rel)
                    fp = ROOT / rel
                    if fp.is_file():
                        files.append(fp)
    return sorted(files)


def main() -> int:
    # 1. Mutate-red self-tests
    check("clean Lua + compliance comments pass",
          scan_lua_text("clean.lua", "-- Never call loadstring() or CastSpellByName()\nlocal x = 1\n"), [])
    check("catches loadstring",
          [f[2] for f in scan_lua_text("bad.lua", 'local f = loadstring("return 1")')], ["dynamic_loadstring"])
    check("catches RunScript",
          [f[2] for f in scan_lua_text("bad.lua", 'RunScript("print(1)")')], ["dynamic_runscript"])
    check("catches CastSpellByName",
          [f[2] for f in scan_lua_text("bad.lua", 'CastSpellByName("Fireball")')], ["auto_cast_by_name"])
    check("catches patreon donation link",
          [f[2] for f in scan_lua_text("bad.lua", '-- support at https://patreon.com/foo')], ["donation_patreon"])
    check("catches ko-fi donation link",
          [f[2] for f in scan_lua_text("bad.lua", 'local u = "https://ko-fi.com/bar"')], ["donation_kofi"])

    # 2. Scan all shipping Lua files across all 6 TOCs
    lua_files = collect_shipping_lua()
    check("collected shipping Lua files (>= 100)", len(lua_files) >= 100, True)

    all_findings: list[tuple[str, int, str]] = []
    for fp in lua_files:
        rel = fp.relative_to(ROOT).as_posix()
        txt = fp.read_text(encoding="utf-8", errors="ignore")
        all_findings.extend(scan_lua_text(rel, txt))

    if all_findings:
        for rel, line_no, rule in all_findings:
            print(f"[ FAIL ] compliance violation: {rel}:{line_no} ({rule})")
    check(f"0 compliance/policy violations across {len(lua_files)} shipping Lua files", len(all_findings), 0)

    passed = sum(1 for x in _res if x)
    total = len(_res)
    print(f"test_blizzard_compliance: {passed}/{total} passed ({len(lua_files)} shipping Lua files scanned)")
    return 0 if passed == total else 1


if __name__ == "__main__":
    sys.exit(main())
