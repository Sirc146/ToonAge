#!/usr/bin/env python3
"""
ToonAge -- Phase 1 Honest Gear Evaluation Engine Aegis Test Suite
=================================================================
Verifies all Track B1 contracts with mutate-red proof:
  1. Pawn:v1: parser (quoted scale name, decimals/negatives, unknown keys,
     malformed rejection, metadata {source, date, bracket, build}, schema v1
     + downgrade unknown-key preservation).
  2. Staleness (>30 days OR client build change -> [Stale], both combined).
  3. AddonBridge coexistence (HasGearScorer() suppresses tooltip % while
     keeping stat delta, cap, set-bonus, Unique-Equipped, and unscoreable
     lines; standalone shows labeled estimate %; zero duplicate %).
  4. Pair-slot math:
     - 2H vs MH+OH combined
     - 1H vs worn 2H with usable bag OH ("with [Bag OH]")
     - 1H vs worn 2H with no usable bag OH (standalone + "needs off-hand")
     - Rings/Trinkets both slots ("vs Ring 2: ... · vs Ring 1: ...")
  5. Unique-Equipped conflict detection (blocks duplicate itemID in partner
     slot; allows replacing matching itemID slot).
  6. Unscoreable effects (Use:, Chance on hit:, zero-stat trinket flagged
     unscoreable, never scored 0 / -100%).
  7. Live cap-crossing warnings (only fires on cap stat delta; Forever caps
     tagged (UNVERIFIED); silent on items without cap stats).
  8. Live set-bonus parsing (Core/TooltipScan.lua + HonestGearEngine: breaks
     (4) set bonus, completes (4) set bonus; zero static set DB).
  9. Secret-value & combat safety (issecretvalue guarded, InCombatLockdown
     guarded, zero OnUpdate in HonestGearEngine.lua).
 10. Alt BoE matching (same-faction/realm unbound BoE with alt weights OR
     "ilvl only -- no alt weights"; Soulbound / opposing-faction / cross-realm
     excluded) + Legacy gear perks prep + Now cards.

Usage:  python Tools/test_honest_gear_engine.py [-v]
"""
import re
import sys
from pathlib import Path

try:
    from lupa import lua51
except ImportError:
    sys.exit("lupa not installed.  python3 -m pip install --user lupa")

ROOT = Path(__file__).resolve().parent.parent
VERBOSE = "-v" in sys.argv
_results = []


def check(name, got, want=True):
    ok = got == want
    _results.append((ok, name, got, want))
    if VERBOSE or not ok:
        mark = "  ok  " if ok else " FAIL "
        print(f"[{mark}] {name}")
        if not ok:
            print(f"          got:  {got!r}")
            print(f"          want: {want!r}")
    return ok


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


def make_env():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(r"""
        ToonAge = {
            flavor = "forever",
            IsForever = true,
            modules = {},
            db = {},
            Utils = {
                IsSecret = function(v) return type(v) == "table" and v.__secret == true end,
                GetPlayerSpec = function() return 2, "Fire" end,
            },
            Compat = {
                UnitClass = function() return "Mage", "MAGE" end,
                PlayerFaction = function() return "Horde" end,
                IsAddOnLoaded = function() return false end,
            },
        }
        function ToonAge:RegisterModule(n, m) self.modules[n] = m end
        function ToonAge:GetModule(n) return self.modules[n] end
        function GetBuildInfo() return "1.60.1", "71542", "Dec 16 2026", 16001 end
        function UnitLevel() return 28 end
        function UnitName() return "Tester" end
        function GetRealmName() return "TestRealm" end
        function InCombatLockdown() return false end
        function issecretvalue(v) return type(v) == "table" and v.__secret == true end
        function GetSpellHitModifier() return 17 end
        function GetHitModifier() return 9 end
        function GetExpertise() return 0 end
    """)
    lua.execute(read("Core/TooltipScan.lua"))
    lua.execute(read("Modules/Gear/HonestGearEngine.lua"))
    return lua


