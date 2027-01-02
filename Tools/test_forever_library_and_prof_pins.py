#!/usr/bin/env python3
"""Tests for Forever Library Treasures & Per-Profession Pins.

Verifies:
1. M.STUDY_LIBRARIES has zero misclassified book spots (no Orgrimmar stone in Library pin).
2. Data/Forever/LibraryBooks.lua has valid sourced coordinates, faction filtering,
   in-zone + same-continent priority sorting, collected checkoff, and milestone tracking.
3. Data/Forever/ProfessionPins.lua covers all 13 professions for both factions and
   resolves Journeyman / Expert (including secondary books) / Artisan (including quests).
4. Pin tag isolation: pinning a book or profession does not mark IsPinned("library") true.
5. UI rendering: Scrolls renders "Library Treasures" with Pin + Mark collected, and
   ProfessionBoard renders "Profession pins" buttons for learned professions + nearest book.

Usage:  python3 Tools/test_forever_library_and_prof_pins.py [-v]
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
ToonAge = {
    modules = {},
    Data = {},
    flavor = "forever",
    IsForever = true,
    version = "test",
    LOG = { OUTPUT = 0, INFO = 3 },
    db = {},
    charDB = {},
}
function ToonAge:RegisterModule(name, mod) self.modules[name] = mod end
function ToonAge:GetModule(name)
    local m = self.modules[name]
    if not m or m._disabled then return nil end
    return m
end
function ToonAge:GetRegisteredModule(name) return self.modules[name] end
function ToonAge:Print() end
function ToonAge:Raw() end
function ToonAge:RegisterEvent() end
function ToonAge:QueueUIRefresh() end
ToonAge._ApplyBackdrop = function() end
ToonAge.Utils = {
    IsSecret = function() return false end,
    StripMarkup = function(s) return tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end,
    Trim = function(s) return tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "") end,
    Glyph = function() return "-" end,
    SafeNum = function(v, fb) return tonumber(v) or fb end,
    GetPlayerName = function() return "TestMage" end,
    GetPlayerLevel = function() return 22 end,
    GetPlayerClassLocalized = function() return "Mage" end,
    GetPlayerClass = function() return "MAGE" end,
    GetPlayerRace = function() return "Undead", "Scourge" end,
    GetPlayerSpec = function() return 0, "Arcane" end,
    GetSpecLabel = function() return "Arcane" end,
    GetAverageIlvl = function() return 11, 12 end,
    InferRole = function() return "Caster" end,
}

STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
ChatFontNormal = "ChatFontNormal"
UIParent = nil
issecretvalue = function() return false end
UnitClass = function() return "Mage", "MAGE" end
UnitLevel = function() return 22 end
UnitFactionGroup = function() return "Horde", "Horde" end
C_Timer = { After = function() end }
GameTooltip = setmetatable({}, { __index = function() return function() end end })

local function Widget(kind)
    local f = {
        kind = kind, _children = {}, _regions = {}, _shown = true, scripts = {},
        _text = "", _fontSize = 10, _w = 0, _h = 0,
    }
    setmetatable(f, {
        __index = function(_, key)
            if key == "GetChildren" then return function(self) return unpack(self._children) end end
            if key == "GetRegions" then return function(self) return unpack(self._regions) end end
            local head = type(key) == "string" and key:sub(1, 3) or ""
            if head == "Set" or head == "Get" or head == "Ena" or head == "Is"
                or key == "Hide" or key == "Show" or key == "ClearAllPoints" then
                return function() end
            end
            return nil
        end,
    })
    function f:SetParent(p)
        self._parent = p
        if type(p) == "table" and p._children then p._children[#p._children + 1] = self end
    end
    function f:GetParent() return self._parent end
    function f:SetSize(w, h) self._w, self._h = w, h end
    function f:SetWidth(w) self._w = w end
    function f:SetHeight(h) self._h = h end
    function f:GetWidth() return self._w or 0 end
    function f:GetHeight() return self._h or 0 end
    function f:SetText(t) self._text = t or "" end
    function f:GetText() return self._text or "" end
    function f:SetFont(_, sz) if sz then self._fontSize = sz end end
    function f:GetStringWidth() return #self._text * 5 end
    function f:GetStringHeight() return 12 end
    function f:Show() self._shown = true end
    function f:Hide() self._shown = false end
    function f:IsShown() return self._shown end
    function f:SetScript(ev, fn) self.scripts[ev] = fn end
    function f:GetScript(ev) return self.scripts[ev] end
    function f:CreateTexture()
        local t = Widget("Texture"); t._parent = self; self._regions[#self._regions + 1] = t; return t
    end
    function f:CreateFontString()
        local fs = Widget("FontString"); fs._parent = self; self._regions[#self._regions + 1] = fs; return fs
    end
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
    lua.execute(read("Core/Theme.lua"))
    lua.execute(read("Core/Layout.lua"))
    lua.execute(read("Data/Forever/Trainers.lua"))
    lua.execute(read("Data/Forever/LibraryBooks.lua"))
    lua.execute(read("Data/Forever/ProfessionPins.lua"))
    lua.execute(read("Modules/Forever/Pins.lua"))
    lua.execute(read("Modules/Forever/Scrolls.lua"))
    lua.execute(read("Modules/Character/ProfessionBoard.lua"))

    # 1. STUDY_LIBRARIES contains zero misclassified book coordinates
    r1 = lua.eval(r"""
    (function()
        local P = ToonAge:GetModule("ForeverPins")
        return {
            hStudy = #(P.STUDY_LIBRARIES.Horde or {}),
            aStudy = #(P.STUDY_LIBRARIES.Alliance or {}),
            hAll = #(P.AllLibraries("Horde") or {}),
            aAll = #(P.AllLibraries("Alliance") or {}),
            hName = P.AllLibraries("Horde")[1].name,
            aName = P.AllLibraries("Alliance")[1].name,
        }
    end)()
    """)
    check("STUDY_LIBRARIES clears misclassified world book coordinates",
          (r1["hStudy"], r1["aStudy"]), (0, 0))
    check("Built-in libraries are only Owen Thadd (Horde) & Garion Wendell (Alliance)",
          (r1["hAll"], r1["hName"], r1["aAll"], r1["aName"]),
          (1, "Owen Thadd", 1, "Garion Wendell"))

    # 2. LibraryBooks data integrity, sorting, faction filtering, checkoff & pin isolation
    r2 = lua.eval(r"""
    (function()
        local P = ToonAge:GetModule("ForeverPins")
        local books = ToonAge.Data.ForeverLibraryBooks.books
        local bad = 0
        for _, b in ipairs(books) do
            if type(b.key) ~= "string" or type(b.title) ~= "string" or type(b.zone) ~= "string"
                or type(b.x) ~= "number" or type(b.y) ~= "number"
                or type(b.source) ~= "string" or not b.source:match("^https?://") then
                bad = bad + 1
            end
        end

        local Arrow = {
            manualWaypoint = nil,
            MapIDForZone = function(z)
                local ids = {
                    ["Orgrimmar"] = 1454, ["The Barrens"] = 1413, ["Undercity"] = 1458,
                    ["Dustwallow Marsh"] = 1445, ["Hillsbrad Foothills"] = 1424,
                }
                return ids[z] or 1454
            end,
            MapName = function(id) return id == 1454 and "Orgrimmar" or "The Barrens" end,
            SetWaypoint = function(self, mapID, x, y, title)
                self.manualWaypoint = { map = mapID, x = x, y = y, title = title }
            end,
            ClearActiveWaypoint = function(self) self.manualWaypoint = nil end,
        }
        ToonAge:RegisterModule("Arrow", Arrow)
        ToonAge.Compat = {
            PlayerFaction = function() return "Horde" end,
            BestMapForUnit = function() return 1454 end,
        }

        -- Horde in Orgrimmar sees The Lessons of Ta'zo first (current zone)
        local neededH, colH, totH = P.LibraryBookList("Horde", "Orgrimmar", "KAL")
        local firstH = neededH[1] and neededH[1].title
        local hasAllianceOnly = false
        for _, b in ipairs(neededH) do
            if b.key == "antonidas" or b.key == "theocritus" then hasAllianceOnly = true end
        end

        -- Pinning a book isolates tag from "library"
        P:ToggleBookPin(neededH[1])
        local bookPinned = P:IsPinned("book:tazo")
        local libPinnedWhileBook = P:IsPinned("library")

        -- Mark Ta'zo collected -> next book in Kalimdor is Nar'thalas Almanac (Darkshore Lv 14)
        P.SetBookCollected("tazo", true)
        local neededH2, colH2 = P.LibraryBookList("Horde", "Orgrimmar", "KAL")
        local secondH = neededH2[1] and neededH2[1].title

        local ms0Mage = P.NextBookMilestone(0, true)
        local ms1Mage = P.NextBookMilestone(1, true)
        local ms0War  = P.NextBookMilestone(0, false)

        return {
            totalBooks = #books, bad = bad, totH = totH,
            firstH = firstH, hasAllianceOnly = hasAllianceOnly,
            bookPinned = bookPinned, libPinnedWhileBook = libPinnedWhileBook,
            colCount = #colH2, secondH = secondH,
            ms0Mage = ms0Mage and ms0Mage.count,
            ms1Mage = ms1Mage and ms1Mage.count,
            ms0War  = ms0War and ms0War.count,
        }
    end)()
    """)
    check("LibraryBooks has 39 verified sourced books (37 Horde) with 0 malformed rows",
          (r2["totalBooks"], r2["totH"], r2["bad"]), (39, 37, 0))
    check("Horde in Orgrimmar prioritizes The Lessons of Ta'zo and hides Alliance-only books (Elwynn & Ironforge)",
          (r2["firstH"], r2["hasAllianceOnly"]), ("The Lessons of Ta'zo", False))
    check("Book pin tag does not falsely trigger IsPinned('library')",
          (r2["bookPinned"], r2["libPinnedWhileBook"]), (True, False))
    check("Marking Ta'zo collected advances to next low-level Kalimdor book",
          (r2["colCount"], r2["secondH"]), (1, "Nar'thalas Almanac, Vol. 74"))
    check("Milestones show Study (1) for Mage at 0, then 10 for Mage at 1 / non-Mage at 0",
          (r2["ms0Mage"], r2["ms1Mage"], r2["ms0War"]), (1, 10, 10))

    # 3. ProfessionPins coverage & tier resolution
    r3 = lua.eval(r"""
    (function()
        local P = ToonAge:GetModule("ForeverPins")
        local profs = ToonAge.Data.ForeverProfessionPins.professions
        local count = 0
        for _ in pairs(profs) do count = count + 1 end

        local pSkinH, tSkinH = P.NextProfessionPin("Skinning", 225, "Horde", "Orgrimmar", "KAL")
        local pTailH150, tTailH150 = P.NextProfessionPin("Tailoring", 150, "Horde", "Orgrimmar", "KAL")
        local pTailH225, tTailH225 = P.NextProfessionPin("Tailoring", 225, "Horde", "Orgrimmar", "KAL")
        local pFAH150, tFAH150 = P.NextProfessionPin("First Aid", 150, "Horde", "Orgrimmar", "KAL")
        local pFAA150, tFAA150 = P.NextProfessionPin("First Aid", 150, "Alliance", "Ironforge", "EK")
        local pCookH225 = P.NextProfessionPin("Cooking", 225, "Horde", "Orgrimmar", "KAL")
        local pFishA150 = P.NextProfessionPin("Fishing", 150, "Alliance", "Stormwind City", "EK")
        local pCompH = P.NextProfessionPin("Comprehension", 110, "Horde", "Orgrimmar", "KAL")
        local pCompA = P.NextProfessionPin("Comprehension", 110, "Alliance", "Stormwind City", "EK")

        P:ToggleProfessionPin("First Aid", 150)
        local profPinned = P:IsPinned("prof:First Aid")
        local libPinned = P:IsPinned("library")
        P:ToggleProfessionPin("First Aid", 150)
        local clearedAfterToggle = not P:IsPinned("prof:First Aid")

        return {
            count = count,
            skinNpc = pSkinH and pSkinH.npc,
            tail150Npc = pTailH150 and pTailH150.npc, tail150Tier = tTailH150,
            tail225Npc = pTailH225 and pTailH225.npc, tail225Tier = tTailH225,
            faH150Npc = pFAH150 and pFAH150.npc, faH150Tier = tFAH150,
            faA150Npc = pFAA150 and pFAA150.npc,
            cook225Npc = pCookH225 and pCookH225.npc,
            fish150Npc = pFishA150 and pFishA150.npc,
            compHNpc = pCompH and pCompH.npc,
            compANpc = pCompA and pCompA.npc,
            profPinned = profPinned, libPinned = libPinned, cleared = clearedAfterToggle,
        }
    end)()
    """)
    check("ProfessionPins covers all 13 Forever professions", r3["count"], 13)
    check("Horde Skinning -> Thuwd; Tailoring 150 -> Magar (Org), 225 -> Daryl Stack",
          (r3["skinNpc"], r3["tail150Npc"], r3["tail150Tier"], r3["tail225Npc"], r3["tail225Tier"]),
          ("Thuwd", "Magar", "expert", "Daryl Stack", "artisan"))
    check("Secondary Expert books & Artisan quests resolve cleanly",
          (r3["faH150Npc"], r3["faA150Npc"], r3["cook225Npc"], r3["fish150Npc"]),
          ("Balai Lok'Wein", "Deneb Walker", "Dirge Quikcleave", "Old Man Heming"))
    check("Comprehension routes to Owen Thadd (Horde) & Garion Wendell (Alliance)",
          (r3["compHNpc"], r3["compANpc"]), ("Owen Thadd", "Garion Wendell"))
    check("ToggleProfessionPin toggles on/off cleanly without colliding with library tag",
          (r3["profPinned"], r3["libPinned"], r3["cleared"]), (True, False, True))

    # 4. UI Rendering: Scrolls (Library Treasures) + ProfessionBoard (Profession pins)
    r4 = lua.eval(r"""
    (function()
        local function gatherText(root)
            local out = {}
            local function walk(f)
                for _, r in ipairs(f._regions or {}) do
                    if r._text and r._text ~= "" then out[#out + 1] = r._text end
                end
                for _, c in ipairs(f._children or {}) do
                    if c._text and c._text ~= "" then out[#out + 1] = c._text end
                    walk(c)
                end
            end
            walk(root)
            return table.concat(out, "\n")
        end

        C_TradeSkillUI = {
            GetProfessionInfoBySkillLineID = function(id)
                if id == 3012 then return { skillLevel = 42, maxSkillLevel = 115 } end
                return nil
            end,
        }
        local S = ToonAge:GetModule("ForeverScrolls")
        S.ScanBags = function() return {}, 0 end
        local sc = CreateFrame("Frame")
        sc:SetSize(640, 500)
        S:Render(sc, nil)
        local sBlob = gatherText(sc)

        -- Verify live growth refresh when SKILL_LINES_CHANGED fires while Scrolls tab is open
        local refreshedOnSkill = false
        ToonAge.UI = { activeTab = "scrolls", contentChild = sc }
        ToonAge.QueueUIRefresh = function(_, ev)
            if ev == "SKILL_LINES_CHANGED" then refreshedOnSkill = true end
        end
        S:OnEvent("SKILL_LINES_CHANGED")

        ToonAge.ProfessionSkills = {
            Collect = function()
                return {
                    reader = true,
                    cards = {
                        { name = "Skinning", rank = 148, max = 225, secondary = false },
                        { name = "Tailoring", rank = 70, max = 150, secondary = false },
                        { name = "Comprehension", rank = 42, max = 110, secondary = true },
                        { name = "First Aid", rank = 61, max = 150, secondary = true },
                    },
                }
            end,
        }
        local PB = ToonAge:GetModule("ProfessionBoard")
        local pc = CreateFrame("Frame")
        pc:SetSize(640, 500)
        PB:Render(pc, nil)
        local pBlob = gatherText(pc)

        return {
            scrollsHasTreasures = sBlob:find("Library Treasures", 1, true) ~= nil,
            scrollsHasPinBtn    = sBlob:find("Pin treasure", 1, true) ~= nil,
            scrollsHasMarkBtn   = sBlob:find("Mark collected", 1, true) ~= nil,
            scrollsHasNearest   = sBlob:find("Pin nearest book", 1, true) ~= nil,
            scrollsHasCompBar   = sBlob:find("42 / 115", 1, true) ~= nil and sBlob:find("37%", 1, true) ~= nil and sBlob:find("Scaled", 1, true) ~= nil,
            refreshedOnSkill    = refreshedOnSkill,
            profHasHeader       = pBlob:find("Profession pins", 1, true) ~= nil,
            profHasSkinning     = pBlob:find("Skinning · Thuwd", 1, true) ~= nil,
            profHasTailoring    = pBlob:find("Tailoring · Magar", 1, true) ~= nil,
            profHasFirstAid     = pBlob:find("First Aid · Balai Lok'Wein", 1, true) ~= nil,
            profHasBookBtn      = pBlob:find("Library Book ·", 1, true) ~= nil,
        }
    end)()
    """)
    check("Scrolls tab renders Comprehension as a Professions-style bar and refreshes on SKILL_LINES_CHANGED",
          (r4["scrollsHasCompBar"], r4["refreshedOnSkill"]), (True, True))
    check("Scrolls tab renders Library Treasures with Pin treasure, Mark collected & Pin nearest book",
          (r4["scrollsHasTreasures"], r4["scrollsHasPinBtn"], r4["scrollsHasMarkBtn"], r4["scrollsHasNearest"]),
          (True, True, True, True))
    check("ProfessionBoard renders Profession pins strip for learned professions + Library Book",
          (r4["profHasHeader"], r4["profHasSkinning"], r4["profHasTailoring"], r4["profHasFirstAid"], r4["profHasBookBtn"]),
          (True, True, True, True, True))

    passed = sum(1 for x in _results if x)
    total = len(_results)
    print(f"{passed}/{total} passed")
    sys.exit(0 if passed == total else 1)


if __name__ == "__main__":
    main()
