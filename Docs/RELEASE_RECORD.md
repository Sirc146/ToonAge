# ToonAge Master Release Record (Rubric v3)

> Canonical release status ledger for `v2.0.0-dev.1`. Maintained alongside [Docs/AUDIT_RUBRIC.md](AUDIT_RUBRIC.md) and [Docs/MASTER_README.md](MASTER_README.md).
> Regenerate the automated scorecard and snapshot table anytime via `python Tools/score_rubric.py --release-record`.

## Current Release Record (`v2.0.0-dev.1`)

| Field | Value |
|---|---|
| Addon / Release version / Build identifier | `ToonAge` / `2.0.0-dev.1` / `antigravity/wave9-leveling-companion` |
| Supported WoW versions | Forever (`16001`) · Retail (`120107, 120105, 120100, 120001`) · Anniversary TBC (`20506`) · Mists Classic (`50504`) · Era/HC/SoD (`11509`) |
| Development status (Merge-to-test) | Complete (Dev gate PASS on `score_rubric.py`) |
| Automated tests | Pass (`106/106` suites incl. `test_blizzard_compliance.py` & `test_data_honesty.py`) |
| Blizzard compliance | Pass (static policy/automation gate + live Forever `blocked=0 forbidden=0`) |
| In-game tests (`/ta probe` + `/ta test`, per flavor) | Forever `71542`: **Pass** (`2026-12-22`, Lv 28 & Lv 8: `100 pass · 0 fail · 0 errors · 1,823/1,823 SpellRanks agree`, `Polestar` + `ForeverLevelingBiS` detected) · Retail Midnight `12.1.7 (71586)`: **Pass** (`2026-12-22`: `77 pass · 0 fail · blocked=0 forbidden=0`, `418` guides loaded, `/ta events` live stack verified: `Turbulent Timeways +30% XP` + `Midnight Dungeon Event +50% Rep`; caught & fixed `PullPlanner.lua` missing `local U` nil error) · TBC Anniversary `2.5.6 (71321)`: **Pass** (`2026-12-22`: `94 pass · 0 fail · 0 errors · 28/28 modules · 0.0 frame leaks across 12 tabs · +7 KB · blocked=0 forbidden=0 · 1,209 rotation spells · ElvUI detected cleanly`; caught & fixed pooled tab-button width leakage) · Classic Era, Hardcore & SoD `1.15.9 (71313)`: **Pass** (`2026-12-22`, all 3 `_classic_era_` modes: `81/81/78 pass · 0 fail · 0 errors · 21/21 modules · 0.0 frame leaks · +6-7 KB · blocked=0 forbidden=0 · 940 rotation spells · /ta events clean`; `Classic Hardcore 1.15.9` mode label live-confirmed, SoD non-pet `[pets]` skip clean; caught & fixed pooled tab-button width leakage truncating `Reputati...` / `Stat Ca...` and TBC `P...`) · Mists (`50504`): **Pending fresh post-Wave-7 pass** |
| Player testing | Sole-tester live Forever alpha/beta pass (`Lv 4`, `Lv 8`, `Lv 28`) |
| Gate sign-offs | Gilder: Pending · Prism: Pending · Aegis: Pending · Owner direct word: Pending for `v2.0.0` |
| CurseForge / Wago / WowUp verification | Not published (pre-release) |
| Weighted quality score (Part 1 Overall) | `9.6 / 10.0` (automated) |
| Hard fails / Critical defects unresolved | `0` |
| Known issues published | Yes (see below) |
| Changelog / Rollback plan | [CHANGELOG.md](../CHANGELOG.md) / `ToonAge_Backups\<client>\` + prior release tag |
| Final decision | **Conditional** *(Dev gate PASS; Release gate awaits multi-flavor live pass, gate sign-offs, and platform publish)* |

---

## 15-Phase Testing Checklist (`v2.0.0-dev.1`)

| Phase | Test | Status | Evidence / Blocker |
|---:|---|---|---|
| 1 | Requirements review | **Pass** | [MASTER_README.md](MASTER_README.md) + locked Phase 1 Gear Engine spec |
| 2 | Static analysis | **Pass** | `Tools/check_lua.py --toc` green on all `8/8` TOCs |
| 3 | Unit testing | **Pass** | `106/106` `Tools/test_*.py` suites green |
| 4 | Integration testing | **Pass** | `test_addon_bridge.py` (`19` rows incl. `gear_score`), `test_tab_frame_pools.py` |
| 5 | Blizzard API testing | **Pass** | `test_enginegate.py`, `test_compat.py`, `test_blizzard_compliance.py` |
| 6 | Functional testing | **Pass (Forever, Retail, TBC, Era/HC/SoD)** | Live Forever `71542`, Retail `12.1.7 (71586)`, TBC `2.5.6 (71321)`, Classic Era/HC/SoD `1.15.9 (71313)` (`2026-12-22`) `/ta test` verified (`6/7` versions); `Classic Hardcore 1.15.9` mode label confirmed; `PullPlanner.lua` missing `local U` fixed |
| 7 | UI testing | **Pass (Forever, TBC, Era/HC/SoD) / Pending (Retail `W8.3`)** | Forever, TBC & Era/HC/SoD `0.0` leaks (pooled tab-label truncation fixed); Retail `reputations` & `professions` `0.0` leaks, `8` legacy Retail tabs queued in `W8.3` |
| 8 | Performance testing | **Pass (Forever, TBC, Era/HC/SoD)** | Forever `0.0` leaks (`-38 KB`, `Gear` `5.2 ms` Lv 8); TBC `0.0` leaks (`1.0-4.1 ms` avg, `+7 KB`); Era/HC/SoD `0.0` leaks (`0.6-1.8 ms` avg, `+6-7 KB`); `Rotation` `_catalogShipped` cache bug fixed |
| 9 | Compatibility testing | **Partial** | Forever `71542`, Retail `71586`, TBC `71321`, Era/HC/SoD `71313` live `2026-12-22` (`6/7` versions, `4/5` client families green); only Mists (`50504`) pending fresh pass |
| 10 | Regression testing | **Pass** | Full `106/106` suite rerun on every PR |
| 11 | Alpha testing | **Pass** | `0` unresolved Critical/High defects on Forever |
| 12 | Beta testing | **Pending** | External beta player-experience `0-4` scorecard not yet run |
| 13 | Packaging testing | **Pass** | `test_release_zip.py` green; `.pkgmeta` excludes dev/WTF |
| 14 | Distribution testing | **Not run** | CurseForge (`1734520`), Wago (`56ndnjG9`), WowUp Hub publish pending `v2.0.0` |
| 15 | Release verification | **Pending** | Awaits `test -> main` soak + owner approval + `v2.0.0` tag |

---

## Known Issues (`v2.0.0-dev.1`)

- **Retail legacy tab migration (`W8.3`):** `8` legacy Retail tabs (`Character`, `Guide`, `Gear`, `Talents`, `Rotation`, `Delves`, `Weekly`, `Pets`) still discard frames instead of using pooled `Core/Layout.lua` (`Reputations` & `Professions` already at `0.0` leaks).
- **Skyborne profession racials (`UNVERIFIED`):** Forever `High Order` / `Windshaper` Skyborne profession skill bonuses are explicitly labeled `UNVERIFIED` until harvested.
- **Forever boss caps (`UNVERIFIED`):** Boss spell-hit (`17%` per addon listings) and Stamina tuning remain labeled `UNVERIFIED` until client-confirmed.
- **Non-Forever fresh live pass pending:** Mists Classic (`50504`) needs a fresh `/ta test` pass before `v2.0.0` stable tag (Forever `71542`, Retail `12.1.7 (71586)`, TBC `2.5.6 (71321)`, and Classic Era, Hardcore & SoD `1.15.9 (71313)` passed `2026-12-22`; `PullPlanner.lua` and `Core/UI.lua` pooled tab-width fixes await next local install sync).
- **WoW Forever Hardcore watch item (launches Feb 4):** `Core/Environment.lua`'s `TA.IsHardcore` currently checks `TA.IsClassicEra` only. Run `/ta probe` on Forever Hardcore after Feb 4 launch to confirm Hardcore and Self-Found detection APIs so `TA.IsHardcore`, `BagTriage` (suppressing AH/alt-mail when Self-Found), `DeathRecovery`, and `PvP` adapt cleanly.
- **Stale Dec 6 error-log entries:** Existing installs may still show 2 old `VersionCheck` lines from `2026-12-06`; clear with `/ta errors clear`.
- **Branch protection:** PRs `#110` and `#111` are CI-green and await GitHub approving review (`REVIEW_REQUIRED`) to merge into `test`.

---

## Rollback Plan

1. Every `-Install` via `Tools/build_flavors.ps1` automatically backs up `WTF\Account\*\SavedVariables\ToonAge*.lua` (last 10 snapshots) into `<WoW>\ToonAge_Backups\<client>\<timestamp>\`.
2. Schema migrations (`Core/Init.lua`) preserve unknown keys on downgrade (verified by `Tools/test_migrations.py`).
3. If a tagged release regresses, re-publish the prior known-good `v*` Git tag and restore the matching `ToonAge_Backups` snapshot if needed.