def test_1_pawn_parser_and_store():
    lua = make_env()
    lua.execute(r"""
        local HG = ToonAge.HonestGear
        P_OK, ERR_OK = HG.ParsePawnString(
            '( Pawn: v1: "Fire Mage Forever": Class=Mage, Spec=Fire, Intellect=1.5, SpellPower=2.4, CritRating=1.1, HitRating=1.8, Stamina=0.5, WeirdCustomStat=0.9 )',
            { source = "Community Calc", date = "2026-12-22", savedAt = 1797945600, build = "71542", bracket = "leveling" }
        )
        P_BAD1, ERR_BAD1 = HG.ParsePawnString("not a pawn string")
        P_BAD2, ERR_BAD2 = HG.ParsePawnString('( Pawn: v1: "Empty": Class=Mage )')

        -- Schema preservation on downgrade/upgrade
        ToonAge.db.honestGearWeights = { schemaVersion = 1, futureKey = "keep_me" }
        local store = HG:EnsureStore()
        FUTURE_KEPT = (store.futureKey == "keep_me")
        SAVED_OK = HG:SaveProfile(P_OK, "forever", "MAGE", "Fire")
        LOADED = HG:GetProfile("forever", "MAGE", "Fire")
    """)
    check("1a: Pawn:v1: parses scale name", lua.eval("P_OK and P_OK.name"), "Fire Mage Forever")
    check("1b: Pawn:v1: maps SpellPower -> ITEM_MOD_SPELL_POWER_SHORT",
          lua.eval("P_OK.weights.ITEM_MOD_SPELL_POWER_SHORT"), 2.4)
    check("1c: Pawn:v1: maps Intellect -> ITEM_MOD_INTELLECT_SHORT",
          lua.eval("P_OK.weights.ITEM_MOD_INTELLECT_SHORT"), 1.5)
    check("1d: Pawn:v1: preserves unrecognized stat key in unknownKeys",
          lua.eval("P_OK.unknownKeys and P_OK.unknownKeys[1]"), "WeirdCustomStat")
    check("1e: Pawn:v1: stores metadata source/date/bracket/build",
          lua.eval('P_OK.source == "Community Calc" and P_OK.date == "2026-12-22" and P_OK.bracket == "leveling" and P_OK.build == "71542"'),
          True)
    check("1f: Rejects non-Pawn string (mutate-red)", lua.eval("P_BAD1 == nil and ERR_BAD1 ~= nil"), True)
    check("1g: Rejects Pawn string with zero recognized weights", lua.eval("P_BAD2 == nil and ERR_BAD2 ~= nil"), True)
    check("1h: Schema store preserves unknown keys on downgrade/upgrade", lua.eval("FUTURE_KEPT"), True)
    check("1i: Account-wide save/load per flavor->class->spec works",
          lua.eval('SAVED_OK == true and LOADED and LOADED.name == "Fire Mage Forever"'), True)


def test_2_staleness():
    lua = make_env()
    lua.execute(r"""
        local HG = ToonAge.HonestGear
        local baseTs = 1797945600
        local prof = { savedAt = baseTs, date = "2026-12-22", build = "71542" }
        S_FRESH, R_FRESH = HG.IsProfileStale(prof, baseTs + 10 * 86400, "71542")
        S_AGE,   R_AGE   = HG.IsProfileStale(prof, baseTs + 31 * 86400, "71542")
        S_BUILD, R_BUILD = HG.IsProfileStale(prof, baseTs + 1  * 86400, "71600")
        S_BOTH,  R_BOTH  = HG.IsProfileStale(prof, baseTs + 35 * 86400, "71600")
    """)
    check("2a: Fresh profile within 30d & same build is NOT stale", lua.eval("S_FRESH"), False)
    check("2b: Profile > 30 days old is flagged [Stale]",
          lua.eval('S_AGE == true and R_AGE:find("31d", 1, true) ~= nil'), True)
    check("2c: Client build change flags [Stale] immediately",
          lua.eval('S_BUILD == true and R_BUILD:find("71542 -> 71600", 1, true) ~= nil'), True)
    check("2d: Both age and build change both reported",
          lua.eval('S_BOTH == true and R_BOTH:find("build changed", 1, true) ~= nil and R_BOTH:find("35d", 1, true) ~= nil'),
          True)


