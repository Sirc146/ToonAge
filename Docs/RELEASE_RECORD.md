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
| In-game tests (`/ta probe` + `/ta test`, per flavor) | **All 5/5 client families (7/7 gameplay versions) Pass (`2026-12-22`, 0 fail):** Forever `71542` (`100 pass · 0 fail · 0 errors · 1,823/1,823 SpellRanks agree`, `Polestar` + `ForeverLevelingBiS` detected) · Retail Midnight `12.1.7 (71586)` (`77 pass · 0 fail · blocked=0 forbidden=0`, `418` guides, `/ta events` live stack verified; `PullPlanner.lua` missing `local U` fixed in `39feb45`) · TBC Anniversary `2.5.6 (71321)` (`94 pass · 0 fail · 0 errors · 28/28 modules · 0.0 leaks across 12 tabs · +7 KB · blocked=0 forbidden=0 · 1,209 rotation spells · ElvUI detected`) · Classic Era, Hardcore & SoD `1.15.9 (71313)` (`81/81/78 pass · 0 fail · 0 errors · 21/21 modules · 0.0 leaks · +6-7 KB · blocked=0 forbidden=0 · 940 rotation spells · /ta events clean`; `Classic Hardcore 1.15.9` label confirmed; SoD non-pet `[pets]` skip clean) · Mists Classic `5.5.4 (71317)` (`79 pass · 0 fail · 0 errors · 37/37 modules · 3 guides · 0.0 leaks across 7 tabs · 0.5-2.6 ms avg · -0 KB · blocked=0 forbidden=0 · 394 rotation spells · ElvUI detected · /ta events live verified`; pooled tab-button width leakage truncating `Gui...` / `P...`, TBC `P...`, and Era/HC `Reputati...` / `Stat Ca...` fixed in `39feb45`) |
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
| 6 | Functional testing | **Pass (All 5 client families / 7 versions)** | Live `2026-12-22` `/ta test` (`0 fail`) on Forever `71542`, Retail `71586`, TBC `71321`, Era/HC/SoD `71313`, Mists `71317`; `Classic Hardcore 1.15.9` label confirmed; `PullPlanner.lua` missing `local U` fixed |
| 7 | UI testing | **Pass (Forever, TBC, Era/HC/SoD, Mists) / Pending (Retail `W8.3`)** | `4/5` client families at `0.0` leaks (pooled tab-label truncation fixed across all flavors in `39feb45`); Retail `reputations` & `professions` `0.0` leaks, `8` legacy Retail tabs queued in `W8.3` |
| 8 | Performance testing | **Pass (Forever, TBC, Era/HC/SoD, Mists)** | Forever `0.0` leaks (`-38 KB`, `Gear` `5.2 ms` Lv 8); TBC `0.0` leaks (`1.0-4.1 ms` avg, `+7 KB`); Era/HC/SoD `0.0` leaks (`0.6-1.8 ms` avg, `+6-7 KB`); Mists `0.0` leaks (`0.5-2.6 ms` avg, `-0 KB`); `Rotation` `_catalogShipped` cache bug fixed |
| 9 | Compatibility testing | **Pass (All 5 client families / 7 versions)** | Forever `71542`, Retail `71586`, TBC `71321`, Era/HC/SoD `71313`, Mists `71317` all `0 fail` live `2026-12-22` |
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
- **Local install sync for `39feb45` fixes:** All 5 client families (7 versions) passed live `/ta test` on `2026-12-22`; Retail `PullPlanner.lua` and cross-flavor `Core/UI.lua` pooled tab-width fixes are pushed in PR `#111` and await local install sync.
- **WoW Forever Hardcore watch item (launches Feb 4):** `Core/Environment.lua`'s `TA.IsHardcore` currently checks `TA.IsClassicEra` only. Run `/ta probe` on Forever Hardcore after Feb 4 launch to confirm Hardcore and Self-Found detection APIs so `TA.IsHardcore`, `BagTriage` (suppressing AH/alt-mail when Self-Found), `DeathRecovery`, and `PvP` adapt cleanly.
- **Stale Dec 6 error-log entries:** Existing installs may still show 2 old `VersionCheck` lines from `2026-12-06`; clear with `/ta errors clear`.
- **Branch protection:** PRs `#110` and `#111` are CI-green and await GitHub approving review (`REVIEW_REQUIRED`) to merge into `test`.

---

## Rollback Plan

1. Every `-Install` via `Tools/build_flavors.ps1` automatically backs up `WTF\Account\*\SavedVariables\ToonAge*.lua` (last 10 snapshots) into `<WoW>\ToonAge_Backups\<client>\<timestamp>\`.
2. Schema migrations (`Core/Init.lua`) preserve unknown keys on downgrade (verified by `Tools/test_migrations.py`).
3. If a tagged release regresses, re-publish the prior known-good `v*` Git tag and restore the matching `ToonAge_Backups` snapshot if needed.
