# ToonAge — Master README & Living Work Tracker

> **Single Source of Truth** to prevent duplicate work across sessions, branches, and flavors.
> Update this file whenever a phase lands, a bug is fixed, or a milestone changes status.
> Never put private names, character names, personal PC paths, or secrets here (`Tools/check_pii_hygiene.py` enforces this).

- **Project:** ToonAge (`Sirc146/ToonAge`, GitHub · CurseForge `1734520` · Wago `56ndnjG9`)
- **Version:** `v2.0.0-dev.1` · **Language:** Lua 5.1
- **Lead Client:** **WoW Forever** (`1.60.1`, build `71542`, interface `16001`, `ToonAge_Camelot.toc`)
- **5 Live Shipped Flavors:** WoW Forever (`ToonAge_Camelot.toc`), Retail — Midnight (`ToonAge_Mainline.toc`), TBC Anniversary (`ToonAge_TBC.toc`), Classic Era / Hardcore / SoD (`ToonAge_Vanilla.toc`), Mists Classic (`ToonAge_Mists.toc`) · Legacy scaffolds: Cata (`ToonAge_Cata.toc`), Wrath (`ToonAge_Wrath.toc`)
- **Last Verified State:** `2026-12-20` · PR `#110` (`antigravity/sprint2-public-polish` @ `e2ac455` -> `test`) has both `verify` CI checks GREEN and awaits GitHub approving review (`REVIEW_REQUIRED` on `test` branch protection). Live Forever `1.60.1` build `71542` `/ta test` **`99 pass · 0 fail`** + `/ta probe` confirmed `C_Calendar`, `C_DateAndTime`, `C_TransmogCollection`, `C_MountJournal`, `C_AuctionHouse`, `C_DamageMeter`, and `GetNumSavedInstances` all LIVE. Stage 1 Leveling Companion + 34 `SpellRanks.lua` fixes on `antigravity/wave9-leveling-companion`.

---

## 1. Standing Rules (Non-Negotiable)

1. **Owner Approval Gate:** Only **the owner's direct word** approves pushes to GitHub, merges to `test`/`main`, flavor installs (`build_flavors.ps1 -Install`), deletions, or release tags (`v*`).
2. **Never Touch `_retail_`:** Only install to `_forever_` when testing Forever work; keep `_retail_` untouched unless explicitly instructed.
3. **Read-Only Honesty:** Never spend talent points, cast protected spells, modify Blizzard action buttons, or invent stat weights / fake BiS / raid-sim DPS scores. Mark uncertain facts `UNVERIFIED` or `UNKNOWN`.
4. **Strict Forever `1.60.1` API & Pool Invariants:**
   - Every `C_<NS>.<Method>` call in `ToonAge_Camelot.toc` MUST exist in `Data/Forever/ApiManifest.lua` (`Tools/test_enginegate.py`).
   - Guard combat-secret values with `issecretvalue` / `canaccessvalue`.
   - Only call `SetScript("OnClick", ...)` on `Button` objects (never `Frame`).
   - Reused tab frames MUST set `_laKind` (`0` `CreateFrame` churn on pass 2; `CountDescendants(content) == 0`).
   - Regenerate `Core/Init.lua` event routes via `python Tools/gen_event_routes.py` whenever adding events to `M.Events`.
5. **Hygiene:** Zero emojis in `.lua`/`.py`, zero `TODO`/`FIXME` placeholders, zero PII or personal PC paths (`Tools/check_pii_hygiene.py`).

---

## 2. Active Branch Stack (All Local / Unpushed Pending Owner Word)

Base: `origin/test @ 6eeb530` (do NOT drop/pop `stash@{0}`; do NOT rebase/force-push shared branches).