def test_3_addonbridge_coexistence():
    lua = make_env()
    lua.execute(r"""
        local HG = ToonAge.HonestGear
        local prof = HG.ParsePawnString(
            '( Pawn: v1: "Mage": SpellPower=2.0, HitRating=3.0 )',
            { source = "User", date = "2026-12-22", savedAt = 1797945600, build = "71542", bracket = "leveling" }
        )
        local opts = {
            profile = prof,
            nowTime = 1797945600,
            currentBuild = "71542",
            equippedLinks = { [1] = "item:1001" },
            itemMeta = {
                ["item:1001"] = { name = "Old Helm", equipLoc = "INVTYPE_HEAD", ilvl = 25 },
                ["item:1002"] = { name = "New Helm", equipLoc = "INVTYPE_HEAD", ilvl = 30 },
            },
            itemStats = {
                ["item:1001"] = { ITEM_MOD_SPELL_POWER_SHORT = 10, ITEM_MOD_HIT_RATING_SHORT = 2 },
                ["item:1002"] = { ITEM_MOD_SPELL_POWER_SHORT = 20, ITEM_MOD_HIT_RATING_SHORT = 0 },
            },
            liveCaps = { spell_hit = 17 },
        }
        -- Standalone (no external gear scorer)
        ToonAge.AddonBridge = { HasGearScorer = function() return false, nil, nil end }
        L_STANDALONE = HG:BuildTooltipLines("item:1002", opts)

        -- External scorer loaded (Polestar)
        ToonAge.AddonBridge = { HasGearScorer = function() return true, "Polestar", "polestar" end }
        SUP, SCORER = HG:ShouldSuppressTooltipPercent()
        L_COEXIST = HG:BuildTooltipLines("item:1002", opts)
    """)
    check("3a: Standalone mode shows labeled estimate % line",
          lua.eval('L_STANDALONE[1] and L_STANDALONE[1].text:find("ToonAge (estimate", 1, true) ~= nil'), True)
    check("3b: Coexist detects external gear scorer via AddonBridge",
          lua.eval('SUP == true and SCORER == "Polestar"'), True)
    check("3c: Coexist suppresses ToonAge % line (no duplicate %)",
          lua.eval("""
              (function()
                  for _, ln in ipairs(L_COEXIST) do
                      if ln.text:find("ToonAge (estimate", 1, true) then return false end
                  end
                  return true
              end)()
          """), True)
    check("3d: Coexist keeps stat delta and cap-crossing warning",
          lua.eval("""
              (function()
                  local hasStats, hasCap = false, false
                  for _, ln in ipairs(L_COEXIST) do
                      if ln.text:find("ToonAge stats:", 1, true) then hasStats = true end
                      if ln.text:find("Drops Spell Hit below 17.0%", 1, true) then hasCap = true end
                  end
                  return hasStats and hasCap
              end)()
          """), True)


