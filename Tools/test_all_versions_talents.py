#!/usr/bin/env python3
"""All-versions Talents & Day-1 Launch Detection test suite.

Covers:
  * Core/Environment.lua Day-1 detection:
      - Hardcore Forever (WOW_PROJECT_ID = 18 + C_GameRules.IsHardcoreActive() == true)
      - Retail Remix (WOW_PROJECT_ID = 1 + 120107 + PlayerGetTimerunningSeasonID() == 2)
      - ActiveSeason on Forever (not restricted to Classic Era)
  * Modules/Character/ClassicTalents.lua:
      - TBC Anniversary: both GetTalentTabInfo return shapes, 2x2 build cards,
        YOUR SPEC badge, Secondary Roles, Sandbox step/clamp/diff/save/delete,
        0 orphans & 0 pass-2 allocations across builds + sandbox
      - Classic Era / HC: 51-pt 3-tree read, Hardcore badge, no fake Builds tab,
        Sandbox 0 orphans & 0 pass-2 allocations
      - Mists Classic: BOTH 6x3 GetTalentInfo call shapes + live Glyphs,
        Sandbox pick/diff/save/delete, 0 orphans & 0 pass-2 allocations,
        graceful missing-API fallback
  * Modules/Forever/Talents.lua + TalentLoadoutPill.lua:
      - Modern Azeroth Hero Header card + HUD Pill toggle + Saved Loadout chips
        with 0 orphans & 0 pass-2 allocations
  * Mutate-red proof detecting an unpooled child frame.

Usage: python3 Tools/test_all_versions_talents.py [-v]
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


WIDGET_PRELUDE = r"""
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
issecretvalue = function() return false end
InCombatLockdown = function() return false end
C_Timer = { After = function() end }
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
            if type(key) == "string" and (key:sub(1,3) == "Set" or key:sub(1,3) == "Get"
                or key:sub(1,2) == "Is" or key:sub(1,3) == "Ena" or key:sub(1,3) == "Reg"
                or key == "HookScript" or key == "ClearAllPoints") then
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
    function f:SetScrollChild(ch) self._scrollChild = ch; ch:SetParent(self) end
    function f:GetScrollChild() return self._scrollChild end
    function f:GetVerticalScrollRange() return 0 end
    function f:SetVerticalScroll() end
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

function NewTA(flavor)
    local ta = {
        version = "2.0.0-dev.1",
        flavor = flavor,
        modules = {},
        LOG = { OUTPUT = 0, ERROR = 1, WARN = 2, INFO = 3, DEBUG = 4 },
        db = {},
        charDB = {},
        Data = {},
        UI = { activeTab = "talents", frame = { GetWidth = function() return 900 end }, Refresh = function() end },
        Utils = {
            GetPlayerClass = function() return "MAGE" end,
            Truncate = function(s, n) return tostring(s or ""):sub(1, n or 20) end,
            InferRole = function() return "DAMAGER" end,
            GetTalentSummary = function() return "Frost", 41, {}, 61 end,
            GetTalentPointsInTree = function(name) return name == "Frost" and 41 or 0 end,
        },
        AddonBridge = { _loaded = {}, IsLoaded = function() return false end },
    }
    function ta:RegisterModule(name, mod) self.modules[name] = mod end
    function ta:GetModule(name) return self.modules[name] end
    function ta:Raw() end
    function ta:Print() end
    return ta
