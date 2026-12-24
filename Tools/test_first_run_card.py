#!/usr/bin/env python3
"""
ToonAge -- #4 Inline First-Run Card tests
=========================================
Exercises the real Core/Init.lua, Core/Theme.lua, Core/Layout.lua, and
Modules/Forever/Now.lua under Lua 5.1:

  * Fresh SavedVariables (nil and {}) stamp firstRunCard = { fresh = true, dismissed = false }
  * Reload before dismissing preserves fresh = true, dismissed = false
  * Dismissal persists across reloads and calls UI refresh
  * Existing users (schema 2, schema 1, unstamped schema 0, downgrade 999,
    recovered DB) NEVER see the card
  * Exactly 3 quick-start actions (Scan Character, 1-60 Route, Settings)
    with fallbacks verified
  * Silent coexistence copy hygiene (zero unloaded addon names in copy/tooltips)
  * Pooled rendering: 0 leaked descendants and 0 new frames on pass 2
    (both with card visible and after dismissal)
  * Combat & secret-value safety
  * Mutate-red proof: breaking the fresh-DB guard fails the suite

Usage:  python Tools/test_first_run_card.py [-v]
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
WOW_PROJECT_ID = 18
LE_EXPANSION_LEVEL_CURRENT = 0
GetBuildInfo = function() return "1.60.1", "71619", "Dec 2026", 16001 end
UnitName = function() return "Examplechar" end
GetRealmName = function() return "ForeverRealm" end
UnitClass = function() return "Mage", "MAGE", 8 end
UnitLevel = function() return 1 end
UnitFactionGroup = function() return "Horde", "Horde" end
UnitExists = function() return true end
GetRealZoneText = function() return "Tirisfal Glades" end
GetTime = function() return 100 end
time = function() return 1798156000 end
InCombatLockdown = function() return _inCombat == true end
issecretvalue = function(v) return type(v) == "table" and v._secret == true end
C_AddOns = {
    GetAddOnMetadata = function() return "2.0.0-dev.1" end,
}
tinsert = table.insert
wipe = function(t) for k in pairs(t) do t[k] = nil end end
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
ChatFontNormal = "ChatFontNormal"
UISpecialFrames = {}
StaticPopupDialogs = {}
RAID_CLASS_COLORS = {
    MAGE = { r = 0.247, g = 0.780, b = 0.922 },
}
C_Timer = {
    After = function(_, fn) if fn then fn() end end,
    NewTicker = function() return { Cancel = function() end } end,
}

createdFrames = 0

local function Widget(kind, name, template)
    local f = {
        _kind = kind, _name = name, _template = template,
        _children = {}, _regions = {}, _shown = true, _alpha = 1,
        _width = 0, _height = 0, _text = "", _fontSize = 11,
        _anchors = {}, _scripts = {}, _level = 1,
    }
    local mt = {
        __index = function(_, key)
            if type(key) ~= "string" then return nil end
            if key == "GetChildren" then
                return function(self) return unpack(self._children) end
            end
            if key == "GetRegions" then
                return function(self) return unpack(self._regions) end
            end
            local head = key:sub(1, 3)
            if head == "Set" or head == "Get" or head == "Ena" or head == "Is"
                or head == "Reg" or key == "Hide" or key == "Show" or key == "ClearAllPoints" then
                return function() end
            end
            return nil
        end,
    }
    setmetatable(f, mt)
    function f:SetParent(parent)
        if self._parent and self._parent._children then
            for i = #self._parent._children, 1, -1 do
                if self._parent._children[i] == self then
                    table.remove(self._parent._children, i)
                end
            end
        end
        self._parent = parent
        if type(parent) == "table" and parent._children then
            local seen = false
            for i = 1, #parent._children do
                if parent._children[i] == self then seen = true end
            end
            if not seen then parent._children[#parent._children + 1] = self end
        end
    end
    function f:GetParent() return self._parent end
    function f:ClearAllPoints() self._anchors = {} end
    function f:SetPoint(point, rel, relPoint, x, y)
        self._anchors[#self._anchors + 1] = {
            point = point, rel = rel, relPoint = relPoint, x = x or 0, y = y or 0,
        }
    end
    function f:SetAllPoints(rel)
        self:ClearAllPoints()
        self:SetPoint("ALL", rel or self._parent, "ALL", 0, 0)
    end
    function f:SetSize(w, h) self._width = w; self._height = h end
    function f:SetWidth(w) self._width = w end
    function f:SetHeight(h) self._height = h end
    function f:GetWidth() return self._width or 0 end
    function f:GetHeight() return self._height or 0 end
    function f:SetAlpha(a) self._alpha = a end
    function f:GetAlpha() return self._alpha or 1 end
    function f:Show() self._shown = true end
    function f:Hide() self._shown = false end
    function f:IsShown() return self._shown end
    function f:IsVisible() return self._shown end
    function f:SetFrameLevel(n) self._level = n end
    function f:GetFrameLevel() return self._level or 1 end
    function f:SetBackdrop(bd) self._backdrop = bd end
    function f:SetBackdropColor(r, g, b, a) self._backdropColor = { r, g, b, a } end
    function f:SetBackdropBorderColor(r, g, b, a) self._borderColor = { r, g, b, a } end
    function f:SetTexture(path) self._texture = path end
    function f:GetTexture() return self._texture end
    function f:SetVertexColor(r, g, b, a) self._vertexColor = { r, g, b, a } end
    function f:SetColorTexture(r, g, b, a) self._colorTex = { r, g, b, a } end
    function f:SetTextColor(r, g, b, a) self._textColor = { r, g, b, a } end
    function f:SetFont(_, size) if size then self._fontSize = size end end
    function f:SetText(t) self._text = t or "" end
    function f:GetText() return self._text or "" end
    function f:GetStringWidth()
        local clean = tostring(self._text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        return #clean * ((self._fontSize or 11) * 0.56)
    end
    function f:GetStringHeight() return (self._fontSize or 11) + 4 end
    function f:SetScript(ev, fn) self._scripts[ev] = fn end
    function f:GetScript(ev) return self._scripts[ev] end
    function f:CreateTexture()
        local t = Widget("Texture")
        t._parent = self
        self._regions[#self._regions + 1] = t
        return t
    end
    function f:CreateFontString()
        local fs = Widget("FontString")
        fs._parent = self
        self._regions[#self._regions + 1] = fs
        return fs
    end
    return f
end

function CreateFrame(kind, name, parent, template)
    createdFrames = createdFrames + 1
    local f = Widget(kind, name, template)
    if parent then f:SetParent(parent) end
    if name then _G[name] = f end
    return f
end

UIParent = Widget("Frame", "UIParent")
UIParent:SetSize(1920, 1080)

function CountDescendants(frame)
    if not frame or not frame.GetChildren then return 0 end
    local n = 0
    for _, child in ipairs({ frame:GetChildren() }) do
        if not child._laKind then
            n = n + 1 + CountDescendants(child)
        end
    end
    return n
end

function CollectTextAndButtons(pane)
    local texts, buttons = {}, {}
    local function walk(f)
        if not f or not f._shown then return end
        for _, r in ipairs(f._regions or {}) do
            if r._kind == "FontString" and r._text and r._text ~= "" then
                texts[#texts + 1] = tostring(r._text)
            end
        end
        if f._kind == "Button" and f.lbl and f.lbl._text and f.lbl._text ~= "" then
            buttons[tostring(f.lbl._text)] = f
        end
        for _, ch in ipairs(f._children or {}) do
            walk(ch)
        end
    end
    walk(pane)
    return texts, buttons
end
"""


