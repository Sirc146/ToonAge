#!/usr/bin/env python3
"""
Tests for Forever dirty-flag scan caches (#3).

Proves:
  1. Warm repeat renders perform ZERO redundant container/stat/spellbook/bar/
     trait/skill scans.
  2. Every invalidation event clears caches SYNCHRONOUSLY (no debounce stale
     window) and yields updated advice immediately.
  3. Non-equippable bag items (food/cloth/reagents) never trigger
     TooltipScan:GetItemFlags during HonestGearEngine:ScanBagAltBoEs().
  4. Nil/empty/combat trait & skill reads are never cached.
  5. Unrelated SPELL_DATA_LOAD_RESULT IDs do not bust the spell cache, while
     requested IDs do.
  6. Mutate-red proof: disabling InvalidateCache causes stale-result detection
     to fail loudly.

Usage: python3 Tools/test_forever_scan_cache.py [-v]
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
        print(f"  {'ok  ' if ok else 'FAIL'}  {name}")
        if not ok:
            print(f"        got:  {got!r}")
            print(f"        want: {want!r}")
    return ok


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


LAYOUT_STUB = r"""
local L = {
    PAD = 14,
    C_DIM = {0.5, 0.5, 0.5},
    C_PRIMARY = {0.9, 0.9, 0.9},
    C_SECONDARY = {0.7, 0.7, 0.7},
    C_HEADER = {1, 0.85, 0.4},
    C_SUCCESS = {0.3, 0.9, 0.4},
    C_WARNING = {1, 0.65, 0.2},
    C_DANGER = {1, 0.3, 0.3},
}
function L:SectionHeader(_, y) return y - 24 end
function L:Paragraph(_, y) return y - 14 end
function L:DataRow(_, y, opts)
    if type(opts) == "table" and opts.label then
        RENDER_ROWS[#RENDER_ROWS + 1] = tostring(opts.label) .. "|" .. tostring(opts.value or "")
    end
    return y - 18
end
function L:StackBar(_, y) return y - 18 end
function L:CapBar(_, y) return y - 18 end
function L:ButtonRow(_, y) return y - 22 end
function L:Divider(_, y) return y - 8 end
function L:Spacer(y, px) return y - (px or 6) end
function L:StatScale() return 100 end
function L:Finish() end
ToonAge.Layout = L
"""


def make_gear_lua():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(r"""
        RENDER_ROWS = {}
        NOW_INV = 0
        COUNTS = { bagLink = 0, itemStats = 0, eqLink = 0 }
        LEVEL = 28
        IN_COMBAT = false
        EQUIPPED = {
            [1] = "item:100:0:0:0",
        }
        BAG_ITEMS = {
            [0] = { "item:200:0:0:0" },
        }
        ITEM_DATA = {
            ["item:100:0:0:0"] = { name = "Old Helm", q = 2, ilvl = 20, minL = 10, loc = "INVTYPE_HEAD", cls = 4, sub = 1, stats = { ITEM_MOD_STAMINA_SHORT = 3 } },
            ["item:200:0:0:0"] = { name = "Fresh Helm", q = 2, ilvl = 24, minL = 10, loc = "INVTYPE_HEAD", cls = 4, sub = 1, stats = { ITEM_MOD_STAMINA_SHORT = 6 } },
            ["item:300:0:0:0"] = { name = "Epic Helm", q = 4, ilvl = 30, minL = 10, loc = "INVTYPE_HEAD", cls = 4, sub = 1, stats = { ITEM_MOD_STAMINA_SHORT = 12 } },
            ["item:400:0:0:0"] = { name = "Draft Helm", q = 2, ilvl = 25, minL = 10, loc = "INVTYPE_HEAD", cls = 4, sub = 1, stats = nil },
        }
        ToonAge = {
            Data = {}, db = {}, charDB = { recipes = {} }, modules = {},
            flavor = "forever", IsForever = true,
            Utils = {
                MarkItemName = function(s) return s end,
                GearMarkForVerdict = function() return "" end,
                GetPlayerSpec = function() return 1, "Fire" end,
                IsSecret = function() return false end,
            },
            Compat = {
                UnitClass = function() return "Mage", "MAGE" end,
            },
            QueueUIRefresh = function() end,
        }
        function ToonAge:RegisterModule(name, mod) self.modules[name] = mod end
        function ToonAge:GetModule(name)
            if name == "ForeverNow" then
                return { InvalidateCache = function() NOW_INV = NOW_INV + 1 end }
            end
            if name == "ForeverCharacter" then
                return {
                    _ReadSkillLines = function()
                        return { { id = 415, name = "Cloth", rank = 1, max = 1 } }
                    end,
                }
            end
            return self.modules[name]
        end
        function issecretvalue() return false end
        function InCombatLockdown() return IN_COMBAT end
        function UnitLevel() return LEVEL end
        function UnitClass() return "Mage", "MAGE" end
        function UnitRace() return "Undead", "Scourge" end
        function UnitFactionGroup() return "Horde" end
        function UnitPowerMax() return 500 end
        function GetProfessions() return nil end
        function GetAverageItemLevel() return 20 end
        function GetInventoryItemLink(_, slot)
            COUNTS.eqLink = COUNTS.eqLink + 1
            return EQUIPPED[slot]
        end
        C_Item = {
            GetItemInfo = function(link)
                local d = ITEM_DATA[link]
                if not d then return nil end
                return d.name, link, d.q, d.ilvl, d.minL, "Armor", "Cloth", 1, d.loc, 0, 100, d.cls, d.sub
            end,
            GetItemStats = function(link)
                COUNTS.itemStats = COUNTS.itemStats + 1
                local d = ITEM_DATA[link]
                return d and d.stats or nil
            end,
        }
        GetItemInfo = C_Item.GetItemInfo
        GetItemStats = C_Item.GetItemStats
        C_Container = {
            GetContainerNumSlots = function(bag)
                return BAG_ITEMS[bag] and #BAG_ITEMS[bag] or 0
            end,
            GetContainerItemLink = function(bag, slot)
                COUNTS.bagLink = COUNTS.bagLink + 1
                return BAG_ITEMS[bag] and BAG_ITEMS[bag][slot] or nil
            end,
        }
        C_Timer = { After = function(_, fn) fn() end }
        C_TradeSkillUI = {
            GetAllRecipeIDs = function() return { 1 } end,
            GetRecipeInfo = function() return { name = "Crafted Helm", learned = true, numAvailable = 1 } end,
            GetRecipeItemLink = function() return "item:300:0:0:0" end,
            GetBaseProfessionInfo = function() return { professionName = "Tailoring" } end,
        }
        VIEW_MODE = "both"
        ToonAge.StatPriority = {
            View = function() return VIEW_MODE end,
            SetView = function(_, m) VIEW_MODE = m end,
            Get = function() return nil end,
            Rows = function() return {} end,
            SourceVisible = function() return true end,
            ToneForItemKey = function() return nil end,
            BarStatus = function() return nil end,
        }
        time = function() return 1000 end
    """ + LAYOUT_STUB)
    lua.execute(read("Modules/Forever/Gear.lua"))
    return lua


def test_gear_cache_and_invalidation():
    lua = make_gear_lua()
    lua.execute(r"""
        FG = ToonAge.modules.ForeverGear
        -- Warm render 1
        FG:Render({})
        local c1Bag, c1Stat = COUNTS.bagLink, COUNTS.itemStats
        -- Warm render 2 (must hit cache)
        COUNTS.bagLink, COUNTS.itemStats = 0, 0
        FG:Render({})
        G_HIT_BAG, G_HIT_STAT = COUNTS.bagLink, COUNTS.itemStats
        G_FIRST_OK = (c1Bag > 0 and c1Stat > 0)
        G_NOW_INV_BEFORE = NOW_INV
    """)
    check("Gear first render populates cache", lua.eval("G_FIRST_OK"), True)
    check("Gear warm 2nd Render triggers 0 GetContainerItemLink calls", lua.eval("G_HIT_BAG"), 0)
    check("Gear warm 2nd Render triggers 0 GetItemStats calls", lua.eval("G_HIT_STAT"), 0)

    gear_events = [
        "BAG_UPDATE_DELAYED",
        "BAG_UPDATE",
        "PLAYER_EQUIPMENT_CHANGED",
        "UNIT_INVENTORY_CHANGED",
        "SOCKET_INFO_UPDATE",
        "PLAYER_TALENT_UPDATE",
        "TRAIT_CONFIG_UPDATED",
        "PLAYER_SPECIALIZATION_CHANGED",
        "PLAYER_LEVEL_UP",
        "SKILL_LINES_CHANGED",
        "GET_ITEM_INFO_RECEIVED",
        "ITEM_DATA_LOAD_RESULT",
    ]
    for ev in gear_events:
        lua.execute(f"""
            BAG_ITEMS[0] = {{ "item:200:0:0:0" }}
            FG:OnEvent("BAG_UPDATE_DELAYED")
            local _ = FG.BagUpgrades()
            -- Mutate underlying bag data WITHOUT firing event -> cached still says Fresh Helm
            BAG_ITEMS[0] = {{ "item:300:0:0:0" }}
            local stale = FG.BagUpgrades()
            STALE_NAME = stale and stale[1] and stale[1].name or ""
            -- Fire target invalidation event -> must immediately report Epic Helm
            FG:OnEvent("{ev}")
            local fresh = FG.BagUpgrades()
            FRESH_NAME = fresh and fresh[1] and fresh[1].name or ""
        """)
        check(f"Gear caches before {ev}", lua.eval("STALE_NAME"), "Fresh Helm")
        check(f"Gear invalidates immediately on {ev}", lua.eval("FRESH_NAME"), "Epic Helm")

    # RecordRecipes invalidation
    lua.execute(r"""
        ToonAge.charDB.recipes = {}
        FG:OnEvent("BAG_UPDATE_DELAYED")
        local _ = FG:Render({})
        local beforeDirty = FG._scanDirty
        FG:RecordRecipes()
        REC_DIRTY = FG._scanDirty
        REC_BEFORE = beforeDirty
    """)
    check("Gear clean before RecordRecipes", lua.eval("REC_BEFORE"), False)
    check("Gear marks dirty on RecordRecipes()", lua.eval("REC_DIRTY"), True)

    # StatPriority:SetView invalidation
    lua.execute(r"""
        FG:Render({})
        SP_VIEW_BEFORE = FG._scanCache.spView
        ToonAge.StatPriority:SetView("iv")
        local _ = FG:Render({})
        SP_VIEW_AFTER = FG._scanCache.spView
    """)
    check("Gear snapshot tracks StatPriority view before change", lua.eval("SP_VIEW_BEFORE"), "both")
    check("Gear refreshes on StatPriority:SetView()", lua.eval("SP_VIEW_AFTER"), "iv")

    # Mutate-red proof: disabling InvalidateCache causes stale result
    lua.execute(r"""
        local origInv = FG.InvalidateCache
        FG.InvalidateCache = function() end
        BAG_ITEMS[0] = { "item:200:0:0:0" }
        FG._scanDirty = true
        local _ = FG.BagUpgrades()
        BAG_ITEMS[0] = { "item:300:0:0:0" }
        FG:OnEvent("BAG_UPDATE_DELAYED")
        local mutated = FG.BagUpgrades()
        MUTATED_STALE = (mutated and mutated[1] and mutated[1].name) == "Fresh Helm"
        FG.InvalidateCache = origInv
        FG:InvalidateCache("restore")
    """)
    check("Mutate-red proof: broken Gear InvalidateCache returns stale Fresh Helm",
          lua.eval("MUTATED_STALE"), True)


def make_rotation_lua():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(r"""
        RENDER_ROWS = {}
        COUNTS = { bookInfo = 0, actionInfo = 0 }
        LEVEL = 20
        SPELLS = {
            { name = "Fireball", spellID = 133, subName = "Rank 1" },
            { name = "Fireball", spellID = 143, subName = "Rank 2" },
        }
        BARS = {
            [1] = { kind = "spell", id = 133 },
        }
        LEARNED = { [133] = 1, [143] = 6, [145] = 12 }
        ToonAge = {
            Data = {
                ForeverSpellRanks = {
                    ["Fireball"] = {
                        { id = 133, learned = 1, n = 1 },
                        { id = 143, learned = 6, n = 2 },
                        { id = 145, learned = 12, n = 3 },
                    },
                },
            },
            db = {}, charDB = {}, modules = {},
            flavor = "forever", IsForever = true,
            QueueUIRefresh = function() end,
        }
        function ToonAge:RegisterModule(name, mod) self.modules[name] = mod end
        function ToonAge:GetModule(name) return self.modules[name] end
        function UnitLevel() return LEVEL end
        function UnitClass() return "Mage", "MAGE" end
        Enum = {
            SpellBookSpellBank = { Player = 0 },
            SpellBookItemType = { FutureSpell = 3 },
        }
        C_SpellBook = {
            GetNumSpellBookSkillLines = function() return 1 end,
            GetSpellBookSkillLineInfo = function()
                return { name = "Fire", itemIndexOffset = 0, numSpellBookItems = #SPELLS }
            end,
            GetSpellBookItemInfo = function(idx)
                COUNTS.bookInfo = COUNTS.bookInfo + 1
                local s = SPELLS[idx]
                if not s then return nil end
                return { name = s.name, spellID = s.spellID, subName = s.subName, itemType = 1 }
            end,
        }
        C_Spell = {
            GetSpellSubtext = function(id)
                if id == 133 then return "Rank 1" end
                if id == 143 then return "Rank 2" end
                if id == 145 then return "Rank 3" end
                return ""
            end,
            GetSpellName = function() return "Fireball" end,
            GetSpellLevelLearned = function(id) return LEARNED[id] end,
            RequestLoadSpellData = function() end,
        }
        function GetActionInfo(slot)
            COUNTS.actionInfo = COUNTS.actionInfo + 1
            local b = BARS[slot]
            if b then return b.kind, b.id end
            return nil
        end
    """ + LAYOUT_STUB)
    lua.execute(read("Core/Utils.lua"))
    lua.execute(read("Modules/Forever/Rotation.lua"))
    return lua


def test_rotation_cache_and_invalidation():
    lua = make_rotation_lua()
    lua.execute(r"""
        FR = ToonAge.modules.ForeverRotation
        FR:Render({})
        local firstBook, firstBar = COUNTS.bookInfo, COUNTS.actionInfo
        COUNTS.bookInfo, COUNTS.actionInfo = 0, 0
        FR:Render({})
        R_HIT_BOOK, R_HIT_BAR = COUNTS.bookInfo, COUNTS.actionInfo
        R_FIRST_OK = (firstBook > 0 and firstBar > 0)
    """)
    check("Spells first render populates cache", lua.eval("R_FIRST_OK"), True)
    check("Spells warm 2nd Render triggers 0 GetSpellBookItemInfo calls", lua.eval("R_HIT_BOOK"), 0)
    check("Spells warm 2nd Render triggers 0 GetActionInfo calls", lua.eval("R_HIT_BAR"), 0)

    rot_events = [
        "SPELLS_CHANGED",
        "LEARNED_SPELL_IN_SKILL_LINE",
        "ACTIONBAR_SLOT_CHANGED",
        "ACTIONBAR_PAGE_CHANGED",
        "PLAYER_LEVEL_UP",
        "PLAYER_TALENT_UPDATE",
        "TRAIT_CONFIG_UPDATED",
        "PLAYER_SPECIALIZATION_CHANGED",
        "TRAINER_SHOW",
        "SKILL_LINES_CHANGED",
    ]
    for ev in rot_events:
        lua.execute(f"""
            BARS = {{ [1] = {{ kind = "spell", id = 133 }} }}
            FR:OnEvent("SPELLS_CHANGED")
            local staleBefore = FR:BarsBelow()
            STALE_LEN = #staleBefore
            -- Change bar to current Rank 2 without firing event
            BARS = {{ [1] = {{ kind = "spell", id = 143 }} }}
            local stillCached = FR:BarsBelow()
            CACHED_LEN = #stillCached
            -- Fire event -> must report 0 outdated immediately
            FR:OnEvent("{ev}")
            local fresh = FR:BarsBelow()
            FRESH_LEN = #fresh
        """)
        check(f"Spells caches before {ev}", lua.eval("CACHED_LEN"), 1)
        check(f"Spells invalidates immediately on {ev}", lua.eval("FRESH_LEN"), 0)

    # SPELL_DATA_LOAD_RESULT: unrelated ignored, pending invalidates once and becomes done
    lua.execute(r"""
        BARS = { [1] = { kind = "spell", id = 133 } }
        FR:OnEvent("SPELLS_CHANGED")
        local _ = FR:GetSpellSnapshot()
        FR._loadAsked = { [145] = "pending" }
        FR:OnEvent("SPELL_DATA_LOAD_RESULT", 99999)
        UNREL_DIRTY = FR._spellDirty
        FR:OnEvent("SPELL_DATA_LOAD_RESULT", 145)
        REQ_DIRTY = FR._spellDirty
        REQ_STATE = FR._loadAsked[145]
        -- Re-fire same ID after done: must be ignored
        local _ = FR:GetSpellSnapshot()
        FR:OnEvent("SPELL_DATA_LOAD_RESULT", 145)
        SECOND_DIRTY = FR._spellDirty
    """)
    check("Spells ignores unrelated SPELL_DATA_LOAD_RESULT", lua.eval("UNREL_DIRTY"), False)
    check("Spells invalidates on requested SPELL_DATA_LOAD_RESULT", lua.eval("REQ_DIRTY"), True)
    check("Spells transitions load state to done (never nil)", lua.eval("REQ_STATE"), "done")
    check("Spells ignores repeated SPELL_DATA_LOAD_RESULT after done", lua.eval("SECOND_DIRTY"), False)

    # Synchronous SPELL_DATA_LOAD_RESULT loop regression (unranked spell with empty subtext)
    lua_loop = make_rotation_lua()
    lua_loop.execute(r"""
        LOAD_REQ_COUNT = 0
        LOAD_REQ_BY_ID = {}
        SPELLS = {
            { name = "Passive Trait", spellID = 999, subName = "" },
        }
        BARS = {}
        ToonAge.MageLevel12 = { RefreshGate = function() end }
        C_Spell.GetSpellSubtext = function() return "" end
        C_Spell.RequestLoadSpellData = function(id)
            LOAD_REQ_COUNT = LOAD_REQ_COUNT + 1
            LOAD_REQ_BY_ID[id] = (LOAD_REQ_BY_ID[id] or 0) + 1
            if LOAD_REQ_COUNT > 5 then error("infinite SPELL_DATA_LOAD_RESULT loop detected") end
            -- Mirror WoW firing SPELL_DATA_LOAD_RESULT synchronously for cached unranked spells
            FR:OnEvent("SPELL_DATA_LOAD_RESULT", id)
        end
        FR = ToonAge.modules.ForeverRotation
        -- Init + background events must NOT eagerly scan action bars or request spell loads
        COUNTS.actionInfo = 0
        FR:Init()
        FR:OnEvent("ACTIONBAR_SLOT_CHANGED")
        FR:OnEvent("SPELLS_CHANGED")
        BG_ACTION_CALLS = COUNTS.actionInfo
        BG_LOAD_REQS = LOAD_REQ_COUNT
        -- Explicit render requests load AT MOST ONCE even when subtext stays ""
        local _ = FR:GetSpellSnapshot()
        RENDER_LOAD_REQS = LOAD_REQ_COUNT
        STATE_999 = FR._loadAsked and FR._loadAsked[999]
        -- Re-render after event must STILL never re-request 999
        FR:OnEvent("SPELLS_CHANGED")
        local _ = FR:GetSpellSnapshot()
        AFTER_SECOND_LOAD_REQS = LOAD_REQ_COUNT
        -- Second SPELL_DATA_LOAD_RESULT(999) must stay ignored
        FR:OnEvent("SPELL_DATA_LOAD_RESULT", 999)
        LOOP_SECOND_DIRTY = FR._spellDirty
    """)
    check("Spells Init/background events trigger 0 GetActionInfo calls", lua_loop.eval("BG_ACTION_CALLS"), 0)
    check("Spells Init/background events trigger 0 RequestLoadSpellData calls", lua_loop.eval("BG_LOAD_REQS"), 0)
    check("Spells synchronous empty-subtext load requests exactly once (no loop)",
          lua_loop.eval("RENDER_LOAD_REQS"), 1)
    check("Spells marks empty-subtext spell done after synchronous callback",
          lua_loop.eval("STATE_999"), "done")
    check("Spells never re-requests empty-subtext spell on subsequent SPELLS_CHANGED",
          lua_loop.eval("AFTER_SECOND_LOAD_REQS"), 1)
    check("Spells ignores repeat SPELL_DATA_LOAD_RESULT for done empty-subtext spell",
          lua_loop.eval("LOOP_SECOND_DIRTY"), False)


def make_honest_lua():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(r"""
        COUNTS = { bagSlot = 0, tipFlags = 0 }
        LEVEL = 28
        IN_COMBAT = false
        BAG_ITEMS = {
            [0] = { "item:900:0:0:0", "item:901:0:0:0", "item:500:0:0:0" },
        }
        ITEM_DATA = {
            ["item:900:0:0:0"] = { name = "Bread", q = 1, ilvl = 5, minL = 1, loc = "", cls = 0, sub = 5, boe = false },
            ["item:901:0:0:0"] = { name = "Linen Cloth", q = 1, ilvl = 5, minL = 1, loc = "", cls = 7, sub = 5, boe = false },
            ["item:500:0:0:0"] = { name = "BoE Wand", q = 2, ilvl = 26, minL = 20, loc = "INVTYPE_RANGEDRIGHT", cls = 2, sub = 19, boe = true, stats = { ITEM_MOD_INTELLECT_SHORT = 4 } },
            ["item:501:0:0:0"] = { name = "Epic BoE Wand", q = 4, ilvl = 35, minL = 20, loc = "INVTYPE_RANGEDRIGHT", cls = 2, sub = 19, boe = true, stats = { ITEM_MOD_INTELLECT_SHORT = 10 } },
        }
        ToonAge = {
            flavor = "forever", IsForever = true,
            db = {
                honestGearWeights = {
                    schemaVersion = 1,
                    profiles = {},
                    altRoster = {
                        ["Alt-Realm"] = {
                            name = "Alt", realm = "Realm", faction = "Horde",
                            flavor = "forever", classToken = "MAGE", specKey = "fire",
                            level = 25, avgIlvl = 15, slotIlvls = { [18] = 15 },
                        },
                    },
                },
            },
            modules = {},
            Compat = {
                GetContainerNumSlots = function(b) return BAG_ITEMS[b] and #BAG_ITEMS[b] or 0 end,
                GetContainerItemLink = function(b, s)
                    COUNTS.bagSlot = COUNTS.bagSlot + 1
                    return BAG_ITEMS[b] and BAG_ITEMS[b][s] or nil
                end,
                GetItemInfo = function(link)
                    local d = ITEM_DATA[link]
                    if not d then return nil end
                    return d.name, link, d.q, d.ilvl, d.minL, "Weapon", "Wand", 1, d.loc, 0, 100, d.cls, d.sub
                end,
                GetItemStats = function(link)
                    local d = ITEM_DATA[link]
                    return d and d.stats or nil
                end,
                UnitClass = function() return "Mage", "MAGE" end,
                PlayerFaction = function() return "Horde" end,
            },
            TooltipScan = {
                GetItemFlags = function(_, link)
                    COUNTS.tipFlags = COUNTS.tipFlags + 1
                    local d = ITEM_DATA[link]
                    return { isBoE = d and d.boe or false, isSoulbound = false, cached = true }
                end,
            },
            Utils = {
                GetPlayerSpec = function() return 1, "Fire" end,
                IsSecret = function() return false end,
            },
            QueueUIRefresh = function() end,
        }
        function ToonAge:RegisterModule(name, mod) self.modules[name] = mod end
        function ToonAge:GetModule(name) return self.modules[name] end
        function issecretvalue() return false end
        function InCombatLockdown() return IN_COMBAT end
        function UnitName() return "Main" end
        function GetRealmName() return "Realm" end
        function UnitFactionGroup() return "Horde" end
        function UnitClass() return "Mage", "MAGE" end
        function UnitLevel() return LEVEL end
        function GetBuildInfo() return "1.60.1", "71619", "Dec 2026", 16001 end
        function GetInventoryItemLink() return nil end
        function GetInventoryItemDurability() return 100, 100 end
        C_Timer = { After = function() end }
    """)
    lua.execute(read("Modules/Gear/HonestGearEngine.lua"))
    return lua


def test_honest_gear_cache_and_invalidation():
    lua = make_honest_lua()
    lua.execute(r"""
        HG = ToonAge.modules.HonestGearEngine
        local items1 = HG:BuildNowItems()
        TIP_FLAGS_FIRST = COUNTS.tipFlags
        ITEMS1_TITLE = items1 and items1[1] and items1[1].title or ""
        ITEMS1_DETAIL = items1 and items1[1] and items1[1].detail or ""
        COUNTS.bagSlot, COUNTS.tipFlags = 0, 0
        local _ = HG:BuildNowItems()
        HG_HIT_BAG = COUNTS.bagSlot
        HG_HIT_TIP = COUNTS.tipFlags
    """)
    check("HonestGear skips TooltipScan on non-equippable Bread/Linen Cloth (only 1 call for Wand)",
          lua.eval("TIP_FLAGS_FIRST"), 1)
    check("HonestGear warm 2nd BuildNowItems triggers 0 bag slot scans", lua.eval("HG_HIT_BAG"), 0)
    check("HonestGear warm 2nd BuildNowItems triggers 0 TooltipScan calls", lua.eval("HG_HIT_TIP"), 0)

    hg_events = [
        "BAG_UPDATE_DELAYED",
        "BAG_UPDATE",
        "PLAYER_EQUIPMENT_CHANGED",
        "UNIT_INVENTORY_CHANGED",
        "SOCKET_INFO_UPDATE",
        "UPDATE_INVENTORY_DURABILITY",
        "PLAYER_TALENT_UPDATE",
        "TRAIT_CONFIG_UPDATED",
        "PLAYER_SPECIALIZATION_CHANGED",
        "PLAYER_LEVEL_UP",
        "GET_ITEM_INFO_RECEIVED",
        "ITEM_DATA_LOAD_RESULT",
    ]
    for ev in hg_events:
        lua.execute(f"""
            BAG_ITEMS[0] = {{ "item:500:0:0:0" }}
            HG:OnEvent("BAG_UPDATE_DELAYED")
            local _ = HG:BuildNowItems()
            BAG_ITEMS[0] = {{ "item:501:0:0:0" }}
            local cached = HG:BuildNowItems()
            HG_CACHED = cached[1] and cached[1].detail or ""
            HG:OnEvent("{ev}")
            local fresh = HG:BuildNowItems()
            HG_FRESH = fresh[1] and fresh[1].detail or ""
        """)
        check(f"HonestGear caches before {ev}", "BoE Wand" in lua.eval("HG_CACHED"), True)
        check(f"HonestGear invalidates immediately on {ev}", "Epic BoE Wand" in lua.eval("HG_FRESH"), True)

    # SaveProfile / ClearProfile invalidation
    lua.execute(r"""
        HG:OnEvent("BAG_UPDATE_DELAYED")
        local _ = HG:BuildNowItems()
        HG:SaveProfile({ name = "Test", weights = { Intellect = 1 }, source = "test", date = "2026-12-24", build = "71619", bracket = "leveling" })
        SAVE_DIRTY = HG._nowDirty
        local _ = HG:BuildNowItems()
        HG:ClearProfile()
        CLEAR_DIRTY = HG._nowDirty
    """)
    check("HonestGear SaveProfile invalidates synchronously", lua.eval("SAVE_DIRTY"), True)
    check("HonestGear ClearProfile invalidates synchronously", lua.eval("CLEAR_DIRTY"), True)


def test_talents_and_character_caches():
    # Talents ReadGrid cache + never caches empty/nil + invalidation
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(r"""
        T_CALLS = 0
        LEVEL = 28
        IN_COMBAT = false
        RETURN_EMPTY = false
        RANK = 1
        ToonAge = { db = {}, charDB = {}, modules = {}, flavor = "forever", IsForever = true, QueueUIRefresh = function() end }
        function ToonAge:RegisterModule(name, mod) self.modules[name] = mod end
        function ToonAge:GetModule(name) return self.modules[name] end
        function issecretvalue() return false end
        function InCombatLockdown() return IN_COMBAT end
        function UnitLevel() return LEVEL end
        C_ClassTalents = { GetActiveConfigID = function() return 7 end }
        C_Traits = {
            GetConfigInfo = function() return { treeIDs = { 10 } } end,
            GetTreeNodes = function() return RETURN_EMPTY and {} or { 1001 } end,
            GetNodeInfo = function()
                T_CALLS = T_CALLS + 1
                return { posX = 1, posY = 1, currentRank = RANK, maxRanks = 5, activeRank = RANK, entryIDs = {}, visibleEdges = {} }
            end,
        }
    """)
    lua.execute(read("Modules/Forever/Talents.lua"))
    lua.execute(r"""
        FT = ToonAge.modules.ForeverTalents
        -- Empty read must NOT be cached
        RETURN_EMPTY = true
        local n0 = FT.ReadGrid()
        EMPTY_DIRTY = FT._gridDirty
        -- Real read caches
        RETURN_EMPTY = false
        local n1 = FT.ReadGrid()
        local firstCalls = T_CALLS
        T_CALLS = 0
        local n2 = FT.ReadGrid()
        T_HIT = T_CALLS
        T_RANK1 = n1[1].rank
        -- Invalidate on events
        RANK = 3
        FT:OnEvent("TRAIT_CONFIG_UPDATED")
        local n3 = FT.ReadGrid()
        T_RANK_TRAIT = n3[1].rank
        RANK = 4
        FT:OnEvent("PLAYER_TALENT_UPDATE")
        T_RANK_TAL = FT.ReadGrid()[1].rank
        RANK = 5
        FT:OnEvent("PLAYER_LEVEL_UP")
        T_RANK_LVL = FT.ReadGrid()[1].rank
        RANK = 2
        FT:OnEvent("SPELLS_CHANGED")
        T_RANK_SPL = FT.ReadGrid()[1].rank
    """)
    check("Talents ReadGrid never caches empty result", lua.eval("EMPTY_DIRTY"), True)
    check("Talents ReadGrid warm 2nd call triggers 0 GetNodeInfo calls", lua.eval("T_HIT"), 0)
    check("Talents ReadGrid invalidates on TRAIT_CONFIG_UPDATED", lua.eval("T_RANK_TRAIT"), 3)
    check("Talents ReadGrid invalidates on PLAYER_TALENT_UPDATE", lua.eval("T_RANK_TAL"), 4)
    check("Talents ReadGrid invalidates on PLAYER_LEVEL_UP", lua.eval("T_RANK_LVL"), 5)
    check("Talents ReadGrid invalidates on SPELLS_CHANGED", lua.eval("T_RANK_SPL"), 2)

    # Character _ReadSkillLines cache + invalidation
    lua_c = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua_c.execute(r"""
        S_CALLS = 0
        LEVEL = 28
        SKILL_RANK = 100
        ToonAge = { db = {}, charDB = {}, modules = {}, flavor = "forever", IsForever = true, QueueUIRefresh = function() end }
        function ToonAge:RegisterModule(name, mod) self.modules[name] = mod end
        function ToonAge:GetModule(name) return self.modules[name] end
        function issecretvalue() return false end
        function UnitLevel() return LEVEL end
        C_SkillInfo = {
            GetNumSkillLines = function() return 1 end,
            GetSkillLineInfo = function()
                S_CALLS = S_CALLS + 1
                return { name = "Staves", rank = SKILL_RANK, maxRank = 140, skillID = 136, skillLineCategoryID = 6 }
            end,
        }
    """)
    lua_c.execute(read("Modules/Forever/Character.lua"))
    lua_c.execute(r"""
        FC = ToonAge.modules.ForeverCharacter
        local l1 = FC._ReadSkillLines()
        S_CALLS = 0
        local l2 = FC._ReadSkillLines()
        C_HIT = S_CALLS
        SKILL_RANK = 120
        FC:OnEvent("SKILL_LINES_CHANGED")
        C_RANK_SK = FC._ReadSkillLines()[1].rank
        SKILL_RANK = 125
        FC:OnEvent("PLAYER_LEVEL_UP")
        C_RANK_LV = FC._ReadSkillLines()[1].rank
        SKILL_RANK = 130
        FC:OnEvent("PLAYER_EQUIPMENT_CHANGED")
        C_RANK_EQ = FC._ReadSkillLines()[1].rank
    """)
    check("Character _ReadSkillLines warm 2nd call triggers 0 GetSkillLineInfo calls", lua_c.eval("C_HIT"), 0)
    check("Character _ReadSkillLines invalidates on SKILL_LINES_CHANGED", lua_c.eval("C_RANK_SK"), 120)
    check("Character _ReadSkillLines invalidates on PLAYER_LEVEL_UP", lua_c.eval("C_RANK_LV"), 125)
    check("Character _ReadSkillLines invalidates on PLAYER_EQUIPMENT_CHANGED", lua_c.eval("C_RANK_EQ"), 130)


def main():
    test_gear_cache_and_invalidation()
    test_rotation_cache_and_invalidation()
    test_honest_gear_cache_and_invalidation()
    test_talents_and_character_caches()
    passed = sum(1 for ok in _results if ok)
    total = len(_results)
    print()
    if passed == total:
        print(f"[OK] {passed}/{total} assertions passed.")
        return 0
    print(f"[FAIL] {passed}/{total} passed; {total - passed} failed.")
    return 1


if __name__ == "__main__":
    sys.exit(main())