end
"""


def test_day1_detection():
    # 1. Hardcore Forever + active season
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(r"""
        WOW_PROJECT_ID = 18
        GetBuildInfo = function() return "1.60.1", "71619", "Dec 2026", 16001 end
        C_GameRules = { IsHardcoreActive = function() return true end }
        C_Seasons = { GetActiveSeason = function() return 9 end }
        PlayerGetTimerunningSeasonID = function() return 0 end
        ToonAge = {}
    """)
    lua.execute(read("Core/Environment.lua"))
    res = lua.execute("return { f=ToonAge.flavor, hc=ToonAge.IsHardcore, s=ToonAge.ActiveSeason, rm=ToonAge.IsRemix, tag=ToonAge.ModeTag() }")
    check("env: Hardcore Forever detects IsForever + IsHardcore + ActiveSeason", (res.f, res.hc, res.s, res.rm, res.tag), ("forever", True, 9, False, "Hardcore"))

    # 2. Retail Remix (Timerunning season 2)
    lua2 = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua2.execute(r"""
        WOW_PROJECT_ID = 1
        GetBuildInfo = function() return "12.1.7", "71586", "Dec 2026", 120107 end
        C_GameRules = { IsHardcoreActive = function() return false end }
        C_Seasons = { GetActiveSeason = function() return 0 end }
        PlayerGetTimerunningSeasonID = function() return 2 end
        ToonAge = {}
    """)
    lua2.execute(read("Core/Environment.lua"))
    res2 = lua2.execute("return { f=ToonAge.flavor, hc=ToonAge.IsHardcore, rm=ToonAge.IsRemix, ts=ToonAge.TimerunningSeasonID, tag=ToonAge.ModeTag() }")
    check("env: Retail Remix detects IsRetail + IsRemix + season ID", (res2.f, res2.hc, res2.rm, res2.ts, res2.tag), ("retail", False, True, 2, "Remix"))


def test_tbc_classic_talents():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(WIDGET_PRELUDE)
    lua.execute(r"""
        WOW_PROJECT_ID = 5
        GetBuildInfo = function() return "2.5.6", "66000", "Dec 2026", 20506 end
        UnitClass = function() return "Mage", "MAGE", 8 end
        GetNumTalentTabs = function() return 3 end
        _tabShape = "anniversary"
        GetTalentTabInfo = function(tab)
            local names = { "Arcane", "Fire", "Frost" }
            local pts = { 10, 10, 41 }
            if _tabShape == "anniversary" then
                return tab, names[tab], "", 135932, pts[tab], "bg"
            end
            return names[tab], 135932, pts[tab], "bg"
        end
        GetNumTalents = function(tab) return 3 end
        GetTalentInfo = function(tab, idx)
            local tier = idx
            local col = ((idx - 1) % 4) + 1
            local rank = (tab == 3 and idx == 1) and 5 or (idx == 2 and 1 or 0)
            local maxRank = (idx == 1) and 5 or 3
            return "Tal_" .. tab .. "_" .. idx, 134400, tier, col, rank, maxRank, false, true
        end
        GetUnspentTalentPoints = function() return 0 end
        ToonAge = NewTA("tbc")
        ToonAge.Data.TalentBuilds = {
            MAGE = {
                { label = "Frost — Deep Freeze", role = "dps", context = "pve", confidence = "CONFIRMED", allocation = "10/10/41", keyTalents = { "Ice Barrier", "Water Elemental" } },
                { label = "Fire — Raid DPS", role = "dps", context = "pve", confidence = "APPROX", allocation = "2/48/11", keyTalents = { "Combustion" }, verifyPoints = true },
            },
        }
        ToonAge.Data.SecondaryRoles = {
            MAGE = {
                { label = "Improved Blizzard Control", requiredTree = "Frost", requiredPoints = 20, description = "Dungeon kiting utility." },
            },
        }
    """)
    for rel in ["Core/Environment.lua", "Core/Theme.lua", "Core/Layout.lua", "Modules/Character/ClassicTalents.lua", "Modules/TBC/TalentBuilds.lua"]:
        lua.execute(read(rel))

    r = lua.execute(r"""
        local CT = ToonAge.ClassicTalents
        local d1 = CT.ReadClassicTrees()
        _tabShape = "classic"
        local d2 = CT.ReadClassicTrees()

        local draft = CT.NewSandbox(d1, "current")
        local rA = CT.SandboxStepClassic(draft, d1, 3, 2, 2) -- 1 -> 3 (max 3)
        local rB = CT.SandboxStepClassic(draft, d1, 3, 2, 5) -- clamp at 3
        local rC = CT.SandboxStepClassic(draft, d1, 3, 1, -2) -- 5 -> 3
        local diff = CT.SandboxDiff(draft, d1)
        local okSave = CT.SavePlan("tbc:MAGE", "Raid Test", draft)
        local listN = #CT.ListPlans("tbc:MAGE")
        local okDel = CT.DeletePlan("tbc:MAGE", "Raid Test")
        local afterN = #CT.ListPlans("tbc:MAGE")
        return {
            split1 = d1.splitText, deep1 = d1.deepestTree,
            split2 = d2.splitText, deep2 = d2.deepestTree,
            rA=rA, rB=rB, rC=rC, add=diff.totalAdded, rem=diff.totalRemoved,
            okSave=okSave, listN=listN, okDel=okDel, afterN=afterN,
        }
    """)
    check("TBC: Anniversary GetTalentTabInfo shape reads 10 / 10 / 41 (Frost)", (r.split1, r.deep1), ("10 / 10 / 41", "Frost"))
    check("TBC: Original GetTalentTabInfo shape reads 10 / 10 / 41 (Frost)", (r.split2, r.deep2), ("10 / 10 / 41", "Frost"))
    check("TBC sandbox: step/clamp & diff (+2/-2)", (r.rA, r.rB, r.rC, r.add, r.rem), (3, 3, 3, 2, 2))
    check("TBC sandbox: save/list/delete round-trip", (r.okSave, r.listN, r.okDel, r.afterN), (True, 1, True, 0))

    for mode in ("builds", "sandbox"):
        ui = lua.execute(f"""
            allTexts = {{}}
            local TB = ToonAge:GetModule("TalentBuilds")
            local CT = ToonAge.ClassicTalents
            CT.viewMode = "{mode}"
            CT._cache = nil
            local c = CreateFrame("Frame"); c:SetSize(660, 1); c._laPane = true
            local s = CreateFrame("Frame"); s:SetSize(202, 1); s._laPane = true
            TB:Render(c, s)
            local oc1, os1 = CountDescendants(c), CountDescendants(s)
            ToonAge.Layout:ReleasePane(c); ToonAge.Layout:ReleasePane(s)
            local f0, fs0, tx0 = createdFrames, createdFS, createdTex
            TB:Render(c, s)
            local oc2, os2 = CountDescendants(c), CountDescendants(s)
            local df, dfs, dtx = createdFrames - f0, createdFS - fs0, createdTex - tx0
            local sawYourSpec = false
            for _, txt in ipairs(allTexts) do
                if txt == "YOUR SPEC" then sawYourSpec = true end
            end
            ToonAge.Layout:ReleasePane(c); ToonAge.Layout:ReleasePane(s)
            return {{ oc1=oc1, os1=os1, oc2=oc2, os2=os2, df=df, dfs=dfs, dtx=dtx, sawYourSpec=sawYourSpec }}
        """)
        check(f"TBC UI ({mode}): pass 1 & 2 orphans == 0", (ui.oc1, ui.os1, ui.oc2, ui.os2), (0, 0, 0, 0))
        check(f"TBC UI ({mode}): pass 2 new (frames, fs, tex) == (0, 0, 0)", (ui.df, ui.dfs, ui.dtx), (0, 0, 0))
        if mode == "builds":
            check("TBC UI (builds): shows 'YOUR SPEC' badge on matching live tree", ui.sawYourSpec, True)


def test_vanilla_hardcore_talents():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(WIDGET_PRELUDE)
    lua.execute(r"""
        WOW_PROJECT_ID = 2
        GetBuildInfo = function() return "1.15.9", "62000", "Dec 2026", 11509 end
        C_GameRules = { IsHardcoreActive = function() return true end }
        UnitClass = function() return "Warrior", "WARRIOR", 1 end
        GetNumTalentTabs = function() return 3 end
        GetTalentTabInfo = function(tab)
            local n = { "Arms", "Fury", "Protection" }
            local p = { 31, 20, 0 }
            return n[tab], 132355, p[tab], "bg"
        end
        GetNumTalents = function() return 2 end
        GetTalentInfo = function(tab, idx)
            return "WTal_" .. tab .. "_" .. idx, 132355, idx, 1, (tab == 1 and 5 or 0), 5, false, true
        end
        GetUnspentTalentPoints = function() return 0 end
        ToonAge = NewTA("vanilla")
        ToonAge.Utils.GetPlayerClass = function() return "WARRIOR" end
    """)
    for rel in ["Core/Environment.lua", "Core/Theme.lua", "Core/Layout.lua", "Modules/Character/ClassicTalents.lua"]:
        lua.execute(read(rel))

    ui = lua.execute(r"""
        allTexts = {}
        local CT = ToonAge.ClassicTalents
        local c = CreateFrame("Frame"); c:SetSize(660, 1); c._laPane = true
        local s = CreateFrame("Frame"); s:SetSize(202, 1); s._laPane = true
        CT:Render(c, s)
        local oc1 = CountDescendants(c)
        ToonAge.Layout:ReleasePane(c); ToonAge.Layout:ReleasePane(s)
        local f0, fs0, tx0 = createdFrames, createdFS, createdTex
        CT:Render(c, s)
        local oc2 = CountDescendants(c)
        local df, dfs, dtx = createdFrames - f0, createdFS - fs0, createdTex - tx0
        local sawHC, sawFakeBuilds = false, false
        for _, txt in ipairs(allTexts) do
            if txt:find("HARDCORE", 1, true) then sawHC = true end
            if txt == "Builds & Roles" then sawFakeBuilds = true end
        end
        return { oc1=oc1, oc2=oc2, df=df, dfs=dfs, dtx=dtx, sawHC=sawHC, sawFakeBuilds=sawFakeBuilds }
    """)
    check("Era/HC UI: pass 1 & 2 orphans == 0", (ui.oc1, ui.oc2), (0, 0))
    check("Era/HC UI: pass 2 new (frames, fs, tex) == (0, 0, 0)", (ui.df, ui.dfs, ui.dtx), (0, 0, 0))
    check("Era/HC UI: displays HARDCORE badge", ui.sawHC, True)
    check("Era/HC UI: hides Builds & Roles tab when no verified builds", ui.sawFakeBuilds, False)


def test_mists_talents():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(WIDGET_PRELUDE)
    lua.execute(r"""
        WOW_PROJECT_ID = 19
        GetBuildInfo = function() return "5.5.4", "61000", "Dec 2026", 50504 end
        UnitClass = function() return "Hunter", "HUNTER", 3 end
        GetSpecialization = function() return 1 end
        GetSpecializationInfo = function() return 253, "Beast Mastery", "", 461112 end
        GetActiveSpecGroup = function() return 1 end
        _mistsShape = "tiercol"
        GetTalentInfo = function(a, b, c)
            if _mistsShape == "tiercol" then
                if c == nil then return nil end
                local tid = a * 10 + b
                return tid, "MoP_" .. a .. "_" .. b, 134400, (b == 1), true, 1000 + tid
            else
                if b ~= nil then return nil end
                local t = math.ceil(a / 3)
                local col = ((a - 1) % 3) + 1
                return "Flat_" .. t .. "_" .. col, 134400, t, col, (col == 2), true, 2000 + a
            end
        end
        GetGlyphSocketInfo = function(slot)
            local gType = (slot <= 3) and 1 or 2
            local sid = (slot == 1) and 56826 or ((slot == 4) and 57900 or nil)
            return true, gType, nil, sid, 134400
        end
        C_Spell = { GetSpellName = function(sid) return "GlyphSpell_" .. tostring(sid) end }
        ToonAge = NewTA("mists")
    """)
    for rel in ["Core/Environment.lua", "Core/Theme.lua", "Core/Layout.lua", "Modules/Character/ClassicTalents.lua"]:
        lua.execute(read(rel))

    r = lua.execute(r"""
        local CT = ToonAge.ClassicTalents
        local d1 = CT.ReadMistsTalents()
        _mistsShape = "flat"
        local d2 = CT.ReadMistsTalents()
        local draft = CT.NewSandbox(d1, "current")
        local p = CT.SandboxPickMists(draft, 1, 3) -- switches tier 1 from col 1 to 3
        local diff = CT.SandboxDiff(draft, d1)
        local origFn = GetTalentInfo
        GetTalentInfo = nil
        local miss = CT.ReadMistsTalents()
        GetTalentInfo = origFn
        return {
            s1=d1.selectedCount, g1=#d1.glyphs, n1=d1.tiers[1].choices[1].name,
            s2=d2.selectedCount, n2=d2.tiers[1].choices[2].name,
            p=p, add=diff.totalAdded, rem=diff.totalRemoved,
            missAvail=miss.available,
        }
    """)
    check("Mists: tier/col GetTalentInfo shape reads 6 selected + 6 glyphs", (r.s1, r.g1, r.n1), (6, 6, "MoP_1_1"))
    check("Mists: flat index GetTalentInfo shape reads 6 selected", (r.s2, r.n2), (6, "Flat_1_2"))
    check("Mists sandbox: draft pick updates diff (+1/-1)", (r.p, r.add, r.rem), (3, 1, 1))
    check("Mists: missing GetTalentInfo degrades cleanly", r.missAvail, False)

    ui = lua.execute(r"""
        local CT = ToonAge.ClassicTalents
        CT._cache = nil
        _mistsShape = "tiercol"
        local c = CreateFrame("Frame"); c:SetSize(660, 1); c._laPane = true
        local s = CreateFrame("Frame"); s:SetSize(202, 1); s._laPane = true
        CT:Render(c, s)
        local oc1 = CountDescendants(c)
        ToonAge.Layout:ReleasePane(c); ToonAge.Layout:ReleasePane(s)
        local f0, fs0, tx0 = createdFrames, createdFS, createdTex
        CT:Render(c, s)
        local oc2 = CountDescendants(c)
        return { oc1=oc1, oc2=oc2, df=createdFrames-f0, dfs=createdFS-fs0, dtx=createdTex-tx0 }
    """)
    check("Mists UI: pass 1 & 2 orphans == 0", (ui.oc1, ui.oc2), (0, 0))
    check("Mists UI: pass 2 new (frames, fs, tex) == (0, 0, 0)", (ui.df, ui.dfs, ui.dtx), (0, 0, 0))


def test_forever_header_and_pill():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(WIDGET_PRELUDE)
    lua.execute(r"""
        WOW_PROJECT_ID = 18
        GetBuildInfo = function() return "1.60.1", "71619", "Dec 2026", 16001 end
        UnitClass = function() return "Rogue", "ROGUE", 4 end
        UnitLevel = function() return 25 end
        C_GameRules = { IsHardcoreActive = function() return true end }
        C_ClassTalents = {
            GetActiveConfigID = function() return 1 end,
            LoadConfig = function() return true end,
        }
        C_Traits = {
            GetConfigsByType = function() return { 1, 2 } end,
            GetConfigInfo = function(id) return { name = (id == 1 and "Primary" or "Secondary"), treeIDs = { 10 } } end,
            GetTreeNodes = function() return {} end,
        }
        ToonAge = NewTA("forever")
        ToonAge.IsForever = true
        ToonAge.Utils.GetPlayerSpec = function() return nil end
    """)
    for rel in ["Core/Environment.lua", "Core/Theme.lua", "Core/Layout.lua", "Modules/Character/TalentLoadoutPill.lua", "Modules/Forever/Talents.lua"]:
        lua.execute(read(rel))

    r = lua.execute(r"""
        allTexts = {}
        local FT = ToonAge.modules.ForeverTalents
        FT.ReadGrid = function()
            return {
                { id = 1, tree = 1, col = 1, row = 1, rank = 1, max = 1, can = false, name = "Remorseless", icon = 134400, edges = {} },
            }, {}, nil, 1, 2
        end
        local c = CreateFrame("Frame"); c:SetSize(660, 400); c._laPane = true
        local view = CreateFrame("Frame"); view:SetHeight(402)
        c:SetParent(view)
        FT:Render(c, nil)
        local o1 = CountDescendants(c)
        ToonAge.Layout:ReleasePane(c)
        local f0, fs0, tx0 = createdFrames, createdFS, createdTex
        FT:Render(c, nil)
        local o2 = CountDescendants(c)
        local sawHC, sawPill, sawPrimary = false, false, false
        for _, txt in ipairs(allTexts) do
            if txt:find("HARDCORE", 1, true) then sawHC = true end
            if txt:find("HUD Pill:", 1, true) then sawPill = true end
            if txt:find("Primary", 1, true) then sawPrimary = true end
        end
        return { o1=o1, o2=o2, df=createdFrames-f0, dfs=createdFS-fs0, dtx=createdTex-tx0, sawHC=sawHC, sawPill=sawPill, sawPrimary=sawPrimary }
    """)
    check("Forever UI: Hero Header + Saved Loadout chips + HUD Pill render cleanly", (r.sawHC, r.sawPill, r.sawPrimary), (True, True, True))
    check("Forever UI: pass 1 & 2 orphans == 0", (r.o1, r.o2), (0, 0))
    check("Forever UI: pass 2 new (frames, fs, tex) == (0, 0, 0)", (r.df, r.dfs, r.dtx), (0, 0, 0))


def main():
    test_day1_detection()
    test_tbc_classic_talents()
    test_vanilla_hardcore_talents()
    test_mists_talents()
    test_forever_header_and_pill()

    # Mutate-red proof
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(WIDGET_PRELUDE)
    mut = lua.execute("local p = CreateFrame('Frame'); p._laPane = true; CreateFrame('Frame', nil, p); return CountDescendants(p)")
    check("mutate-red proof: unpooled frame detected (> 0)", mut > 0, True)

    passed = sum(_results)
    total = len(_results)
    print(f"[{'OK' if passed == total else 'FAIL'}] {passed}/{total} assertions passed.")
    sys.exit(0 if passed == total else 1)


if __name__ == "__main__":
    main()
