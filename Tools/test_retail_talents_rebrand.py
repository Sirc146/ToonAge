#!/usr/bin/env python3
"""Tests for Retail Talents Modern Azeroth Rebrand, Sandbox Planner & Loadout Pill.

Covers:
  * TalentLoadoutPill saved-loadout read, switch, and import string guards (combat, short string, missing API)
  * Live C_Traits tree reader (Class/Spec/Hero split, spell metadata, graceful fallback)
  * Non-destructive Sandbox state (clone/empty, step clamp, choice cycle, diff, save/list/delete plans)
  * Silent coexistence policy (standalone ON, external switcher loaded OFF, explicit override)
  * Rebranded Talents.lua UI invariants (zero raw C8PAD base64 strings, zero max-level ENDGAME iLvl box,
    0 orphaned frames & 0 pass-2 allocations in builds + sandbox views)
  * Mutate-red proof: unpooled widget without _laKind is caught

Usage: python3 Tools/test_retail_talents_rebrand.py [-v]
"""
import sys
from pathlib import Path

try:
    from lupa import lua51
except ImportError:
    sys.exit("lupa not installed. python3 -m pip install --user lupa")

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
WOW_PROJECT_ID = 1
LE_EXPANSION_LEVEL_CURRENT = 11
GetBuildInfo = function() return "12.1.7", "71586", "Dec 2026", 120107 end
UnitClass = function() return "Hunter", "HUNTER", 3 end
UnitLevel = function() return 90 end
GetMaxLevelForPlayerExpansion = function() return 90 end
GetMaxPlayerLevel = function() return 90 end
GetAverageItemLevel = function() return 209, 209 end
GetNumSpecializations = function() return 3 end
GetSpecialization = function() return 3 end
GetSpecializationInfo = function(i)
    local specs = {
        { 253, "Beast Mastery", "BM", 461112, "DAMAGER" },
        { 254, "Marksmanship", "MM", 236179, "DAMAGER" },
        { 255, "Survival", "SV", 461113, "DAMAGER" },
    }
    local s = specs[i] or specs[1]
    return s[1], s[2], s[3], s[4], s[5]
end
GetSpecializationInfoByID = function(id)
    if id == 255 then return 255, "Survival", "SV", 461113, "DAMAGER" end
    if id == 254 then return 254, "Marksmanship", "MM", 236179, "DAMAGER" end
    return 253, "Beast Mastery", "BM", 461112, "DAMAGER"
end
LOCALIZED_CLASS_NAMES_MALE = { MAGE = "Mage", ROGUE = "Rogue", WARRIOR = "Warrior" }
RAID_CLASS_COLORS = {
    MAGE    = { colorStr = "ff3fc7eb" },
    ROGUE   = { colorStr = "fffff468" },
    WARRIOR = { colorStr = "ffc69b6d" },
}
C_PvP = { IsWarModeDesired = function() return true end }
C_SpecializationInfo = {
    GetAllSelectedPvpTalentIDs = function() return { 501, 502, 0 } end,
    GetPvpTalentSlotInfo = function() return { availableTalentIDs = { 501, 502, 503, 504 } } end,
}
GetPvpTalentInfoByID = function(id)
    return id, "PvPTalent_" .. tostring(id), 134400, (id == 501 or id == 502), false, 90000 + id
end
IsInRaid = function() return false end
IsInGroup = function() return false end
GetInventoryItemLink = function(_, slot)
    if slot == 16 then return "item:90016" end
    if slot == 5 then return "item:90005" end
    return nil
end
_combat = false
InCombatLockdown = function() return _combat end
time = function() return 1798400000 end
issecretvalue = function() return false end
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
C_Timer = { After = function(_, fn) if fn then fn() end end }