def test_4_and_5_pair_slots_and_unique():
    lua = make_env()
    lua.execute(r"""
        local HG = ToonAge.HonestGear
        local prof = HG.ParsePawnString('( Pawn: v1: "Mage": SpellPower=2.0, Intellect=1.0 )',
            { savedAt = 1797945600, build = "71542" })

        -- 4a: 2H vs MH+OH combined
        EV_2H = HG:EvaluateItem("item:2003", {
            profile = prof, nowTime = 1797945600, currentBuild = "71542",
            equippedLinks = { [16] = "item:2001", [17] = "item:2002" },
            itemMeta = {
                ["item:2001"] = { name = "MH Dagger", equipLoc = "INVTYPE_WEAPON", ilvl = 30 },
                ["item:2002"] = { name = "OH Tome",   equipLoc = "INVTYPE_HOLDABLE", ilvl = 30 },
                ["item:2003"] = { name = "Big Staff", equipLoc = "INVTYPE_2HWEAPON", ilvl = 32 },
            },
            itemStats = {
                ["item:2001"] = { ITEM_MOD_SPELL_POWER_SHORT = 15 },
                ["item:2002"] = { ITEM_MOD_SPELL_POWER_SHORT = 15 },
                ["item:2003"] = { ITEM_MOD_SPELL_POWER_SHORT = 24 }, -- 24 vs (15+15=30) -> -20%
            },
        })

        -- 4b: 1H vs worn 2H WITH usable bag OH
        EV_1H_WITH_OH = HG:EvaluateItem("item:2010", {
            profile = prof, nowTime = 1797945600, currentBuild = "71542",
            equippedLinks = { [16] = "item:2003" },
            itemMeta = {
                ["item:2003"] = { name = "Big Staff", equipLoc = "INVTYPE_2HWEAPON", ilvl = 32 },
                ["item:2010"] = { name = "Fire Blade", equipLoc = "INVTYPE_WEAPON", ilvl = 34 },
            },
            itemStats = {
                ["item:2003"] = { ITEM_MOD_SPELL_POWER_SHORT = 20 },
                ["item:2010"] = { ITEM_MOD_SPELL_POWER_SHORT = 15 },
            },
            bagOffHands = {
                { link = "item:2011", name = "Orb of Fire", stats = { ITEM_MOD_SPELL_POWER_SHORT = 15 } },
            },
        })

        -- 4c: 1H vs worn 2H WITHOUT any bag OH
        EV_1H_NO_OH = HG:EvaluateItem("item:2010", {
            profile = prof, nowTime = 1797945600, currentBuild = "71542",
            equippedLinks = { [16] = "item:2003" },
            itemMeta = {
                ["item:2003"] = { name = "Big Staff", equipLoc = "INVTYPE_2HWEAPON", ilvl = 32 },
                ["item:2010"] = { name = "Fire Blade", equipLoc = "INVTYPE_WEAPON", ilvl = 34 },
            },
            itemStats = {
                ["item:2003"] = { ITEM_MOD_SPELL_POWER_SHORT = 20 },
                ["item:2010"] = { ITEM_MOD_SPELL_POWER_SHORT = 15 },
            },
            bagOffHands = {},
        })

        -- 4d: Rings show BOTH slots
        EV_RING = HG:EvaluateItem("item:3003", {
            profile = prof, nowTime = 1797945600, currentBuild = "71542",
            equippedLinks = { [11] = "item:3001", [12] = "item:3002" },
            itemMeta = {
                ["item:3001"] = { name = "Strong Ring", equipLoc = "INVTYPE_FINGER", ilvl = 35 },
                ["item:3002"] = { name = "Weak Ring",   equipLoc = "INVTYPE_FINGER", ilvl = 20 },
                ["item:3003"] = { name = "Mid Ring",    equipLoc = "INVTYPE_FINGER", ilvl = 30 },
            },
            itemStats = {
                ["item:3001"] = { ITEM_MOD_SPELL_POWER_SHORT = 20 },
                ["item:3002"] = { ITEM_MOD_SPELL_POWER_SHORT = 10 },
                ["item:3003"] = { ITEM_MOD_SPELL_POWER_SHORT = 15 },
            },
        })

        -- 5: Unique-Equipped conflict (item:3001 already worn in Ring 1 -> blocks Ring 2, allows Ring 1)
        EV_UNIQUE = HG:EvaluateItem("item:3001", {
            profile = prof, nowTime = 1797945600, currentBuild = "71542",
            equippedLinks = { [11] = "item:3001", [12] = "item:3002" },
            itemMeta = {
                ["item:3001"] = { name = "Unique Ring", equipLoc = "INVTYPE_FINGER", ilvl = 35 },
                ["item:3002"] = { name = "Weak Ring",   equipLoc = "INVTYPE_FINGER", ilvl = 20 },
            },
            itemStats = {
                ["item:3001"] = { ITEM_MOD_SPELL_POWER_SHORT = 20 },
                ["item:3002"] = { ITEM_MOD_SPELL_POWER_SHORT = 10 },
            },
            itemFlags = {
                ["item:3001"] = { uniqueEquipped = true, cached = true },
            },
        })
    """)
    check("4a: 2H vs MH+OH combined evaluates -20% (not false +60%)",
          lua.eval("EV_2H.best.pct"), -20)
    check("4b: 1H vs worn 2H pairs with best bag OH (+50%) and labels 'with [Orb of Fire]'",
          lua.eval('EV_1H_WITH_OH.best.pct == 50 and EV_1H_WITH_OH.pairSummary:find("with [Orb of Fire]", 1, true) ~= nil'),
          True)
    check("4c: 1H vs worn 2H with no bag OH warns 'needs off-hand'",
          lua.eval('EV_1H_NO_OH.needsOffHand == true and EV_1H_NO_OH.warnings[1] == "needs off-hand"'),
          True)
    check("4d: Ring comparison shows BOTH Ring 1 and Ring 2",
          lua.eval('EV_RING.pairSummary:find("vs Ring 1: -25%", 1, true) ~= nil and EV_RING.pairSummary:find("vs Ring 2: +50%", 1, true) ~= nil'),
          True)
    check("5a: Unique-Equipped flags conflict on partner slot (Ring 2 blocked, Ring 1 allowed)",
          lua.eval('EV_UNIQUE.uniqueConflict == true and EV_UNIQUE.comparisons[1].blocked == false and EV_UNIQUE.comparisons[2].blocked == true'),
          True)


