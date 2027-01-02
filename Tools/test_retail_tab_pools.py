#!/usr/bin/env python3
"""W8.3 Retail 8-tab pooling test suite.

Loads the real Core/Environment.lua, Core/Theme.lua, Core/Layout.lua,
Core/UIModern.lua, Modules/Progression/WorldQuests.lua, Modules/Gear/Heirlooms.lua,
and all 8 legacy Retail tabs:
  Character, Guide (QuestTracker), Gear, Talents, Rotation, Delves, Weekly, Pets.

For every tab and key alternate views, runs pass 1 -> ReleasePane -> pass 2
and verifies:
  * CountDescendants(content) == 0 and CountDescendants(side) == 0 on pass 1 & 2
  * pass 2 creates 0 new Frames, 0 new FontStrings, and 0 new Textures
  * mutate-red proof: removing _laKind on a simulated unpooled child fails the check

Usage: python3 Tools/test_retail_tab_pools.py [-v]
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
UnitName = function(u) return u == "target" and "Inspectee" or (u == "pet" and "Cringer" or "Hero") end
GetRealmName = function() return "TestRealm" end
UnitClass = function() return "Hunter", "HUNTER", 3 end
UnitRace = function() return "Dwarf", "Dwarf" end
UnitLevel = function() return 90 end
UnitExists = function(u) return u == "player" or u == "target" or u == "pet" end
UnitIsPlayer = function() return true end
UnitCreatureFamily = function() return "Spirit Beast" end
CanInspect = function() return true end
NotifyInspect = function() end
UnitGUID = function() return "Player-1-001" end
UnitHealthMax = function() return 500000 end
UnitStat = function() return 1000, 1000, 200, 0 end
GetCombatRating = function() return 1500 end
GetCombatRatingBonus = function() return 15.0 end
GetVersatilityBonus = function() return 2.5 end
GetCritChance = function() return 22.5 end
GetHaste = function() return 18.0 end
GetMasteryEffect = function() return 30.0 end
GetAverageItemLevel = function() return 296, 296 end
GetMoney = function() return 123456 end
GetMoneyString = function() return "12g 34s" end
GetNumSpecializations = function() return 3 end
GetSpecialization = function() return 1 end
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
    if id == 253 then return 253, "Beast Mastery", "", 461112, "DAMAGER" end
    if id == 254 then return 254, "Marksmanship", "", 236179, "DAMAGER" end
    if id == 255 then return 255, "Survival", "", 461113, "DAMAGER" end
    return 253, "Beast Mastery", "", 461112, "DAMAGER"
end
GetMaxLevelForPlayerExpansion = function() return 90 end
GetMaxPlayerLevel = function() return 90 end
GetInventoryItemLink = function(_, slot)
    if slot == 4 or slot == 19 then return nil end
    return "item:100" .. tostring(slot) .. ":0:0:0"
end
GetInventoryItemID = function(_, slot)
    if slot == 4 or slot == 19 then return nil end
    return 1000 + slot
end
GetItemInfoInstant = function() return 1001, "Armor", "Mail", "INVTYPE_HEAD", 1234, 4, 3 end
IsInInstance = function() return false, "none" end
GetNumGroupMembers = function() return 1 end
IsInRaid = function() return false end
IsInGroup = function() return false end
InCombatLockdown = function() return false end
GetTime = function() return 100 end
time = function() return 1798300000 end
date = function() return "1200" end
issecretvalue = function() return false end
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
tinsert = table.insert
wipe = function(t) for k in pairs(t) do t[k] = nil end end
strsplit = function(sep, str)
    if not str then return end
    local res = {}
    for part in string.gmatch(str, "([^" .. sep .. "]+)") do
        res[#res + 1] = part
    end
    return unpack(res)
end
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
ChatFontNormal = "ChatFontNormal"
UISpecialFrames = {}
StaticPopupDialogs = {}
Enum = {
    WeeklyRewardChestThresholdType = { Activities = 1, Raid = 3, World = 6 },
}
RAID_CLASS_COLORS = {
    HUNTER = { r = 0.667, g = 0.827, b = 0.447, colorStr = "ffabd473" },
    MAGE   = { r = 0.247, g = 0.780, b = 0.922, colorStr = "ff3fc7eb" },
    ROGUE  = { r = 1.000, g = 0.957, b = 0.408, colorStr = "fffff468" },
}
LOCALIZED_CLASS_NAMES_MALE = {
    HUNTER = "Hunter",
    MAGE   = "Mage",
    ROGUE  = "Rogue",
}
C_SpecializationInfo = {
    GetAllSelectedPvpTalentIDs = function() return { 501, 502, 0 } end,
    GetPvpTalentSlotInfo = function() return { availableTalentIDs = { 501, 502, 503, 504 } } end,
}
GetPvpTalentInfoByID = function(id)
    return id, "PvPTalent_" .. tostring(id), 134400, (id == 501 or id == 502), false, 90000 + id
end
C_Timer = {
    After = function() end,
    NewTicker = function() return { Cancel = function() end } end,
}
C_PvP = { IsWarModeDesired = function() return false end }
C_Map = {
    GetBestMapForUnit = function() return 2393 end,
    GetMapInfo = function() return { name = "Eversong Woods" } end,
}
C_QuestLog = {
    GetTitleForQuestID = function(qid) return "Quest " .. tostring(qid) end,
    IsQuestFlaggedCompleted = function() return false end,
}
C_CurrencyInfo = {
    GetCurrencyInfo = function() return { quantity = 45, maxQuantity = 90 } end,
}
C_Container = {
    GetContainerNumSlots = function() return 0 end,
    GetContainerItemLink = function() return nil end,
}
C_ClassTalents = {
    GetActiveConfigID = function() return 101 end,
    GetLastSelectedSavedConfigID = function() return 201 end,
    GetConfigIDsBySpecID = function() return { 201, 202 } end,
    LoadConfig = function() return true end,
    ImportLoadout = function() return true end,
}
C_Traits = {
    GenerateImportString = function() return "C0PAAAAAAAAAAAAAAAAAAAAAAAMmxwMzwAzMA" end,
    GetConfigInfo = function(id)
        if id == 201 then return { name = "Raid", treeIDs = { 1 } } end
        if id == 202 then return { name = "Delves", treeIDs = { 1 } } end
        return { name = "Active", treeIDs = { 1 } }
    end,
    GetTreeNodes = function() return { 11, 12, 13, 14, 15, 16 } end,
    GetNodeInfo = function(_, nid)
        local map = {
            [11] = { posX = 1000, posY = 1000, activeRank = 1, maxRanks = 1, entryIDs = { 111 }, activeEntry = { entryID = 111 }, visibleEdges = { { targetNode = 12 } } },
            [12] = { posX = 1000, posY = 2000, activeRank = 0, maxRanks = 2, entryIDs = { 112 } },
            [13] = { posX = 5000, posY = 1000, activeRank = 1, maxRanks = 1, entryIDs = { 113, 114 }, activeEntry = { entryID = 113 } },
            [14] = { posX = 3000, posY = 1500, activeRank = 1, maxRanks = 1, subTreeID = 77, entryIDs = { 115 }, activeEntry = { entryID = 115 }, visibleEdges = { { targetNode = 15 } } },
            [15] = { posX = 3000, posY = 2500, activeRank = 1, maxRanks = 1, subTreeID = 77, entryIDs = { 116 }, activeEntry = { entryID = 116 } },
            [16] = { posX = 3500, posY = 1500, activeRank = 0, maxRanks = 1, subTreeID = 78, entryIDs = { 117 } },
        }
        return map[nid]
    end,
    GetEntryInfo = function(_, eid) return { definitionID = eid * 10 } end,
    GetDefinitionInfo = function(did) return { spellID = did } end,
    GetSubTreeInfo = function(_, id)
        if id == 78 then return { name = "Pack Leader" } end
        return { name = "Sentinel" }
    end,
}
C_Spell = {
    GetSpellInfo = function(sid) return { name = "Spell " .. tostring(sid), iconID = 12345 } end,
    GetSpellName = function(sid) return "Spell " .. tostring(sid) end,
}
C_WeeklyRewards = {
    HasAvailableRewards = function() return true end,
    GetActivities = function(t)
        if t == 1 then
            return {
                { id = 1, index = 1, threshold = 1, progress = 1, level = 10, rewards = { { type = 1, itemDBID = "a" } } },
                { id = 2, index = 2, threshold = 4, progress = 2, level = 6 },
            }
        elseif t == 3 then
            return { { id = 3, index = 1, threshold = 2, progress = 0, level = 14 } }
        elseif t == 6 then
            return { { id = 4, index = 1, threshold = 2, progress = 2, level = 8 } }
        end
        return {}
    end,
    GetActivityEncounterInfo = function() return {} end,
    GetExampleRewardItemHyperlinks = function() return nil, nil end,
}
C_TaskQuest = {
    GetQuestsForPlayerByMapID = function()
        return {
            { questId = 9001, x = 0.4, y = 0.5 },
            { questId = 9002, x = 0.6, y = 0.5 },
        }
    end,
    GetQuestInfoByQuestID = function(id) return "World Quest " .. tostring(id) end,
    GetQuestTimeLeftMinutes = function() return 120 end,
}
GetQuestLogRewardMoney = function() return 500000 end
GetNumQuestLogRewardCurrencies = function() return 0 end
GetNumQuestLogRewards = function() return 0 end
C_UnitAuras = {}
C_Heirloom = {
    GetHeirloomItemIDs = function() return {} end,
}

createdFrames = 0
createdFS = 0
createdTex = 0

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
            if key == "GetChildren" then return function(self) return unpack(self._children) end end
            if key == "GetRegions" then return function(self) return unpack(self._regions) end end
            local head = key:sub(1, 3)
            if head == "Set" or head == "Get" or head == "Ena" or head == "Is"
                or head == "Reg" or key == "Hide" or key == "Show" or key == "ClearAllPoints"
                or key == "HookScript" or key == "RefreshUnit" then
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
        self._anchors[#self._anchors + 1] = { point = point, rel = rel, relPoint = relPoint, x = x or 0, y = y or 0 }
    end
    function f:SetAllPoints(rel) self:ClearAllPoints(); self:SetPoint("ALL", rel or self._parent, "ALL", 0, 0) end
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
    function f:SetVertexColor() end
    function f:SetColorTexture() end
    function f:SetTextColor() end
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
    function f:NumLines() return 0 end
    function f:ClearLines() end
    function f:SetOwner() end
    function f:SetHyperlink() end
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
    function f:SetScrollChild(ch) self._scrollChild = ch end
    function f:GetScrollChild() return self._scrollChild end
    function f:SetVerticalScroll() end
    function f:GetVerticalScroll() return 0 end
    function f:GetVerticalScrollRange() return 0 end
    function f:SetFocus() end
    function f:ClearFocus() end
    function f:SetTextInsets() end
    function f:SetAutoFocus() end
    function f:SetMaxLetters() end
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

function CountRegions(frame)
    if not frame or not frame.GetNumRegions then return 0 end
    local n = frame:GetNumRegions() or 0
    for _, child in ipairs({ frame:GetChildren() }) do
        if not child._laKind then
            n = n + CountRegions(child)
        end
    end
    return n
end

ToonAge = {
    version = "2.0.0-dev.1",
    flavor = "retail",
    IsRetail = true,
    modules = {},
    Guides = {
        ["midnight_eversong"] = {
            id = "midnight_eversong", title = "Eversong Woods", expansion = "midnight",
            minLevel = 80, maxLevel = 83,
            steps = { { questID = 101, text = "Talk" }, { questID = 102, text = "Kill" } },
        },
    },
    Data = {
        StatWeights = {
            [253] = {
                pve = { AGI = 1.0, STR = 0, INT = 0, STAMINA = 0.2, CRIT = 1.0, HASTE = 0.9, MASTERY = 0.8, VERS = 0.6 },
                pvp = { AGI = 1.0, STR = 0, INT = 0, STAMINA = 0.2, CRIT = 0.6, HASTE = 0.8, MASTERY = 0.7, VERS = 1.0 },
                primary = "AGI",
            },
            GetPrimary = function() return "AGI" end,
            GetWeights = function(self, id, mode)
                local e = self[id] or self[253]
                return e[mode or "pve"] or e.pve
            end,
            ScoreItem = function() return 100 end,
        },
        Zones = {
            TRACKS = {
                explorer = { ilvlMin = 240, ilvlMax = 263, source = "World quests" },
                adventurer = { ilvlMin = 250, ilvlMax = 272, source = "Heroic dungeons" },
                veteran = { ilvlMin = 263, ilvlMax = 285, source = "LFR & Delves" },
                champion = { ilvlMin = 276, ilvlMax = 298, source = "Normal raid" },
                hero = { ilvlMin = 289, ilvlMax = 311, source = "Heroic raid" },
                myth = { ilvlMin = 302, ilvlMax = 324, source = "Mythic raid" },
            },
        },
        ItemLevels = {
            TRACKS = {
                explorer = { ilvlMin = 240, ilvlMax = 263, source = "World quests" },
                adventurer = { ilvlMin = 250, ilvlMax = 272, source = "Heroic dungeons" },
                veteran = { ilvlMin = 263, ilvlMax = 285, source = "LFR & Delves" },
                champion = { ilvlMin = 276, ilvlMax = 298, source = "Normal raid" },
                hero = { ilvlMin = 289, ilvlMax = 311, source = "Heroic raid" },
                myth = { ilvlMin = 302, ilvlMax = 324, source = "Mythic raid" },
            },
        },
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
                        solo = { name = "BM Solo", desc = "Pack Leader leveling", string = "C0PAAAA", nodes = { 1, 2, 3 } },
                        mplus = { name = "BM M+", desc = "Mythic+ cleave", string = "", nodes = { 1, 2 } },
                        raid = { name = "BM Raid", desc = "ST", string = "C0PBBBB", nodes = { 1 } },
                        delves = { name = "BM Delves", desc = "Solo delves", string = "C0PCCCC", nodes = { 2 } },
                    },
                }
            end,
        },
        Rotations = {
            Get = function()
                return {
                    tip = "Keep Barbed Shot rolling.",
                    priorities = {
                        { priority = 1, name = "Barbed Shot", spellID = 217200, why = "Frenzy" },
                        { priority = 2, name = "Kill Command", spellID = 34026, why = "Core" },
                        { name = "Bestial Wrath", spellID = 19574, isMajorCd = true, why = "Burst" },
                        { name = "Exhilaration", spellID = 109304, isCd = true, tags = { "defensive" }, why = "Heal" },
                    },
                }
            end,
        },
        Pets = {
            ClassPetDB = { HUNTER = {} },
            FamilyDB = {
                ["Spirit Beast"] = { role = "TENACITY", exotic = true, bestFor = "Solo survivability.", shield = true },
                ["Wolf"] = { role = "FEROCITY", lust = true, bestFor = "Group DPS." },
                ["Crab"] = { role = "TENACITY", shield = true, bestFor = "Tanking." },
            },
            GetFamilyInfo = function(self, name) return self.FamilyDB[name] end,
            GetZonePets = function()
                return {
                    { name = "Loque'nahak", family = "Spirit Beast", rarity = "Rare", note = "Rare spawn", prereqs = { "exotic" } },
                    { name = "Frost Wolf", family = "Wolf", rarity = "Common" },
                }
            end,
            GetClassPets = function()
                return { { name = "Felguard", role = "Tank", spec = "Demonology", summonType = "Permanent", desc = "Cleave" } }
            end,
            GetPrereqText = function(_, k) return "Requires " .. tostring(k) end,
        },
    },
    Compat = {
        GetItemInfo = function(link) return "Test Item " .. tostring(link), link, 4, 296, 80, "Armor", "Mail", 1, "INVTYPE_HEAD", 1234, 100 end,
        GetItemInfoInstant = function() return 1001, "Armor", "Mail", "INVTYPE_HEAD", 1234, 4, 3 end,
        GetItemQualityColor = function() return 0.64, 0.21, 0.93 end,
        GetItemStats = function() return { ITEM_MOD_AGILITY_SHORT = 100, ITEM_MOD_CRIT_RATING_SHORT = 50 } end,
        GetSpellInfo = function() return { name = "Spell", iconID = 1234 } end,
    },
    TalentsAPI = {
        GetActiveTalentIDs = function() return { 1, 2 } end,
        GetSpecInfo = function() return { role = "DAMAGER", style = "ranged" } end,
    },
    Utils = {
        IsSecret = function() return false end,
        SafeNum = function(v) return tonumber(v) or 0 end,
        Glyph = function() return "*" end,
        Truncate = function(s, n) return tostring(s or ""):sub(1, n or 20) end,
        GetPlayerName = function() return "Hero" end,
        GetPlayerLevel = function() return 90 end,
        GetPlayerClass = function() return "HUNTER" end,
        GetPlayerClassLocalized = function() return "Hunter" end,
        GetPlayerRace = function() return "Dwarf", "Dwarf" end,
        GetPlayerSpec = function() return 253, "Beast Mastery" end,
        GetSpecLabel = function() return "Beast Mastery" end,
        GetPlayerRole = function() return "DPS" end,
        GetGroupType = function() return "solo" end,
        GetGroupSize = function() return 1 end,
        IsHealer = function() return false end,
        IsTank = function() return false end,
        GetAverageIlvl = function() return 296, 15 end,
        InferRole = function() return "RANGED" end,
        GetCurrentMapID = function() return 2393 end,
        GetItemIlvl = function() return 296 end,
        GetItemQuality = function() return 4 end,
        MarkItemName = function(name) return name end,
        FormatNumber = function(n) return tostring(n or 0) end,
        ReadItemStats = function() return { AGI = 100, STR = 0, INT = 0, STAM = 50, CRIT = 50, HASTE = 40, MASTERY = 30, VERS = 20 } end,
        GetSpellTexture = function() return "Interface\\Icons\\INV_Misc_QuestionMark" end,
    },
    db = {
        disabledTabs = {},
        useUnifiedUI = false,
        modules = {},
        harvest = { captures = {} },
    },
    charDB = {
        pvxMode = "pve",
        weightSource = "built-in",
        gearSets = { Raid = { slots = { [1] = 1001 }, specID = 253 } },
        knownPets = { { name = "Cringer", family = "Spirit Beast" } },
        tasks = { list = { { id = "custom_1", text = "Test task", category = "Custom", reset = "weekly", done = false } } },
    },
    LOG = { OUTPUT = 0, ERROR = 1, WARN = 2, INFO = 3, DEBUG = 4 },
    UI = {
        sidebar = Widget("Frame", "TASidebar"),
        activeTab = "character",
        Refresh = function() end,
    },
}
ToonAge.UI.sidebar:SetSize(210, 500)
function ToonAge:RegisterModule(name, mod) self.modules[name] = mod end
function ToonAge:GetModule(name) return self.modules[name] end
function ToonAge:GetRegisteredModule(name) return self.modules[name] end
function ToonAge:Print() end
function ToonAge:Raw() end
function ToonAge:RegisterEvent() end
"""