def boot(db_literal="nil", init_src_override=None):
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(PRELUDE)
    lua.execute(init_src_override if init_src_override is not None else read("Core/Init.lua"))
    lua.execute(r"""
        ToonAge.Utils = {
            IsSecret = function(v) return type(v) == "table" and v._secret == true end,
            Glyph = function() return "*" end,
        }
        ToonAge.flavor = "forever"
        ToonAge.IsForever = true
    """)
    lua.execute(read("Core/Theme.lua"))
    lua.execute(read("Core/Layout.lua"))
    lua.execute(read("Modules/Forever/Now.lua"))
    lua.execute(f"ToonAgeDB = {db_literal}")
    lua.execute(r"""
        _refreshed = 0
        _openedTabs = {}
        _optionsToggled = 0
        _scanStarted = 0
        _routeShown = 0
        ToonAge.UI = {
            Refresh = function() _refreshed = _refreshed + 1 end,
            SetTab = function(_, tabID) _openedTabs[#_openedTabs + 1] = tabID end,
        }
        ToonAge.ToggleOptionsPanel = function() _optionsToggled = _optionsToggled + 1 end
        ToonAge:InitDB()
    """)
    return lua


def render_now(lua):
    return lua.execute(r"""
        local Now = ToonAge:GetModule("ForeverNow")
        local content = CreateFrame("Frame")
        content:SetSize(640, 1)
        content._laPane = true
        local side = CreateFrame("Frame")
        side:SetSize(184, 1)
        Now:Render(content, side)
        local texts, buttons = CollectTextAndButtons(content)
        local hasWelcome, hasFirstRun = false, false
        for _, t in ipairs(texts) do
            if t == "Welcome to ToonAge" then hasWelcome = true end
            if t == "First run" then hasFirstRun = true end
        end
        return {
            hasWelcome = hasWelcome,
            hasFirstRun = hasFirstRun,
            hasScan = buttons["Scan Character"] ~= nil,
            hasRoute = buttons["1-60 Route"] ~= nil,
            hasSettings = buttons["Settings"] ~= nil,
            hasDismiss = buttons["Dismiss"] ~= nil,
            texts = texts,
            buttons = buttons,
            content = content,
            side = side,
            now = Now,
        }
    """)


