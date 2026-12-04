# ToonAge — Master README & Living Work Tracker

> **Single Source of Truth** to prevent duplicate work across sessions, branches, and flavors.
> Update this file whenever a phase lands, a bug is fixed, or a milestone changes status.
> Never put private names, character names, personal PC paths, or secrets here (`Tools/check_pii_hygiene.py` enforces this).

- **Project:** ToonAge (`Sirc146/ToonAge`, GitHub · CurseForge `1734520` · Wago `56ndnjG9`)
- **Version:** `v2.0.0-dev.1` · **Language:** Lua 5.1
- **Lead Client:** **WoW Forever** (`1.60.1`, build `71139`, interface `16001`, `ToonAge_Camelot.toc`)
- **5 Live Shipped Flavors:** WoW Forever (`ToonAge_Camelot.toc`), Retail — Midnight (`ToonAge_Mainline.toc`), TBC Anniversary (`ToonAge_TBC.toc`), Classic Era / Hardcore / SoD (`ToonAge_Vanilla.toc`), Mists Classic (`ToonAge_Mists.toc`) · Legacy scaffolds: Cata (`ToonAge_Cata.toc`), Wrath (`ToonAge_Wrath.toc`)
- **Last Verified State:** `2026-12-04` · Branch `antigravity/sprint2-public-polish` (`190b656` pushed · all 5 live clients installed & synced · `0` PII/hygiene findings · live `/ta test` `0 fail` verified on Forever `94 pass`, TBC `89 pass`, Retail `73 pass`, Mists `71 pass`)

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

## 4. Rubric v2 Baseline Scores (Verified `2026-11-21`)

Full criteria, weights, and hard fails live in [Docs/AUDIT_RUBRIC.md](AUDIT_RUBRIC.md). Run `python Tools/score_rubric.py` anytime to re-measure Part 1.

- **Part 1 (Addon & PR Quality):** **9.6 / 10.0** (Merge Bar `>= 8.0`: **PASS** · `0` Hard Fails · `8/8` TOCs · `88/88` test suites · `0` PII findings)
- **Part 2 (Forever `1.60.1` Character & Game Data):** **8.5 / 10.0** (Strongest: Racials `9.5`, Live Telemetry `9.5`, Enchants `9.0`, Faction Rewards `9.0`, Reagents `8.5` · Remaining upside: Multi-class SpellRanks `8.0`, Live PvP Currency & Profession Skill IDs `7.5`)

---

## 5. Roadmap to 10 / 10 (Working Queue)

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

---

## 6. Verification Commands (Local Windows — Python 3.12)

```powershell
# Syntax check all TOCs
python Tools/check_lua.py --toc ToonAge_Camelot.toc

# Full Rubric v2 Part 1 automated scorecard (all 8 TOCs + all test suites + PII scan)
python Tools/score_rubric.py

# Fast Forever scorecard
python Tools/score_rubric.py --quick

# PII & hygiene scan only
python Tools/check_pii_hygiene.py

# Regenerate Core/Init.lua event routes after editing any M.Events table
python Tools/gen_event_routes.py

# Install & verify Forever ONLY (never run without owner approval; never touch _retail_)
.\Tools\build_flavors.ps1 -Flavor Forever -Install
.\Tools\build_flavors.ps1 -Flavor Forever -Check
```