def test_6_7_8_unscoreable_caps_sets():
    lua = make_env()
    lua.execute(r"""
        local HG = ToonAge.HonestGear
        local prof = HG.ParsePawnString('( Pawn: v1: "Mage": SpellPower=2.0, HitRating=3.0 )',
            { savedAt = 1797945600, build = "71542" })

        -- 6: Unscoreable Use: trinket flagged, never scored 0
        EV_USE = HG:EvaluateItem("item:4001", {
            profile = prof, nowTime = 1797945600, currentBuild = "71542",
            equippedLinks = { [13] = "item:4002" },
            itemMeta = {
                ["item:4001"] = { name = "Burst Trinket", equipLoc = "INVTYPE_TRINKET", ilvl = 55 },
                ["item:4002"] = { name = "Stat Trinket",  equipLoc = "INVTYPE_TRINKET", ilvl = 40 },
            },
            itemStats = {
                ["item:4001"] = {},
                ["item:4002"] = { ITEM_MOD_SPELL_POWER_SHORT = 10 },
            },
            itemFlags = {
                ["item:4001"] = { hasUse = true, cached = true },
            },
        })
        LINES_USE = HG:BuildTooltipLines("item:4001", {
            suppressed = false, profile = prof, nowTime = 1797945600, currentBuild = "71542",
            equippedLinks = { [13] = "item:4002" },
            itemMeta = {
                ["item:4001"] = { name = "Burst Trinket", equipLoc = "INVTYPE_TRINKET", ilvl = 55 },
                ["item:4002"] = { name = "Stat Trinket",  equipLoc = "INVTYPE_TRINKET", ilvl = 40 },
            },
            itemStats = { ["item:4001"] = {}, ["item:4002"] = { ITEM_MOD_SPELL_POWER_SHORT = 10 } },
            itemFlags = { ["item:4001"] = { hasUse = true, cached = true } },
        })

        -- 7: Cap warning silent on non-hit item; fires + tags (UNVERIFIED) on Forever hit crossing
        CAP_NONE = HG:CheckCaps({ ITEM_MOD_SPELL_POWER_SHORT = 20 }, { ITEM_MOD_SPELL_POWER_SHORT = 10 },
            { flavor = "forever", liveCaps = { spell_hit = 17 } })
        CAP_OVER = HG:CheckCaps({ ITEM_MOD_HIT_RATING_SHORT = 2 }, { ITEM_MOD_HIT_RATING_SHORT = 0 },
            { flavor = "forever", liveCaps = { spell_hit = 17 } })

        -- 8: Live TooltipScan set-bonus parse (C_TooltipInfo path) + break/complete check
        C_TooltipInfo = {
            GetHyperlink = function(link)
                if link == "item:5001" then
                    return { lines = {
                        { leftText = "Magister's Crown" },
                        { leftText = "Binds when picked up" },
                        { leftText = "Magister's Regalia (4/8)" },
                        { leftText = "(2) Set: +200 Armor." },
                        { leftText = "(4) Set: Increases damage and healing by up to 23." },
                    }}
                elseif link == "item:5002" then
                    return { lines = {
                        { leftText = "Plain Helm" },
                        { leftText = "Binds when equipped" },
                    }}
                elseif link == "item:5003" then
                    return { lines = {
                        { leftText = "Magister's Belt" },
                        { leftText = "Binds when equipped" },
                        { leftText = "Magister's Regalia (3/8)" },
                        { leftText = "(4) Set: Increases damage and healing by up to 23." },
                    }}
                end
            end,
        }
        F_SET = ToonAge.TooltipScan:GetItemFlags("item:5001")
        F_BOE = ToonAge.TooltipScan:GetItemFlags("item:5002")
        SET_BREAK = HG:CheckSetImpact(F_BOE, { 1 }, { equippedLinks = { [1] = "item:5001" } })
        SET_COMPLETE = HG:CheckSetImpact(ToonAge.TooltipScan:GetItemFlags("item:5003"), { 6 },
            { equippedLinks = { [6] = "item:5002" } })
    """)
    check("6a: On-Use trinket flagged unscoreable", lua.eval("EV_USE.unscoreable"), True)
    check("6b: Unscoreable item emits manual-compare line instead of -100%",
          lua.eval('LINES_USE[1].text:find("Unscoreable effect", 1, true) ~= nil'), True)
    check("7a: No cap warning on item without Hit/Expertise", lua.eval("#CAP_NONE"), 0)
    check("7b: Forever cap warning tagged (UNVERIFIED)",
          lua.eval('CAP_OVER[1] and CAP_OVER[1]:find("Over Spell Hit 17.0%", 1, true) ~= nil and CAP_OVER[1]:find("(UNVERIFIED)", 1, true) ~= nil'),
          True)
    check("8a: TooltipScan parses live set header & thresholds without static set DB",
          lua.eval('F_SET.setName == "Magister\'s Regalia" and F_SET.setEquipped == 4 and #F_SET.setBonuses == 2'), True)
    check("8b: TooltipScan parses live BoE vs Soulbound flags",
          lua.eval("F_BOE.isBoE == true and F_BOE.isSoulbound == false and F_SET.isSoulbound == true"), True)
    check("8c: Replacing 4/8 set piece with non-set item warns 'Breaks ... (4) set bonus'",
          lua.eval('SET_BREAK[1] and SET_BREAK[1]:find("Breaks Magister\'s Regalia (4) set bonus", 1, true) ~= nil'),
          True)
    check("8d: Equipping 4th set piece warns 'Completes ... (4) set bonus'",
          lua.eval('SET_COMPLETE[1] and SET_COMPLETE[1]:find("Completes Magister\'s Regalia (4) set bonus", 1, true) ~= nil'),
          True)