# 1. Truly fresh SavedVariables (nil)
lua = boot("nil")
check("fresh nil DB stamps firstRunCard.fresh", lua.eval("ToonAgeDB.firstRunCard.fresh"), True)
check("fresh nil DB stamps firstRunCard.dismissed = false", lua.eval("ToonAgeDB.firstRunCard.dismissed"), False)
check("fresh nil DB ShouldShowFirstRunCard() == true", lua.eval('ToonAge:GetModule("ForeverNow"):ShouldShowFirstRunCard()'), True)
r = render_now(lua)
check("fresh nil DB renders Welcome to ToonAge", r.hasWelcome, True)
check("fresh nil DB renders First run badge", r.hasFirstRun, True)
check("fresh nil DB renders Scan Character button", r.hasScan, True)
check("fresh nil DB renders 1-60 Route button", r.hasRoute, True)
check("fresh nil DB renders Settings button", r.hasSettings, True)
check("fresh nil DB renders Dismiss button", r.hasDismiss, True)

# 2. Truly fresh SavedVariables ({})
lua = boot("{}")
check("fresh empty DB stamps firstRunCard.fresh", lua.eval("ToonAgeDB.firstRunCard.fresh"), True)
check("fresh empty DB ShouldShowFirstRunCard() == true", lua.eval('ToonAge:GetModule("ForeverNow"):ShouldShowFirstRunCard()'), True)

# 3. Reload before dismissing preserves card
lua.execute("ToonAge:InitDB()")
check("reload before dismiss keeps fresh = true", lua.eval("ToonAgeDB.firstRunCard.fresh"), True)
check("reload before dismiss keeps dismissed = false", lua.eval("ToonAgeDB.firstRunCard.dismissed"), False)
check("reload before dismiss keeps card visible", lua.eval('ToonAge:GetModule("ForeverNow"):ShouldShowFirstRunCard()'), True)

# 4. Clicking Dismiss persists dismissal and refreshes UI
lua = boot("nil")
r = render_now(lua)
lua.execute(r"""
    local Now = ToonAge:GetModule("ForeverNow")
    local content = CreateFrame("Frame")
    content:SetSize(640, 1)
    content._laPane = true
    local side = CreateFrame("Frame")
    side:SetSize(184, 1)
    Now:Render(content, side)
    local _, buttons = CollectTextAndButtons(content)
    buttons["Dismiss"]._scripts.OnClick(buttons["Dismiss"])
""")
check("Dismiss sets firstRunCard.dismissed = true", lua.eval("ToonAgeDB.firstRunCard.dismissed"), True)
check("Dismiss records dismissedAt timestamp", lua.eval("type(ToonAgeDB.firstRunCard.dismissedAt) == 'number' and ToonAgeDB.firstRunCard.dismissedAt > 0"), True)
check("Dismiss triggers UI refresh", lua.eval("_refreshed"), 1)
check("Dismiss hides card immediately", lua.eval('ToonAge:GetModule("ForeverNow"):ShouldShowFirstRunCard()'), False)
r_after = render_now(lua)
check("Re-render after Dismiss hides Welcome card", r_after.hasWelcome, False)
check("Re-render after Dismiss hides Dismiss button", r_after.hasDismiss, False)
# Simulated /reload
lua.execute("ToonAge:InitDB()")
check("Reload after Dismiss keeps card hidden", lua.eval('ToonAge:GetModule("ForeverNow"):ShouldShowFirstRunCard()'), False)