def main():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(PRELUDE)
    for rel in [
        "Core/Environment.lua",
        "Core/Theme.lua",
        "Core/Layout.lua",
        "Core/UIModern.lua",
        "Modules/Progression/WorldQuests.lua",
        "Modules/Gear/Heirlooms.lua",
        "Modules/Character/Character.lua",
        "Modules/Navigation/QuestTracker.lua",
        "Modules/Gear/Gear.lua",
        "Modules/Character/TalentLoadoutPill.lua",
        "Modules/Character/Talents.lua",
        "Modules/Character/TalentsPvP.lua",
        "Modules/Combat/Rotation.lua",
        "Modules/Progression/Delves.lua",
        "Modules/Progression/Weekly.lua",
        "Modules/Character/Pets.lua",
    ]:
        lua.execute(read(rel))

    # Stub non-tab collaborators
    lua.execute(r"""
        ToonAge.Data.TalentsPvP = {
            GetForSpec = function() return { heroSpec = "Sentinel" } end,
        }
        ToonAge.Data.PvPMatchups = {
            GetForSpec = function()
                return {
                    favorable = { "MAGE" },
                    unfavorable = { { class = "ROGUE", tip = "Flare stealth openers." } },
                }
            end,
        }
        ToonAge:RegisterModule("CombatState", {
            state = { inCombat = false },
            GetNextAbility = function() return 1, nil end,
            GetNextN = function(_, prios)
                return { { entry = prios[1] }, { entry = prios[2] } }
            end,
        })
        ToonAge:RegisterModule("Retrospective", {
            AnalyzeGuide = function()
                return { title = "Eversong", skipped = { { questID = 501, text = "Missed Q" } } }
            end,
        })
        ToonAge:RegisterModule("DungeonGear", {
            GetFormattedSuggestions = function() return { "Head: upgrade in dungeon" } end,
        })
        ToonAge:RegisterModule("GearSets", { SaveSet = function() end, DeleteSet = function() end, EquipSet = function() end })
        ToonAge.Chromie = {
            Detect = function() return { active = nil, eligible = {} } end,
            Resolve = function() return ToonAge.modules.QuestTracker._forcedChoice or { key = "midnight" } end,
            PillText = function() return "Chromie Time · Legion" end,
            ZonesWeHave = function() return { { key = "midnight", label = "Midnight", count = 1 } } end,
            ShouldShowSkipCard = function() return true end,
            ReadAchievementComplete = function() return true end,
            IsIntroGuide = function() return false end,
            IsTimelineGuide = function() return false end,
        }
        ToonAge.modules.QuestTracker._expansions = {
            { key = "midnight", label = "Midnight" },
            { key = "dragonflight", label = "Dragonflight" },
        }
        ToonAge.modules.QuestTracker._selectedExpansion = "midnight"
        ToonAge.modules.QuestTracker.guideID = "midnight_eversong"
    """)

    def test_tab(label, setup_lua, mod_name):
        res = lua.execute(f"""
            {setup_lua}
            local mod = ToonAge:GetModule("{mod_name}")
            local content = CreateFrame("Frame")
            content:SetSize(660, 1)
            content._laPane = true
            local side = CreateFrame("Frame")
            side:SetSize(202, 1)
            side._laPane = true

            -- Pass 1 (warms pools)
            mod:Render(content, side)
            local oc1, os1 = CountDescendants(content), CountDescendants(side)
            ToonAge.Layout:ReleasePane(content)
            ToonAge.Layout:ReleasePane(side)

            -- Pass 2 (must allocate 0 new widgets)
            local f0, fs0, tx0 = createdFrames, createdFS, createdTex
            mod:Render(content, side)
            local oc2, os2 = CountDescendants(content), CountDescendants(side)
            local df, dfs, dtx = createdFrames - f0, createdFS - fs0, createdTex - tx0

            -- Clean up back to pools for next test
            ToonAge.Layout:ReleasePane(content)
            ToonAge.Layout:ReleasePane(side)
            return {{ oc1=oc1, os1=os1, oc2=oc2, os2=os2, df=df, dfs=dfs, dtx=dtx }}
        """)
        check(f"{label}: pass 1 orphaned descendants (content, side) == (0, 0)", (res.oc1, res.os1), (0, 0))
        check(f"{label}: pass 2 orphaned descendants (content, side) == (0, 0)", (res.oc2, res.os2), (0, 0))
        check(f"{label}: pass 2 new (frames, fontstrings, textures) == (0, 0, 0)", (res.df, res.dfs, res.dtx), (0, 0, 0))

    # All 8 Retail tabs + alternate views
    test_tab("character", "", "Character")
    test_tab("guide (zone cards)", 'ToonAge.modules.QuestTracker._forcedChoice = { key="midnight" }; ToonAge.modules.QuestTracker._selectedExpansion = "midnight"; ToonAge.modules.QuestTracker._showMissedForGuide = "midnight_eversong"', "QuestTracker")
    test_tab("guide (missing timeline)", 'ToonAge.modules.QuestTracker._forcedChoice = { mode="missing", header="Missing" }; ToonAge.modules.QuestTracker._expansionPinned = false; ToonAge.modules.QuestTracker._showMissedForGuide = nil', "QuestTracker")
    test_tab("gear (player)", 'ToonAge.modules.Gear.viewMode = "player"', "Gear")
    test_tab("gear (target)", 'ToonAge.modules.Gear.viewMode = "target"', "Gear")
    test_tab("talents (with string)", 'ToonAge.modules.Talents.viewMode = "builds"; ToonAge.modules.Talents._editingSlots = false; ToonAge.modules.Talents.viewBuildType = "solo"', "Talents")
    test_tab("talents (no string)", 'ToonAge.modules.Talents.viewMode = "builds"; ToonAge.modules.Talents._editingSlots = false; ToonAge.modules.Talents.viewBuildType = "mplus"', "Talents")
    test_tab("talents (customize tiles)", 'ToonAge.modules.Talents.viewMode = "builds"; ToonAge.modules.Talents._editingSlots = true; ToonAge.modules.Talents.viewBuildType = "mplus"', "Talents")
    test_tab("talents (sandbox spec)", 'ToonAge.modules.Talents.viewMode = "sandbox"; ToonAge.modules.Talents._editingSlots = false; ToonAge.modules.Talents.sandboxTree = "spec"', "Talents")
    test_tab("talents (sandbox hero)", 'ToonAge.modules.Talents.viewMode = "sandbox"; ToonAge.modules.Talents._editingSlots = false; ToonAge.modules.Talents.sandboxTree = "hero"', "Talents")
    test_tab("talents (pvp talents)", 'ToonAge.modules.Talents.viewMode = "pvp"; ToonAge.modules.Talents._editingSlots = false; ToonAge.modules.TalentsPvP.activePanel = "pvp"', "Talents")
    test_tab("talents (pvp matchups)", 'ToonAge.modules.Talents.viewMode = "pvp"; ToonAge.modules.Talents._editingSlots = false; ToonAge.modules.TalentsPvP.activePanel = "matchups"', "Talents")
    test_tab("rotation", 'ToonAge.modules.Talents.viewMode = "builds"; ToonAge.modules.Talents._editingSlots = false', "Rotation")
    test_tab("delves (bountiful)", 'GetAverageItemLevel = function() return 296, 296 end', "Delves")
    test_tab("delves (low tier)", 'GetAverageItemLevel = function() return 245, 245 end', "Delves")
    test_tab("weekly (+ WorldQuests sidebar)", "", "Weekly")
    test_tab("pets (active)", 'ToonAge.modules.Pets.view = "active"', "Pets")
    test_tab("pets (zone)", 'ToonAge.modules.Pets.view = "zone"', "Pets")
    test_tab("pets (stable)", 'ToonAge.modules.Pets.view = "stable"', "Pets")
    test_tab("pets (finder)", 'ToonAge.modules.Pets.view = "finder"', "Pets")

    # Gear RenderSidebarDetails repeat-click test (must allocate 0 on 2nd click)
    sd = lua.execute(r"""
        local G = ToonAge:GetModule("Gear")
        local side = CreateFrame("Frame")
        side:SetSize(202, 1)
        side._laPane = true
        G:RenderSidebarDetails(side, 1, "item:1001", "item:2001", 100, 120, false, 0, 1)
        local o1 = CountDescendants(side)
        local f0, fs0, tx0 = createdFrames, createdFS, createdTex
        G:RenderSidebarDetails(side, 1, "item:1001", "item:2001", 100, 120, false, 0, 1)
        local o2 = CountDescendants(side)
        return { o1=o1, o2=o2, df=createdFrames-f0, dfs=createdFS-fs0, dtx=createdTex-tx0 }
    """)
    check("gear sidebar details: pass 1 & 2 orphans == 0", (sd.o1, sd.o2), (0, 0))
    check("gear sidebar details: pass 2 new (frames, fs, tex) == (0, 0, 0)", (sd.df, sd.dfs, sd.dtx), (0, 0, 0))

    # Mutate-red proof: an unpooled child frame without _laKind MUST be caught
    mut = lua.execute(r"""
        local pane = CreateFrame("Frame")
        pane._laPane = true
        local bad = CreateFrame("Frame", nil, pane)
        return CountDescendants(pane)
    """)
    check("mutate-red proof: unpooled frame without _laKind is detected (> 0)", mut > 0, True)

    passed = sum(_results)
    total = len(_results)
    print(f"[{'OK' if passed == total else 'FAIL'}] {passed}/{total} assertions passed.")
    sys.exit(0 if passed == total else 1)


if __name__ == "__main__":
    main()
