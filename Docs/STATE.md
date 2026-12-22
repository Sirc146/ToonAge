# ToonAge — Project State

> **Canonical living tracker moved to [Docs/MASTER_README.md](MASTER_README.md).**
> Edit `Docs/MASTER_README.md` as the single source of truth for active branches, completed phases, module ownership, Rubric v2 baseline scores, and the Roadmap to 10/10.

## Quick Snapshot (`2026-12-13`)
- **Active branch:** `antigravity/sprint2-public-polish` (latest code commit `47b5c1b` — Wave 7 + `CalendarEvents` + `W8.1`/`W8.2` probe shipped).
- **Flavors (5 live + 2 scaffolds):** Forever (`16001`, `ToonAge_Camelot.toc`, `88` files), TBC Anniversary (`20506`, `ToonAge_TBC.toc`, `61` files), Classic Era (`11509`, `ToonAge_Vanilla.toc`, `45` files), Mists Classic (`50504`, `ToonAge_Mists.toc`, `64` files), Retail Midnight (`120107`, `ToonAge_Mainline.toc`, `203` files).
- **Automated gates:** `8/8` TOCs Lua 5.1 parse clean · `102/102` `Tools/test_*.py` suites green (incl. `test_audit_invariants.py` & `test_calendar_events.py`) · `Tools/check_pii_hygiene.py` clean (`523` tracked files scanned, `0` findings).
- **Rubric v2 Baselines ([Docs/AUDIT_RUBRIC.md](AUDIT_RUBRIC.md)):**
  - **Part 1 (Addon & PR Quality):** `9.6 / 10.0` (Merge Bar `>= 8.0`: **PASS**; pending in-game `/ta test` & `/ta probe` verification on live clients).
  - **Part 2 (Forever `1.60.1` Character & Game Data):** `7.5 / 10.0` (see Roadmap Milestones `2A`–`2D` and Waves 8–10 in `Docs/MASTER_README.md`).
