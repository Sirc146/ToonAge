# ToonAge: Plan to Launch & Maintenance Playbook

**Author:** Sirc
**Repo:** `Sirc146/ToonAge`
**Verified against live repo & clients:** December 4, 2026

> Every fact, path, version, and rule in this document has been verified against the live `ToonAge` repository and tested clients. Unverified rumors, stale metrics, and conflicting pipeline advice were intentionally omitted. Always re-check `## Interface:` numbers against live clients (`.build.info`) before every release.

---

## ToonAge Current Snapshot (Verified)

| Fact | Current Value |
|---|---|
| Repository | `Sirc146/ToonAge` (feature branches -> owner approval before `main` or release tags) |
| Version | `2.0.0-dev.1` |
| Scale | 330 non-Lib Lua files, 132 `RegisterModule` calls |
| Dependencies | `LibStub` + vendored `Libs/WagoAnalytics/Shim.lua` (`OptionalDependencies: WagoAnalytics`); zero hard runtime dependencies |
| Live shipped TOCs (5) | `ToonAge_Mainline.toc` (200 files, plus base `ToonAge.toc`), `ToonAge_Camelot.toc` (84 files), `ToonAge_Mists.toc` (63 files), `ToonAge_TBC.toc` (59 files), `ToonAge_Vanilla.toc` (43 files) |
| Legacy scaffold TOCs (2) | `ToonAge_Wrath.toc` (`30405`), `ToonAge_Cata.toc` (`40402`) — core engine only |
| Store IDs (in all TOCs) | `## X-Curse-Project-ID: 1734520` · `## X-Wago-ID: 56ndnjG9` |
| Local build & install | `Tools/build_flavors.ps1` (`-Release`, `-Flavor <name>`, `-Install`, `-Check`) — TOC is the sole manifest |
| Release pipeline | `.github/workflows/release.yml` on `v*` tags: `softprops` creates the GitHub Release (ZIP + `release.json` for WowUp); `BigWigsMods/packager` uploads to CurseForge (`CF_API_KEY`) and Wago (`WAGO_API_TOKEN`) without `GITHUB_OAUTH` so the two do not collide |
| Offline CI | `.github/workflows/ci.yml`: `Tools/check_lua.py` syntax checks + `Tools/test_*.py` Lua 5.1 unit suites |
| In-game self-test | `/ta test` (`Modules/Infrastructure/TestHarness.lua`), 11 coroutine suites (`env`, `gate`, `api`, `state`, `guides`, `events`, `tabs`, `settings`, `bridge`, `perf`, `blocks`) |
| Architecture | Harvest-first (`Harvest` records observed client data verbatim); `Init / OnEvent / Render / SlashCommands` module contract wrapped in `pcall` |
| Design rule | Never invent game numbers; flavors without researched data ship core engine only |

---

## 1. Non-Breakable Rules (Blizzard & Platforms)

### Blizzard UI AddOn Development Policy (8 Rules)
Published March 20, 2009 (reposted November 19, 2018; policy questions: `WoWUI@blizzard.com`):
1. **Free of charge** — No paid versions, paywalled features, or fees for downloads/services.
2. **Completely visible code** — No obfuscated or hidden addon code.
3. **No negative impact on realms or players** — No chat spam, excessive disk I/O, or frame-rate degradation.
4. **No advertisements** — Addons may not advertise goods or services.
5. **No in-game donation requests** — Donation links belong on store/website pages, never inside the game.
6. **No offensive or objectionable material** — Must conform to WoW's ESRB "T" rating.
7. **Abide by WoW ToU and EULA** — No gameplay automation, botting, or unattended play; protected actions require a real hardware click/keypress (or out-of-combat secure templates).
8. **Blizzard may disable any addon functionality at its sole discretion.**