# 5. Existing users NEVER see the card
for label, db_lit in [
    ("existing schema 2 DB", '{ schemaVersion = 2, logLevel = 2, char = { ["Vespera-"] = { lastTab = "now" } }, harvest = { captures = {} } }'),
    ("existing schema 1 DB", '{ schemaVersion = 1, analytics = true, char = {} }'),
    ("unstamped legacy schema 0 DB", '{ onboardScope = "account", onboardedAccount = true, char = {} }'),
    ("downgrade schema 999 DB", '{ schemaVersion = 999, char = {} }'),
]:
    ex = boot(db_lit)
    check(f"{label} leaves firstRunCard nil", ex.eval("ToonAgeDB.firstRunCard"), None)
    check(f"{label} ShouldShowFirstRunCard() == false", ex.eval('ToonAge:GetModule("ForeverNow"):ShouldShowFirstRunCard()'), False)
    rx = render_now(ex)
    check(f"{label} never renders Welcome card", rx.hasWelcome, False)

# Recovered DB never shows the card
rec = boot("nil")
rec.execute('ToonAgeDB._recovered = { at = 123, data = { schemaVersion = 2 } }')
check("recovered DB ShouldShowFirstRunCard() == false", rec.eval('ToonAge:GetModule("ForeverNow"):ShouldShowFirstRunCard()'), False)
rrec = render_now(rec)
check("recovered DB never renders Welcome card", rrec.hasWelcome, False)

# 6. Exactly 3 quick-start actions + fallbacks
act_lua = boot("nil")
res = act_lua.execute(r"""
    local Now = ToonAge:GetModule("ForeverNow")
    local actions = Now:GetFirstRunActions()
    local ids = {}
    for i, a in ipairs(actions) do ids[i] = a.id end

    -- Fallback when Harvester / LevelingHelper absent
    ToonAge.Harvester = nil
    ToonAge.LevelingHelper = nil
    actions[1].onClick()
    actions[2].onClick()
    actions[3].onClick()
    local tab1, tab2, opt1 = _openedTabs[1], _openedTabs[2], _optionsToggled

    -- Live Harvester + LevelingHelper (< 60)
    ToonAge.Harvester = { StartScan = function() _scanStarted = _scanStarted + 1 end }
    ToonAge.LevelingHelper = { ShowRoute = function() _routeShown = _routeShown + 1 end }
    actions[1].onClick()
    actions[2].onClick()
    local scan1, route1 = _scanStarted, _routeShown

    -- At Lv 60, 1-60 Route falls back to character tab
    UnitLevel = function() return 60 end
    actions[2].onClick()
    local route2, tab3 = _routeShown, _openedTabs[3]

    return {
        count = #actions,
        id1 = ids[1], id2 = ids[2], id3 = ids[3],
        tab1 = tab1, tab2 = tab2, opt1 = opt1,
        scan1 = scan1, route1 = route1,
        route2 = route2, tab3 = tab3,
    }
""")
check("GetFirstRunActions returns exactly 3 actions", res.count, 3)
check("action IDs are harvest, route, settings", (res.id1, res.id2, res.id3), ("harvest", "route", "settings"))
check("Scan Character falls back to harvest tab", res.tab1, "harvest")
check("1-60 Route falls back to character tab when helper absent", res.tab2, "character")
check("Settings action invokes ToggleOptionsPanel", res.opt1, 1)
check("Scan Character calls Harvester:StartScan", res.scan1, 1)
check("1-60 Route calls LevelingHelper:ShowRoute below Lv 60", res.route1, 1)
check("1-60 Route falls back to character tab at Lv 60", (res.route2, res.tab3), (1, "character"))

# 7. Silent coexistence copy hygiene (no unloaded addon names in copy or tooltips)
banned = ("pawn", "zygor", "polestar", "elvui", "melloui", "tomtom", "classcodex", "craftbuddy")
hyg = boot("nil")
all_copy = hyg.execute(r"""
    local Now = ToonAge:GetModule("ForeverNow")
    local parts = {}
    local content = CreateFrame("Frame")
    content:SetSize(640, 1)
    content._laPane = true
    local side = CreateFrame("Frame")
    side:SetSize(184, 1)
    Now:Render(content, side)
    local texts = CollectTextAndButtons(content)
    for _, t in ipairs(texts) do parts[#parts + 1] = t end
    for _, a in ipairs(Now:GetFirstRunActions()) do
        parts[#parts + 1] = a.label or ""
        if a.tooltip then
            for _, ln in ipairs(a.tooltip) do parts[#parts + 1] = ln end
        end
    end
    return table.concat(parts, "\n"):lower()
""")
leaked = [b for b in banned if b in all_copy]
check("no unloaded addon names in first-run card copy or tooltips", leaked, [])

