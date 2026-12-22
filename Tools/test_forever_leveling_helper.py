#!/usr/bin/env python3
"""Unit tests for Data/Forever/LevelingRoutes.lua, Modules/Forever/LevelingHelper.lua,
and ForeverNow integration."""

from __future__ import annotations

import os
import sys

from lupa import lua51

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VERBOSE = "-v" in sys.argv
_res: list[bool] = []


def check(name: str, got, want=True) -> None:
    ok = got == want
    _res.append(ok)
    if not ok:
        print(f"[ FAIL ] {name}\n          got:  {got!r}\n          want: {want!r}")
    elif VERBOSE:
        print(f"[  ok  ] {name}")


def read(rel: str) -> str:
    return open(os.path.join(ROOT, rel), encoding="utf-8").read()


PRELUDE = r"""
ToonAge = {
    modules = {},
    Data = {},
    db = {},
    flavor = "forever",
    IsForever = true,
    IsRetail = false,
    IsTBC = false,
    IsVanilla = false,
    IsMists = false,
    LOG = { INFO = 1, OUTPUT = 1 },
}
function ToonAge:RegisterModule(name, mod) self.modules[name] = mod end
function ToonAge:GetModule(name) return self.modules[name] end
function ToonAge:RegisterEvent() end
function ToonAge:Raw() end
function ToonAge:QueueUIRefresh() end
ToonAge.Utils = {
    IsSecret = function(v) return v == "__SECRET__" end,
    Glyph = function() return "*" end,
}
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
function issecretvalue(v) return v == "__SECRET__" end

_player = {
    level = 26,
    raceDisplay = "Undead",
    raceToken = "Scourge",
    faction = "Horde",
    xp = 10000,
    xpMax = 20000,
    exhaustion = 5000,
    resting = false,
    auras = {},
    perks = {},
}
function UnitLevel() return _player.level end
function UnitRace() return _player.raceDisplay, _player.raceToken end
function UnitFactionGroup() return _player.faction end
function UnitClass() return "Mage", "MAGE" end
function UnitXP() return _player.xp end
function UnitXPMax() return _player.xpMax end
function GetXPExhaustion() return _player.exhaustion end
function IsResting() return _player.resting end
C_UnitAuras = {
    GetBuffDataByIndex = function(unit, idx)
        if unit ~= "player" then return nil end
        return _player.auras[idx]
    end,
}
ToonAge.Legacy = {
    HasPerk = function(self, name)
        return _player.perks[name] == true
    end,
}
_copyTitle, _copyText = nil, nil
function ToonAge:ShowCopyWindow(title, text)
    _copyTitle = title
    _copyText = text
end
"""


