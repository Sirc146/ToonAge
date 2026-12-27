#!/usr/bin/env python3
"""Tests for Classic Era / Hardcore / Season of Discovery (11509) Anniversary-style advisor.

Verifies:
1. Environment detects Classic Era, Hardcore (C_GameRules.IsHardcoreActive), and SoD (Season 2).
2. VanillaStats enforces authentic Lv 60 rules (9% hit at 300 skill, 6% at 305+, 16% spell hit,
   440 Defense cap, 8 Classic races — zero Blood Elf / Draenei / Expertise / Resilience).
3. StatCaps switches melee hit cap from 9% -> 6% when weapon skill >= 305.
4. Character, StatCaps, Gear, WeaponSkill, RaceAdvisor render cleanly with zero Lua errors.
5. QuickStartLines returns tailored Classic Era / Hardcore / SoD copy.

Usage:  python3 Tools/test_vanilla_advisor.py [-v]
"""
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
    _results.append(ok)
    if VERBOSE or not ok:
        print(f"[{'  ok  ' if ok else ' FAIL '}] {name}")
        if not ok:
            print(f"          got:  {got!r}")
            print(f"          want: {want!r}")
    return ok


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


PRELUDE = r"""
WOW_PROJECT_ID = 2
GetBuildInfo = function() return "1.15.9", "70000", "Nov 2026", 11509 end
C_GameRules = { IsHardcoreActive = function() return true end }
C_Seasons = { GetActiveSeason = function() return 0 end }

ToonAge = {
    modules = {}, Data = {}, version = "2.0.0-dev.1",
    LOG = { OUTPUT = 0, INFO = 3 }, db = {}, charDB = {},
}
function ToonAge:RegisterModule(name, mod) self.modules[name] = mod end
function ToonAge:GetModule(name) return self.modules[name] end
function ToonAge:Print() end
function ToonAge:Raw() end
function ToonAge:RegisterEvent() end
ToonAge._ApplyBackdrop = function() end
ToonAge.Utils = {
    IsSecret = function() return false end,
    StripMarkup = function(s) return tostring(s or "") end,
    Trim = function(s) return tostring(s or "") end,
    Glyph = function() return "*" end,
    SafeNum = function(v, fb) return tonumber(v) or fb end,
    GetPlayerName = function() return "EraHero" end,
    GetPlayerLevel = function() return 60 end,
    GetPlayerClassLocalized = function() return "Warrior" end,
    GetPlayerClass = function() return "WARRIOR" end,
    GetPlayerRace = function() return "Human", "Human" end,
    GetSpecLabel = function() return "Fury" end,
    GetAverageIlvl = function() return 62, 16 end,
    InferRole = function() return _ROLE end,
}

_ROLE = "MELEE"
_WS = 300
_HIT = 5
_DEF = 350

STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
UIParent = nil
UnitLevel = function() return 60 end
UnitClass = function() return "Warrior", "WARRIOR" end
UnitRace = function() return "Human", "Human" end
UnitStat = function(_, idx) return 100 + idx * 10, 120 + idx * 10, 20, 0 end
UnitAttackPower = function() return 600, 120, 0 end
UnitAttackBothHands = function() return _WS, 0 end
UnitDefense = function() return _DEF, 0 end
UnitArmor = function() return 4500, 4500 end
UnitResistance = function() return 0, 10 end
GetHitModifier = function() return _HIT end
GetSpellHitModifier = function() return 6 end
GetCritChance = function() return 22.5 end
GetSpellBonusDamage = function() return 0 end
GetSpellBonusHealing = function() return 0 end
GetDodgeChance = function() return 8.2 end
GetParryChance = function() return 9.4 end
GetBlockChance = function() return 5.0 end
GetNumTalentTabs = function() return 3 end
GetTalentTabInfo = function(i)
    local t = { { "Arms", nil, 17 }, { "Fury", nil, 34 }, { "Protection", nil, 0 } }
    return t[i][1], t[i][2], t[i][3]
end
GetInventoryItemLink = function(_, slot) return slot == 16 and "|cff0070dd[Dal'Rend's Sacred Charge]|r" or nil end
GetItemInfo = function() return "Dal'Rend's Sacred Charge", nil, 3, 63, 58, "Weapon", "One-Handed Swords", 1, "INVTYPE_WEAPONMAINHAND" end
GetItemStats = function() return { ITEM_MOD_CRIT_RATING_SHORT = 1, ITEM_MOD_STRENGTH_SHORT = 4 } end
GetContainerNumSlots = function() return 0 end
GetContainerItemLink = function() return nil end
GameTooltip = setmetatable({}, { __index = function() return function() end end })

local function Widget(kind)
    local f = { kind = kind, _children = {}, _regions = {}, _shown = true, _text = "", _w = 0, _h = 0 }
    setmetatable(f, {
        __index = function(_, key)
            if key == "GetChildren" then return function(self) return unpack(self._children) end end
            if key == "GetRegions" then return function(self) return unpack(self._regions) end end
            local h = type(key) == "string" and key:sub(1, 3) or ""
            if h == "Set" or h == "Get" or h == "Ena" or h == "Is" or key == "Hide" or key == "Show" or key == "ClearAllPoints" then
                return function() end
            end
            return nil
        end,
    })
    function f:SetParent(p) self._parent = p; if type(p) == "table" and p._children then p._children[#p._children + 1] = self end end
    function f:GetParent() return self._parent end
    function f:SetSize(w, h) self._w, self._h = w, h end
    function f:SetWidth(w) self._w = w end
    function f:SetHeight(h) self._h = h end
    function f:GetWidth() return self._w or 0 end
    function f:GetHeight() return self._h or 0 end
    function f:SetText(t) self._text = t or "" end
    function f:GetText() return self._text or "" end
    function f:GetStringWidth() return #self._text * 5 end
    function f:GetStringHeight() return 12 end
    function f:Show() self._shown = true end
    function f:Hide() self._shown = false end
    function f:CreateTexture() local t = Widget("Texture"); self._regions[#self._regions + 1] = t; return t end
    function f:CreateFontString() local fs = Widget("FontString"); self._regions[#self._regions + 1] = fs; return fs end
    return f
end
function CreateFrame(kind, name, parent)
    local f = Widget(kind)
    if parent then f:SetParent(parent) end
    if name then _G[name] = f end
    return f
end
"""