| Phase | Branch | Commit | Status | Summary |
|---|---|---|---|---|
| **1a** | `antigravity/phase1a-modern-azeroth-tokens` | `af313cc` | Done (local) | `Core/Theme.lua` Modern Azeroth tokens, 3 theme packs (`class` default, `toonage_gold`, `blizzard`), reduced motion, classic fallback |
| **1b** | `antigravity/phase1b-talents-plan-dock` | `f23608f` | Done (local) | Read-only Talents Plan Mode (`NodeDetail`, `PlanRoute`, `WhatIfRank`, `GetNextPlannedPoint`, pooled `TATalentDetailDock`) |
| **2** | `antigravity/phase2-modern-azeroth-shell` | `e1900ae` | Done (local, live-verified) | 68px Liquid Glass shell (`UI.lua`/`UIModern.lua`), 7 TGAs, `Now` lead tab, Settings drawer auto-fit + Appearance packs, Reputation standing bars, 2-col Professions batch UI, `Talents` `OnClick` Frame-vs-Button fix, `Media\glass` in `build_flavors.ps1` |
| **3** | `antigravity/phase3-talents-intelligence` | `1b19f9f` | Done (local) | `TalentIntel.lua`: Spell-Filter Pills + spotlight dimming, `Lxx` unlock badges, Sandbox (`+1/-1`, Shift/Right-Click, 51-pt cap), Multi-Milestone Roadmap, `Solo`/`Dungeon`/`PvP` Saved Plans -> `Now`, live tooltip Math + `Casts` + `Gear` dock callouts |
| **4** | `antigravity/phase4-inline-cleanup-pins` | `749c3dc` | Done (local) | Removed legacy Character popup row; inline XP/hr + ETA on Experience bar; inline `Since` delta on `Now`; inline `Gathering log` on `Professions`; filtered `"Attack Rank 1"`; toggle-to-clear Library & Light Feathers pins on `Scrolls` + auto-learn `Study` spots |
| **5** | `antigravity/phase5-spells-playbook` | `aa34b8e` | Done (local) | `SpellPlaybook.lua`: replaced Lv 10-19 Mage experimental disclaimer wall with working 9-class, Lv 1-60 Playbook (`Single Target`/`Opener`/`AoE`/`Emergency`/`DPS & DPM`, Spec cycler, live buff/wand checks, Casts & Trainer tags) |
| **6** | `antigravity/phase6-pvp-readiness` | `c68db43` | Done (local) | `PvP.lua` v2: Live Status/Flag/Timer/Zone/BG banner + `Now` Priority 1 alert, Forever BG brackets (incl. 15v15 Darkspear Islands), Readiness checklist (trinket/consumables/plan slot), untruncated utility racials, live spellbook CC counter map, Target Dossier |
| **7** | `antigravity/phase7-rubric-v2-and-hygiene` | `1bbaddb` | Done (local) | Unified Master Rubric v2 (`Docs/AUDIT_RUBRIC.md`, Part 1 + Part 2 Sections A-L + filled Forever/Remix professions matrix), `Tools/check_pii_hygiene.py`, `Tools/score_rubric.py`, `Tools/test_rubric_tools.py`, fixed TZ-flaky `test_harvest_capture.py` |
| **8** | `antigravity/phase8-loot-watch-and-libraries` | `b33fca7` | Pushed to `origin` | `LootWatch.lua`, all-continent Study libraries, regenerated `EVENT_ROUTES`, `MEDIA.md` (102 TGAs), `MASTER_README.md` |
| **9** | `antigravity/phase9-roadmap-backup-reagents` | `f87c0b9` | Pushed to `origin` | Roadmap `1.2` + `2A`: pre-install SavedVariables auto-backup in `build_flavors.ps1` (last 10 snapshots in `<WoW>\ToonAge_Backups\<client>\`); verified Forever reagent IDs `17020`/`17031`/`17032` in `Data/Forever/Reagents.lua` |
| **10** | `antigravity/phase10-enchants-and-factions` | `0bb4538` | Pushed to `origin` | Roadmap `2B`: `Data/Forever/Enchants.lua` + `Gear.lua` role-aware Forever Enchant Guide (Necklace, Off-Hand, Relics, Enchanter Rings, no gems); `Data/Forever/FactionRewards.lua` + `FactionTracker.lua` faction-filtered standing unlock milestones (`test_forever_enchants_factions.py` 52/52) |
| **11** | `antigravity/phase11-retail-midnight-fixes` | `a5c9cd3` | Pushed to `origin` (installed `_retail_`, `_forever_`, `_anniversary_`) | Retail `Midnight 12.x` fixes `R1`-`R7` + `build_flavors.ps1` Retail/PTR/Remix `Media\*` assets + TBC Anniversary live Reputation walk & clean `_anniversary_` sync (`test_retail_midnight_fixes.py`) |
| **12** | `antigravity/phase12-combat-suggest-hud` | `d8c0f89` | Pushed to `origin` | Option A 9-class Live Combat Suggest HUD (opt-in: Prep out of combat, Blizzard `C_AssistedCombat` in combat), single-copy 60k Modern Azeroth `ToonAgeCopyWindow`, Professions scroll-flash fix & trainer tier reminders, `Journey.lua` secret-string guard, `LootWatch.lua` icon layering + width fix, Gear <-> Professions <-> Reputation sourcing, 20 sourced Forever Rare Gear Quests (`Data/Forever/RareGearQuests.lua`), cross-flavor Socket/JC BoP gem audit |
| **13** | `antigravity/phase13-trainers-and-mage-portals` | `1576881` | Pushed to `origin` | All-9-class faction & location-aware Class Trainer Locator (`Data/Forever/Trainers.lua`, `SpellPlaybook.lua`, `Now.lua`), Mage Teleports & Portals training reminders (Lv 20/30/40/50 + Dalaran), 1-click toggle-to-clear `ForeverPins:ToggleTargetPin` waypoints (`test_forever_trainers_portals.py`) |
| **S1** | `antigravity/sprint2-public-polish` | `c2ec567` | Pushed & installed | Sprint 1 performance hardening (unit-filtered auras, idle-zero HUD/tickers, playbook cache, debounced dungeon pins), Season 1 PvP Rank Points & Honor currency, vendor emerald upgrade highlights |
| **S2–S3** | `antigravity/sprint2-public-polish` | `d332d89` | Pushed & installed | Reputation-style Professions + Per-Profession Pins, Dev-Mode gate, Quick Start (`?`), 39 Forever Library Books, live Comprehension `StatBar`, all 20 Classic/Forever Dungeon Quest pins, lossless Forever build `71139` harvest import (`425` spell chains / `2,060` ranks, `734` items, `8` skill lines) |
| **UI + Era** | `antigravity/sprint2-public-polish` | `01d2240` | Pushed & installed | Unified Forever 3D portrait sidebar, `DataRow` dynamic value width, non-truncating title-bar badges, Retail Reputation/Gear/Weekly/Talents polish, TBC Title Case headers + `StatBar` attributes, and graduated **Classic Era / Hardcore / SoD (`11509`)** to full 9-tab Lv 60 advisor |
| **Mists + CB** | `antigravity/sprint2-public-polish` | `a46b6fd` | Pushed & installed | Mists shared `Settings.lua`, 3D Character sidebar, pooled `Gear`/`Guide`/`PetCare`, 5-digit Reputation column width, Forever `SpellRanks` fixes, removed manual `ProfessionBatch` from Forever TOC, added `CraftBuddy` to `AddonBridge` |
| **Release Prep** | `antigravity/sprint2-public-polish` | `190b656` | Pushed & installed | Synchronized `.pkgmeta`/`release.yml`/`build_release_layout.ps1` exclusions (`deepseek-tui`, `_workflows`, `.agents`, `Releases`), CI `test` gate in `release.yml`, multi-TOC version bump in `release.ps1`, Forever Addon Compartment, verified `Docs/LAUNCH_AND_MAINTENANCE_GUIDE.md` |
| **Discord Copy** | `antigravity/sprint2-public-polish` | `31410ed` | Pushed & installed | Fixed Forever `Legacy.lua` forward ref (`InferTreeName`), added 100% lossless `<2k` Discord split pagination (`Split (<2k)` / `Prev` / `Next`) in `ToonAgeCopyWindow` & `/ta test discord` |
| **Waves 1–4** | `antigravity/sprint2-public-polish` | `9d0954a` | Pushed & installed | 81-file 5-flavor audit repair: removed dead Settings toggles/buttons & unwired `VersionCheck`, fixed `ContextAction` `ClearOverrideBindings`, fixed Forever `Legacy` textures/`Talents` 3-tree headers/`TalentIntel`/`MageSuggest`/`SessionCheck`/`StatPriority`/`Now`, fixed TBC Expertise/Armor/Spell schools/`AutoEquip`, fixed Mists duplicate `QuestTracker` stubs/compass rotation/`Character`/`Gear`, hardened Retail Midnight secret values/Vault enums/`TooltipScorer`/`AutoEquip`/`intro.lua` |
| **Wave 5** | `antigravity/sprint2-public-polish` | `67e7d74` | Pushed & installed | Fixed `Utils.SpellRankDisagreements` (`r.n` vs index — 0 remaining Forever spell-rank warnings), combined-bag `GearAdvice`, TBC ranged hit cap & `/ta role`, Retail `TalentsHelpers`/`CoordResolver`/`NavHud`/`DungeonTalents`/`AltQuickStart`/`DungeonGear`/`WorldQuests`/`Weekly`/`GearSets` |
| **Wave 6** | `antigravity/sprint2-public-polish` | `c71f7d9` | Pushed & installed | Live-synced `Layout.lua`/`UIModern.lua` theme refs, pooled `RebuildTabs`/`RefreshSettingsDrawer`/`Settings.lua`/`UIModern.RebuildDrawerChild`/`Restock`/`Heirlooms`/`WorldQuests`/`AltTracker`/`Delves`/`Weekly`/`Rotation`/TBC tabs, added opt-in Automation Settings toggles, populated Era `WeaponSkills`/`SubTypeToSkill`/`Professions`, added Mists `GatherTracker:GetSummary()`/bag upgrades/guide level+race filters, removed fake Retail `DungeonGear` IDs & `639` ilvl |

---

## 3. Forever Tab & Module Ownership Map (Do Not Duplicate)

| Tab / Feature | Primary Files | Shared Data / Cross-Tab Feeds |
|---|---|---|
| **Shell & Theme** | `Core/Theme.lua`, `Core/UI.lua`, `Core/UIModern.lua`, `Core/Layout.lua` | Drives all tabs; Settings Appearance switcher updates live |
| **Now (Lead Tab)** | `Modules/Forever/Now.lua` | Pulls from `ForeverSessionCheck:Summary`, `ForeverRotation:TrainableNow`, `ForeverTalents.GetNextPlannedPoint`, `ForeverPvP.GetAlert`, `ForeverCharacter`, `DataHarvester` |
| **Character** | `Modules/Forever/Character.lua` | 3D portrait sidebar (`RenderSidebarPublic` shared across tabs), inline `XPTracker` rate/ETA, stats, weapon/Defense skills |
| **Gear** | `Modules/Forever/Gear.lua`, `StatPriority.lua`, `GearAdvice.lua` | Equipped totals, upgrade arrows, defers to Polestar/Pawn via `AddonBridge` |
| **Professions** | `Modules/Character/ProfessionBoard.lua`, `ProfessionSkills.lua`, `Data/Forever/ProfessionPins.lua` | Reputation-style progress bars, Next Tier alerts, 1-click Profession Pins, inline `GatherTracker:GetSummary` Gathering log (coexists cleanly with `CraftBuddy` via `AddonBridge`) |
| **Reputation** | `Modules/Progression/FactionTracker.lua` | Standing colors/badges, client group headers, in-tier progress bars |
| **Talents** | `Modules/Forever/Talents.lua`, `Modules/Forever/TalentIntel.lua` | Pooled tree, Filter Pills, `Lxx` badges, Sandbox/Saved Plans (`TA.charDB.talentPlans`), live Math/Casts/Gear dock |
| **Spells** | `Modules/Forever/SpellPlaybook.lua`, `Rotation.lua`, `MageSuggest.lua`, `MageGuidance.lua` | 9-class Playbook, live buffs/wand, Tooltip DPS & DPM, Trainer Due, Bar Rank Check, optional research draft toggle |
| **PvP** | `Modules/Forever/PvP.lua` | Live flag/zone/BG context, Forever brackets (WSG/AB/Darkspear/AV), trinket/consumables readiness, spellbook-aware racial clashes, Target Dossier |
| **Scrolls** | `Modules/Forever/Scrolls.lua`, `Restock.lua`, `Pins.lua` | Tooltip-parsed scroll verdicts, Comprehension (`3012`), reagent restock, toggleable nearest Library & Light Feathers AH pins + Study auto-learning |
| **Casts** | `Modules/Forever/CastLog.lua` | Out-of-combat fight cast recorder (feeds `TalentIntel` & `SpellPlaybook`) |
| **Harvest** | `Modules/Infrastructure/Harvester.lua`, `Modules/Harvest/*` | Client data recorder & export (`Data/Forever/*.lua`) |
| **Dungeon Loot Watch** | `Modules/Forever/LootWatch.lua` | Private pooled toast (`TALootWatchToast`, `/ta lootwatch`, Settings toggle), resets per run |
| **Settings** | `Modules/Infrastructure/Settings.lua` | Auto-fit drawer, Appearance packs, Loot Watch toggle/preview, Quick Actions |

---

## 4. Rubric v3 Baseline Scores (Historical v2 Verified `2026-12-06` at `c71f7d9`)

Full criteria, approval levels, 8 hard fails, 15-phase workflow, defect severity, and Master Release Record live in [Docs/AUDIT_RUBRIC.md](AUDIT_RUBRIC.md). Run `python Tools/score_rubric.py --release-record` anytime to re-measure the automated Part 1 gates.

- **Automated Part 1 (`Tools/score_rubric.py`):** **9.6 / 10.0** (`0` Hard Fails · `8/8` TOCs · `100/100` test suites · `0` PII findings across 520 files).
- **Honest Manual Audit Part 1 (All 5 Flavors + Live Screenshots `c71f7d9`):** **7.3 / 10.0** *(Automated tests pass, but live screenshots & line-by-line review surfaced real gaps in `#2` API/Secret Safety `5.5`, `#4` Frame Pooling `6.0`, `#5` Data Honesty `6.5`, and `#7` UX & Modern Azeroth Craft `5.5` — all queued in Wave 7 & Wave 8 to bring honest Part 1 to `>= 9.2 / 10.0` before `v2.0.0` tag).*
- **Honest Manual Audit Part 2 (Game Data by Flavor at `c71f7d9`):**
  - **WoW Forever (`16001`):** **8.2 / 10.0** (Target after Wave 7: **9.4+**)
  - **TBC Anniversary (`20506`):** **6.8 / 10.0** (Target after Wave 7: **9.0+**)
  - **Classic Era / HC / SoD (`11509`):** **6.5 / 10.0** (Target after Wave 7: **8.8+**)
  - **Mists Classic (`50504`):** **5.6 / 10.0** (Target after Wave 7–8: **8.8+**)
  - **Retail — Midnight (`120107`):** **5.2 / 10.0** (Target after Wave 7–8: **8.5+**)

---

## 5. Roadmap to 10 / 10 (Rubric v3 Working Queue)

Criterion-by-criterion path from **9.6 / 10.0** (automated) / **Conditional** release decision to **10.0 / 10.0** across all 3 approval levels (full record in [Docs/RELEASE_RECORD.md](RELEASE_RECORD.md)):

| # | Criterion (Wt) | Now | Gap to 10.0 | Track / Next Action |
|---:|---|---:|---|---|
| 1 | Multi-Flavor Stability (15) | `9.0` | Fresh live `/ta test` on TBC, Era, Mists, Retail (Forever `71542` passed `100/0`) | **Track C (Owner Live)** |
| 2 | API, Secrets & Compliance (10) | `10.0` | Static gate `test_blizzard_compliance.py` wired; re-check after any patch-day bump | Done (automated) |
| 3 | Tests, Mutate-Red & CI (10) | `10.0` | `106/106` suites green incl. mutate-red compliance & data honesty proofs | Done (automated) |
| 4 | Perf, Memory & Pooling (8) | `9.5` | Re-measure Forever `Gear` & `Spells` rebuild `<16.6 ms` after new link/catalog caches; migrate 7 Retail tabs (`W8.3`) | **Track A -> B** |
| 5 | Data Honesty & Provenance (10) | `9.5` | `test_data_honesty.py` wired; verify Skyborne racials, Forever boss caps (`17%` hit), & Phase 1 Gear Engine | **Track B (Data)** |
| 6 | Cross-Tab Cohesion & Deferral (8) | `9.5` | `AddonBridge:HasGearScorer()` added (`19` rows); wire tooltip `%` suppression into Phase 1 Gear Engine | **Track B (Gear Engine)** |
| 7 | UX, Modern Azeroth & Access. (10) | `9.5` | Complete `W8.3` Retail `TA.Layout` migration + Gilder/Prism sign-off | **Track B -> C** |
| 8 | SavedVariables & Migrations (6) | `10.0` | Schema v2 + downgrade guard + `ToonAge_Backups` active | Done (automated) |
| 9 | Security, PII & Asset Licensing (8) | `10.0` | `check_pii_hygiene.py` `0` findings enforced in CI | Done (automated) |
| 10 | Git Discipline & Approval (7) | `9.5` | Approve & merge PR `#110` + PR `#111` -> `test`, soak -> `main` on owner word | **Track C (Owner Gate)** |
| 11 | Release & Packaging (5) | `9.0` | Verify live CurseForge (`1734520`), Wago (`56ndnjG9`), and WowUp Hub install/update on `v2.0.0` tag | **Track C (Distribution)** |
| 12 | Docs & Living State (3) | `10.0` | [RELEASE_RECORD.md](RELEASE_RECORD.md) + [AUDIT_RUBRIC.md](AUDIT_RUBRIC.md) v3 + `MASTER_README.md` synced | Done |

Check items off here as they complete so nothing is rebuilt twice.

### Part 1 — Addon & Engineering (`9.6 -> 10.0`)
- [x] **1.1 Live In-Game Sign-Off (Forever, Retail, TBC, Mists):** Verified `/ta test` with `0 fail` on Forever (`94 pass`, `0.0` leaks), TBC (`89 pass`), Retail (`73 pass`), and Mists (`71 pass`) — Classic Era / Mists post-polish spot-check queued before `v2.0.0` tag.
- [x] **1.2 Automatic Pre-Install SavedVariables Backup:** Added timestamped `WTF\Account\*\SavedVariables\ToonAge*.lua` backup (last 10 snapshots in `<WoW>\ToonAge_Backups\<client>\`) before `-Install` in `Tools/build_flavors.ps1` -> Criterion `#8` `9.0 -> 10.0`.
- [x] **1.3 Living State Sync:** Created canonical `Docs/MASTER_README.md`, `Docs/LAUNCH_AND_MAINTENANCE_GUIDE.md`, and root `CHANGELOG.md` -> Criterion `#12` `9.0 -> 10.0`.
- [x] **1.4 Feature Branches Pushed to GitHub (`origin`):** Pushed `antigravity/phase1a-*` through `antigravity/sprint2-public-polish` to `Sirc146/ToonAge` (`test`/`main` untouched pending owner merge approval).
- [ ] **1.5 Approved PR Merges & `v2.0.0` Release Tag:** Merge approved PR into `test`/`main` and tag `v2.0.0` on owner's direct word -> `#10` & `#11` `-> 10.0`.

### Part 2 — Forever `1.60.1` Character & Game Data (`9.5 / 10.0`)
- [x] **2A. Reagents & Consumables Data (`G: 6.0 -> 8.5`):** Verified Forever item IDs against `db.icy-veins.com/wow-forever/items/*` for `Arcane Powder` (`17020`), `Rune of Teleportation` (`17031`), and `Rune of Portals` (`17032`) in `Data/Forever/Reagents.lua` — zero `UNKNOWN` rows on `Scrolls`! *(Remaining for `9.5`: campsite buff stacking & expanded First Aid potions catalog.)*
- [x] **2B. Forever Enchants & Faction Rewards (`J: 5.0 -> 9.0`, `F: 6.5 -> 9.0`):** Added sourced `Data/Forever/Enchants.lua` (Necklace, Off-Hand, Class Relics, Enchanter Rings, zero-gems note) wired into `Modules/Forever/Gear.lua`, plus `Data/Forever/FactionRewards.lua` (Darkspear Raiders, Theramore Expeditionary Force, WSG/AB/AV, Argent Dawn, Thorium Brotherhood, Timbermaw Hold) wired into `Modules/Progression/FactionTracker.lua` with Horde/Alliance filtering & next-tier tooltips (`test_forever_enchants_factions.py` 52/52).
- [x] **2C. Multi-Class Spell Ranks & Generalized Live Combat Suggest HUD (`B: 8.0 -> 9.5`, `L: 9.5 -> 10.0`):** Imported verified build `71139` spell rank chains across all 9 classes (`425` spells / `2,060` ranks) into `Data/Forever/SpellRanks.lua`; generalized Combat Suggest HUD to all 9 classes with in-tab toggle.
- [x] **2D. Live Client Probes for PvP Currency & Profession Skill IDs (`K: 7.5 -> 9.5`):** Wired live Season 1 Rank Points (Major Faction `2800`) and Honor currency on `PvP.lua`, plus 8 confirmed `C_SkillInfo` profession skill lines in `Data/Forever/ProfessionSkills.lua`.
- [ ] **2E. Optional Google Docs Mirror:** If Google Docs plugin is connected later, sync this file's sections to a read/review mirror in Google Drive while keeping `Docs/MASTER_README.md` as the git source of truth.

### Part 3 — Retail (`Midnight 12.x`) Priority Fix Track (Audited from 10 Live Screenshots `2026-11-21`)
- [x] **R1. Settings & Modern Azeroth Shell Sync:** Synced Phase 2 Modern Azeroth shell + auto-fit Settings drawer (`FitStateLabel` + height clamp) to Retail.
- [x] **R2. Character Tab Versatility % Bug:** Fixed `GetVers()` in `Modules/Character/Character.lua` to call `GetCombatRatingBonus(29) + GetVersatilityBonus(29)` with enum `CR_VERSATILITY_DAMAGE_DONE` (`29`) instead of passing the rating number.
- [x] **R3. Rotation Tab Blank for Non-Rogue / Healer Specs:** Updated `Modules/Combat/Rotation.lua` to render Midnight reference priorities with an explicit `"Reference guide (unverified)"` banner (noting Blizzard Assisted Combat drives live combat), keeping `"No suggestions for this spec"` only when a spec truly has no data.
- [x] **R4. Professions Tab `0 / 100` & Clipped Expansion Tooltip:** Seeded Midnight's current expansion segment from `GetProfessionInfo` when child skill lines return `0`, fixed `RankOf` fallback in `ProfessionBoard.lua`, and switched `L:ProfessionCard` tooltip to `ANCHOR_CURSOR` + `SetClampedToScreen(true)`.
- [x] **R5. Weekly Great Vault Thresholds & Ready Banner:** Derived Great Vault labels dynamically from live `tier.threshold` (`Kill 2/4/6` for Midnight Raid) and clarified `"Claim last week's Great Vault reward!"` (`Prior week`).
- [x] **R6. Gear Tab Layout & Cosmetic Slot Noise:** Marked `Shirt`/`Tabard` as `isCosmetic = true` (never flagged red `"Missing Item"`), cleaned up single-line `"GEAR ADVISOR"` header with zero button overlap, and hid empty `"No heirloom upgrades"` card at max level (`Lv 80+`).
- [x] **R7. Guide & Reputation Tab Polish:** Gated Chromie Time `(Suggested)` badge to `level < 80` in `QuestTracker.lua` and populated Retail Reputation's sidebar via `L:CharacterSidebar(side)` in `FactionTracker.lua`.

### Part 4 — Wave 7: Full 5-Flavor Stabilization, Live Screenshot Fixes & UI/UX Cohesion (Shipped @ `2196a9c`, Rubric v2 `9.6 / 10.0`, `101/101` tests)
*Sourced from the post-Wave-6 (`c71f7d9`) line-by-line 5-flavor audit, dedicated UI/UX scorecard, and 6 live `/ta test` passes + 5 live client screenshots (`2026-12-06`).*

- [x] **W7.1 Core Safety, Copy Window & Event Fixes (All 5 Flavors):**
  - Fix combat-lockdown `_laSecure` recycling in `Core/UI.lua` (`RebuildChild`), `Core/Layout.lua` (`ReleasePane`), and `Core/UIModern.lua` (`RebuildDrawerChild`), plus `PetCare` `RegisterForClicks("AnyUp")`.
  - Release override keybinds when `ContextAction` hides (`Paint(nil)` -> `ClearOverrideBindings`) and guard `EnsureButton()` / key-capture against combat.
  - Replace `UI.lua` `Plain()` with `U.StripMarkup()` (stop raw `|H`/`|T` leaks), add read-only `OnTextChanged` restore in `ToonAgeCopyWindow` (pressing `W` won't wipe reports), show `Clear Errors` only on error views, and route `ErrorLog` through `ToonAgeCopyWindow`.
  - Fix `Init.lua` empty `EVENT_ROUTES` blackhole (`COMBAT_RATING_UPDATE`, `UNIT_ATTACK_POWER`), `PLAYER_LOGOUT` `elseif`, double `ErrorLog:Log`, `ErrorLog` non-string error guard, and `Utils.SafeGetNum`/`SafeCall` secret-value crashes.
  - Fix `TestHarness` `SuiteSettings` false-FAIL when a module is toggled off, `Analytics.lua` `modules:loaded` / `errors:session`, `RotationLists.lua` `C_SpellBook.IsSpellKnown` + `TA.Compat.GetSpellInfo`, and `Harvester` `< Prev`/`Next >` UI refresh.
- [x] **W7.2 Live Screenshot & Core UI/UX Polish (All 5 Flavors):**
  - Fix **Background Opacity** floor/sync (raise readable floor from `0.15` to `0.50` / default `1.00` AAA contrast and sync Settings drawer opacity so the main window never goes invisible while the drawer stays solid dark).
  - Fix **drawer-on-drawer collision**: suppress `ToonAgeDrawer` (Guide Tracker) whenever `TASettingsDrawer` opens, and anchor `ToonAgeDrawer`'s edge toggle outside the drawer with corrected chevron direction + tooltip.
  - Fix **Settings Drawer** text wrapping & collisions: fix truncated `QUEST AUTOMATION` toggle labels on Classic, dynamically measure `ncNote` & footer `note` (stop collision with `"Run setup wizard"` and bottom clipping), preserve scroll on toggle (`preserveScroll = true`), use dedicated `"settings"` pool key, deduplicate the 7 repeated module toggles, gate individual `COMBAT`/`GEAR` rows, add `Reduced Motion`, `Visible Tabs` (retire dead `OpenOptionsFrame`), and `repairFromGuild` toggles, hide `Accent theme pack` in Classic, hide `GUIDE ADDONS` on Forever, and pool `AddonBridge:DrawReport` + `ContextAction:DrawKeybindRow`.
  - Fix **Tab Bar & Theme Cohesion**: clamp `btn.label` right edge when scaled down (stop label bleed at 12+ tabs), add `Legacy` tab icon (`TAB_GLYPH`), add tab hover tooltips, standardize `Theme.lua` `glass.rim` (`shell_rim`/`sheet_rim`), fix Classic `_glassFrost` `FrameLevel`, theme `Layout.lua` (`StyleButton`, `SectionHeader`, `Divider`, `CapBar`, `CharacterSidebar`) & `ShowQuickStart`/`Self-test` button, fix `L:CapBar` / `L:DataRow` / `L:ProfessionGearRow` wrapping & `TOPRIGHT` anchoring, and replace hardcoded `"Fonts\\FRIZQT__.TTF"` with `STANDARD_TEXT_FONT`.
- [x] **W7.3 WoW Forever (`16001`) Fixes:**
  - Fix `MageSuggest` `OnUpdate` dying on hidden frame (reload/login/empty combat) and stop showing an empty black 64×76 box when `C_AssistedCombat` is `nil`.
  - Fix `Forever/Gear.lua` Wave 6 `TA.GearAdvice` lookup (vendor tooltip dedup) and `FullInfo(link)` OH weapon + held-item enchant check.
  - Fix `SessionCheck:Summary()` missing `self._loginSnap or` (6s `Now` tab reset), `Pins.lua` unfiltered `UNIT_SPELLCAST_SUCCEEDED` secret hazard, `GearAdvice` class/DW/2H/`sameAs` checks, `LootWatch` `|cnIQ...:` link parsing, and `Modules/Automation/RestOptimizer.lua` 8× rate (`0.00625/hr`) + false quest-XP copy.
  - Fix `Character.lua` school-specific Spell Power/Crit (`2..7` max instead of Arcane-only), `Talents.lua` Warlock 11-col headers + 18px scroll drift + `whyBar`/`MountDetailDock` wrapping, `Legacy.lua` dock wrapping, `Restock.lua` Mage-only reagent class filter, and `CastLog.lua` stale beta/Lv-20 warning + instant-cast active time.
- [x] **W7.4 TBC Anniversary (`20506`) & Classic Era (`11509`) Fixes:**
  - Fix `TBC/Gear.lua` symmetric `adjGaps` scoring (score both equipped & candidate against `adjGaps`), add `ITEM_MOD_DAMAGE_PER_SECOND_SHORT` & `ITEM_MOD_FERAL_ATTACK_POWER_SHORT` weights + stop Healer SP double-count, fix Druid Polearms / DW / Relic checks & 1H-vs-2H `worstSlot`, and drop unneeded `Heirlooms` card on TBC (`0.0` leaks on all 12 tabs!).
  - Fix `TBC/StatCaps.lua` 4× Expertise bug + polluted `GetExpertiseRatingPerPoint()` + parry cap (`20`/`56`), and update TBC 2.4.3 racials (`+5 Expertise` / `+1% Crit`) in `TBCRaces.lua` / `WeaponSkill.lua` / `RaceAdvisor.lua`.
  - Fix `TBC/AutoEquip.lua` (guard 2H on slot 17, enforce class/DW/minLevel/proc checks, stop ilvl-vs-score mixing) and `AutoQuest.lua` (`QUEST_GREETING` complete-only active check + stop ilvl-vs-score mixing + pool `Render()`).
  - Fix Classic Era `RotationBoard` for Lv 1–19 (clear unspecialized / low-level explanation note), `Vanilla/Gear.lua` 2H/DW/Relic/Weapon DPS checks, `Vanilla/StatCaps.lua` level-appropriate display + `/ta role` override, and `Data/Vanilla/VanillaStats.lua` `tier = "secondary"` key for `SkillScan` (kept authentic item-level ladder in `PetFoods.lua`).
- [x] **W7.5 Mists of Pandaria Classic (`50504`) Fixes:**
  - Implement `InitDrawerMode` / `UpdateDrawer` in `Mists/QuestTracker.lua` so the default Unified HUD Guide Tracker drawer renders live steps instead of a blank box!
  - Fix `Mists/Character.lua` & `Mists/Gear.lua` for unchosen/initial spec IDs (e.g. `1448` Lv 21 Hunter showing `Intellect` as Primary — fall back to class primary stat `Agility` and show clean spec-unlock message on `Rotation`).
  - Fix `Mists/QuestTracker.lua` `type="quest"` auto-advance (`IsReadyForTurnIn`), Horde faction check in `AutoSelectGuide`, `autoRewardPick = false` honor + combat-safe `CloseQuest`/`WatchFrame`, `ShouldShowStep` class filtering on Wandering Isle, and `_stepRing` vs `x` close button collision.
  - Fix `Mists/CoordResolver.lua` step-aware cache key (stop `"questID:0"` collision), `Mists/Arrow.lua` subzone `coordMap` bug + `coord=nil` `CoordResolver` fallback (49 steps), `Mists/Gear.lua` `claimedBags` `_` vs `:` mismatch + `SP`/`DPS` weights + `"Equipped Gear"` header placement + Shield/Weapon/Ring2 checks, `Mists/AutoEquip` scale mixing, `Mists/Character.lua` healer/caster/hunter stat APIs, and `FactionTracker` Exalted `0/999` full bar.
- [x] **W7.6 Retail — Midnight (`12.1.7` / `120107`) Hardening:**
  - Bump `ToonAge_Mainline.toc` `## Interface: 120107, 120105, 120100, 120001`.
  - Replace all 6 raw removed global item calls (`AutoEquip`, `QuestRewardAdvisor`, `GearSets`, `QuestTracker`, `AltQuickStart`) with `C_Item.*` / `TA.Compat.*`.
  - Fix inverted `NavHud.lua` secret guard (`tonumber(rawPx)` crash), `AntTrail` secret guards + compass sign, `CoordResolver` `nil`-key crash + `GetMapPosFromWorldPos` arg order, `Arrow`/`NavHud` `coord=nil` bypass (490+ Midnight steps), `PullPlanner` combat/instance/secret guards, and `CombatRecorder`/`CombatState`/`Gear` secret checks.
  - Fix `Gear.lua` & `Rotation.lua` direct `self:Render` stacking pooled buttons (route through `TA:QueueUIRefresh` / `ReleasePane`), `Gear.lua` Target Scouter `ilvlBox` overlap & sidebar `hint` overlap, `Weekly.lua` `AddTask` & Vault ilvl, `GuideContextMenu` `ownerRegion.id` & `addon:ToonAge:` hover regex, `TalentsPvP` Class Tree / PvP Talent APIs, `WorldQuests` sidebar title/reward overlap, `Delves` card overflow, and `Heirlooms` secure button pooling & scroll clipping.

### Part 5 — Wave 8: Deep Retail Legacy Tab Migration, CI Guardrails & `main` Sync (Post-Wave 7)
- [x] **W8.1 Permanent Regression Guardrails (`Tools/test_audit_invariants.py` + CI):** Added automated checks for unregistered `TA:GetModule("...")` names, bare removed Retail 12.x globals (`GetItemInfo*`/`GetDetailedItemLevelInfo`), missing `Media\*` asset paths, sparse `ipairs(GetProfessions)` loops, and Blizzard-frame `SetScript` taint, plus added `Tools/check_pii_hygiene.py` to `.github/workflows/ci.yml`.
- [x] **W8.2 Harvester Wave 9/10 & Calendar API Probe:** Added 1-click `wave9apis` probe in `Modules/Harvest/Packs/Forever.lua`; live Forever `1.60.1` build `71542` `/ta probe` (`2026-12-19`) confirmed `C_DateAndTime`, `C_Calendar`, `C_TransmogCollection`, `C_MountJournal` (`136` mounts), `C_AuctionHouse.IsThrottledMessageSystemReady`, `C_DamageMeter` (`30` sessions), and `GetNumSavedInstances` are all LIVE (`C_Reputation.GetFactionDataByID(72)` nil, `GetFactionInfoByID` missing).
- [ ] **W8.3 Migrate Remaining 7 Legacy Retail Tabs onto `Core/Layout.lua`:** Convert `Character`, `Guide`, `Gear`, `Talents`, `Rotation`, `Delves`, `Weekly`, and `Pets` off raw `CreateFrame` onto pooled Modern Azeroth `TA.Layout` (`0.0` leaks across all 10 Retail tabs + unified theme + central secret-string protection).
- [ ] **W8.4 Mists & Retail Content Polish:** Add Mists `CutsceneSkip`/`AutoMount` Settings toggles & Guide tab switcher; fix `Mists/GatherTracker` mob-loot filter & skinning tracking; fix Retail `DungeonGuide` unknown-instance popup in Midnight dungeons; evaluate trimming ~1.2 MB unused `Data/Retail/Midnight/professions/*.lua`.
- [ ] **W8.5 Owner-Approved Orphan Cleanup & `main` Branch Sync:** Removed 6 verified 100%-unreferenced orphan files in `e2ac455` (`VersionCheck.lua`, `test_version_check.py`, `Update-ToonAge.bat`, `Send-ToonAge-Test.bat`, `TAG_Exiles_Reach.lua`, `BlockWatch.lua`); retained 6 files still referenced by active tests/contracts (`ToonAge_Wrath.toc`, `ToonAge_Cata.toc`, `Data/TBC/StatWeights.lua`, `Modules/Character/ProfessionBatch.lua`, `Modules/Harvest/Domains/TalentTrees.lua`, `Modules/Mists/Settings.lua`). PR `#110` (`antigravity/sprint2-public-polish` -> `test`) has both `verify` CI checks GREEN and awaits GitHub approving review (`REVIEW_REQUIRED`); `test -> main` remains gated on soak + reviews + owner word.

### Part 6 — Wave 9: High-ROI Quick-Win Elevators (Forever + Retail)
*Verified against `c71f7d9` crawl (excluding 11 features already shipped on `antigravity/sprint2-public-polish`).*

- [ ] **W9.1 `/simc`-Style Character Export (`#3`):** Add `/ta simc` and Gear-tab Export button outputting gear/talents/stats/bags into `ToonAgeCopyWindow` (bridge to MythicSim / Raidbots / Timesaver.gg; Forever + Retail).
- [ ] **W9.2 Transmog `"Can I learn this?"` Tooltip Line (`#10`):** Add lightweight `C_TransmogCollection` appearance-known status line to `GearAdvice` (Forever) and `TooltipScorer` (Retail); coexist with CanIMogIt.
- [ ] **W9.3 Forever Instance Lockout Tracker (`#43`):** Surface `GetNumSavedInstances` / `GetSavedInstanceInfo` raid/dungeon lockouts and reset timers in `Now` & `Character` (supports Barrow Deeps 10, Hyjal Summit 20, Onyxia 40).
- [ ] **W9.4 Wire Safe Automation Modules to Forever (`#39`):** Wire flavor-neutral `VendorAssist` (`C_Container`) and `AutoQuest` (and `AutoMount` if `W8.2` confirms `C_MountJournal`) into `ToonAge_Camelot.toc` with zero `Data/Retail` dependencies.
- [ ] **W9.5 Forever Target Inspect (`#16`):** Port `CanInspect` / `NotifyInspect` / `INSPECT_READY` target gear inspection from Retail `Gear.lua` into `Modules/Forever/Gear.lua` with full secret-value degradation.
- [ ] **W9.6 Forever Consumables & Pawn String Import (`#19`, `#21`):** Stage 1 XP/Rested buff tracker (`Well-Fed`, `Cozy Sleeping Bag` stacks, `Sayge's Dark Fortune`, `Ribbon Dance`, `Well Rested` Legacy perk) implemented in `Modules/Forever/LevelingHelper.lua` (shown in `Now` + `Character` Experience bar, hidden at Lv 60). Still queued: sourced `Data/Forever/Consumables.lua` (elixirs, food, oils, potions, First Aid poultices, campsite stacking rules per Rubric `G`). **Phase 1 Honest Gear Evaluation Engine (`Modules/Gear/HonestGearEngine.lua`) implemented on `antigravity/phase1-honest-gear-engine`** (ready for live Forever `/ta probe` + `/ta test` + hover verification):
  - **Coexist & suppress duplicate `%`:** Detect `kind = "gear_score"` addons via `AddonBridge` (`Polestar`, `ForeverLevelingBiS` verified on disk; `Pawn`, `PawnDynamic`, `GlassGear`, `GearSetImprover` `UNVERIFIED`). When any is active, suppress ToonAge's tooltip `%` line; when none is active, show `%` labeled estimate (`sum stat * weight`).
  - **User-supplied weights:** Standard `Pawn:v1:` paste + `{ source, date, bracket = "leveling" | "endgame" }` stored account-wide per `flavor -> class -> spec`. Flag `[Stale]` after **30 days OR client build change** (whichever comes first). Zero baked-in BiS.
  - **Pair-slot & guardrails:** `1H` vs worn `2H` pairs with best usable bag `OH` (`"with [Bag OH]"`, fallback standalone + `"needs off-hand"`); Rings/Trinkets show **both** slots + `Unique-Equipped` check; live cap-crossing checks (`UNVERIFIED` tagged until client-confirmed) and live tooltip set-bonus break/complete warnings.
  - **`Now` card & Legacy awareness:** Bag upgrades + unbound alt BoEs (fallback `"ilvl only -- no alt weights"` with usable armor/weapon match when alt lacks weights) + Legacy perks affecting gear/repair/enchant prep (harvest-verbatim only).
- [ ] **Upcoming Forever Content Notes (per Blizzard, Dec 2026):**
  - **WoW: Forever Hardcore Ruleset (launches Feb 4, 2027, 3:00 pm PST — `/ta probe` checklist, zero guessed APIs before launch):**
    - `Core/Environment.lua`: probe `C_GameRules.IsHardcoreActive()` and the Self-Found buff on Forever Hardcore (`TA.IsHardcore` is currently Classic Era-only).
    - `BagTriage` & `HonestGearEngine`: when Self-Found is active, suppress Alt Mail, AH, trade, and player-enchant prompts (permanently disabled at an Apprentice Watcher in Ironforge/Darnassus/Orgrimmar/Undercity).
    - `ForeverLegacy`: surface the one-way Hardcore Legacy boundary (non-HC points unavailable in HC; 12 HC-only Legacy points at launch; shared achievements earned in HC transfer out to non-HC).
    - `ForeverPvP`, `DeathRecovery` & `ForeverDungeonPins`: hide disabled BGs/Battlemasters in HC (explicit `/pvp` opt-in + `/makgora` `String of Ears` Lv 19+/5-lvl range only), respect permadeath/ghost one-way transfer, 24-hour sub-60 dungeon lockouts (no Lv 60 with <60), no Paladin Bubble Hearth, and Lv 60 titles (`the Undying` / `the Lone Survivor`).
  - **Feast of Winter Veil (Dec 15 – Jan 2 — queued `CalendarEvents.lua` follow-up):** enrich focus text with Forever Lv 10–40 XP/rep/`Preserved Holly` quests, Smokywood Pastures patterns/recipes, and Dec 25 presents under the tree, plus Retail Midnight Greench `Winterrrgl` mount, Tree-fense minigame, and Holiday Decor vendors.
- [x] **W9.7 Upcoming Events & Bonus-XP Reward Tracker (`CalendarEvents` — All 5 Flavors):** Added `Modules/Progression/CalendarEvents.lua` reading live `C_Calendar` + `C_DateAndTime`, flavor-scoped reward focus (Darkmoon Faire `+10% XP WHEE!` vs Sayge `+10% Damage`, Anniversary, Turbulent Timeways, Winds of Mysterious Fortune, Joyous Journeys, Midsummer, Hallow's End, Pilgrim's Bounty, etc.), bonus stack overlap detection, `/ta events` / `/ta calendar`, and integration in `ForeverNow` and Retail `Weekly` (`26/26` unit tests green).

### Part 7 — Wave 10: Flagship Expansion Builds (Forever-Primary)
*Scoped by owner calls: Coexist on Combined Bags (`BagTriage` + Blizzard Combine Bags / Bagnon), Coexist on Damage Meter (`CastLog` + Details!/Blizzard meter), Coexist on Boss Mods/Collections/External Sims, Skip Party Guide Sync & Forever Achievements/Housing.*

- [ ] **W10.1 Forever Leveling Guides (`#7` — Scope A First):** Stage 1 advisory 1-60 low-travel routes shipped in `Data/Forever/LevelingRoutes.lua` + `Modules/Forever/LevelingHelper.lua` (10 race openers -> 3 regional 30-60 spines, Forever-exclusive zone overlays, `Now` card + `/ta route` copy window, hidden at Lv 60). Next: port `QuestTracker` onto `ToonAge_Camelot.toc` (building on already-shipped `Arrow` + `MapPins`) and author quest-by-quest routes for Forever-exclusive zones (Hyjal, Riverglades, Shen'dralas, Dalaran, Zephras Isle) + Lv 25–60 path. Coexist with Questie for map markers.
- [ ] **W10.2 Leveling BiS Per Slot & Hunt Tracker (`#1`):** Build harvested `Data/Forever/BiS.lua` (extending `RareGearQuests.lua`) showing top 1–3 slot upgrades by class/spec/level with source and active hunt tracking + drop toast.
- [ ] **W10.3 Forever Raid & Dungeon Boss Strats (`#18`):** Port display-only `DungeonGuide` + `Data/Forever/Dungeons.lua` (Barrow Deeps 10, Hyjal Summit 20, Onyxia 40, Classic 5-mans); coexist with DBM/BigWigs.
- [ ] **W10.4 Cross-Character Inventory, Bank & Gold Lookup (`#17` + `#25`):** Extend account-wide SavedVariables store with per-character bag/bank/gold/currency snapshots searchable from `AltTracker` across Forever + Retail (without replacing Blizzard's bag window), plus custom checklist tasks.
- [ ] **W10.5 Standalone Gold / AH Scanner & Craft Profit (`#11`, `#12`):** Build `C_AuctionHouse` scan, tooltip market prices, shopping lists, and per-recipe craft cost/profit + skill-up leveling routes inside `Professions` (pending `W8.2` probe; coexist with TSM).
- [ ] **W10.6 Sim-Verified Rotation Conditions, Trinket Rankings & Mounts (`#2`, `#4`, `#14`):** Author open-world `when`-conditions for Forever specs (verified against `wowsims/forever`/`simc-forever`, display-only in restricted content), trinket rankings, and `C_MountJournal` mount collection tracker (pending `W8.2` probe).

---

## 6. Verification Commands (Local Windows — Python 3.12)

```powershell
# Syntax check all TOCs
python Tools/check_lua.py --toc ToonAge_Camelot.toc

# Full Rubric v3 Part 1 automated scorecard (all 8 TOCs + all test suites + PII scan)
python Tools/score_rubric.py

# Fast Forever scorecard + pre-filled Master Release Record
python Tools/score_rubric.py --quick --release-record

# PII & hygiene scan only
python Tools/check_pii_hygiene.py

# Regenerate Core/Init.lua event routes after editing any M.Events table
python Tools/gen_event_routes.py

# Install & verify Forever ONLY (never run without owner approval; never touch _retail_)
.\Tools\build_flavors.ps1 -Flavor Forever -Install
.\Tools\build_flavors.ps1 -Flavor Forever -Check
```