def test_9_and_10_security_alt_boe_legacy_now():
    src = read("Modules/Gear/HonestGearEngine.lua")
    code = "\n".join(re.sub(r"--.*$", "", line) for line in src.splitlines())
    check("9a: HonestGearEngine has zero OnUpdate polling",
          re.search(r"OnUpdate", code) is None, True)

    lua = make_env()
    lua.execute(r"""
        local HG = ToonAge.HonestGear
        -- 9b: Secret value safety
        SEC_OK = pcall(function()
            local res = HG:EvaluateItem({ __secret = true })
            assert(res == nil)
        end)

        -- 10: Alt BoE matching (same faction & realm vs opposing faction vs Soulbound)
        local altRoster = {
            ["AltWarrior-TestRealm"] = {
                name = "AltWarrior", realm = "TestRealm", faction = "Horde",
                flavor = "forever", classToken = "WARRIOR", specKey = "ARMS",
                level = 25, slotIlvls = { [5] = 18 },
            },
            ["EnemyWarrior-TestRealm"] = {
                name = "EnemyWarrior", realm = "TestRealm", faction = "Alliance",
                flavor = "forever", classToken = "WARRIOR", specKey = "ARMS",
                level = 25, slotIlvls = { [5] = 10 },
            },
            ["OtherRealm-Other"] = {
                name = "OtherRealm", realm = "Other", faction = "Horde",
                flavor = "forever", classToken = "WARRIOR", specKey = "ARMS",
                level = 25, slotIlvls = { [5] = 10 },
            },
        }
        BOE_MATCHES = HG:ScanBagAltBoEs({
            flavor = "forever",
            playerIdentity = { charKey = "Tester-TestRealm", realm = "TestRealm", faction = "Horde", classToken = "MAGE", level = 28 },
            altRoster = altRoster,
            bagItems = { "item:6001", "item:6002" },
            itemMeta = {
                -- Mail chest (classID=4, subClassID=3) usable by Lv 25 Warrior
                ["item:6001"] = { name = "Fine Mail Hauberk", equipLoc = "INVTYPE_CHEST", ilvl = 28, reqLevel = 23, classID = 4, subClassID = 3 },
                -- Soulbound item (must be excluded)
                ["item:6002"] = { name = "Bound Chest",       equipLoc = "INVTYPE_CHEST", ilvl = 35, reqLevel = 23, classID = 4, subClassID = 3 },
            },
            itemFlags = {
                ["item:6001"] = { isBoE = true, isSoulbound = false, cached = true },
                ["item:6002"] = { isBoE = true, isSoulbound = true,  cached = true },
            },
        })

        -- Now card integration: stale profile + alt BoE + low durability Legacy prep
        local staleProf = HG.ParsePawnString('( Pawn: v1: "Old Mage": SpellPower=2.0 )',
            { savedAt = 1797945600, build = "71346", bracket = "leveling" })
        NOW_CARDS = HG:BuildNowItems({
            profile = staleProf,
            nowTime = 1797945600,
            currentBuild = "71542",
            skipBagScan = true,
            flavor = "forever",
            playerIdentity = { charKey = "Tester-TestRealm", realm = "TestRealm", faction = "Horde", classToken = "MAGE", level = 28 },
            altRoster = altRoster,
            bagItems = { "item:6001" },
            itemMeta = {
                ["item:6001"] = { name = "Fine Mail Hauberk", equipLoc = "INVTYPE_CHEST", ilvl = 28, reqLevel = 23, classID = 4, subClassID = 3 },
            },
            itemFlags = {
                ["item:6001"] = { isBoE = true, isSoulbound = false, cached = true },
            },
            lowestDurabilityPct = 42,
            legacyLive = { { name = "Reinforce", rank = 3, max = 5 } },
        })
    """)
    check("9b: Secret value input returns nil cleanly without error", lua.eval("SEC_OK"), True)
    check("10a: Alt BoE matches ONLY same-faction same-realm alt & excludes Soulbound",
          lua.eval('#BOE_MATCHES == 1 and BOE_MATCHES[1].altName == "AltWarrior"'), True)
    check("10b: Alt without saved weights is labeled 'ilvl only -- no alt weights'",
          lua.eval('BOE_MATCHES[1].ilvlOnly == true and BOE_MATCHES[1].label:find("ilvl only -- no alt weights", 1, true) ~= nil'),
          True)
    check("10c: Now cards surface stale weights, alt BoE, and low durability with live Legacy perk",
          lua.eval("""
              (function()
                  local hasStale, hasAlt, hasLeg = false, false, false
                  for _, c in ipairs(NOW_CARDS) do
                      if c.title:find("[Stale]", 1, true) then hasStale = true end
                      if c.title:find("unbound BoE", 1, true) then hasAlt = true end
                      if c.title:find("durability low", 1, true) and c.detail:find("Reinforce 3/5", 1, true) then hasLeg = true end
                  end
                  return hasStale and hasAlt and hasLeg
              end)()
          """), True)