def run_tests() -> int:
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(PRELUDE)
    lua.execute(read("Data/Forever/LevelingRoutes.lua"))
    lua.execute(read("Modules/Forever/LevelingHelper.lua"))
    lua.execute(read("Modules/Forever/Now.lua"))

    # 1. All 10 races & 3 regional spines
    lua.execute("""
    LH = ToonAge:GetModule("ForeverLevelingHelper")
    r_undead26 = LH:GetRouteForPlayer(26, "Undead", "Scourge", "Horde")
    r_undead_alias = LH:GetRouteForPlayer(15, "Undead", "UNDEAD", "Horde")
    r_nelf26 = LH:GetRouteForPlayer(26, "Night Elf", "NightElf", "Alliance")
    r_human1 = LH:GetRouteForPlayer(1, "Human", "Human", "Alliance")
    r_dwarf22 = LH:GetRouteForPlayer(22, "Dwarf", "Dwarf", "Alliance")
    r_gnome27 = LH:GetRouteForPlayer(27, "Gnome", "Gnome", "Alliance")
    r_orc18 = LH:GetRouteForPlayer(18, "Orc", "Orc", "Horde")
    r_troll56 = LH:GetRouteForPlayer(56, "Troll", "Troll", "Horde")
    r_tauren5 = LH:GetRouteForPlayer(5, "Tauren", "Tauren", "Horde")
    r_ho_disp = LH:GetRouteForPlayer(6, "High Order", "UnknownTok", "Alliance")
    r_ho_tok  = LH:GetRouteForPlayer(6, "Skyborne", "HighOrder", "Alliance")
    r_ws_disp = LH:GetRouteForPlayer(6, "Windshaper", "UnknownTok", "Horde")
    r_ws_tok  = LH:GetRouteForPlayer(6, "Skyborne", "Windshaper", "Horde")
    r_sky_a   = LH:GetRouteForPlayer(10, "Skyborne", "Skyborne", "Alliance")
    r_sky_h   = LH:GetRouteForPlayer(10, "Skyborne", "Skyborne", "Horde")
    r_unk_h   = LH:GetRouteForPlayer(10, "MysteryRace", "Mystery", "Horde")
    r_unk_a   = LH:GetRouteForPlayer(10, "MysteryRace", "Mystery", "Alliance")
    r_max60   = LH:GetRouteForPlayer(60, "Undead", "Scourge", "Horde")
    """)
    g = lua.globals()

    check("Lv 26 Undead current zone is Hillsbrad Foothills", g.r_undead26.current.zone, "Hillsbrad Foothills")
    check("Lv 26 Undead current bracket 20-30", (g.r_undead26.current["min"], g.r_undead26.current["max"]), (20, 30))
    check("Lv 26 Undead next zone is Arathi Highlands", g.r_undead26["next"].zone, "Arathi Highlands")
    check("Lv 26 Undead next bracket 30-35", (g.r_undead26["next"]["min"], g.r_undead26["next"]["max"]), (30, 35))
    check("Undead alias maps to Silverpine at Lv 15", g.r_undead_alias.current.zone, "Silverpine Forest")
    check("Undead region is Horde Eastern Kingdoms", g.r_undead26.region, "Horde Eastern Kingdoms")

    check("Lv 26 Night Elf current zone is Stonetalon Mountains", g.r_nelf26.current.zone, "Stonetalon Mountains")
    check("Lv 26 Night Elf next zone is Desolace", g.r_nelf26["next"].zone, "Desolace")
    check("Night Elf region is Kalimdor (Alliance)", g.r_nelf26.region, "Kalimdor (Alliance)")

    check("Lv 1 Human starts in Elwynn Forest", g.r_human1.current.zone, "Elwynn Forest")
    check("Lv 22 Dwarf is in Wetlands", g.r_dwarf22.current.zone, "Wetlands")
    check("Lv 27 Gnome is in Duskwood", g.r_gnome27.current.zone, "Duskwood")
    check("Lv 18 Orc is in The Barrens", g.r_orc18.current.zone, "The Barrens")
    check("Lv 56 Troll is in Eastern Plaguelands (alt Silithus)",
          (g.r_troll56.current.zone, g.r_troll56.current.alt), ("Eastern Plaguelands", "Silithus"))
    check("Lv 5 Tauren starts in Mulgore", g.r_tauren5.current.zone, "Mulgore")

    check("High Order display name resolves to Zephras Isle", g.r_ho_disp.current.zone, "Zephras Isle")
    check("High Order flagged unverifiedToken", g.r_ho_disp.unverifiedToken, True)
    check("High Order token resolves to Alliance EK", g.r_ho_tok.region, "Alliance Eastern Kingdoms")
    check("Windshaper display name resolves to Zephras Isle", g.r_ws_disp.current.zone, "Zephras Isle")
    check("Windshaper flagged unverifiedToken", g.r_ws_disp.unverifiedToken, True)
    check("Windshaper token resolves to Kalimdor (Horde)", g.r_ws_tok.region, "Kalimdor (Horde)")
    check("Skyborne disambiguated Alliance -> High Order", g.r_sky_a.raceKey, "HIGHORDER")
    check("Skyborne disambiguated Horde -> Windshaper", g.r_sky_h.raceKey, "WINDSHAPER")

    check("Unknown Horde race falls back with fallback=true", (g.r_unk_h.fallback, g.r_unk_h.raceKey), (True, "ORC"))
    check("Unknown Alliance race falls back with fallback=true", (g.r_unk_a.fallback, g.r_unk_a.raceKey), (True, "HUMAN"))
    check("Lv 60 GetRouteForPlayer returns nil", g.r_max60 is None, True)

    # 2. XP Buffs, rested %, sleeping bag stacks, secret aura skipping, Well Rested perk
    lua.execute("""
    _player.level = 26
    _player.xp = 10000
    _player.xpMax = 20000
    _player.exhaustion = 5000
    _player.resting = false
    _player.auras = {
        { name = "__SECRET__", applications = 9 },
        { name = "Well Fed", applications = 0 },
        { name = "Cozy Sleeping Bag", applications = 3 },
        { name = "Sayge's Dark Fortune of Damage", applications = 0 },
        { name = "Ribbon Dance", applications = 0 },
    }
    _player.perks = { ["Well Rested"] = true }
    xp_full = LH:GetXPBuffStatus()

    _player.exhaustion = 0
    _player.resting = false
    _player.auras = { { name = "__SECRET__", applications = 1 } }
    _player.perks = {}
    xp_miss = LH:GetXPBuffStatus()

    _player.level = 60
    xp_60 = LH:GetXPBuffStatus()
    """)
    check("Rested pct computed (25%)", g.xp_full.restedPct, 25)
    check("Well-Fed detected", g.xp_full.wellFed, True)
    check("Sleeping Bag + stack count 3 detected", (g.xp_full.sleepingBag, g.xp_full.sleepingBagStacks), (True, 3))
    check("Sayge detected", g.xp_full.sayge, True)
    check("Ribbon Dance detected", g.xp_full.ribbonDance, True)
    check("Well Rested Legacy perk detected", g.xp_full.hasWellRestedPerk, True)
    check("No missing XP buffs when all stacked + rested", g.xp_full.missingCount, 0)
    check("compactTags includes Sleeping Bag x3", "Sleeping Bag x3" in str(g.xp_full.compactTags), True)
    check("Secret aura skipped cleanly (missingCount=3)", g.xp_miss.missingCount, 3)
    check("Lv 60 GetXPBuffStatus returns nil", g.xp_60 is None, True)

    # 3. BuildRouteReport & ShowRoute
    lua.execute("""
    _player.level = 26
    LH:ShowRoute()
    """)
    rep = str(g._copyText or "")
    check("ShowRoute opens copy window title", g._copyTitle, "Forever 1-60 Leveling Route")
    check("Report marks active bracket with >>", ">> 20-30  Hillsbrad Foothills" in rep, True)
    for z in ("Zephras Isle", "Riverglades", "Shen'dralas", "Hyjal", "Dalaran"):
        check(f"Report includes Forever-exclusive zone {z}", z in rep, True)
    for url in ("foreverdb.net/guide/leveling", "metabot.gg/en/wow-forever/guides/leveling-route-1-60"):
        check(f"Report cites source {url}", url in rep, True)

    # 4. ForeverNow:BuildItems integration (shows < 60, hides at 60)
    lua.execute("""
    NOW = ToonAge:GetModule("ForeverNow")
    _player.level = 26
    _player.auras = {}
    _player.exhaustion = 0
    _player.resting = false
    items26 = NOW:BuildItems()
    hasLvl26, hasXP26 = false, false
    for _, it in ipairs(items26) do
        if it.category == "Leveling" then hasLvl26 = true end
        if it.category == "XP Buffs" then hasXP26 = true end
    end

    _player.level = 60
    items60 = NOW:BuildItems()
    hasLvl60, hasXP60 = false, false
    for _, it in ipairs(items60) do
        if it.category == "Leveling" then hasLvl60 = true end
        if it.category == "XP Buffs" then hasXP60 = true end
    end
    """)
    check("ForeverNow shows Leveling card at Lv 26", g.hasLvl26, True)
    check("ForeverNow shows XP Buffs card at Lv 26", g.hasXP26, True)
    check("ForeverNow hides Leveling card at Lv 60", g.hasLvl60, False)
    check("ForeverNow hides XP Buffs card at Lv 60", g.hasXP60, False)

    passed = sum(1 for x in _res if x)
    total = len(_res)
    print(f"test_forever_leveling_helper: {passed}/{total} passed")
    return 0 if passed == total else 1


if __name__ == "__main__":
    sys.exit(run_tests())