### Midnight & Forever Combat Restrictions (API-Enforced, 12.0+ / 1.60+)
- **Context-scoped secret values:** Combat state values become secret during **restricted content** (active raid encounters, Mythic+, PvP matches, restricted instance contexts) — **open-world combat is unaffected**. Addons may display secret values via sanctioned frames, but cannot read, compare, or do arithmetic on them. Guard reads with `issecretvalue()`, `canaccessvalue()`, `issecrettable()`, and check `C_Secrets.ShouldAurasBeSecret()` / `C_Secrets.ShouldCooldownsBeSecret()`.
- **Combat log behavior:** In restricted content, `COMBAT_LOG_EVENT_UNFILTERED` does not deliver readable combat data to addons and `CombatLogGetCurrentEventInfo()` returns secret values (it is not removed, so an existence check alone is insufficient). Open-world combat remains unaffected. React to transitions with `ADDON_RESTRICTION_STATE_CHANGED` and `C_RestrictedActions`.
- **Encounter comms blackout:** `C_ChatInfo.SendAddonMessage()` and addon-sent chat/whispers are blocked during active encounters and Mythic+ runs (`C_ChatInfo.InChatMessagingLockdown()`).
- **No automated combat decisions:** Retail/Forever combat tabs must remain reference/display layers in restricted contexts (or use Blizzard's native Assisted Combat / Cooldown Manager surfaces).
- **Namespace removals:** Deprecated 11.x globals were removed in 12.0.0/12.0.1 and are absent on Forever (`GetSpellInfo` -> `C_Spell.GetSpellInfo`, `GetItemInfo` -> `C_Item.GetItemInfo`, `GetAddOnMetadata` -> `C_AddOns.GetAddOnMetadata`, spellbook -> `C_SpellBook`, talents -> `C_Traits`). Always go through `Core/Compat/API.lua`.

### Taint vs. Combat Lockdown
- **Taint (`ADDON_ACTION_FORBIDDEN`):** Tainted code reached a protected function. Prevent by never calling `SetScript` on Blizzard frames (use `HookScript`), never overwriting Blizzard globals (use `hooksecurefunc`), and keeping all addon code local except the single `ToonAge` global. Diagnose with `/console taintLog 1` (`Logs/taint.log`).
- **Combat Lockdown (`InCombatLockdown()`):** Attempting to show, hide, move, resize, reparent, or change attributes on protected frames mid-combat. Fix by queueing protected UI mutations until `PLAYER_REGEN_ENABLED`.

### Distribution Platform Rules
- **CurseForge:** Enforces Blizzard's policy; no paywalled/donor-only features; donation links at bottom of project page only; project owner must be enrolled in the Rewards Program for points (no fixed published rate; 60-day login activity rule).
- **Wago Addons:** Verified Blizzard/GitHub account required; clean ZIP with no executables or PII collection; no ads/brand promotion; multi-interface releases supported via `## X-Wago-ID:`.
- **WowUp:** Ships as **WowUp** (GitHub + Wago providers) and **WowUp-CF** (adds CurseForge). GitHub provider uses `release.json` on GitHub Releases (private repos require a read-only Contents PAT).
- **Licensing & Third-Party Code:** Ship `LICENSE.md` (MIT). Only reuse code whose license permits it (MIT with attribution). Treat GPL, ARR, and CC BY-NC-ND addons strictly as ideas — write clean-room implementations.

---

## 2. Live Flavor Matrix (Verified December 4, 2026)

| Flavor | Client Version | `## Interface:` | Level Cap | ToonAge TOC | API & Combat Reality |
|---|---|---|---|---|---|
| Retail — Midnight | `12.1.5` | `120100, 120105, 120001` | `90` | `ToonAge_Mainline.toc` (+ `ToonAge.toc`) | `C_Spell` / `C_Item` / `C_Traits`; secret values in restricted content; Blizzard Settings API; Addon Compartment enabled |
| WoW Forever (Classic+) | `1.60.1` | `16001` | `60` | `ToonAge_Camelot.toc` | `C_Spell` / `C_Item` / `C_Traits`; old globals absent; secret values in restricted content; harvest-first data; near-daily hotfixes |
| Mists of Pandaria Classic | `5.5.4` | `50504` | `90` | `ToonAge_Mists.toc` | Mixed `C_*` + Classic globals; CLEU available; shared `Settings.lua` & pooled `Core/Layout.lua` |
| TBC Classic Anniversary | `2.5.6` | `20506` | `70` | `ToonAge_TBC.toc` | Classic globals + `GetTalentTabInfo`; CLEU available; dynamic cap arithmetic |
| Classic Era / Hardcore / SoD | `1.15.9` | `11509` | `60` | `ToonAge_Vanilla.toc` | Classic globals + `GetTalentTabInfo` + `C_GameRules.IsHardcoreActive` / `C_Seasons.GetActiveSeason`; CLEU available |

### Critical Flavor Rules
- **Never rename `ToonAge_Camelot.toc`:** WoW Forever matches the literal `Camelot` filename suffix. Renaming it to `ToonAge_Forever.toc` causes Forever to fall through to `ToonAge_Mainline.toc` and load Retail files.
- **Nil can mean uncached:** A `nil` from `C_Spell.GetSpellInfo` or `C_Item.GetItemInfo` frequently means the client hasn't cached that record yet — never persist a first-call `nil` as "does not exist."
- **Feature-detect, don't version-sniff:** Centralize API branching in `Core/Compat/API.lua` and `Core/Environment.lua`, and regenerate `Data/<Flavor>/ApiManifest.lua` with `Tools/gen_api_manifest.py` whenever a TOC or API call changes.
- **Frame pooling & performance:** The Retail (11.1.5+) and Forever built-in Addon Profilers are always visible to players. Reuse pooled widgets (`Core/Layout.lua`, `_laKind` on reused holders) and keep per-tab redraw leaks at `0.0 frames discarded` in `/ta test`.

---

## 3. Sole-Tester Workflow & Verification Loop

### Offline Checks (Before Every Commit)
1. **Lua syntax across all 5 live TOCs:** `Tools/check_lua.py --toc <ToonAge_*.toc>`
2. **Unit & contract suites:** `Tools/test_*.py` (`test_toc_set`, `test_profile`, `test_enginegate`, `test_faction_tracker`, `test_tbc_render`, `test_vanilla_advisor`, `test_mists_data`, `test_modern_azeroth_shell`, `test_settings_drawer_layout`, `test_tab_frame_pools`, `test_addon_bridge`, etc.)
3. **PII & hygiene scan:** `Tools/check_pii_hygiene.py` (`0 findings` required)
4. **Flavor install audit:** `Tools/build_flavors.ps1 -Check`

### In-Game Loop (Per Flavor)
1. Install with `Tools/build_flavors.ps1 -Release -Install` (or `-Flavor <name> -Install`) — SavedVariables under `WTF\Account\` are automatically backed up and untouched.
2. Full client restart if a TOC or SavedVariables schema changed; otherwise `/reload`.
3. Enable `/console scriptErrors 1` (plus BugSack/BugGrabber).
4. Open every tab visually; check fonts, alignment, sidebar 3D portrait, and tooltips.
5. Run `/ta test` — confirm `0 fail`, `0.0` frame leaks on pooled tabs, and `0` Blizzard-UI blocks.
6. Check `/ta errors copy` and profile CPU/memory (`/console scriptProfile 1` or built-in Addon Profiler; target under ~1 ms average CPU/frame).

### In-Game Test Harness (`/ta test`)
- `/ta test` runs all 11 suites; `/ta test <suite> [...]` runs specific suites; `/ta test list` lists suites; append `chat` to mirror to chat.
- Suites in `Modules/Infrastructure/TestHarness.lua`: `env`, `gate`, `api`, `state`, `guides`, `events`, `tabs`, `settings`, `bridge`, `perf`, `blocks`.
- Uses one coroutine per suite resumed per frame (`coroutine.resume` is the error boundary because Lua 5.1 cannot yield across `pcall`).

---

## 4. Patch-to-Patch & Expansion Cadence

### Patch Cycle (`Watch -> Diff -> Test -> Release -> Monitor`)
1. **Watch (PTR phase):** Monitor Warcraft Wiki `Patch X.Y.Z/API changes`, `Ketho/BlizzardInterfaceResources`, `Gethe/wow-ui-source`, WoWUIDev Discord, and Blizzard patch/hotfix logs.
2. **Diff:** Run `Tools/gen_api_manifest.py` against PTR; add the new `## Interface:` number only after loading it in-game; treat prior-cycle deprecations as immediate removals; verify `Data/<Flavor>/` tables against live sources or flag unverified data honestly.
3. **Test:** Run `/ta test` on PTR + enter an instance/encounter to verify secret-value degradation, test `InCombatLockdown()` queuing, and verify SavedVariables migrations on a backed-up copy of a real file.
4. **Release:** Bump SemVer across all shipped TOCs and `Core/Init.lua`, update `CHANGELOG.md`, verify `.pkgmeta` exclusions, tag (`vX.Y.Z`) and push only on owner approval, then verify GitHub Release + CurseForge + Wago + WowUp pickup.
5. **Monitor (first 48 hours):** Crash -> same-day hotfix (no bundled features); wrong data -> verify & cite source; "won't load" -> verify `## Interface:` first.

### Expansion Cycle (6-Month Pattern)
- **T-6 months (Announcement/Alpha):** Opt into Beta Profile in Battle.net Account Settings; review system/class/UI changes.
- **T-3 months (Beta):** Full API diff (`x.0` and `x.0.1` act as one breaking wave); migrate all deprecations; test restricted-content behavior inside an instance.
- **T-1 month (Pre-Patch):** Freeze features — compatibility work only; test SavedVariables migrations on a backed-up file; ship pre-patch build before pre-patch day.
- **Launch week & x.1 patch:** Daily hotfix watch; treat `x.1` as a second breaking wave and re-run the full patch checklist.

### Recurring Events
- Re-check data 1–2 weeks ahead of Darkmoon Faire, seasonal holidays, Timewalking rotations, M+/PvP/Delve season starts, and Forever content milestones (raids, dungeons, hotfix waves). Flag new event data unverified until confirmed in-game.

---

## 5. Active Pre-`v2.0.0` Hardening Checklist (From Repo Audit)

These real gaps were verified directly in the repository on December 4, 2026:

1. **[x] `.pkgmeta` / `release.yml` / `build_release_layout.ps1` ignore lists (CRITICAL):** Added `deepseek-tui`, `_workflows`, `.agents`, and `Releases` so dev folders are never packaged into GitHub/CurseForge/Wago ZIPs.
2. **[x] `CHANGELOG.md` (HIGH):** Created root `CHANGELOG.md` with `## [2.0.0]` entries for `BigWigsMods/packager` and GitHub Releases.
3. **[x] `release.yml` CI gate (HIGH):** Added a prerequisite `test` job (`needs: test`) to `.github/workflows/release.yml` running Lua parse, PII hygiene, and release-gate suites before publishing.
4. **[x] `Tools/release.ps1` multi-TOC bump (HIGH):** Updated `release.ps1` to bump `## Version:` across every `ToonAge*.toc` plus `Core/Init.lua`.
5. **[x] Forever Addon Compartment (MEDIUM):** Added `AddonCompartmentFunc` / `OnEnter` / `OnLeave` headers to `ToonAge_Camelot.toc` (matching `ToonAge_Mainline.toc`).
6. **[ ] Restriction-state event hook (MEDIUM):** Listen for `ADDON_RESTRICTION_STATE_CHANGED` and query `C_RestrictedActions` so combat/harvest features distinguish restricted instances from open-world combat cleanly.
7. **[ ] Legacy TOC decision (LOW):** Confirm whether to keep or retire `ToonAge_Wrath.toc` and `ToonAge_Cata.toc` before tagging `v2.0.0`.

---

## 6. Verified Cross-Version Reference Directory & API Traps

Curated from December 5, 2026 verification sweep across all 5 live flavors. License rule: **MIT** code may be reused with attribution; **GPL / AGPL / ARR** projects (`SimulationCraft`, `simc-forever`, `WoWAnalyzer`) are strictly reference/output-only — never copy their source code into MIT ToonAge.

### Tooling & Debugging References
- **TSM `wowlua-ls` (VS Code + CI CLI):** `https://marketplace.visualstudio.com/items?itemName=TradeSkillMaster.wowlua-ls` — 9,000+ WoW API stubs including Forever, flavor filtering, secret-value diagnostics, and CI CLI (`wowlua_ls check`).
- **Blizzard UI Systems & Settings API:** `https://www.better-addons.com/blizzard-systems/` — Settings Panel API (incl. 11.0.2 signature change), canvas vs. vertical layout, Edit Mode taint notes.
- **Taint Diagnosis Workflow:** `https://github.com/ziyuefan/eventalertmodremake/blob/HEAD/.AI/skills/wow-addon-dev/references/debugging-and-taint.md` — walking `Logs/taint.log` back from `blocked` to root taint source.
- **SavedVariables Reference:** `https://wowpedia.fandom.com/wiki/Saving_variables_between_game_sessions` — `## SavedVariables` vs. `## SavedVariablesPerCharacter`, load order (`ADDON_LOADED` -> `PLAYER_LOGIN`), `PLAYER_LOGOUT` write, type limits.
- **CurseForge Auto-Packaging:** `https://support.curseforge.com/support/solutions/articles/9000197281-automatic-packaging` — `.pkgmeta` tokens and release-channel tagging.
- **In-Game Unit/Player API Reference:** `https://warcraft.wiki.gg/wiki/World_of_Warcraft_API#Unit` and `ExportInterfaceFiles` (`https://warcraft.wiki.gg/wiki/Viewing_Blizzard%27s_interface_code`).

### Authoritative Character & Theorycraft Sources by Flavor

| Flavor | Character Lookup / API | Theorycraft / Gear / Performance Verification |
|---|---|---|
| **WoW Forever (`16001`)** | `wowdb.dev/character` (live Forever Armory; note late-Nov 2026 Blizzard iLvl omission, Lv 10+ after logout) · Forever Armory via `worldofwarcraft.blizzard.com` | `musingsofmy.today/2026/09/24/wow-forever-api-surface-build-69913/` · `github.com/simulationcraft` (`simc-forever`, GPL output only) · `Icy Veins` / `Wowhead` Forever guides · Live `C_DamageMeter` confirmed by Forever meters (`Rocket Meter`, `TomoDamageMeter`, `ForeverUI`) |
| **Retail — Midnight (`120105`)** | Official Armory · Battle.net Profile API (`community.developer.battle.net/documentation/world-of-warcraft/profile-apis`) · `Wowhead Profiler` · `Raider.IO` (`raider.io/api/v1`) · `Check-PvP` · `WowAudit` | `Raidbots` / `SimulationCraft` (DPS) · `Bloodmallet` (trinkets) · `QuestionablyEpic / QE Live` (healers) · `Archon.gg` (M+) · `Murlok.io` (PvP) · `Warcraft Logs` + `WoWAnalyzer` (AGPL output only) · `Class Discords` (`wowhead.com/discord-servers`) |
| **TBC Anniversary (`20506`)** | Classic Battle.net Profile API · `WowAudit` (supports Anniversary) · `Warcraft Logs Classic` | `Icy Veins` & `Wowhead` TBC guides · `AskMrRobotClassic` · `Class Discords` |
| **Classic Era / HC / SoD (`11509`)** | Classic Battle.net Profile API (1.14.4+) · `Warcraft Logs Classic` | `Wowhead` & `Icy Veins` Classic Era guides · `AskMrRobotClassic` · `Class Discords` |
| **Mists Classic (`50504`)** | Classic Battle.net Profile API · `Warcraft Logs Classic` | `Archon.gg` MoP Classic · `QuestionablyEpic / QE Live` (`/qe` healer importer) · `Wowhead` & `Icy Veins` MoP guides · `Class Discords` |

### Verified Per-Flavor API Traps & Lawful External Bridges
- **Forever API traps (measured on build `69913` / confirmed on `71139`):**
  - **NEVER call `C_Housing.GetMaxHouseLevel`:** Documented and present at runtime, yet access-violates/crashes the client. Never blind-probe every `C_*` namespace in `Harvester`.
  - **Achievements are not live in-game:** `GetAchievementInfo` returns `nil` and `C_AchievementInfo` exposes stubs only.
  - **Own guild lookup:** `C_GuildInfo` has 39 functions and none return your own guild name/rank — use undocumented `GetGuildInfo("player")`.
  - **Profession IDs:** `GetProfessions()` / `GetProfessionInfo()` are present (undocumented); the 7th return is the canonical skill-line ID (`165`, `393`, `356`, etc.).
  - **Restricted-content combat:** `C_DamageMeter` is the lawful combat-meter surface on both Midnight and Forever; `CLEU` is unavailable/secret in restricted instances (open-world combat unaffected).
- **Classic family traps (TBC `20506`, Classic Era `11509`, Mists `50504`):**
  - `C_Item.GetItemStats`, `C_ClassTalents`, `C_MajorFactions`, and `C_TooltipInfo` are absent — always route through `Core/Compat/API.lua`, `GetItemStats`, `GetNumTalentTabs`/`GetTalentTabInfo`, and live client faction walking.
  - Mists `5.5.4` is a hybrid surface (`GetSpecialization` absent while `C_Traits` partially exists, `C_Heirloom` exists, `C_QuestLog` is partial) — always feature-detect per call.
- **3 Lawful Out-of-Game Bridges (Sandbox-Compliant):**
  1. **Clipboard copy/paste strings** (`/simc`, `/qe`, AMR export) — zero dependencies, works on every flavor.
  2. **Offline `SavedVariables` sync** while WoW is closed (logout overwrites disk).
  3. **Bundled addon data snapshots** refreshed by a desktop client (Raider.IO model).
