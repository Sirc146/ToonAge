# Changelog

All notable changes to **ToonAge** are documented in this file.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and Semantic Versioning.

## [2.0.0] - Unreleased

### Highlights (All 5 Live Flavors)
- **Unified Modern Azeroth Look & Feel:** Shared 68px Liquid Glass shell, 3 theme packs (`Class Color`, `ToonAge Gold`, `Blizzard`), reduced-motion option, auto-fit Settings drawer, and a pooled **3D `PlayerModel` identity sidebar** across Character, Reputation, Professions, Gear, Rotation, and Pet tabs (`0.0` frame leaks).
- **Five Live Flavors Shipped in One Addon:** **WoW Forever (`16001`)**, **Retail — Midnight (`120105`)**, **TBC Classic Anniversary (`20506`)**, **Classic Era / Hardcore / Season of Discovery (`11509`)**, and **Mists of Pandaria Classic (`50504`)**.
- **Performance Hardening (Sprint 1):** Unit-filtered aura events, idle-zero HUD/tickers, cached spell playbooks, debounced map pins, and pooled `Core/Layout.lua` rows.
- **Public Polish (Sprint 2):** Dev-Mode gate for internal diagnostics (`Harvest`, `Self-test`), Quick Start (`?`) card per flavor, clean inline Settings states, and `AddonBridge` coexistence detection (`Zygor`, `MittenQuest`, `MelloUI Quest List`, `CraftBuddy`, `ElvUI`, `MelloUI`, `TomTom`, `LibDBIcon`).
- **Release & Packaging Hardening:** Synchronized `.pkgmeta`, `release.yml`, and `build_release_layout.ps1` exclusions, CI test gate (`needs: test`) before publishing, multi-TOC version bumping in `Tools/release.ps1`, and automatic pre-install SavedVariables backups.

### WoW Forever (`1.60.1`, `ToonAge_Camelot.toc`)
- **Now Lead Tab & Session Delta:** Surfaces live PvP alerts, trainable spells, planned talent points, and since-last-session progress.
- **Talents Intelligence:** Pooled trait tree with Spell-Filter Pills, unlock level badges, Sandbox mode, `Solo`/`Dungeon`/`PvP` saved plans, and tooltip math/Casts/Gear dock callouts.
- **9-Class Spells Playbook & Opt-In Combat Suggest HUD:** Level 1–60 playbook across all 9 classes, faction/location-aware Class Trainer Locator, Mage Teleports & Portals reminders, and opt-in Assisted Combat HUD.
- **Scrolls, Library Treasures & Comprehension:** Live `StatBar` for Comprehension, 39 sourced Forever Library Books (with 10/20/25 milestones and bag-safety notes), verified reagent IDs, and toggleable Library / Light Feathers map pins.
- **Gear, Enchants, Vendors & Loot Watch:** Sourced Forever Enchant Guide, 20 Rare Gear Quests, emerald upgrade highlights on vendors, private Dungeon Loot Watch toast, and 20 Classic/Forever Dungeon Quest map pins.
- **Professions & Reputation:** Reputation-style progress bars, Next Tier alerts, 1-click Profession Trainer pins across all 13 professions, Gathering log, faction-filtered standing reward milestones, and removal of the unlinked manual batch calculator in favor of clean coexistence with CraftBuddy.
- **Build `71139` Harvest Import:** Verified 425 multi-rank spell chains (2,060 ranks), 734 items, and 8 `C_SkillInfo` profession lines, plus Addon Compartment registration.

### Retail — Midnight (`12.1.5`, `ToonAge_Mainline.toc`)
- Fixed Character Versatility calculation (`CR_VERSATILITY_DAMAGE_DONE`), Midnight Profession expansion badges (`Max` at `100/100`), Delves progression bar spacing, and Preservation Evoker solo rotation list.
- Upgraded Reputation to Forever-style `16px` `StatBar` rows with `Paragon` / `Renown` / `Max` badges, hover tooltips, and zero dead button clutter.
- Replaced legacy Blizzard buttons on Gear Advisor with Modern Azeroth dark-glass buttons; fixed left-alignment on Gear cards, Weekly `What to Do Next` rows, and Talents build descriptions.
- Marked Shirt/Tabard as cosmetic, hid empty max-level heirloom boxes, and gated Chromie Time badges below level 80.

### Burning Crusade Classic Anniversary (`2.5.6`, `ToonAge_TBC.toc`)
- Dynamic level-scaled Stat Caps, Weapon Skill, Cap-Aware Gear Scoring (skipping Cloth cloaks in armor-type checks), Talents, Rotation, Spells, Racials, Professions, Pet Care, and PvP Advisor.
- Unified 3D portrait sidebar across all tabs (including Pet Care), `StatBar` Primary Attributes, Title Case section headers, untruncated title-bar flavor badge, and dynamic `DataRow` right-column sizing.
- Enabled live client Reputation walking and hid Forever-only action buttons.

### Classic Era, Hardcore & Season of Discovery (`1.15.9`, `ToonAge_Vanilla.toc`)
- Graduated from core-only scaffold to a full 9-tab Level 60 Anniversary-style advisor: **Character**, **Reputation**, **Stat Caps** (authentic Lv 60 `9%`/`6%` hit, `16%` spell hit, `440` Defense, `305/308` weapon skill glancing), **Gear**, **Rotation**, **Weapons**, **Racials** (8 Era races), **Professions**, and **Pets** (Lv 5–55 Era pet foods).
- Automatic realm-mode detection for **Classic Era**, **Hardcore** (`C_GameRules.IsHardcoreActive`), and **Season of Discovery** (`C_Seasons.GetActiveSeason`).

### Mists of Pandaria Classic (`5.5.4`, `ToonAge_Mists.toc`)
- Switched to the shared Modern Azeroth `Settings.lua` drawer (eliminating toggle text overlaps) and unified 3D portrait sidebar across Character, Guide, Reputation, Gear, Rotation, Professions, and Pets.
- Rebuilt Gear, Guide, and Pet Care tabs with pooled `Core/Layout.lua` rows (eliminating region/frame leaks and fixing centered Guide steps), widened Reputation value columns for 5-digit totals, and normalized Rotation headers to Title Case.
