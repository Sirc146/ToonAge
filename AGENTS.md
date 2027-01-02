# ToonAge Agent Instructions (`AGENTS.md`)

Single instruction file for building, verifying, and auditing **ToonAge (`Sirc146/ToonAge`)**.
The repository root is the addon root (do not prefix repo-relative paths with a parent wrapper folder).

## 1. Standing Gates (Non-Negotiable)

- **Branching:** Feature-branch pull requests targeting `test` only. `main` is reserved for soaked releases.
- **No direct pushes** to `main` or `test`, **no force-pushes**, and **no `v*` tag pushes**.
- **Owner approval required** before any merge, tag/release, WoW client install, local cleanup, or deletion.
- **`TOONAGE_OWNER_APPROVE=1`** is strictly manual for the repository owner. Agents must **never** set or suggest automating it.
- **No silent deletions** and **no unapproved edits** to installed WoW clients (including `_retail_`).
- **Isolation:** Refer only to ToonAge (`Sirc146/ToonAge`) in this repo. Do not reference, rename, or compare other projects.
- **Hygiene:** Zero emojis in `.lua`, `.py`, `.ps1`, or shell scripts. Zero personal OS paths, secrets, tokens, or SavedVariables/WTF dumps in tracked files.
- **Cross-version rule:** One addon, one codebase, consistent Modern Azeroth UI across all five supported client families (Forever `16001`, Retail Midnight `120107`, Anniversary TBC `20506`, Mists Classic `50504`, Classic Era/HC/SoD `11509`). Never assume Retail mechanics apply to Classic or Forever.

## 2. Roles & Review Protocol

1. **Builder:** Implements scoped changes on a feature branch, adds regression tests with mutate-red proof, runs `Tools/verify.py`, and opens a PR using `.github/pull_request_template.md`.
2. **Fresh Read-Only Auditor:** Runs in a **fresh context on the same platform** (not an independent external reviewer) and **writes its verdict before fixes are applied**, citing exact file-and-line findings.
   - Always checks Rubric v3 **`#2` API/Secrets/Blizzard Compliance**, **`#5` Data Honesty**, and **`#9` Security/PII** on every PR.
   - Checks **`#7` Art/UI/Accessibility** only when the diff touches UI or `Media/` assets.
   - **Evidence Rule:** Any self-score above `7.0` without named, verifiable proof caps at `7.0`. Same-model self-review does not lift the `7.0` cap.

## 3. Model-Routing Guidance

- **Lighter / faster models:** Routine documentation updates, TOC interface bumps, formatting fixes, and single-suite test chores.
- **Heavier reasoning models:** Architecture, multi-flavor compatibility design, combat/secret-value safety, and fresh Read-Only Audits.

## 4. Verification Harness (Local, `$0` Extra Running Cost)

Use **Python 3.12** with `Tools/requirements.txt` (`lupa`, `luaparser`) installed.

- **Tracked Git hooks (must be installed per clone):**
  - Install: `.\Tools\install_hooks.ps1` (refuses to overwrite existing hooks or custom `core.hooksPath`)
  - Verify: `.\Tools\install_hooks.ps1 -Verify`
  - Hook logic lives in `Tools/hooks/` (`pre_commit.py`, `pre_push.py`).
- **Single verification wrapper:**
  - Full merge bar: `python Tools/verify.py --full` (runs Lua checks across all TOCs, PII hygiene, event routes, doc-count parity, and full `Tools/score_rubric.py`).
  - Mid-edit fast check only: `python Tools/verify.py --changed` (**never** merge evidence; output is explicitly labeled).
  - Ledger append (opt-in only): `python Tools/verify.py --full --ledger` appends a row to `Docs/RELEASE_RECORD.md` with blank Owner Approval field.
- **Supporting scripts:**
  - `python Tools/check_doc_counts.py --check` (or `--markdown` / `--json`): generates verified tracked-file count, PII-scanned text-file count, test-suite count, and TOC-to-`gen_release_json.py` interface parity. Always use generated counts in docs instead of hand-typed numbers.
  - `python Tools/diff_tatest.py <before.txt> <after.txt>`: compares `/ta test` pass/fail/warn/memory and per-tab `ms` / leak medians.
  - `python Tools/gen_release_json.py <version> <zip> <out>`: dynamically emits WowUp `release.json` using the highest numeric `## Interface:` from each TOC.
- **Repository maintenance:** Follow `REPO-MAINTENANCE.md` (GitHub Free limits, `$0` budget wall, Phases 0–5, and per-item deletion approval).