_loadConfigCalls = {}
_importCalls = {}
C_ClassTalents = {
    GetActiveConfigID = function() return 101 end,
    GetLastSelectedSavedConfigID = function() return 201 end,
    GetConfigIDsBySpecID = function() return { 201, 202, 203 } end,
    LoadConfig = function(id, autoApply)
        _loadConfigCalls[#_loadConfigCalls + 1] = { id = id, autoApply = autoApply }
        return true
    end,
    ImportLoadout = function(cfgID, str, name)
        _importCalls[#_importCalls + 1] = { cfgID = cfgID, str = str, name = name }
        return true
    end,
}
C_Traits = {
    GenerateImportString = function() return "C8PAD57yiELKEty14ekTDtZEqMgxMG2IbwMM0gFzMzMzwy" end,
    GetConfigInfo = function(id)
        if id == 201 then return { name = "Raid", treeIDs = { 1 } } end
        if id == 202 then return { name = "Delves", treeIDs = { 1 } } end
        if id == 203 then return { name = "M+", treeIDs = { 1 } } end
        return { name = "Active", treeIDs = { 1 } }
    end,
    GetTreeNodes = function() return { 1, 2, 3, 4, 5, 6, 7, 8 } end,
    GetNodeInfo = function(_, nid)
        local map = {
            [1] = { posX = 1000, posY = 1000, activeRank = 1, maxRanks = 1, entryIDs = { 11 }, activeEntry = { entryID = 11 }, visibleEdges = { { targetNode = 2 } } },
            [2] = { posX = 1400, posY = 2000, activeRank = 1, maxRanks = 2, entryIDs = { 12 }, activeEntry = { entryID = 12 } },
            [3] = { posX = 6000, posY = 1000, activeRank = 1, maxRanks = 1, entryIDs = { 13, 14 }, activeEntry = { entryID = 13 }, visibleEdges = { { targetNode = 4 } } },
            [4] = { posX = 6400, posY = 2000, activeRank = 0, maxRanks = 2, entryIDs = { 15 } },
            [5] = { posX = 3000, posY = 1000, activeRank = 1, maxRanks = 1, subTreeID = 78, entryIDs = { 16 }, activeEntry = { entryID = 16 }, visibleEdges = { { targetNode = 6 } } },
            [6] = { posX = 3000, posY = 2000, activeRank = 1, maxRanks = 1, subTreeID = 78, entryIDs = { 17 }, activeEntry = { entryID = 17 } },
            [7] = { posX = 3500, posY = 1000, activeRank = 0, maxRanks = 1, subTreeID = 77, entryIDs = { 18 }, visibleEdges = { { targetNode = 8 } } },
            [8] = { posX = 3500, posY = 2000, activeRank = 0, maxRanks = 1, subTreeID = 77, entryIDs = { 19 } },
        }
        return map[nid]
    end,
    GetEntryInfo = function(_, eid) return { definitionID = eid * 10 } end,
    GetDefinitionInfo = function(did) return { spellID = did } end,
    GetSubTreeInfo = function(_, id)
        if id == 77 then return { name = "Sentinel" } end
        if id == 78 then return { name = "Pack Leader" } end
        return { name = "Hero" }
    end,
}
C_Spell = {
    GetSpellInfo = function(sid) return { name = "TalentSpell_" .. tostring(sid), iconID = 134400 } end,
    GetSpellName = function(sid) return "TalentSpell_" .. tostring(sid) end,
}

createdFrames, createdFS, createdTex = 0, 0, 0
allTexts = {}

local function Widget(kind, name)
    local f = {
        _kind = kind, _name = name, _children = {}, _regions = {},
        _shown = true, _width = 0, _height = 0, _text = "", _scripts = {},
    }
    setmetatable(f, {
        __index = function(_, key)
            if key == "GetChildren" then return function(self) return unpack(self._children) end end
            if key == "GetRegions" then return function(self) return unpack(self._regions) end end
            if type(key) == "string" and (key:sub(1,3) == "Set" or key:sub(1,3) == "Get" or key:sub(1,2) == "Is"
                or key:sub(1,3) == "Ena" or key:sub(1,3) == "Reg" or key == "HookScript") then
                return function() end
            end
        end,
    })
    function f:SetParent(parent)
        if self._parent and self._parent._children then
            for i = #self._parent._children, 1, -1 do
                if self._parent._children[i] == self then table.remove(self._parent._children, i) end
            end
        end
        self._parent = parent
        if type(parent) == "table" and parent._children then
            local seen = false
            for i = 1, #parent._children do if parent._children[i] == self then seen = true end end
            if not seen then parent._children[#parent._children + 1] = self end
        end
    end
    function f:GetParent() return self._parent end
    function f:ClearAllPoints() end
    function f:SetPoint() end
    function f:SetAllPoints() end
    function f:SetSize(w, h) self._width = w; self._height = h end
    function f:SetWidth(w) self._width = w end
    function f:SetHeight(h) self._height = h end
    function f:GetWidth() return self._width end
    function f:GetHeight() return self._height end
    function f:Show() self._shown = true end
    function f:Hide() self._shown = false end
    function f:IsShown() return self._shown end
    function f:SetText(t)
        self._text = tostring(t or "")
        if self._text ~= "" then allTexts[#allTexts + 1] = self._text end
    end
    function f:GetText() return self._text end
    function f:GetStringHeight() return 14 end
    function f:GetStringWidth() return #self._text * 6 end
    function f:SetScript(ev, fn) self._scripts[ev] = fn end
    function f:GetScript(ev) return self._scripts[ev] end
    function f:GetNumRegions() return #self._regions end
    function f:CreateTexture()
        createdTex = createdTex + 1
        local t = Widget("Texture")
        t._parent = self
        self._regions[#self._regions + 1] = t
        return t
    end
    function f:CreateFontString()
        createdFS = createdFS + 1
        local fs = Widget("FontString")
        fs._parent = self
        self._regions[#self._regions + 1] = fs
        return fs
    end
    function f:CreateLine()
        createdTex = createdTex + 1
        local ln = Widget("Line")
        ln._parent = self
        self._regions[#self._regions + 1] = ln
        return ln
    end
    return f
end

function CreateFrame(kind, name, parent)
    createdFrames = createdFrames + 1
    local f = Widget(kind, name)
    if parent then f:SetParent(parent) end
    if name then _G[name] = f end
    return f
end

UIParent = Widget("Frame", "UIParent")
UIParent:SetSize(1920, 1080)

function CountDescendants(frame)
    local n = 0
    for _, ch in ipairs(frame._children) do
        if not ch._laKind then
            n = n + 1 + CountDescendants(ch)
        end
    end
    return n
end

ToonAge = {
    version = "2.0.0-dev.1",
    flavor = "retail",
    IsRetail = true,
    modules = {},
    LOG = { OUTPUT = 0, ERROR = 1, WARN = 2, INFO = 3, DEBUG = 4 },
    db = {},
    charDB = {},
    UI = { activeTab = "talents", Refresh = function() end },
    Data = {
        Talents = {
            BuildTypes = {
                { key = "mplus", label = "Mythic+" },
                { key = "raid", label = "Raid" },
                { key = "delves", label = "Delves" },
                { key = "pvp", label = "PvP" },
                { key = "solo", label = "Leveling" },
            },
            GetBySpecID = function(_, id)
                return {
                    specID = id,
                    builds = {
                        solo = {
                            name = "Sentinel",
                            desc = "Open world and Delves.",
                            string = "C8PAD57yiELKEty14ekTDtZEqMgxMG2IbwMM0gFzMzMzwy",
                            nodes = { 1, 2 },
                        },
                        mplus = { name = "M+ Draft", desc = "AoE build", string = "", nodes = {} },
                        raid = {
                            name = "Sentinel",
                            desc = "Exact active loadout match.",
                            string = "C8PAD57yiELKEty14ekTDtZEqMgxMG2IbwMM0gFzMzMzwy",
                            nodes = {},
                        },
                        delves = {
                            name = "Pack Leader (Delves)",
                            desc = "Same hero tree, different string.",
                            string = "C8PADDIFFERENTSTRING00000000000000000000000000",
                            nodes = {},
                        },
                    },
                }
            end,
        },
        TalentsPvP = {
            GetForSpec = function() return { heroSpec = "Sentinel" } end,
        },
        PvPMatchups = {
            GetForSpec = function()
                return {
                    favorable = { "MAGE" },
                    unfavorable = { { class = "ROGUE", tip = "Flare stealth openers." } },
                }
            end,
        },
        StatWeights = {
            [253] = { pve = { ITEM_MOD_AGILITY_SHORT = 1.0, ITEM_MOD_CRIT_RATING_SHORT = 0.5 } },
            [255] = { pve = { ITEM_MOD_AGILITY_SHORT = 2.0, ITEM_MOD_MASTERY_RATING_SHORT = 1.5 } },
        },
    },
    TalentsAPI = {
        GetActiveTalentIDs = function() return { 1 } end,
        GetSpecInfo = function() return { role = "DAMAGER", style = "melee" } end,
    },
    Utils = {
        GetPlayerSpec = function() return 255, "Survival" end,
        Glyph = function() return "*" end,
        Truncate = function(s, n) return tostring(s or ""):sub(1, n or 20) end,
    },
    Compat = {
        GetItemInfo = function(link)
            if link == "item:90016" then
                return "Polearm", link, 4, 290, 90, "Weapon", "Polearms", 1, "INVTYPE_2HWEAPON"
            end
            return "Chest", link, 4, 290, 90, "Armor", "Mail", 1, "INVTYPE_CHEST"
        end,
        GetItemStats = function(link)
            if link == "item:90016" then
                return { ITEM_MOD_AGILITY_SHORT = 100, ITEM_MOD_MASTERY_RATING_SHORT = 60 }
            end
            return { ITEM_MOD_AGILITY_SHORT = 50, ITEM_MOD_MASTERY_RATING_SHORT = 30 }
        end,
    },
    AddonBridge = {
        _loaded = {},
        IsLoaded = function(self, id) return self._loaded[id] == true end,
    },
}
function ToonAge:RegisterModule(name, mod) self.modules[name] = mod end
function ToonAge:GetModule(name) return self.modules[name] end
function ToonAge:Raw() end
function ToonAge:Print() end
"""


def main():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(PRELUDE)
    for rel in [
        "Core/Environment.lua",
        "Core/Theme.lua",
        "Core/Layout.lua",
        "Modules/Character/TalentLoadoutPill.lua",
        "Modules/Character/Talents.lua",
        "Modules/Character/TalentsPvP.lua",
    ]:
        lua.execute(read(rel))

    # 1. Silent coexistence policy
    co = lua.execute(r"""
        local PM = ToonAge.TalentLoadoutPill
        ToonAge.db.showLoadoutPill = nil
        ToonAge.AddonBridge._loaded = {}
        local standalone = PM.ShouldShowPill()

        ToonAge.AddonBridge._loaded = { classcodex = true }
        local withExternal = PM.ShouldShowPill()

        ToonAge.db.showLoadoutPill = true
        local overrideOn = PM.ShouldShowPill()

        ToonAge.db.showLoadoutPill = false
        local overrideOff = PM.ShouldShowPill()

        ToonAge.db.showLoadoutPill = nil
        ToonAge.AddonBridge._loaded = {}
        return { standalone = standalone, withExternal = withExternal, overrideOn = overrideOn, overrideOff = overrideOff }
    """)
    check("silent coexistence: standalone defaults ON", co.standalone, True)
    check("silent coexistence: external switcher loaded defaults OFF", co.withExternal, False)
    check("silent coexistence: explicit ON override wins", co.overrideOn, True)
    check("silent coexistence: explicit OFF override wins", co.overrideOff, False)

    # 2. Saved loadouts & combat/import guards
    lo = lua.execute(r"""
        local PM = ToonAge.TalentLoadoutPill
        local list = PM.GetSavedLoadouts(255)
        local ok1, err1 = PM.SwitchSavedLoadout(202)
        _combat = true
        local okC, errC = PM.SwitchSavedLoadout(203)
        local okIC = PM.ApplyImportString("C8PAD57yiELKEty14ekTDtZEqMgxMG2IbwMM0gFzMzMzwy", "Test")
        _combat = false
        local okShort = PM.ApplyImportString("too_short", "Test")
        local okImp = PM.ApplyImportString("C8PAD57yiELKEty14ekTDtZEqMgxMG2IbwMM0gFzMzMzwy", "Raid")
        return {
            n = #list, first = list[1] and list[1].name, firstAct = list[1] and list[1].isActive,
            ok1 = ok1, switchedID = _loadConfigCalls[1] and _loadConfigCalls[1].id,
            okC = okC, okIC = okIC, okShort = okShort, okImp = okImp,
            impCount = #_importCalls,
        }
    """)
    check("loadouts: reads 3 saved loadouts", lo.n, 3)
    check("loadouts: sorts active loadout ('Raid') first", (lo.first, lo.firstAct), ("Raid", True))
    check("loadouts: SwitchSavedLoadout invokes LoadConfig(202)", (lo.ok1, lo.switchedID), (True, 202))
    check("loadouts: SwitchSavedLoadout blocked in combat", lo.okC, False)
    check("loadouts: ApplyImportString blocked in combat", lo.okIC, False)
    check("loadouts: ApplyImportString rejects short string", lo.okShort, False)
    check("loadouts: ApplyImportString calls ImportLoadout once", (lo.okImp, lo.impCount), (True, 1))

    # 3. Live C_Traits tree reader + Sandbox state + persistence
    sb = lua.execute(r"""
        local PM = ToonAge.TalentLoadoutPill
        local td = PM.ReadLiveTrees()
        local draft = PM.NewSandbox(td, "current")
        local r2a = PM.SandboxStepNode(draft, td, 2, 1)   -- 1 -> 2 (max 2)
        local r2b = PM.SandboxStepNode(draft, td, 2, 5)   -- clamp at 2
        local r1 = PM.SandboxStepNode(draft, td, 1, -3)   -- clamp at 0
        local r4 = PM.SandboxStepNode(draft, td, 4, 1)    -- 0 -> 1
        local c3 = PM.SandboxCycleChoice(draft, td, 3)    -- 1 -> 2
        local diff = PM.SandboxDiff(draft, td)
        local savedOK = PM.SaveSandboxPlan(255, "Test Plan", draft)
        local plans = PM.ListSandboxPlans(255)
        local delOK = PM.DeleteSandboxPlan(255, "Test Plan")
        local plansAfter = PM.ListSandboxPlans(255)

        local emptyDraft = PM.NewSandbox(td, "empty")
        local emptySpent = PM.SandboxSpent(emptyDraft, td)
        return {
            avail = td.available,
            heroName = td.heroName,
            nHeroSubs = #(td.heroSubTrees or {}),
            heroSub1 = td.heroSubTrees and td.heroSubTrees[1] and td.heroSubTrees[1].name,
            heroSub2 = td.heroSubTrees and td.heroSubTrees[2] and td.heroSubTrees[2].name,
            nEdges1 = td.nodesByID[1] and #(td.nodesByID[1].edges or {}) or 0,
            nClass = #td.trees.class.nodes,
            nSpec = #td.trees.spec.nodes,
            nHero = #td.trees.hero.nodes,
            r2a = r2a, r2b = r2b, r1 = r1, r4 = r4, c3 = c3,
            added = diff.totalAdded, removed = diff.totalRemoved, changed = diff.totalChanged,
            savedOK = savedOK, nPlans = #plans, planName = plans[1] and plans[1].name,
            delOK = delOK, nPlansAfter = #plansAfter,
            emptyTotal = emptySpent.total,
        }
    """)
    check("trees: ReadLiveTrees resolves Class/Spec/Hero (2, 2, 4)", (sb.avail, sb.nClass, sb.nSpec, sb.nHero), (True, 2, 2, 4))
    check("trees: ReadLiveTrees splits 2 Hero subtrees, active first", (sb.nHeroSubs, sb.heroSub1, sb.heroSub2), (2, "Pack Leader", "Sentinel"))
    check("trees: ReadLiveTrees captures visibleEdges", sb.nEdges1, 1)
    check("sandbox: step & clamp within [0, maxRanks]", (sb.r2a, sb.r2b, sb.r1, sb.r4), (2, 2, 0, 1))
    check("sandbox: cycles choice node entry (1 -> 2)", sb.c3, 2)
    check("sandbox: diff reports +2 added, -1 removed, 1 choice changed", (sb.added, sb.removed, sb.changed), (2, 1, 1))
    check("sandbox: save/list/delete round-trip", (sb.savedOK, sb.nPlans, sb.planName, sb.delOK, sb.nPlansAfter), (True, 1, "Test Plan", True, 0))
    check("sandbox: empty draft starts at 0 spent", sb.emptyTotal, 0)

    # 4. Graceful missing C_Traits API
    miss = lua.execute(r"""
        local orig = C_Traits
        C_Traits = nil
        local td = ToonAge.TalentLoadoutPill.ReadLiveTrees()
        C_Traits = orig
        return td.available
    """)
    check("trees: missing C_Traits degrades cleanly (available == false)", miss, False)

    # 4b. Hot-swappable customizable tile helpers + CleanHeroBadge
    tiles = lua.execute(r"""
        local T = ToonAge:GetModule("Talents")
        local d90 = T.DefaultBuildSlots(90, 90)
        local d45 = T.DefaultBuildSlots(45, 90)
        local db = {}
        local act0 = T.ActiveBuildSlots(db, 90, 90)
        T.ToggleBuildSlot(db, "pvp", 90, 90)
        local afterOff = table.concat(db.talentBuildSlots, ",")
        T.ToggleBuildSlot(db, "pvp", 90, 90)
        local afterOn = table.concat(db.talentBuildSlots, ",")

        local oneDB = { talentBuildSlots = { "pvp" } }
        T.ToggleBuildSlot(oneDB, "pvp", 90, 90)
        local neverEmpty = table.concat(oneDB.talentBuildSlots, ",")

        local swapDB = { talentBuildSlots = { "mplus", "raid", "delves", "pvp" } }
        T.SwapBuildSlotOrder(swapDB, 1, 2, 90, 90)
        local afterSwap = table.concat(swapDB.talentBuildSlots, ",")

        T.CycleBuildSlotAt(swapDB, 2, 90, 90)
        local afterCycleHidden = table.concat(swapDB.talentBuildSlots, ",")

        local fullDB = { talentBuildSlots = { "mplus", "raid", "delves", "pvp", "solo" } }
        T.CycleBuildSlotAt(fullDB, 5, 90, 90)
        local afterCycleFull = table.concat(fullDB.talentBuildSlots, ",")

        return {
            d90 = table.concat(d90, ","),
            d45 = table.concat(d45, ","),
            act0 = table.concat(act0, ","),
            afterOff = afterOff,
            afterOn = afterOn,
            neverEmpty = neverEmpty,
            afterSwap = afterSwap,
            afterCycleHidden = afterCycleHidden,
            afterCycleFull = afterCycleFull,
            clean1 = T.CleanHeroBadge("Sentinel (Delves)", "Delves"),
            clean2 = T.CleanHeroBadge("Mythic+", "Mythic+"),
        }
    """)
    check("tiles: max-level default is mplus,raid,delves,pvp", tiles.d90, "mplus,raid,delves,pvp")
    check("tiles: leveling default is solo,delves,mplus,raid", tiles.d45, "solo,delves,mplus,raid")
    check("tiles: ActiveBuildSlots respects default when unset", tiles.act0, "mplus,raid,delves,pvp")
    check("tiles: ToggleBuildSlot removes and re-adds tile", (tiles.afterOff, tiles.afterOn), ("mplus,raid,delves", "mplus,raid,delves,pvp"))
    check("tiles: ToggleBuildSlot never removes last tile", tiles.neverEmpty, "pvp")
    check("tiles: SwapBuildSlotOrder swaps indices 1 and 2", tiles.afterSwap, "raid,mplus,delves,pvp")
    check("tiles: CycleBuildSlotAt swaps in hidden 'solo' tile", tiles.afterCycleHidden, "raid,solo,delves,pvp")
    check("tiles: CycleBuildSlotAt swaps with neighbor when all 5 visible", tiles.afterCycleFull, "solo,raid,delves,pvp,mplus")
    check("tiles: CleanHeroBadge strips trailing '(Delves)'", tiles.clean1, "Sentinel")
    check("tiles: CleanHeroBadge suppresses duplicate content label", tiles.clean2, None)

    # 5. Rebranded UI invariants & zero-leak check across builds, customize tiles, sandbox, and PvP
    for label, mode, sbtree, editing, pvp_panel in (
        ("builds", "builds", "spec", False, "pvp"),
        ("builds (customize tiles)", "builds", "spec", True, "pvp"),
        ("sandbox spec", "sandbox", "spec", False, "pvp"),
        ("sandbox hero", "sandbox", "hero", False, "pvp"),
        ("pvp (talents)", "pvp", "spec", False, "pvp"),
        ("pvp (matchups)", "pvp", "spec", False, "matchups"),
    ):
        ui = lua.execute(f"""
            allTexts = {{}}
            local T = ToonAge:GetModule("Talents")
            local P = ToonAge:GetModule("TalentsPvP")
            T.viewMode = "{mode}"
            T.viewBuildType = "solo"
            T.sandboxTree = "{sbtree}"
            T._editingSlots = {"true" if editing else "false"}
            P.activePanel = "{pvp_panel}"
            local c = CreateFrame("Frame"); c:SetSize(660, 1); c._laPane = true
            local s = CreateFrame("Frame"); s:SetSize(202, 1); s._laPane = true

            T:Render(c, s)
            local oc1, os1 = CountDescendants(c), CountDescendants(s)
            ToonAge.Layout:ReleasePane(c); ToonAge.Layout:ReleasePane(s)

            local f0, fs0, tx0 = createdFrames, createdFS, createdTex
            T:Render(c, s)
            local oc2, os2 = CountDescendants(c), CountDescendants(s)
            local df, dfs, dtx = createdFrames - f0, createdFS - fs0, createdTex - tx0

            local sawRawBase64, sawEndgameBox, sawUnknown = false, false, false
            local sawGoodMatch, sawExact100, sawExactMsg, sawHeroStatus = false, false, false, false
            for _, txt in ipairs(allTexts) do
                if txt:find("C8PAD57", 1, true) then sawRawBase64 = true end
                if txt:find("ENDGAME", 1, true) and txt:find("iLvl", 1, true) then sawEndgameBox = true end
                if txt:find("Unknown / Unknown", 1, true) then sawUnknown = true end
                if txt == "Good Match" then sawGoodMatch = true end
                if txt == "100%" then sawExact100 = true end
                if txt == "Matches your active loadout" then sawExactMsg = true end
                if txt == "HERO" then sawHeroStatus = true end
            end
            ToonAge.Layout:ReleasePane(c); ToonAge.Layout:ReleasePane(s)
            return {{
                oc1=oc1, os1=os1, oc2=oc2, os2=os2, df=df, dfs=dfs, dtx=dtx,
                sawRawBase64=sawRawBase64, sawEndgameBox=sawEndgameBox, sawUnknown=sawUnknown,
                sawGoodMatch=sawGoodMatch, sawExact100=sawExact100, sawExactMsg=sawExactMsg, sawHeroStatus=sawHeroStatus,
            }}
        """)
        check(f"UI ({label}): pass 1 & 2 orphans == 0", (ui.oc1, ui.os1, ui.oc2, ui.os2), (0, 0, 0, 0))
        check(f"UI ({label}): pass 2 new (frames, fs, tex) == (0, 0, 0)", (ui.df, ui.dfs, ui.dtx), (0, 0, 0))
        check(f"UI ({label}): zero raw base64 strings rendered", ui.sawRawBase64, False)
        check(f"UI ({label}): zero max-level ENDGAME iLvl box", ui.sawEndgameBox, False)
        check(f"UI ({label}): zero 'Unknown / Unknown' rows", ui.sawUnknown, False)
        if label == "builds":
            check("UI (builds): GEAR-TO-SPEC FIT renders 'Good Match' on best-fit spec", ui.sawGoodMatch, True)
            check("UI (builds): exact loadout match renders '100%' + message when nodes empty", (ui.sawExact100, ui.sawExactMsg), (True, True))
            check("UI (builds): differing string with matching active Hero renders 'HERO' status", ui.sawHeroStatus, True)

    # 6. Pill UI renders and reuses pooled dropdown rows (0 new frames on re-open)
    pill = lua.execute(r"""
        local PM = ToonAge.TalentLoadoutPill
        PM:UpdatePill()
        local shown1 = PM.pill and PM.pill:IsShown() or false
        PM:OpenDropdown()
        PM:CloseDropdown()
        local f0, fs0, tx0 = createdFrames, createdFS, createdTex
        PM:OpenDropdown()
        PM:CloseDropdown()
        return { shown1 = shown1, df = createdFrames - f0, dfs = createdFS - fs0, dtx = createdTex - tx0 }
    """)
    check("pill: displays standalone", pill.shown1, True)
    check("pill: dropdown re-open allocates 0 new (frames, fs, tex)", (pill.df, pill.dfs, pill.dtx), (0, 0, 0))

    # 7. Mutate-red proof
    mut = lua.execute(r"""
        local pane = CreateFrame("Frame"); pane._laPane = true
        CreateFrame("Frame", nil, pane)
        return CountDescendants(pane)
    """)
    check("mutate-red proof: unpooled frame detected (> 0)", mut > 0, True)

    passed = sum(_results)
    total = len(_results)
    print(f"[{'OK' if passed == total else 'FAIL'}] {passed}/{total} assertions passed.")
    sys.exit(0 if passed == total else 1)


if __name__ == "__main__":
    main()