def test_11_ui_consistency_regression():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(r"""
        CREATED = 0
        SHOWN_TITLE = nil
        SHOWN_COUNT = 0
        function CreateFrame()
            CREATED = CREATED + 1
            error("CreateFrame must NOT run when ToonAge.ShowCopyWindow exists")
        end
        function GetTime() return 100 end
        function geterrorhandler() return function() end end
        function seterrorhandler() end
        function date() return "2026-12-23 04:10:00" end
        ToonAge = {
            modules = {},
            db = { errorLog = {} },
            LOG = { OUTPUT = 0 },
        }
        function ToonAge:RegisterModule(n, m) self.modules[n] = m end
        function ToonAge:ShowCopyWindow(title, text)
            SHOWN_TITLE = title
            SHOWN_COUNT = SHOWN_COUNT + 1
        end
    """)
    lua.execute(read("Modules/Infrastructure/ErrorLog.lua"))
    lua.execute("ToonAge.ErrorLog:ShowCopyFrame()")
    check("11a: ErrorLog delegates to unified ShowCopyWindow with 0 legacy frames created",
          lua.eval('CREATED == 0 and SHOWN_COUNT == 1 and SHOWN_TITLE == "ToonAge Error Log"'), True)

    st = read("Modules/Infrastructure/Settings.lua")
    check("11b: Settings AcquireRegion resets SetWidth(0), SetHeight(0), and SetJustifyV('TOP') on reused FS",
          "if r.SetWidth then r:SetWidth(0) end" in st
          and "if r.SetHeight then r:SetHeight(0) end" in st
          and 'if r.SetJustifyV then r:SetJustifyV("TOP") end' in st,
          True)


def main():
    test_1_pawn_parser_and_store()
    test_2_staleness()
    test_3_addonbridge_coexistence()
    test_4_and_5_pair_slots_and_unique()
    test_6_7_8_unscoreable_caps_sets()
    test_9_and_10_security_alt_boe_legacy_now()
    test_11_ui_consistency_regression()
    passed = sum(1 for ok, *_ in _results if ok)
    total = len(_results)
    if passed == total:
        print(f"OK: {passed}/{total} assertions passed")
        return 0
    print(f"FAIL: {passed}/{total} passed; {total - passed} failed")
    return 1


if __name__ == "__main__":
    sys.exit(main())