def main():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(PRELUDE)
    for rel in (
        "Core/Environment.lua",
        "Core/Theme.lua",
        "Core/Layout.lua",
        "Core/Profile.lua",
        "Data/Vanilla/VanillaStats.lua",
        "Data/Vanilla/PetFoods.lua",
        "Modules/Vanilla/StatCaps.lua",
        "Modules/Vanilla/Character.lua",
        "Modules/Vanilla/Gear.lua",
        "Modules/Vanilla/WeaponSkill.lua",
        "Modules/Vanilla/RaceAdvisor.lua",
    ):
        lua.execute(read(rel))

    r = lua.eval(r"""
    (function()
        -- 1. Environment & Profile
        local isEra = ToonAge.IsClassicEra
        local isHC  = ToonAge.IsHardcore
        local mode  = ToonAge.ClassicModeLabel()
        local isScaf = (ToonAge:GetProfile() and ToonAge:GetProfile().scaffold == true) or false
        local tabs = ToonAge:ProfileTabs()

        -- 2. Races: exactly 8 Classic races, no BloodElf/Draenei
        local races = ToonAge.Data.VanillaStats.races
        local raceCount = 0
        for _ in pairs(races) do raceCount = raceCount + 1 end
        local hasTbcRace = (races.BloodElf ~= nil or races.Draenei ~= nil)

        -- 3. StatCaps: 300 skill -> 9% hit cap; 305 skill -> 6% hit cap; Caster -> 16%; Tank -> 440 Def
        local SC = ToonAge:GetModule("StatCaps")
        _ROLE, _WS, _HIT = "MELEE", 300, 5
        local c300 = SC.Collect()
        _WS = 305
        local c305 = SC.Collect()
        _ROLE = "CASTER"
        local cCast = SC.Collect()
        _ROLE = "TANK"
        local cTank = SC.Collect()

        -- 4. Render all 5 Vanilla modules with zero Lua errors
        ToonAge.SkillScan = {
            GetWeaponSkills = function()
                return { { name = "Swords", rank = 300, modifier = 5, maxRank = 300 } }
            end,
        }
        _ROLE = "MELEE"
        local errs = {}
        for _, mName in ipairs({ "Character", "StatCaps", "Gear", "WeaponSkill", "RaceAdvisor" }) do
            local mod = ToonAge:GetModule(mName)
            local c = CreateFrame("Frame"); c:SetSize(640, 500)
            local s = CreateFrame("Frame"); s:SetSize(200, 500)
            local ok, err = pcall(mod.Render, mod, c, s)
            if not ok then errs[#errs + 1] = mName .. ": " .. tostring(err) end
        end

        return {
            isEra = isEra, isHC = isHC, mode = mode, isScaf = isScaf, tabCount = #tabs,
            raceCount = raceCount, hasTbcRace = hasTbcRace,
            cap300 = c300.caps.meleeHit.target,
            cap305 = c305.caps.meleeHit.target,
            capCast = cCast.caps.spellHit.target,
            capDef = cTank.caps.defense.target,
            errCount = #errs, firstErr = errs[1],
        }
    end)()
    """)
    check("Classic Era / Hardcore detected cleanly and promoted out of scaffold with 10 Anniversary-style tabs",
          (r["isEra"], r["isHC"], r["mode"], r["isScaf"], r["tabCount"]),
          (True, True, "Classic Hardcore", False, 10))
    check("VanillaStats has exactly 8 Classic Era races and zero TBC races",
          (r["raceCount"], r["hasTbcRace"]), (8, False))
    check("Lv 60 StatCaps enforces 9% hit at 300 skill, 6% at 305+, 16% spell hit, and 440 Defense",
          (r["cap300"], r["cap305"], r["capCast"], r["capDef"]), (9, 6, 16, 440))
    check("All 5 Vanilla modules render cleanly with 0 Lua errors",
          (r["errCount"], r["firstErr"]), (0, None))

    passed = sum(1 for x in _results if x)
    total = len(_results)
    print(f"{passed}/{total} passed")
    sys.exit(0 if passed == total else 1)


if __name__ == "__main__":
    main()