# 8. BuildItems() stays pure (no first-run card injected into BuildItems)
bi_count = boot("nil").eval('#ToonAge:GetModule("ForeverNow"):BuildItems()')
check("BuildItems() excludes first-run card (only Harvest card in bare mock)", bi_count, 1)

# 9. Frame pooling & zero leaks (visible and dismissed)
pool = boot("nil")
pr = pool.execute(r"""
    local Now = ToonAge:GetModule("ForeverNow")
    local content = CreateFrame("Frame")
    content:SetSize(640, 1)
    content._laPane = true
    local side = CreateFrame("Frame")
    side:SetSize(184, 1)

    Now:Render(content, side)
    local orphanVis1 = CountDescendants(content)
    ToonAge.Layout:ReleasePane(content)
    local c1 = createdFrames
    Now:Render(content, side)
    local addedVis2 = createdFrames - c1
    local orphanVis2 = CountDescendants(content)

    Now:DismissFirstRunCard()
    ToonAge.Layout:ReleasePane(content)
    Now:Render(content, side)
    local orphanDis1 = CountDescendants(content)
    ToonAge.Layout:ReleasePane(content)
    local c2 = createdFrames
    Now:Render(content, side)
    local addedDis2 = createdFrames - c2
    local orphanDis2 = CountDescendants(content)

    return {
        orphanVis1 = orphanVis1, addedVis2 = addedVis2, orphanVis2 = orphanVis2,
        orphanDis1 = orphanDis1, addedDis2 = addedDis2, orphanDis2 = orphanDis2,
    }
""")
check("visible card pass 1 has 0 orphaned descendants", pr.orphanVis1, 0)
check("visible card pass 2 allocates 0 new frames and 0 orphans", (pr.addedVis2, pr.orphanVis2), (0, 0))
check("dismissed pass 1 has 0 orphaned descendants", pr.orphanDis1, 0)
check("dismissed pass 2 allocates 0 new frames and 0 orphans", (pr.addedDis2, pr.orphanDis2), (0, 0))

# 10. Combat & secret safety
cs = boot("nil")
ok_combat = cs.execute(r"""
    _inCombat = true
    UnitLevel = function() return { _secret = true } end
    local Now = ToonAge:GetModule("ForeverNow")
    local content = CreateFrame("Frame")
    content:SetSize(640, 1)
    content._laPane = true
    local side = CreateFrame("Frame")
    side:SetSize(184, 1)
    local ok1 = pcall(Now.Render, Now, content, side)
    local actions = Now:GetFirstRunActions()
    local ok2 = pcall(actions[2].onClick)
    local ok3, ret = pcall(Now.DismissFirstRunCard, Now)
    return ok1 and ok2 and ok3 and ret == true and ToonAgeDB.firstRunCard.dismissed == true
""")
check("combat + secret UnitLevel safe for Render, route click, and Dismiss", ok_combat, True)

# 11. Mutate-red proof: breaking the fresh-DB guard MUST flip existing-DB check red
mut_init = read("Core/Init.lua").replace(
    "if fresh then\n        db.schemaVersion = DB_SCHEMA_VERSION\n        db.firstRunCard = { fresh = true, dismissed = false }\n    else",
    "if true then\n        db.schemaVersion = DB_SCHEMA_VERSION\n        db.firstRunCard = { fresh = true, dismissed = false }\n    else",
    1,
)
check("mutate-red patch applied to Init.lua in memory", mut_init != read("Core/Init.lua"), True)
mut = boot('{ schemaVersion = 2, char = { ["Vespera-"] = { lastTab = "now" } } }', init_src_override=mut_init)
check(
    "mutate-red proof: broken fresh guard incorrectly shows card on existing DB",
    mut.eval('ToonAge:GetModule("ForeverNow"):ShouldShowFirstRunCard()'),
    True,
)

passed = sum(_results)
total = len(_results)
print(f"[{'OK' if passed == total else 'FAIL'}] {passed}/{total} assertions passed.")
sys.exit(0 if passed == total else 1)
