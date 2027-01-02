-- ToonAge/Modules/Forever/Gear.lua  (WoW Forever — Mainline API, Vanilla content)
--
-- ══════════════════════════════════════════════════════════════════════════
-- ── WHAT THIS TAB IS (AND ISN'T) ──────────────────────────────────────────
-- ══════════════════════════════════════════════════════════════════════════
--
-- A readout of what you are wearing, nothing more. It lists every equipped
-- slot with the item's name (in its quality colour) and item level, then a
-- combined tally of the stats those items carry, read straight from the client.
--
-- The rows below are a readout. GearAdvice.lua adds a separate suggestion
-- on item tooltips and a small arrow on bags, loot and quest rewards. That
-- suggestion scores each stored Forever guide on its own and does not merge
-- them. The Gear tab still does not replace this readout with one score.
--
-- APIs: C_Item.GetItemInfo / C_Item.GetItemStats (confirmed present in
-- Data/Forever/ApiManifest.lua) with the old globals as a fallback, and
-- GetInventoryItemLink for the equipped slots. Every call goes through Try(),
-- so a slot the client cannot answer is skipped rather than shown as a zero.
-- ══════════════════════════════════════════════════════════════════════════

local TA = ToonAge
local U  = TA.Utils
local L                       -- resolved at render; see M:Render

local M = {}
TA:RegisterModule("ForeverGear", M)

-- ─── READS ─────────────────────────────────────────────────────────────────

--- Call an API that may not exist on this client. nil means "no answer".
local function Try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local res = { pcall(fn, ...) }
    if not res[1] then return nil end
    return select(2, unpack(res))
end

local function Num(v)
    if v == nil then return nil end
    if type(issecretvalue) == "function" then
        local ok, sec = pcall(issecretvalue, v)
        if ok and sec then return nil end
    end
    return tonumber(tostring(v))
end

-- Equipped inventory slots that hold gear, in the order the character sheet
-- reads top-to-bottom. Slot 4 (shirt) and 19 (tabard) are cosmetic and left
-- out; ranged/relic (18) is kept because hunters and casters use it.
local SLOTS = {
    { id = 1,  name = "Head"      },
    { id = 2,  name = "Neck"      },
    { id = 3,  name = "Shoulder"  },
    { id = 15, name = "Back"      },
    { id = 5,  name = "Chest"     },
    { id = 9,  name = "Wrist"     },
    { id = 10, name = "Hands"     },
    { id = 6,  name = "Waist"     },
    { id = 7,  name = "Legs"      },
    { id = 8,  name = "Feet"      },
    { id = 11, name = "Ring 1"    },
    { id = 12, name = "Ring 2"    },
    { id = 13, name = "Trinket 1" },
    { id = 14, name = "Trinket 2" },
    { id = 16, name = "Main Hand" },
    { id = 17, name = "Off Hand"  },
    { id = 18, name = "Ranged"    },
}

-- Item quality colours (Vanilla 0-5: poor/common/uncommon/rare/epic/legendary).
local QUALITY_HEX = {
    [0] = "9d9d9d", [1] = "ffffff", [2] = "1eff00",
    [3] = "0070dd", [4] = "a335ee", [5] = "ff8000",
}

--- name, itemLevel, quality, link for an item link/id, via C_Item then globals.
local itemInfoCache, itemInfoCount = {}, 0
local fullInfoCache, fullInfoCount = {}, 0
local itemStatsCache, itemStatsCount = {}, 0

local function ItemInfo(link)
    if not link then return nil end
    local hit = itemInfoCache[link]
    if hit then return hit[1], hit[2], hit[3] end
    -- C_Item.GetItemInfo is the modern form Forever exposes; the global is the
    -- fallback for any client that still answers it.
    local name, _, quality, ilvl
    if C_Item and C_Item.GetItemInfo then
        local r = { Try(C_Item.GetItemInfo, link) }
        name, quality, ilvl = r[1], r[3], r[4]
    end
    if not name then
        local r = { Try(GetItemInfo, link) }
        name, quality, ilvl = r[1], r[3], r[4]
    end
    local qNum, iNum = Num(quality), Num(ilvl)
    if name then
        if itemInfoCount >= 256 then
            itemInfoCache, itemInfoCount = {}, 0
        end
        itemInfoCache[link] = { name, iNum, qNum }
        itemInfoCount = itemInfoCount + 1
    end
    return name, iNum, qNum
end

--- Item stat table for a link, via C_Item.GetItemStats then the global.
local function ItemStats(link)
    if not link then return nil end
    local hit = itemStatsCache[link]
    if hit ~= nil then
        if hit == false then return nil end
        return hit
    end
    local t
    if C_Item and C_Item.GetItemStats then
        t = Try(C_Item.GetItemStats, link)
    end
    if type(t) ~= "table" then
        t = Try(GetItemStats, link)
    end
    if type(t) == "table" then
        if itemStatsCount >= 256 then
            itemStatsCache, itemStatsCount = {}, 0
        end
        itemStatsCache[link] = t
        itemStatsCount = itemStatsCount + 1
        return t
    end
    return nil
end

-- Human labels for the stat keys C_Item.GetItemStats returns. Only the ones
-- that exist in Vanilla are listed; anything the client returns that isn't here
-- is shown under its raw key rather than hidden, so nothing is silently lost.
local STAT_LABELS = {
    ITEM_MOD_STRENGTH_SHORT          = "Strength",
    ITEM_MOD_AGILITY_SHORT           = "Agility",
    ITEM_MOD_STAMINA_SHORT           = "Stamina",
    ITEM_MOD_INTELLECT_SHORT         = "Intellect",
    ITEM_MOD_SPIRIT_SHORT            = "Spirit",
    ITEM_MOD_ATTACK_POWER_SHORT      = "Attack Power",
    ITEM_MOD_CRIT_RATING_SHORT       = "Critical Strike",
    ITEM_MOD_HIT_RATING_SHORT        = "Hit",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "Defense",
    ITEM_MOD_DODGE_RATING_SHORT      = "Dodge",
    ITEM_MOD_PARRY_RATING_SHORT      = "Parry",
    ITEM_MOD_BLOCK_RATING_SHORT      = "Block",
    ITEM_MOD_BLOCK_VALUE_SHORT       = "Block Value",
    ITEM_MOD_SPELL_POWER_SHORT       = "Spell Power",
    ITEM_MOD_SPELL_HEALING_DONE_SHORT= "Healing Power",
    ITEM_MOD_MANA_REGENERATION_SHORT = "Mana per 5s",
    ITEM_MOD_POWER_REGEN0_SHORT      = "Mana per 5s",
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "Weapon DPS",
    ITEM_MOD_MANA_SHORT              = "Mana",
    ITEM_MOD_HEALTH_SHORT            = "Health",
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "Spell Damage",
    RESISTANCE1_NAME                 = "Holy Resistance",
    RESISTANCE2_NAME                 = "Fire Resistance",
    RESISTANCE3_NAME                 = "Nature Resistance",
    RESISTANCE4_NAME                 = "Frost Resistance",
    RESISTANCE5_NAME                 = "Shadow Resistance",
    RESISTANCE6_NAME                 = "Arcane Resistance",
    ITEM_MOD_HEALTH_REGENERATION_SHORT = "Health per 5s",
    RESISTANCE0_NAME                 = "Armor",
    ITEM_MOD_FIRE_RESISTANCE_SHORT   = "Fire Resistance",
    ITEM_MOD_FROST_RESISTANCE_SHORT  = "Frost Resistance",
    ITEM_MOD_NATURE_RESISTANCE_SHORT = "Nature Resistance",
    ITEM_MOD_SHADOW_RESISTANCE_SHORT = "Shadow Resistance",
    ITEM_MOD_ARCANE_RESISTANCE_SHORT = "Arcane Resistance",
    -- School damage (measured in harvested items 2026-09-30: FIRE_ and
    -- HOLY_DAMAGE_DONE_SHORT showed up raw on the Gear tab).
    ITEM_MOD_FIRE_DAMAGE_DONE_SHORT   = "Fire Damage",
    ITEM_MOD_FROST_DAMAGE_DONE_SHORT  = "Frost Damage",
    ITEM_MOD_NATURE_DAMAGE_DONE_SHORT = "Nature Damage",
    ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = "Shadow Damage",
    ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT = "Arcane Damage",
    ITEM_MOD_HOLY_DAMAGE_DONE_SHORT   = "Holy Damage",
}

--- A readable name for any stat key: the table above, then the client's own
--- localized global of the same name, then the key tidied ("ITEM_MOD_X_Y_SHORT"
--- -> "X Y"). A raw ITEM_MOD_ constant never reaches the screen.
local function StatLabel(key)
    if STAT_LABELS[key] then return STAT_LABELS[key] end
    local g = _G[key]
    if type(g) == "string" and g ~= "" and not g:find("%%") then return g end
    local t = tostring(key):gsub("^ITEM_MOD_", ""):gsub("_SHORT$", ""):gsub("_NAME$", "")
    t = t:gsub("_DONE$", ""):gsub("_", " "):lower():gsub("(%a)(%w*)", function(a, b) return a:upper() .. b end)
    return t
end

-- Weapon DPS: labelled like any other stat, but deliberately kept OUT of the
-- combined totals -- see ScanEquipped.
local DPS_KEY = "ITEM_MOD_DAMAGE_PER_SECOND_SHORT"

-- Order the aggregated stats read sensibly: primaries, then offense, then
-- defense/resist. Keys not listed here fall to the end, alphabetically.
local STAT_ORDER = {
    "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_STAMINA_SHORT",
    "ITEM_MOD_INTELLECT_SHORT", "ITEM_MOD_SPIRIT_SHORT",
    "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_SPELL_POWER_SHORT",
    "ITEM_MOD_SPELL_HEALING_DONE_SHORT", "ITEM_MOD_CRIT_RATING_SHORT",
    "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_MANA_REGENERATION_SHORT",
    "RESISTANCE0_NAME", "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT",
    "ITEM_MOD_DODGE_RATING_SHORT", "ITEM_MOD_PARRY_RATING_SHORT",
    "ITEM_MOD_BLOCK_RATING_SHORT", "ITEM_MOD_BLOCK_VALUE_SHORT",
    "ITEM_MOD_FIRE_RESISTANCE_SHORT", "ITEM_MOD_FROST_RESISTANCE_SHORT",
    "ITEM_MOD_NATURE_RESISTANCE_SHORT", "ITEM_MOD_SHADOW_RESISTANCE_SHORT",
    "ITEM_MOD_ARCANE_RESISTANCE_SHORT",
}

-- ─── GEAR CHECK ──────────────────────────────────────────────────────────
--
-- Facts that point at an action, with no stat weights involved:
--   * WEAPONS: the weapon type in each hand, your skill with it against the
--     cap (C_SkillInfo, measured on Forever 2026-09-29), and whether your
--     race's weapon specialization is active. The racials come from
--     Data/Forever/Racials.lua, read verbatim from this client -- e.g. Human
--     "Sword Specialization: +2% crit while you have a sword or two-handed
--     sword equipped", Dwarf maces +1%, Orc axes +1%.
--   * OLDEST PIECES: equipped items ordered by item level, lowest first.
--   * IN YOUR BAGS: items you can equip right now (level, armour type and
--     weapon skill checked) with a higher item level than what is in that
--     slot, with the exact stat difference. Item level is a fact the client
--     reports; whether the trade is worth it is still yours to judge, which is
--     why the difference is spelled out stat by stat instead of scored.

local WEAPON_CLASS, ARMOR_CLASS = 2, 4

-- Weapon subclass -> skill line (the game's own pairing, unchanged since
-- Vanilla). Mirrors Modules/Forever/Character.lua.
local WEAPON_SKILL = {
    [0] = 44, [1] = 172, [2] = 45, [3] = 46, [4] = 54, [5] = 160, [6] = 229,
    [7] = 43, [8] = 55, [10] = 136, [13] = 473, [15] = 173, [16] = 176,
    [18] = 226, [19] = 228,
}
-- Armour subclass -> proficiency skill line (cloth/leather/mail/plate/shield).
local ARMOR_SKILL = { [1] = 415, [2] = 414, [3] = 413, [4] = 293, [6] = 433 }

-- Words in a racial's tooltip -> the weapon subclasses they name.
local SPEC_WORDS = {
    { "two%-handed sword", { 8 } }, { "sword", { 7, 8 } },
    { "two%-handed mace", { 5 } },  { "mace", { 4, 5 } },
    { "two%-handed ax", { 1 } },    { "ax", { 0, 1 } },
    { "dagger", { 15 } }, { "fist", { 13 } }, { "polearm", { 6 } },
    { "stave", { 10 } }, { "staff", { 10 } }, { "crossbow", { 18 } },
    { "bow", { 2 } }, { "gun", { 3 } }, { "thrown", { 16 } }, { "wand", { 19 } },
}

-- equipLoc -> the inventory slot(s) it goes in.
local EQUIP_SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 },
    INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 },
    INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 },
    INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 },
    INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 },
    INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 },
    INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
local SLOT_NAME = {}
for _, sl in ipairs(SLOTS) do SLOT_NAME[sl.id] = sl.name end

--- Everything the gear check needs about one item.
local function FullInfo(link)
    if not link then return nil end
    local hit = fullInfoCache[link]
    if hit then return hit end
    local r
    if C_Item and C_Item.GetItemInfo then r = { Try(C_Item.GetItemInfo, link) } end
    if not (r and r[1]) then r = { Try(GetItemInfo, link) } end
    if not r[1] then return nil end
    local entry = {
        name = r[1], quality = Num(r[3]), ilvl = Num(r[4]), minLevel = Num(r[5]),
        equipLoc = r[9], classID = Num(r[12]), subclassID = Num(r[13]),
    }
    if fullInfoCount >= 256 then
        fullInfoCache, fullInfoCount = {}, 0
    end
    fullInfoCache[link] = entry
    fullInfoCount = fullInfoCount + 1
    return entry
end

--- skillID -> { rank, max } for every skill line, via the Character module.
local function SkillMap()
    local FC = TA:GetModule("ForeverCharacter")
    local out = {}
    if FC and FC._ReadSkillLines then
        for _, l in ipairs(FC._ReadSkillLines()) do
            if l.id then out[l.id] = { name = l.name, rank = l.rank, max = l.max } end
        end
    end
    return out
end

--- Your race's weapon specializations: { name, crit, subclasses = set }.
local function WeaponSpecs()
    local data = TA.Data and TA.Data.ForeverRacials
    local _, race = Try(UnitRace, "player")
    local faction = Try(UnitFactionGroup, "player")
    local list = data and race and faction and data[race] and data[race][faction]
    local out = {}
    for _, r in ipairs(list or {}) do
        local tip = (r.tooltip or ""):lower()
        if tip:find("equipped", 1, true) and tip:find("critical strike", 1, true) then
            local set, any = {}, false
            local rest = tip:match("while you have (.-) equipped") or tip
            for _, w in ipairs(SPEC_WORDS) do
                if rest:find(w[1]) then
                    for _, sc in ipairs(w[2]) do set[sc] = true; any = true end
                end
            end
            if any then
                out[#out + 1] = { name = r.name, crit = tonumber(tip:match("by (%d+)%%")),
                                  subclasses = set }
            end
        end
    end
    return out
end
M._WeaponSpecs = WeaponSpecs

--- Highest armour subclass you have the skill for (4 plate .. 1 cloth), or nil
--- when no armour skill line could be read (then nothing is filtered).
local function BestArmor(skills)
    for sub = 4, 1, -1 do
        if skills[ARMOR_SKILL[sub]] then return sub end
    end
    return nil
end

--- Can you equip this item now? @return ok, reason
local function CanEquip(info, level, skills)
    if not (info and info.equipLoc and EQUIP_SLOTS[info.equipLoc]) then return false, "not equippable" end
    if info.minLevel and level and info.minLevel > level then
        return false, "requires level " .. info.minLevel
    end
    if info.classID == WEAPON_CLASS then
        local sk = WEAPON_SKILL[info.subclassID or -1]
        if sk and not skills[sk] then return false, "untrained weapon type" end
    elseif info.classID == ARMOR_CLASS then
        local sk = ARMOR_SKILL[info.subclassID or -1]
        if sk and not skills[sk] then return false, "armour type you cannot wear" end
        -- Your best armour type only (2026-10-03): a plate wearer is offered
        -- plate, not every lighter type it can technically wear. "Best" comes
        -- from your skill lines, so a Warrior gets mail until Plate Mail is
        -- trained (Vanilla: level 40) and plate after. Cloaks are cloth for
        -- everyone; rings, necks, trinkets (subclass 0) and shields (6) are
        -- outside the cloth-to-plate ladder.
        local sub = info.subclassID
        if sub and sub >= 1 and sub <= 4 and info.equipLoc ~= "INVTYPE_CLOAK" then
            local best = BestArmor(skills)
            if best and sub < best then return false, "lighter than your best armour type" end
        end
    end
    return true
end

--- "+3 Intellect  -2 Stamina" between two stat tables. nil if identical.
--- Per-stat differences between two stat tables, weapon DPS included.
--- (Until 2026-10-03 DPS was left out, so a Skinning Knife read "same stats"
--- against an empty slot and nothing showed it was 1.5 DPS worse.)
--- @return list { key, d }  sorted gains first; nil when identical
local function StatDeltas(newStats, oldStats)
    local keys, diff = {}, {}
    for k in pairs(newStats or {}) do keys[k] = true end
    for k in pairs(oldStats or {}) do keys[k] = true end
    for k in pairs(keys) do
        local d = (Num((newStats or {})[k]) or 0) - (Num((oldStats or {})[k]) or 0)
        if math.abs(d) > 0.05 then diff[#diff + 1] = { key = k, d = d } end
    end
    if #diff == 0 then return nil end
    table.sort(diff, function(a, b) return a.d > b.d end)
    return diff
end

local function FormatDeltas(diff, ignore)
    if not diff then return nil end
    local parts = {}
    for _, x in ipairs(diff) do
        local fmt = (x.key == DPS_KEY) and "%+.1f %s" or "%+d %s"
        local txt = string.format(fmt, x.d, StatLabel(x.key))
        if ignore and ignore[x.key] then txt = txt .. " (no use without mana)" end
        parts[#parts + 1] = txt
    end
    return table.concat(parts, "  ")
end

local function StatDiff(newStats, oldStats)
    return FormatDeltas(StatDeltas(newStats, oldStats))
end

--- Can this character put a weapon in the off hand? CanDualWield() where the
--- client has it, else the Dual Wield spell (674) via IsPlayerSpell /
--- C_SpellBook.IsSpellKnown. Unknown counts as NO: a false "upgrade" is worse
--- than a missed one. (2026-10-03: a level-8 Warrior was offered a Skinning
--- Knife for the off hand -- Warriors learn Dual Wield at 20.)
local DUAL_WIELD_SPELL = 674
local function CanDualWield()
    local v = Try(_G.CanDualWield)
    if v ~= nil and not (issecretvalue and issecretvalue(v)) then return v == true end
    local known = Try(_G.IsPlayerSpell, DUAL_WIELD_SPELL)
    if known == nil and C_SpellBook and C_SpellBook.IsSpellKnown then
        known = Try(C_SpellBook.IsSpellKnown, DUAL_WIELD_SPELL)
    end
    return known == true
end
M._CanDualWield = CanDualWield

--- The slots an item can really go in for this character right now.
---   * Off hand is closed while a two-hander is equipped: anything there
---     would cost you the two-hander, so it is never an "upgrade over empty".
---   * A weapon (one-hand or off-hand weapon) only goes in the off hand with
---     Dual Wield. Shields and held-in-off-hand items are not weapons.
---   * A one-hander is never offered over an equipped two-hander.
local function SlotsFor(equipLoc, equipped, dualWield)
    local mh = equipped[16] and equipped[16].info
    local twoHanded = mh and mh.equipLoc == "INVTYPE_2HWEAPON"
    local out = {}
    for _, slot in ipairs(EQUIP_SLOTS[equipLoc] or {}) do
        local ok = true
        -- A one-hander is not a like-for-like upgrade over a two-hander: item
        -- level alone can't weigh a dagger against a greatsword.
        if slot == 16 and twoHanded and equipLoc ~= "INVTYPE_2HWEAPON" then ok = false end
        if slot == 17 then
            if twoHanded then ok = false end
            if (equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONOFFHAND") and not dualWield then
                ok = false
            end
        end
        if ok then out[#out + 1] = slot end
    end
    return out
end
M._SlotsFor = SlotsFor

--- Mana-only stats, ignored when this character has no mana pool. Measured,
--- not assumed: UnitPowerMax(player, 0) is a plain number out of combat on
--- Forever (651 on a level-14 Mage, 2026-09-26); 0 means no mana.
local MANA_ONLY = {
    ITEM_MOD_INTELLECT_SHORT = true, ITEM_MOD_MANA_SHORT = true,
    ITEM_MOD_MANA_REGENERATION_SHORT = true, ITEM_MOD_POWER_REGEN0_SHORT = true,
    ITEM_MOD_SPELL_POWER_SHORT = true, ITEM_MOD_SPELL_HEALING_DONE_SHORT = true,
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = true,
    ITEM_MOD_FIRE_DAMAGE_DONE_SHORT = true, ITEM_MOD_FROST_DAMAGE_DONE_SHORT = true,
    ITEM_MOD_NATURE_DAMAGE_DONE_SHORT = true, ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = true,
    ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT = true, ITEM_MOD_HOLY_DAMAGE_DONE_SHORT = true,
}
local NON_MANA_CLASSES = { WARRIOR = true, ROGUE = true }
local function ManaIgnore()
    local maxMana = Try(UnitPowerMax, "player", 0)
    if maxMana ~= nil and not (issecretvalue and issecretvalue(maxMana)) then
        return (tonumber(maxMana) or 0) == 0 and MANA_ONLY or nil
    end
    -- Forever 1.60.1 marks UnitPowerMax secret even out of combat; fall back
    -- to English class token so Warriors/Rogues still ignore caster stats.
    local _, cls = Try(UnitClass, "player")
    return (cls and NON_MANA_CLASSES[cls]) and MANA_ONLY or nil
end

--- Verdict for putting `newStats` in place of `curStats`. No weights: an item
--- is "better" only if it is at least as good on EVERY number the client
--- reports (weapon DPS and armor included) and higher on one; "trade" when it
--- gains some and loses others -- shown with the full difference so you
--- decide; nil when it is worse or the same everywhere. A weapon that loses
--- DPS is never offered: for a weapon slot that number is the point.
local function Judge(newStats, curStats, info, ignore)
    local diff = StatDeltas(newStats, curStats)
    if not diff then return nil end
    local gains, losses = 0, 0
    for _, x in ipairs(diff) do
        if not (ignore and ignore[x.key]) then
            if x.d > 0 then gains = gains + 1 else losses = losses + 1 end
        end
        if x.key == DPS_KEY and x.d < 0 and info.classID == WEAPON_CLASS then return nil end
    end
    if gains == 0 then return nil end
    return { verdict = (losses == 0) and "better" or "trade", text = FormatDeltas(diff, ignore) }
end

M._Judge = Judge
M._ManaIgnore = function() return MANA_ONLY end

--- Everything a verdict depends on that is the same for every item: what you
--- wear, your level and skills, Dual Wield, mana. Built once per scan.
local function JudgeContext()
    local equipped = {}
    for slot = 1, 18 do
        local link = Try(GetInventoryItemLink, "player", slot)
        if link then equipped[slot] = { link = link, info = FullInfo(link) } end
    end
    return {
        equipped = equipped, level = Num(Try(UnitLevel, "player")), skills = SkillMap(),
        dualWield = CanDualWield(), ignore = ManaIgnore(),
    }
end

--- One item against what you wear. Judged on what the client reports, not
--- item level. Each slot it can really go in is compared; the best verdict
--- wins (better > trade-off), ties going to the weaker current piece.
--- @return table|nil { verdict, slot, name, quality, ilvl, curName, curIlvl, diff }
local function EvaluateLink(link, ctx)
    local info = link and FullInfo(link)
    if not (info and CanEquip(info, ctx.level, ctx.skills)) then return nil end
    local newStats = ItemStats(link)
    local best
    for _, slot in ipairs(SlotsFor(info.equipLoc, ctx.equipped, ctx.dualWield)) do
        local cur = ctx.equipped[slot]
        local curIlvl = cur and cur.info and cur.info.ilvl or 0
        local v
        if newStats then
            v = Judge(newStats, cur and ItemStats(cur.link) or {}, info, ctx.ignore)
        elseif info.ilvl and info.ilvl > curIlvl then
            v = { verdict = "unchecked" }      -- stats not cached yet: say so
        end
        if v and v.verdict then
            local rank = (v.verdict == "better" and 3) or (v.verdict == "trade" and 2) or 1
            if not best or rank > best.rank or (rank == best.rank and curIlvl < best.curIlvl) then
                best = { rank = rank, v = v, slot = slot, cur = cur, curIlvl = curIlvl }
            end
        end
    end
    if not best then return nil end
    -- If every visible Forever guide agrees this "trade-off" is actually a
    -- downgrade (e.g. -20% Icy Veins and -23% Wowhead), suppress it so the
    -- Gear tab never recommends an item its own tooltip flags as a downgrade.
    if best.v.verdict == "trade" and TA.GearAdvice and type(TA.GearAdvice.IsDowngrade) == "function" then
        local okD, isDown = pcall(TA.GearAdvice.IsDowngrade, TA.GearAdvice, link)
        if okD and isDown == true then return nil end
    end
    return {
        slot = SLOT_NAME[best.slot] or tostring(best.slot), name = info.name,
        quality = info.quality, ilvl = info.ilvl or 0,
        curName = best.cur and best.cur.info and best.cur.info.name, curIlvl = best.curIlvl,
        verdict = best.v.verdict, diff = best.v.text,
    }
end

--- Public: the same verdict for any item link -- the vendor flags and the
--- session check use this, so every place ToonAge calls something an
--- upgrade agrees.
function M:EvaluateItem(link, ctx)
    return EvaluateLink(link, ctx or JudgeContext())
end
M.JudgeContext = JudgeContext

local VERDICT_ORDER = { better = 1, trade = 2, unchecked = 3 }

local GetScanSnapshot

--- Equippable bag items that beat what you wear on the client's own numbers.
local function BagUpgrades(ctxOverride)
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemLink) then
        return nil
    end
    local ctx = ctxOverride or JudgeContext()
    local out = {}
    for bag = 0, 4 do
        local n = Num(Try(C_Container.GetContainerNumSlots, bag)) or 0
        for i = 1, n do
            local link = Try(C_Container.GetContainerItemLink, bag, i)
            local r = link and EvaluateLink(link, ctx)
            if r then out[#out + 1] = r end
        end
    end
    table.sort(out, function(a, b)
        if VERDICT_ORDER[a.verdict] ~= VERDICT_ORDER[b.verdict] then
            return VERDICT_ORDER[a.verdict] < VERDICT_ORDER[b.verdict]
        end
        return (a.name or "") < (b.name or "")
    end)
    return out
end
M.BagUpgrades = function()
    local snap = GetScanSnapshot and GetScanSnapshot() or nil
    if snap then return snap.bagUpgrades end
    return BagUpgrades()
end

local function Colored(name, quality)
    if not name then return "|cFF6E6A62loading...|r" end
    return "|cFF" .. (QUALITY_HEX[quality or 1] or "ffffff") .. name .. "|r"
end

local function RenderGearCheck(content, y, rows, snap)
    local ctx = snap and snap.ctx
    local skills = (ctx and ctx.skills) or SkillMap()
    y = L:SectionHeader(content, y, "Gear Check",
        "What your gear says right now. Facts only: item levels, skills and racials the client reports.")

    -- Weapons: type, skill against cap, racial specialization.
    local specs = (snap and snap.specs) or WeaponSpecs()
    local anyWeapon = false
    for _, hand in ipairs({ { 16, "Main Hand" }, { 17, "Off Hand" }, { 18, "Ranged" } }) do
        local eq = ctx and ctx.equipped and ctx.equipped[hand[1]]
        local info = eq and eq.info or (not ctx and FullInfo(Try(GetInventoryItemLink, "player", hand[1])) or nil)
        if info and info.classID == WEAPON_CLASS then
            anyWeapon = true
            local sk = skills[WEAPON_SKILL[info.subclassID or -1] or -1]
            local notes = {}
            if sk and sk.rank and sk.max then
                notes[#notes + 1] = string.format("%s skill %d / %d", sk.name, sk.rank, sk.max)
            end
            local status = "neutral"
            for _, sp in ipairs(specs) do
                if sp.subclasses[info.subclassID or -1] then
                    notes[#notes + 1] = string.format("%s active%s", sp.name,
                        sp.crit and string.format(" (+%d%% crit)", sp.crit) or "")
                    status = "good"
                end
            end
            if sk and sk.max and sk.rank and (sk.max - sk.rank) >= 10 then status = "warn" end
            y = L:DataRow(content, y, {
                label = hand[2], value = Colored(info.name, info.quality),
                note = table.concat(notes, "  ·  "), status = status,
                noteColor = (status == "warn") and "warn" or nil,
            })
        end
    end
    -- A racial specialization you are NOT using is worth one line.
    for _, sp in ipairs(specs) do
        local using = false
        for _, slot in ipairs({ 16, 17, 18 }) do
            local eq = ctx and ctx.equipped and ctx.equipped[slot]
            local info = eq and eq.info or (not ctx and FullInfo(Try(GetInventoryItemLink, "player", slot)) or nil)
            if info and info.classID == WEAPON_CLASS and sp.subclasses[info.subclassID or -1] then using = true end
        end
        if not using then
            y = L:Paragraph(content, y, string.format("Your %s%s is not active with the weapons you hold.",
                sp.name, sp.crit and string.format(" (+%d%% crit)", sp.crit) or ""), { color = L.C_DIM })
        end
    end
    if not anyWeapon then
        y = L:Paragraph(content, y, "No weapon equipped.", { color = L.C_WARNING })
    end

    -- Oldest pieces: lowest item level first.
    local worn = {}
    for _, r in ipairs(rows) do
        if not r.empty and r.ilvl and r.ilvl > 0 then worn[#worn + 1] = r end
    end
    table.sort(worn, function(a, b) return a.ilvl < b.ilvl end)
    if #worn > 0 then
        local parts = {}
        for i = 1, math.min(3, #worn) do
            parts[#parts + 1] = string.format("%s (%s, ilvl %d)", worn[i].name or "?", worn[i].slot, worn[i].ilvl)
        end
        y = L:DataRow(content, y, {
            label = "Oldest pieces", value = string.format("ilvl %d", worn[1].ilvl),
            note = table.concat(parts, "  ·  "), status = "dim",
        })
    end

    -- Bag items, judged on the client's own numbers (see Judge).
    local ups = (snap and snap.bagUpgrades) or (not snap and BagUpgrades(ctx) or nil)
    if ups and #ups > 0 then
        local HEAD = {
            better    = { "Better on every number the client reports:", L.C_SUCCESS, "good" },
            trade     = { "Trade-offs -- gains some, loses some; your call:", L.C_WARNING, "warn" },
            unchecked = { "Not checked yet -- stats still loading:", L.C_DIM, "dim" },
        }
        local last
        for _, u in ipairs(ups) do
            if u.verdict ~= last then
                last = u.verdict
                local h = HEAD[u.verdict]
                y = L:Paragraph(content, y, "In your bags -- " .. h[1], { color = h[2] })
            end
            y = L:DataRow(content, y, {
                label = u.slot,
                value = string.format("%s  (ilvl %d vs %d)",
                    U.MarkItemName(Colored(u.name, u.quality),
                        (u.verdict == "better") and "upgrade" or "sidegrade", true),
                    u.ilvl, u.curIlvl or 0),
                note = (u.curName and ("vs " .. u.curName .. ": ") or "empty slot: ")
                    .. (u.diff or "stats not loaded"),
                status = HEAD[u.verdict][3],
            })
        end
    elseif ups then
        y = L:Paragraph(content, y, "Nothing in your bags beats what you wear on the numbers the "
            .. "client reports (weapon DPS, armor, stats).", { color = L.C_DIM })
    end
    return y
end

-- ─── SECTIONS ────────────────────────────────────────────────────────────

--- Scan equipped slots once, returning per-slot rows and the summed stat table.
--- Equip / Use / proc text for one item, or nil.
---
--- GetItemStats returns numeric stats only. "Equip: Increases damage and
--- healing done by magical spells and effects by up to 1." lives in the
--- tooltip and nowhere else, so it is read from a hidden tooltip through
--- Core/TooltipScan.lua -- the same scanner the TBC build uses, matched against
--- Blizzard's own localised trigger strings rather than English text.
---
--- DISPLAY ONLY. These lines are never added to the totals: modern clients
--- fold some of them into ITEM_MOD_SPELL_POWER already, so counting the text
--- as well would count the same point twice.
-- Scanned once per item link, then remembered.
--
-- A scan calls SetHyperlink, and an item the client has not cached yet answers
-- with a stub AND fires GET_ITEM_INFO_RECEIVED when the real data lands. That
-- event queues a UI refresh, the refresh re-renders this tab, the render scans
-- again -- a slow loop that also kept yanking the view back to the top. Caching
-- by link breaks it: each item is scanned once per session.
--
-- Only a CACHED result is stored. An uncached item is left out so it is picked
-- up on the next render, once its data has actually arrived.
local effectCache = {}

local function EffectLines(link)
    if not link then return nil end
    local hit = effectCache[link]
    if hit ~= nil then
        if hit == false then return nil end
        return hit
    end

    local TS = TA.TooltipScan
    if not (TS and TS.GetItemFlags) then return nil end
    local ok, flags = pcall(TS.GetItemFlags, TS, link)
    if not ok or type(flags) ~= "table" then return nil end
    if not flags.cached then return nil end        -- try again once it loads

    if type(flags.effectLines) ~= "table" or #flags.effectLines == 0 then
        effectCache[link] = false
        return nil
    end
    effectCache[link] = flags.effectLines
    return flags.effectLines
end

--- One pass over the equipped slots.
--- @return table rows, table totals, table contributions, number equipped, number empty, number avgIlvl
local function ScanEquipped()
    local rows, totals, contrib = {}, {}, {}
    local equippedCount, emptyCount = 0, 0
    local ilvlSum, ilvlCount = 0, 0

    for _, slot in ipairs(SLOTS) do
        local link = Try(GetInventoryItemLink, "player", slot.id)
        if link then
            equippedCount = equippedCount + 1
            local name, ilvl, quality = ItemInfo(link)
            local row = {
                slot = slot.name, link = link, name = name, ilvl = ilvl,
                quality = quality, stats = {},
            }
            rows[#rows + 1] = row

            if ilvl and ilvl > 0 then
                ilvlSum   = ilvlSum + ilvl
                ilvlCount = ilvlCount + 1
            end

            local stats = ItemStats(link)
            if stats then
                for k, v in pairs(stats) do
                    local n = Num(v)
                    if n then
                        if k == DPS_KEY then
                            row.dps = n
                        else
                            totals[k] = (totals[k] or 0) + n
                            -- Which slot gave you this stat, kept for the
                            -- segmented bars. The total is the sum of exactly
                            -- these numbers, so the breakdown can never
                            -- disagree with the figure beside it.
                            contrib[k] = contrib[k] or {}
                            contrib[k][#contrib[k] + 1] = { label = slot.name, value = n }
                            row.stats[#row.stats + 1] = { key = k, value = n }
                        end
                    end
                end
            end

            row.effects = EffectLines(link)

            -- Read order from pairs() is arbitrary; sort so the same item always
            -- lists its stats the same way.
            table.sort(row.stats, function(a, b)
                return StatLabel(a.key) < StatLabel(b.key)
            end)
        else
            emptyCount = emptyCount + 1
            rows[#rows + 1] = { slot = slot.name, empty = true }
        end
    end

    for _, list in pairs(contrib) do
        table.sort(list, function(a, b) return a.value > b.value end)
    end

    local avg = (ilvlCount > 0) and (ilvlSum / ilvlCount) or nil
    return rows, totals, contrib, equippedCount, emptyCount, avg
end

local function RenderHeadline(content, y, rows, equippedCount, emptyCount, avgIlvl)
    y = L:SectionHeader(content, y, "Equipped Gear")

    -- Averaged over FILLED slots, not all of them.
    --
    -- GetAverageItemLevel counts an empty slot as zero, so a level 14 wearing
    -- nine items of level 10-15 was shown "6". That number is not wrong about
    -- its own arithmetic and is useless as a description of your gear. The
    -- client's figure is kept beside it, because that is what every other addon
    -- and Blizzard's own sheet will say.
    if avgIlvl then
        local blizz = Num(Try(GetAverageItemLevel))
        y = L:DataRow(content, y, {
            label = "Average item level",
            value = string.format("%.1f", avgIlvl),
            bold  = true,
            note  = blizz and string.format(
                "across %d equipped item%s; the client reports %d, counting empty slots as zero",
                equippedCount, equippedCount == 1 and "" or "s", math.floor(blizz)) or nil,
        })
    end

    y = L:DataRow(content, y, {
        label = "Slots filled",
        value = string.format("%d / %d", equippedCount, equippedCount + emptyCount),
    })

    -- Empty slots as ONE line instead of eight rows saying "empty". Eight
    -- repetitions of the same word was the loudest thing on this tab and the
    -- least informative; the list is the same information in a tenth the space.
    if emptyCount > 0 then
        local names = {}
        for _, r in ipairs(rows) do
            if r.empty then names[#names + 1] = r.slot end
        end
        y = L:DataRow(content, y, {
            label = "Empty",
            value = tostring(emptyCount),
            note  = table.concat(names, " · "),
            status = "dim",
        })
    end
    return y
end

--- "+3 Stamina  +1 Spirit" for one item.
local function StatSummary(row)
    if not row.stats or #row.stats == 0 then return nil end
    local parts = {}
    for _, s in ipairs(row.stats) do
        parts[#parts + 1] = string.format("%+d %s", s.value, StatLabel(s.key))
    end
    return table.concat(parts, "  ")
end

local function RenderSlots(content, y, rows)
    y = L:SectionHeader(content, y, "By Slot",
        "What each piece is carrying. Empty slots are listed above.")

    for _, r in ipairs(rows) do
        -- Empty slots are summarised in the headline; repeating them here is
        -- the noise this layout exists to remove.
        if not r.empty then
            local hex = QUALITY_HEX[r.quality or 1] or "ffffff"
            local shown = r.name and ("|cFF" .. hex .. r.name .. "|r") or "|cFF6E6A62loading...|r"

            local note = r.ilvl and ("Item level " .. r.ilvl) or nil
            if r.dps then
                local dps = string.format("%.1f DPS", r.dps)
                note = note and (note .. "  ·  " .. dps) or dps
            end

            y = L:DataRow(content, y, { label = r.slot, value = shown, note = note })

            local summary = StatSummary(r)
            if summary then
                y = L:Paragraph(content, y, summary, { color = L.C_SECONDARY, size = 9, gap = 0 })
            end

            -- Equip / Use / proc text, verbatim from the tooltip. Shown in the
            -- game's own green for effect lines so it reads the way it does on
            -- the item itself, and never folded into the totals below.
            if r.effects then
                for _, line in ipairs(r.effects) do
                    y = L:Paragraph(content, y, line, { color = L.C_SUCCESS, size = 9, gap = 0 })
                end
            end

            y = y - 4
        end
    end
    return y
end

--- Class token and spec name for the priority table. Class goes through
--- Compat (ApiGuard first). Spec is the trait section with the most points.
local function PlayerClassAndSpec()
    local classToken
    if TA.Compat and TA.Compat.UnitClass then
        local _, token = TA.Compat.UnitClass("player")
        if type(token) == "string" and token ~= "" then classToken = token end
    end
    local specName
    if U and U.GetPlayerSpec then
        local _, name = U.GetPlayerSpec()
        if type(name) == "string" and name ~= "" then specName = name end
    end
    return classToken, specName
end

--- Layout status for one item-stat key, or nil when this spec has no tone.
local function StatToneStatus(key, classToken, specName)
    local SP = TA.StatPriority
    if not (SP and SP.ToneForItemKey and SP.BarStatus) then return nil end
    if not (classToken and specName) then
        classToken, specName = PlayerClassAndSpec()
    end
    if not (classToken and specName) then return nil end
    return SP:BarStatus(SP:ToneForItemKey(classToken, specName, key))
end

local function ShowSource(SP, content, y, src)
    if not (src and SP:SourceVisible(src.name)) then return y end
    local head = tostring(src.name or "Guide")
    if src.updated and src.updated ~= "" then
        head = head .. " (" .. src.updated .. ")"
    end
    y = L:Paragraph(content, y, head, { color = L.C_HEADER })
    for _, list in ipairs(src.lists or {}) do
        local line = tostring(list.line or "")
        if list.label and list.label ~= "" then
            line = list.label .. ": " .. line
        end
        y = L:Paragraph(content, y, line)
    end
    if src.caveat and src.caveat ~= "" then
        y = L:Paragraph(content, y, tostring(src.caveat), { color = L.C_DIM })
    end
    if src.url and src.url ~= "" then
        y = L:Paragraph(content, y, tostring(src.url), { color = L.C_DIM })
    end
    return y
end

--- Build a plain-English diff explaining why two Forever guides are flagged CONFLICT.
function M.ExplainConflict(entry)
    local SP = TA.StatPriority
    local rows = (SP and SP.Rows and SP:Rows(entry)) or { entry }
    local firstRow = rows[1]
    local sources = firstRow and firstRow.sources or {}
    if #sources < 2 then
        return {
            summary = "CONFLICT means the public Forever guides disagree on the exact stat order for this spec. ToonAge shows each guide verbatim instead of inventing an average.",
            shared = {},
            diffs = {},
        }
    end
    local function Tokens(src)
        local out, seen = {}, {}
        for _, list in ipairs(src.lists or {}) do
            local line = tostring(list.line or "")
            for part in line:gmatch("[^>]+") do
                local clean = part:gsub("%b()", ""):gsub("^%s+", ""):gsub("%s+$", "")
                if clean ~= "" then
                    local norm = clean:lower():gsub("spell damage", "spell power")
                        :gsub("critical strike chance", "critical strike")
                        :gsub("hit chance.*", "hit chance")
                    if not seen[norm] then
                        seen[norm] = clean
                        out[#out + 1] = { norm = norm, label = clean }
                    end
                end
            end
        end
        return out, seen
    end
    local aTok, aSet = Tokens(sources[1])
    local bTok, bSet = Tokens(sources[2])
    local shared, onlyA, onlyB = {}, {}, {}
    for _, t in ipairs(aTok) do
        if bSet[t.norm] then shared[#shared + 1] = t.label else onlyA[#onlyA + 1] = t.label end
    end
    for _, t in ipairs(bTok) do
        if not aSet[t.norm] then onlyB[#onlyB + 1] = t.label end
    end
    local nameA = tostring(sources[1].name or "Guide 1")
    local nameB = tostring(sources[2].name or "Guide 2")
    local diffs = {}
    if #onlyA > 0 then diffs[#diffs + 1] = "Only in " .. nameA .. ": " .. table.concat(onlyA, ", ") end
    if #onlyB > 0 then diffs[#diffs + 1] = "Only in " .. nameB .. ": " .. table.concat(onlyB, ", ") end
    if #diffs == 0 then
        diffs[1] = nameA .. " and " .. nameB .. " rank the same stats in a different order."
    end
    return {
        summary = "CONFLICT means " .. nameA .. " and " .. nameB
            .. " disagree on the stat order (Forever Lv 60 endgame data is still settling). "
            .. "ToonAge never averages them -- pick the guide you prefer above.",
        shared = shared,
        diffs = diffs,
    }
end

local function RenderStatPriority(content, y, snap)
    y = L:SectionHeader(content, y, "Suggested stat priority",
        "Public Forever guides. Not a score. Which list to follow is not decided yet.")
    local SP = TA.StatPriority
    if SP and SP.View and SP.SetView and L.ButtonRow then
        local mode = SP:View()
        local function pick(nextMode)
            return function()
                if TA.db then SP:SetView(nextMode) end
                if M.InvalidateCache then M:InvalidateCache("STAT_PRIORITY_VIEW") end
                if TA.GearAdvice and TA.GearAdvice.RefreshArrows then
                    pcall(TA.GearAdvice.RefreshArrows, TA.GearAdvice)
                end
                if TA.QueueUIRefresh then TA:QueueUIRefresh("STAT_PRIORITY_VIEW") end
            end
        end
        y = L:ButtonRow(content, y, {
            { label = "Both", active = mode == "both", onClick = pick("both") },
            { label = "Icy Veins", active = mode == "iv", onClick = pick("iv") },
            { label = "Wowhead", active = mode == "wh", onClick = pick("wh") },
            {
                label = M._showConflictHelp and "Hide Conflict Info" or "Why CONFLICT?",
                active = M._showConflictHelp == true,
                onClick = function()
                    M._showConflictHelp = not M._showConflictHelp
                    if TA.QueueUIRefresh then TA:QueueUIRefresh("STAT_PRIORITY_VIEW") end
                end,
            },
        }, { label = "Show" })
    end
    local classToken, specName
    if snap then
        classToken, specName = snap.classToken, snap.specName
    else
        classToken, specName = PlayerClassAndSpec()
    end
    if not (SP and SP.Get and classToken and specName) then
        y = L:Paragraph(content, y,
            "No spec yet. The tree with the most points spent is the spec. "
            .. "Until one tree leads, there is no suggested order.",
            { color = L.C_DIM })
        return y
    end
    local entry = SP:Get(classToken, specName)
    if not entry then
        y = L:Paragraph(content, y,
            "No Forever guide is stored for " .. specName .. " yet, so this tab "
            .. "does not suggest an order.",
            { color = L.C_DIM })
        return y
    end
    local conflictInfo = M.ExplainConflict(entry)
    local hasConflict = (mode == "both") and conflictInfo and type(conflictInfo.diffs) == "table" and #conflictInfo.diffs > 0
    if hasConflict then
        y = L:DataRow(content, y, {
            label = specName,
            value = "CONFLICT",
            note = M._showConflictHelp and nil or "Icy Veins and Wowhead disagree -- click 'Why CONFLICT?' above for the breakdown.",
            status = "warn",
        })
        if M._showConflictHelp then
            y = L:Paragraph(content, y, conflictInfo.summary, { color = L.C_PRIMARY })
            if #conflictInfo.shared > 0 then
                y = L:DataRow(content, y, {
                    label = "Both guides agree",
                    value = "Safe to prioritize",
                    note = table.concat(conflictInfo.shared, " -> "),
                    status = "good",
                })
            end
            for _, d in ipairs(conflictInfo.diffs) do
                y = L:DataRow(content, y, {
                    label = "Where they differ",
                    value = "Guide diff",
                    note = d,
                    status = "warn",
                })
            end
        end
    else
        y = L:DataRow(content, y, {
            label = specName,
            value = (mode == "iv" and "Icy Veins") or (mode == "wh" and "Wowhead") or "Aligned",
            status = "good",
        })
    end
    local rows = SP.Rows and SP:Rows(entry) or { entry }
    for _, row in ipairs(rows) do
        if row.label and row.label ~= "" then
            y = L:Paragraph(content, y, tostring(row.label) .. " - CONFLICT", { color = L.C_HEADER })
        end
        for _, src in ipairs(row.sources or {}) do
            y = ShowSource(SP, content, y, src)
        end
    end
    y = L:Paragraph(content, y,
        "Both orders are shown, labeled by guide. Nothing here merges them. "
        .. "Green on a total means that stat is in the top three of both guides. "
        .. "Grey is every other stat. Red is not used: neither guide calls a stat useless.",
        { color = L.C_DIM })
    if SP.BracketNote then
        y = L:Paragraph(content, y, SP:BracketNote(), { color = L.C_DIM })
    end
    return y
end

local function RenderTotals(content, y, totals, contrib, snap)
    y = L:SectionHeader(content, y, "Combined Stats",
        "Summed from equipped items as the client reports them. Hover a bar to "
        .. "see which slots it came from.")

    local classToken, specName
    if snap then
        classToken, specName = snap.classToken, snap.specName
    else
        classToken, specName = PlayerClassAndSpec()
    end

    -- Ordered known stats first, then anything the client returned that has no
    -- label here -- surfaced under its raw key so an unknown stat is visible
    -- rather than silently dropped. An unknown key is Forever vocabulary nobody
    -- has written down yet, which is worth seeing.
    local ordered, shown = {}, {}
    for _, key in ipairs(STAT_ORDER) do
        local v = totals[key]
        if v and v ~= 0 then
            ordered[#ordered + 1] = { key = key, v = v }
            shown[key] = true
        end
    end
    local extras = {}
    for key, v in pairs(totals) do
        if not shown[key] and v and v ~= 0 then extras[#extras + 1] = { key = key, v = v } end
    end
    table.sort(extras, function(a, b) return a.key < b.key end)
    for _, e in ipairs(extras) do ordered[#ordered + 1] = e end

    if #ordered == 0 then
        y = L:Paragraph(content, y,
            "No item stats to total -- either nothing is equipped, or this client "
            .. "did not answer the item-stat calls.")
        return y
    end

    -- One scale for every bar in the section, so armour's 103 and stamina's 3
    -- are drawn to the same ruler and the comparison between them is real.
    local values = {}
    for _, e in ipairs(ordered) do values[#values + 1] = e.v end
    local scale = L.StatScale and L:StatScale(values) or nil

    for _, e in ipairs(ordered) do
        local segs = contrib[e.key]
        local toneStatus = StatToneStatus(e.key, classToken, specName)
        if scale and L.StackBar and segs and #segs > 0 then
            y = L:StackBar(content, y, {
                label = StatLabel(e.key),
                segments = segs, scale = scale,
                text = string.format("%d", e.v),
                status = toneStatus or (STAT_LABELS[e.key] and nil or "dim"),
                labelStatus = toneStatus,
            })
        else
            y = L:DataRow(content, y, {
                label = StatLabel(e.key),
                value = string.format("%d", e.v),
                status = toneStatus or (STAT_LABELS[e.key] and "neutral" or "dim"),
                labelStatus = toneStatus,
            })
        end
    end

    if totals["RESISTANCE0_NAME"] then
        y = L:Paragraph(content, y,
            "Armor above is the total from your gear. The Character tab shows a "
            .. "higher figure because it adds base armour from agility and level.",
            { color = L.C_DIM })
    end

    y = L:Paragraph(content, y,
        "Forever note: this realm treats Hit as one combined stat and Crit as "
        .. "one combined stat, so if items report melee/ranged/spell variants "
        .. "separately they all feed the same pool. Expertise counts here too, "
        .. "and healing power adds a third of its value as spell damage.",
        { color = L.C_DIM })

    y = L:Paragraph(content, y,
        "Equip and Use lines on the rows above are shown but NOT added here: "
        .. "the client already folds some of them into the stats it reports, and "
        .. "counting the text as well would count the same point twice.",
        { color = L.C_DIM })
    return y
end

local function RenderWeightProfile(content, y)
    local HG = TA.HonestGear
    if not HG then return y end
    y = L:SectionHeader(content, y, "Custom Stat Weights",
        "User-supplied weights only. Zero baked-in BiS. Flagged [Stale] after 30d or build change.")
    local profile = HG.GetActiveProfile and HG:GetActiveProfile() or nil
    if profile then
        local stale, reason = HG.IsProfileStale(profile)
        local br = (profile.bracket == "endgame") and "Endgame" or "Leveling"
        local badge = stale and "[Stale]" or br
        local detail = string.format("%s · %s · build %s%s",
            tostring(profile.source or "User import"),
            tostring(profile.date or "?"),
            tostring(profile.build or "?"),
            stale and (" · " .. tostring(reason)) or "")
        y = L:DataRow(content, y, tostring(profile.name or "Custom Weights"), badge, {
            color = stale and L.C_WARNING or L.C_SUCCESS,
            sub   = detail,
        })
    else
        y = L:Paragraph(content, y,
            "No custom weights imported for this spec. Import stat weights to evaluate bag upgrades, pair-slot swaps, and alt BoEs.",
            { color = L.C_DIM })
    end
    local sup, scorer = false, nil
    if HG.ShouldSuppressTooltipPercent then
        local okS, s, lbl = pcall(HG.ShouldSuppressTooltipPercent, HG)
        if okS and s then sup, scorer = true, lbl end
    end
    y = L:Paragraph(content, y,
        sup and ("Sharing tooltip % with " .. tostring(scorer) .. " (stat deltas, caps, set-bonus, and Unique warnings stay active).")
            or "Standalone mode: tooltips show labeled estimates from your weights.",
        { color = L.C_DIM })
    if L.ButtonRow then
        y = L:ButtonRow(content, y, {
            {
                label = "Import Weights",
                onClick = function()
                    if HG.OpenImportDialog then HG:OpenImportDialog() end
                end,
            },
            {
                label = "Clear Weights",
                onClick = function()
                    if HG.ClearProfile then HG:ClearProfile() end
                    if TA.QueueUIRefresh then TA:QueueUIRefresh("HONEST_GEAR_WEIGHTS") end
                end,
            },
        })
    end
    return y
end

local function RenderFooter(content, y)
    y = L:SectionHeader(content, y, "Scoring")
    y = L:Paragraph(content, y,
        "Tooltip lines and the small arrows on bags, loot and quest rewards "
        .. "are a suggestion from the level 60 guide order above. Each guide "
        .. "is scored on its own. The two are not averaged. Caps named by a "
        .. "guide are shown as text and are not part of the score. The Gear "
        .. "Check still sticks to what the client reports -- item level, your "
        .. "skills, your racials -- and bag rows show the stat difference.")
    return y
end

-- ─── RENDER ────────────────────────────────────────────────────────────────

-- Defined further down (with the vendor and recipe code it shares helpers
-- with); declared here so Render, which comes first, can call it.
local RenderEnchants
local BuildEnchantSnapshot

M._scanDirty = true
M._scanCache = nil

local function RecipeStamp()
    local recipes = TA.charDB and TA.charDB.recipes
    if type(recipes) ~= "table" then return "0:0" end
    local n, maxAt = 0, 0
    for _, rec in pairs(recipes) do
        n = n + 1
        local at = type(rec) == "table" and tonumber(rec.at) or 0
        if at and at > maxAt then maxAt = at end
    end
    return tostring(n) .. ":" .. tostring(maxAt)
end

function M:InvalidateCache(reason)
    self._scanDirty = true
    self._scanCache = nil
    itemStatsCache, itemStatsCount = {}, 0
    if reason == "GET_ITEM_INFO_RECEIVED" or reason == "ITEM_DATA_LOAD_RESULT" then
        itemInfoCache, itemInfoCount = {}, 0
        fullInfoCache, fullInfoCount = {}, 0
    end
    if reason == "SOCKET_INFO_UPDATE" then
        effectCache = {}
    end
    local nowMod = TA.GetModule and TA:GetModule("ForeverNow")
    if nowMod and nowMod ~= self and type(nowMod.InvalidateCache) == "function" then
        nowMod:InvalidateCache(reason)
    end
end

GetScanSnapshot = function()
    local spView = (TA.StatPriority and TA.StatPriority.View and TA.StatPriority:View()) or nil
    local recipeStamp = RecipeStamp()
    local level = Num(Try(UnitLevel, "player"))
    local classToken, specName = PlayerClassAndSpec()
    local cached = M._scanCache
    if not M._scanDirty and cached
        and cached.spView == spView
        and cached.recipeStamp == recipeStamp
        and cached.level == level
        and cached.classToken == classToken
        and cached.specName == specName then
        return cached
    end

    local rows, totals, contrib, equippedCount, emptyCount, avgIlvl = ScanEquipped()
    local ctx = JudgeContext()
    local specs = WeaponSpecs()
    local bagUpgrades = BagUpgrades(ctx)
    local hasUnchecked = false
    for _, u in ipairs(bagUpgrades or {}) do
        if u.verdict == "unchecked" then
            hasUnchecked = true
            break
        end
    end
    local enchantData = BuildEnchantSnapshot and BuildEnchantSnapshot(ctx, classToken, specName) or nil

    local snap = {
        spView        = spView,
        recipeStamp   = recipeStamp,
        level         = level,
        rows          = rows,
        totals        = totals,
        contrib       = contrib,
        equippedCount = equippedCount,
        emptyCount    = emptyCount,
        avgIlvl       = avgIlvl,
        ctx           = ctx,
        specs         = specs,
        bagUpgrades   = bagUpgrades,
        hasUnchecked  = hasUnchecked,
        classToken    = classToken,
        specName      = specName,
        enchantData   = enchantData,
    }
    M._scanCache = snap
    M._scanDirty = false
    return snap
end

function M:Render(content, side)
    L = L or TA.Layout
    if not L then
        local msg = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        msg:SetPoint("TOPLEFT", content, "TOPLEFT", 16, -16)
        msg:SetWidth(420)
        msg:SetText("|cFFFF4444ToonAge:|r Core/Layout.lua did not load, so this tab "
            .. "cannot draw. Report this with /ta health.")
        content:SetHeight(120)
        return
    end

    -- Reuse the Character tab's identity sidebar if it is available, so Gear
    -- has the same left column and does not draw a blank one. Guarded: if that
    -- module or its helper is absent, the sidebar is simply left empty.
    local FC = TA.GetModule and TA:GetModule("ForeverCharacter")
    if FC and FC.RenderSidebarPublic then
        pcall(FC.RenderSidebarPublic, FC, side)
    end

    local snap = GetScanSnapshot()
    local rows, totals, contrib = snap.rows, snap.totals, snap.contrib
    local equippedCount, emptyCount, avgIlvl = snap.equippedCount, snap.emptyCount, snap.avgIlvl

    local y = -8
    y = RenderGearCheck(content, y, rows, snap)
    y = L:Divider(content, y)
    y = RenderEnchants(content, y, snap)
    y = L:Divider(content, y)
    y = RenderHeadline(content, y, rows, equippedCount, emptyCount, avgIlvl)
    y = L:Divider(content, y)
    y = RenderSlots(content, y, rows)
    y = L:Divider(content, y)
    y = RenderStatPriority(content, y, snap)
    y = L:Divider(content, y)
    y = RenderWeightProfile(content, y)
    y = L:Divider(content, y)
    y = RenderTotals(content, y, totals, contrib, snap)
    y = L:Divider(content, y)
    y = RenderFooter(content, y)
    L:Finish(content, y)
end

-- ─── ENCHANTS & CRAFTING (2026-10-03) ─────────────────────────────────────
-- Three questions: is each piece enchanted, which enchants do you know for the
-- ones that aren't, and can any of your professions make an upgrade?
--
--   * Enchanted or not: the item link's second field is the enchant id
--     (item:itemID:enchantID:...). Format, not API -- readable on every client.
--   * Your recipes: only visible while a profession window is open, so they
--     are RECORDED then (charDB.recipes) and used afterwards. Forever's trade
--     skill API is UNVERIFIED: the modern (C_TradeSkillUI) and the Vanilla
--     (GetTradeSkillInfo / GetCraftInfo -- Enchanting used the Craft frame)
--     forms are both tried, and which one answered is recorded with the list.
--   * Craftable upgrades: each recipe's product goes through EvaluateLink, the
--     same verdict as bags and vendors. "Can make now" is the client's own
--     count of how many your bags have materials for, as of the last time the
--     window was open -- said with its time, because it goes stale.
--
-- Enchant recipes are matched to slots by their English name ("Enchant
-- Bracer - ..."). Other locales: the slot list still shows, matching does not.

local ENCHANT_SLOTS = {        -- slot id -> what the enchant recipes call it
    [2] = "Necklace", [5] = "Chest", [8] = "Boots", [9] = "Bracer", [10] = "Gloves",
    [11] = "Ring", [12] = "Ring", [15] = "Cloak", [16] = "Weapon", [17] = "Off-Hand",
}
local ENCHANT_NAME_SLOT = {    -- longest first: "2H Weapon" before "Weapon"
    { "Enchant 2H Weapon", 16, "2h" }, { "Enchant Weapon", 16 }, { "Enchant Bracer", 9 },
    { "Enchant Boots", 8 }, { "Enchant Chest", 5 }, { "Enchant Cloak", 15 },
    { "Enchant Gloves", 10 }, { "Enchant Necklace", 2 }, { "Enchant Neck", 2 },
    { "Enchant Off-Hand", 17, "holdable" }, { "Enchant Shield", 17, "shield" },
    { "Enchant Ring", 11, "ring" },
}

--- Resolve the Forever enchant guide role key for a class + optional spec.
function M.ResolveEnchantRole(classToken, specName)
    local data = TA.Data and TA.Data.ForeverEnchants
    if type(data) ~= "table" or type(data.classRoleMap) ~= "table" then return nil end
    local cls = type(classToken) == "string" and classToken:upper() or nil
    local map = cls and data.classRoleMap[cls]
    if type(map) ~= "table" then return nil end
    if type(specName) == "string" and specName ~= "" and map[specName] then
        return map[specName]
    end
    return map._default
end

--- Return the sourced Forever enchant guide table for a class + spec, or nil.
function M.GetEnchantGuide(classToken, specName)
    local data = TA.Data and TA.Data.ForeverEnchants
    if type(data) ~= "table" or type(data.roles) ~= "table" then return nil end
    local roleKey = M.ResolveEnchantRole(classToken, specName)
    if not roleKey then return nil end
    local role = data.roles[roleKey]
    if type(role) ~= "table" then return nil end
    return {
        roleKey = roleKey,
        role = role,
        meta = data.meta,
        perks = data.perks,
    }
end

--- Enchant id on an equipped item's link, 0 when none, nil when no link.
local function EnchantID(link)
    if not link then return nil end
    local e = link:match("item:%-?%d+:(%-?%d*)")
    return tonumber(e) or 0
end
M._EnchantID = EnchantID

-- Declared here so RecordRecipes, which is above the definitions, closes
-- over these locals rather than a global.
local BlankProfession, NamedProfession

--- Read the open profession window into charDB.recipes[profession].
function M:RecordRecipes()
    local c = TA.charDB
    if not c then return end
    local list, prof, api = {}, nil, nil
    local TS = C_TradeSkillUI
    if TS and TS.GetAllRecipeIDs and TS.GetRecipeInfo then
        local ids = Try(TS.GetAllRecipeIDs)
        if type(ids) == "table" and #ids > 0 then
            api = "C_TradeSkillUI"
            for _, id in ipairs(ids) do
                local info = Try(TS.GetRecipeInfo, id)
                if type(info) == "table" and info.learned ~= false and info.name then
                    list[#list + 1] = { name = info.name, avail = tonumber(info.numAvailable) or 0,
                        link = TS.GetRecipeItemLink and Try(TS.GetRecipeItemLink, id) or nil }
                end
            end
            local base = TS.GetBaseProfessionInfo and Try(TS.GetBaseProfessionInfo)
            -- An empty professionName is not a name. Falling through lets the
            -- skill line supply "Tailoring" instead of saving a second bucket.
            prof = type(base) == "table" and NamedProfession(base.professionName) or nil
            if not prof and _G.GetTradeSkillLine then prof = NamedProfession(Try(GetTradeSkillLine)) end
        end
    end
    if not api and _G.GetNumTradeSkills then
        local n = tonumber(Try(GetNumTradeSkills)) or 0
        if n > 0 then
            api = "GetTradeSkillInfo"
            for i = 1, n do
                local name, kind, avail = Try(GetTradeSkillInfo, i)
                if name and kind ~= "header" then
                    list[#list + 1] = { name = name, avail = tonumber(avail) or 0,
                        link = Try(_G.GetTradeSkillItemLink, i) }
                end
            end
            prof = NamedProfession(Try(_G.GetTradeSkillLine))
        end
    end
    if not api and _G.GetNumCrafts then
        local n = tonumber(Try(GetNumCrafts)) or 0
        if n > 0 then
            api = "GetCraftInfo"
            for i = 1, n do
                local name, _, kind, avail = Try(GetCraftInfo, i)
                if name and kind ~= "header" then
                    list[#list + 1] = { name = name, avail = tonumber(avail) or 0,
                        link = Try(_G.GetCraftItemLink, i) }
                end
            end
            prof = NamedProfession(Try(_G.GetCraftDisplaySkillLine))
        end
    end
    -- "" keeps a read the client has not named yet. Dropping it would lose
    -- the list. The same items are merged with the named read when it arrives.
    prof = NamedProfession(prof) or ""
    c.recipeProbe = (date and date("%Y-%m-%d %H:%M") or "?") .. " | " .. tostring(api or "no trade skill API answered")
        .. " | profession=" .. (prof ~= "" and prof or "?") .. " recipes=" .. #list
    if not (api and #list > 0) then return end
    c.recipes = c.recipes or {}
    c.recipes[prof] = { at = time and time() or nil, api = api, list = list }
    if M.InvalidateCache then M:InvalidateCache("RECIPES_RECORDED") end
    if TA.QueueUIRefresh then TA:QueueUIRefresh("RECIPES_RECORDED") end
end

local recipePending = false
local function QueueRecipes()
    if recipePending then return end
    recipePending = true
    C_Timer.After(0.5, function() recipePending = false; pcall(M.RecordRecipes, M) end)
end

--- A profession label the client did not actually give.
function BlankProfession(name)
    if type(name) ~= "string" then return true end
    local trimmed = name:match("^%s*(.-)%s*$")
    return trimmed == nil or trimmed == "" or trimmed == "nil"
end

function NamedProfession(name)
    if BlankProfession(name) then return nil end
    return (name:match("^%s*(.-)%s*$"))
end

local function ItemIDFromLink(link)
    if type(link) ~= "string" then return nil end
    return tonumber(link:match("item:(%-?%d+)"))
end

local function PreferProfession(a, b)
    local aNamed, bNamed = not BlankProfession(a), not BlankProfession(b)
    if aNamed and not bNamed then return a end
    if bNamed and not aNamed then return b end
    if aNamed and bNamed and a ~= b then
        if a:find(b, 1, true) then return a end
        if b:find(a, 1, true) then return b end
        return a .. " / " .. b
    end
    if aNamed then return a end
    return ""
end

--- One row per item. Item id wins; name and slot cover a link with no id.
--- The profession is kept when only one row has it. Material count keeps the
--- higher number, so a named row does not wipe a count the other row had.
function M.MergeCraftRows(rows)
    local order, byKey = {}, {}
    local function adopt(prev, row)
        local prevBlank = BlankProfession(prev.prof)
        local rowNamed = not BlankProfession(row.prof)
        prev.prof = PreferProfession(prev.prof, row.prof)
        if (tonumber(row.avail) or 0) > (tonumber(prev.avail) or 0) then prev.avail = row.avail end
        if (type(prev.link) ~= "string" or prev.link == "") and type(row.link) == "string" then
            prev.link = row.link
        end
        if rowNamed and prevBlank and type(row.v) == "table" then prev.v = row.v end
        if (tonumber(row.at) or 0) > (tonumber(prev.at) or 0) then prev.at = row.at end
    end
    for _, row in ipairs(rows or {}) do
        if type(row) == "table" then
            local v = row.v
            local id = ItemIDFromLink(row.link)
            local name = type(v) == "table" and v.name or nil
            local slot = type(v) == "table" and v.slot or nil
            local ns = (type(name) == "string" and name ~= "") and (name .. "\0" .. (slot or "")) or nil
            local idKey = id and ("id:" .. id) or nil
            local nsKey = ns and ("ns:" .. ns) or nil
            local prev = (idKey and byKey[idKey]) or (nsKey and byKey[nsKey])
            if not prev then
                if BlankProfession(row.prof) then row.prof = "" end
                order[#order + 1] = row
                prev = row
            else
                adopt(prev, row)
            end
            if idKey then byKey[idKey] = prev end
            if nsKey then byKey[nsKey] = prev end
        end
    end
    return order
end

--- Recipe products that beat what you wear, one row per item.
function M.CraftRows(recipes, evaluate)
    local craft = {}
    if type(recipes) ~= "table" or type(evaluate) ~= "function" then return craft end
    for prof, rec in pairs(recipes) do
        local list = type(rec) == "table" and rec.list or nil
        if type(list) == "table" then
            for _, r in ipairs(list) do
                if type(r) == "table" and type(r.link) == "string" then
                    local v = evaluate(r.link)
                    if type(v) == "table" and v.verdict and v.verdict ~= "unchecked" then
                        craft[#craft + 1] = {
                            v = v, avail = r.avail, prof = prof, at = rec.at, link = r.link,
                        }
                    end
                end
            end
        end
    end
    return M.MergeCraftRows(craft)
end

local function Ago(at)
    if not (at and time) then return "" end
    local m = math.floor((time() - at) / 60)
    if m < 60 then return m .. " min ago" end
    if m < 1440 then return math.floor(m / 60) .. " h ago" end
    return math.floor(m / 1440) .. " d ago"
end

local GATHERING_PROFS = {
    Skinning = true,
    Herbalism = true,
    Mining = true,
    Fishing = true,
}

--- Filter ForeverRareGearQuests by player level, faction, class, and completion.
function M.GetRareGearQuests(level, side, classToken, completedFn)
    local root = TA.Data and TA.Data.ForeverRareGearQuests
    if type(root) ~= "table" or type(root.quests) ~= "table" then return {} end
    local lv = tonumber(level) or 1
    local out = {}
    for _, q in ipairs(root.quests) do
        if type(q) == "table" and type(q.name) == "string" and q.name ~= "" then
            local sideOk = (not q.side) or q.side == "Both" or (not side) or q.side == side
            local lvOk = (not q.minLevel or lv >= q.minLevel) and (not q.maxLevel or lv <= q.maxLevel)
            local clsOk = (type(q.classes) ~= "table") or (not classToken) or (q.classes[classToken] == true)
            local done = false
            if type(q.questID) == "number" then
                if type(completedFn) == "function" then
                    done = completedFn(q.questID) == true
                elseif C_QuestLog and type(C_QuestLog.IsQuestFlaggedCompleted) == "function" then
                    done = Try(C_QuestLog.IsQuestFlaggedCompleted, q.questID) == true
                end
            end
            if sideOk and lvOk and clsOk and not done then
                out[#out + 1] = q
            end
        end
    end
    table.sort(out, function(a, b)
        local va = (a.verified == true) and 1 or 0
        local vb = (b.verified == true) and 1 or 0
        if va ~= vb then return va > vb end
        local ma = tonumber(a.minLevel) or 99
        local mb = tonumber(b.minLevel) or 99
        if ma ~= mb then return ma < mb end
        return tostring(a.name) < tostring(b.name)
    end)
    return out
end

--- Summarize relevant Faction Quartermaster gear sources for the player's side.
function M.GetFactionUpgradeSources(side, limit)
    local root = TA.Data and TA.Data.ForeverFactionRewards
    if type(root) ~= "table" or type(root.factions) ~= "table" then return {} end
    local out = {}
    local cap = tonumber(limit) or 2
    for _, f in ipairs(root.factions) do
        if type(f) == "table" and type(f.name) == "string" then
            local sideOk = (not f.side) or f.side == "Both" or f.side == "Neutral"
                or (not side) or f.side == side
            if sideOk and f.quartermaster then
                out[#out + 1] = {
                    name = f.name,
                    activity = f.activity or f.category or "",
                    quartermaster = f.quartermaster,
                    friendly = f.tiers and f.tiers.Friendly or nil,
                }
                if #out >= cap then break end
            end
        end
    end
    return out
end

BuildEnchantSnapshot = function(ctx, classToken, specName)
    local mh = ctx and ctx.equipped and ctx.equipped[16] and ctx.equipped[16].link or Try(GetInventoryItemLink, "player", 16)
    local mhInfo = ctx and ctx.equipped and ctx.equipped[16] and ctx.equipped[16].info or (mh and FullInfo(mh))
    local twoHanded = mhInfo and mhInfo.equipLoc == "INVTYPE_2HWEAPON"
    local ohLink = ctx and ctx.equipped and ctx.equipped[17] and ctx.equipped[17].link or Try(GetInventoryItemLink, "player", 17)
    local ohInfo = ctx and ctx.equipped and ctx.equipped[17] and ctx.equipped[17].info or (ohLink and FullInfo(ohLink))
    local hasShield = ohInfo and ohInfo.equipLoc == "INVTYPE_SHIELD"
    local hasHoldable = ohInfo and ohInfo.equipLoc == "INVTYPE_HOLDABLE"
    local playerLvl = (ctx and ctx.level) or tonumber(Try(UnitLevel, "player")) or 1
    local playerSide = type(UnitFactionGroup) == "function" and Try(UnitFactionGroup, "player") or nil

    local recipes = (TA.charDB and TA.charDB.recipes) or {}
    local bySlot = {}
    for _, rec in pairs(recipes) do
        for _, r in ipairs(rec.list or {}) do
            for _, m in ipairs(ENCHANT_NAME_SLOT) do
                if r.name:sub(1, #m[1]) == m[1] then
                    local fits = (m[3] == nil)
                        or (m[3] == "2h" and twoHanded)
                        or (m[3] == "shield" and hasShield)
                        or (m[3] == "holdable" and hasHoldable)
                        or (m[3] == "ring")
                    if m[1] == "Enchant Weapon" and twoHanded then fits = true end
                    if fits then
                        bySlot[m[2]] = bySlot[m[2]] or {}
                        table.insert(bySlot[m[2]], { name = r.name, avail = r.avail, at = rec.at })
                        if m[3] == "ring" then
                            bySlot[12] = bySlot[12] or {}
                            table.insert(bySlot[12], { name = r.name, avail = r.avail, at = rec.at })
                        end
                    end
                    break
                end
            end
        end
    end

    local missing = 0
    local missingRows = {}
    local hasEnchanting = recipes["Enchanting"] ~= nil
    if not hasEnchanting and type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
        local ep1, ep2, ep3, ep4, ep5, ep6 = Try(GetProfessions)
        local eSlots = { ep1, ep2, ep3, ep4, ep5, ep6 }
        for ei = 1, 6 do
            local idx = eSlots[ei]
            if idx and Try(GetProfessionInfo, idx) == "Enchanting" then
                hasEnchanting = true
                break
            end
        end
    end
    local checkSlots = { 2, 15, 5, 9, 10, 8, 16, 17 }
    if hasEnchanting then
        checkSlots[#checkSlots + 1] = 11
        checkSlots[#checkSlots + 1] = 12
    end
    for _, slot in ipairs(checkSlots) do
        local link = ctx and ctx.equipped and ctx.equipped[slot] and ctx.equipped[slot].link or Try(GetInventoryItemLink, "player", slot)
        local ohWeapon = (slot == 17 and ohInfo and ohInfo.classID == 2) or false
        local relevant = link and (slot ~= 17 or hasShield or ohWeapon or hasHoldable)
        if relevant then
            local enchanted = (EnchantID(link) or 0) > 0
            if not enchanted then
                missing = missing + 1
                missingRows[#missingRows + 1] = slot
            end
        end
    end

    local useCtx = ctx or JudgeContext()
    local craft = M.CraftRows(recipes, function(link)
        return EvaluateLink(link, useCtx)
    end)
    local function NetNegative(diff)
        if not diff or diff == "" then return false end
        local anyPos = false
        for n in tostring(diff):gmatch("([%+%-]%d+)") do
            local v = tonumber(n)
            if v and v > 0 then anyPos = true end
        end
        return not anyPos and tostring(diff):find("%-%d") ~= nil
    end
    local shown = {}
    local betterCount = 0
    for _, c in ipairs(craft) do
        if not NetNegative(c.v.diff) then
            shown[#shown + 1] = c
            if c.v.verdict == "better" then betterCount = betterCount + 1 end
        end
    end
    table.sort(shown, function(a, b)
        if (a.v.verdict == "better") ~= (b.v.verdict == "better") then return a.v.verdict == "better" end
        return a.avail > b.avail
    end)

    local unread = {}
    local p1, p2, p3, p4, p5, p6 = Try(GetProfessions)
    local pSlots = { p1, p2, p3, p4, p5, p6 }
    for i = 1, 6 do
        local idx = pSlots[i]
        local name = idx and Try(GetProfessionInfo, idx)
        if name and not recipes[name] and not GATHERING_PROFS[name] then
            unread[#unread + 1] = name
        end
    end
    local oldest
    for _, rec in pairs(recipes) do if rec.at and (not oldest or rec.at < oldest) then oldest = rec.at end end

    if not classToken then classToken, specName = PlayerClassAndSpec() end
    local rareQuests = M.GetRareGearQuests(playerLvl, playerSide, classToken)
    local guide = M.GetEnchantGuide(classToken, specName)
    local repSources = (betterCount == 0) and M.GetFactionUpgradeSources(playerSide, 2) or {}

    return {
        twoHanded     = twoHanded,
        hasShield     = hasShield,
        hasHoldable   = hasHoldable,
        playerLvl     = playerLvl,
        playerSide    = playerSide,
        bySlot        = bySlot,
        missing       = missing,
        missingRows   = missingRows,
        hasEnchanting = hasEnchanting,
        shown         = shown,
        betterCount   = betterCount,
        unread        = unread,
        oldest        = oldest,
        classToken    = classToken,
        specName      = specName,
        rareQuests    = rareQuests,
        guide         = guide,
        repSources    = repSources,
    }
end

RenderEnchants = function(content, y, snap)
    y = L:SectionHeader(content, y, "Enchants & crafting",
        "What your professions can craft now, plus where to source upgrades and enchants you cannot make.")
    local ed = (snap and snap.enchantData) or BuildEnchantSnapshot(snap and snap.ctx, snap and snap.classToken, snap and snap.specName)
    local ctx = snap and snap.ctx
    local hasShield = ed.hasShield
    local hasHoldable = ed.hasHoldable
    local playerLvl = ed.playerLvl
    local bySlot = ed.bySlot
    local missing = ed.missing
    local missingRows = ed.missingRows
    local hasEnchanting = ed.hasEnchanting
    local shown = ed.shown
    local betterCount = ed.betterCount
    local unread = ed.unread
    local oldest = ed.oldest
    local classToken = ed.classToken
    local rareQuests = ed.rareQuests
    local guide = ed.guide
    local repSources = ed.repSources

    if missing == 0 then
        y = L:Paragraph(content, y, "Every enchantable piece you wear is enchanted.", { color = L.C_SUCCESS })
    elseif not hasEnchanting then
        y = L:Paragraph(content, y,
            tostring(missing) .. " equipped slot(s) are unenchanted. Without Enchanting, ask a capital-city/guild Enchanter (bring dust & essences from AH) — see the Forever Enchant Guide below.",
            { color = L.C_DIM })
    else
        for _, slot in ipairs(missingRows) do
            local known = bySlot[slot]
            local note
            if known and #known > 0 then
                table.sort(known, function(a, b) return a.avail > b.avail end)
                local parts = {}
                for k = 1, math.min(3, #known) do
                    local e = known[k]
                    parts[#parts + 1] = e.name:gsub("^Enchant [^-]+%- ", "")
                        .. ((e.avail > 0) and (" (materials for " .. e.avail .. ")") or "")
                end
                note = "you know: " .. table.concat(parts, "; ")
            else
                note = "no enchant for this slot among your recorded recipes -- train higher Enchanting or ask an Enchanter"
            end
            y = L:DataRow(content, y, { label = (SLOT_NAME[slot] or tostring(slot)) .. " — not enchanted",
                value = (known and #known > 0) and "you can enchant this" or "Ask Enchanter / train", note = note,
                status = (known and #known > 0) and "warn" or "dim" })
        end
    end

    for k = 1, math.min(6, #shown) do
        local c = shown[k]
        local note = c.v.diff or ""
        if c.avail and c.avail > 0 then
            note = "materials for " .. c.avail .. ((note ~= "") and (" · " .. note) or "")
        end
        local who = (type(c.prof) == "string" and c.prof ~= "") and c.prof or nil
        y = L:DataRow(content, y, {
            label = who and (c.v.slot .. " — " .. who) or (c.v.slot or ""),
            value = U.MarkItemName(Colored(c.v.name, c.v.quality),
                (c.v.verdict == "better") and "upgrade" or "sidegrade", true),
            note = note,
            status = (c.v.verdict == "better") and "good" or "warn",
        })
    end

    -- When current professions cannot craft a clear upgrade at current level,
    -- surface where to look next and link directly to Professions & Reputation.
    if betterCount == 0 then
        local craftMsg = (#shown > 0)
            and ("Only sidegrades in your recorded recipes at Lv " .. tostring(playerLvl) .. ".")
            or ("No craftable gear upgrades found in your recorded professions at Lv " .. tostring(playerLvl) .. ".")
        y = L:DataRow(content, y, {
            label = "Upgrade Sourcing (Next Step)",
            value = "Beyond current recipes",
            note = craftMsg .. " Train higher recipes on Professions, check Dungeon/Rare quests, Faction Quartermasters, or Auction House / Trade crafters.",
            status = "neutral",
        })
        for _, src in ipairs(repSources) do
            y = L:DataRow(content, y, {
                label = "Faction: " .. src.name,
                value = src.activity,
                note = "Quartermaster: " .. src.quartermaster
                    .. (src.friendly and (" · Friendly: " .. src.friendly) or ""),
                status = "neutral",
            })
        end
    end

    if L.ButtonRow then
        local navBtns = {}
        navBtns[#navBtns + 1] = {
            label = "Open Professions",
            onClick = function()
                if TA.UI and TA.UI.SetTab then TA.UI:SetTab("professions") end
            end,
        }
        navBtns[#navBtns + 1] = {
            label = "Open Reputation",
            onClick = function()
                if TA.UI and TA.UI.SetTab then TA.UI:SetTab("reputations") end
            end,
        }
        y = L:ButtonRow(content, y, navBtns)
    end

    local footer = {}
    if #unread > 0 then
        footer[#footer + 1] = "Open your " .. table.concat(unread, ", ")
            .. " window once so ToonAge can scan your recipes."
    end
    if oldest then
        footer[#footer + 1] = "Material counts are from when each crafting window was last open (oldest " .. Ago(oldest) .. ")."
    end
    if #footer > 0 then
        y = L:Paragraph(content, y, table.concat(footer, " "), { color = L.C_DIM })
    end

    -- Forever Rare Gear Quests (sourced from Data/Forever/RareGearQuests.lua).
    if #rareQuests > 0 then
        if L.Spacer then y = L:Spacer(y, 6) end
        y = L:SectionHeader(content, y, "Rare Gear Quests (Forever)",
            "Notable dungeon, rare-drop & chain upgrades for your level, faction, and class.")
        local cap = math.min(#rareQuests, 8)
        for i = 1, cap do
            local q = rareQuests[i]
            local qual = q.quality or (q.verified and "Rare" or "Unverified")
            local badge = (q.slot and (q.slot .. " · " .. qual)) or qual
            local st = (q.verified == true) and "good"
                or (qual == "Disputed" and "warn" or "neutral")
            local where = (q.zone and q.giver) and (q.zone .. " · " .. q.giver)
                or (q.zone or q.giver or "")
            local note = (q.reward and (q.reward .. " · ") or "")
                .. (q.howToStart or where)
            y = L:DataRow(content, y, {
                label = q.name,
                value = badge,
                note = note,
                status = st,
            })
        end
    end

    -- Forever Enchant Guide (sourced per-role reference + how/where to obtain).
    if guide and guide.role then
        local sub = (playerLvl < 60)
            and ("Endgame (Lv 60) reference for " .. guide.role.label .. " · Save gold while leveling · Ask Enchanter / AH")
            or ("Sourced Forever reference for " .. guide.role.label .. " · Craft, Guild/Trade Enchanter, or AH mats")
        if L.Spacer then y = L:Spacer(y, 6) end
        y = L:SectionHeader(content, y, "Forever Enchant Guide (" .. guide.role.label .. ")", sub)
        if guide.meta and guide.meta.summary then
            y = L:Paragraph(content, y, guide.meta.summary, { color = L.C_DIM })
        end
        for _, row in ipairs(guide.role.slots or {}) do
            local link = ctx and ctx.equipped and ctx.equipped[row.slotID] and ctx.equipped[row.slotID].link
                or Try(GetInventoryItemLink, "player", row.slotID)
            local skipOffhand = (row.requireHoldable and link and not hasHoldable)
                or (row.requireShield and link and not hasShield)
            if not skipOffhand then
                local status, badge
                local knownSlot = bySlot[row.slotID]
                local how = ""
                if not link then
                    status, badge = "dim", "Empty slot"
                elseif (EnchantID(link) or 0) > 0 then
                    status, badge = "good", "Enchanted"
                else
                    status, badge = "warn", "Needs enchant"
                    if knownSlot and #knownSlot > 0 then
                        how = " · You can craft (" .. knownSlot[1].name:gsub("^Enchant [^-]+%- ", "") .. ")"
                    else
                        how = " · Ask Enchanter / AH mats"
                    end
                end
                local label = row.foreverNew and (row.slot .. " [New]") or row.slot
                y = L:DataRow(content, y, {
                    label = label,
                    value = badge,
                    note = row.enchant .. how,
                    status = status,
                })
            end
        end
        if guide.perks then
            local ringPerk = guide.perks.enchanterRings
            if ringPerk then
                y = L:DataRow(content, y, {
                    label = ringPerk.label .. " [New]",
                    value = hasEnchanting and "Available" or "Enchanting only",
                    note = ringPerk.note,
                    status = hasEnchanting and "good" or "dim",
                })
            end
            local relicPerk = guide.perks.classRelics
            if relicPerk and (classToken == "PALADIN" or classToken == "SHAMAN" or classToken == "DRUID") then
                y = L:DataRow(content, y, {
                    label = relicPerk.label .. " [New]",
                    value = "Class slot",
                    note = relicPerk.note,
                    status = "neutral",
                })
            end
        end
    end
    return y
end

-- ─── VENDOR FLAGS (2026-10-03) ────────────────────────────────────────────
-- At a vendor, items that would be an upgrade get a small badge on their
-- button -- "UP" (green) for better on every reported number, "+/-" (orange)
-- for a trade-off -- and a ToonAge line in their tooltip with the difference.
-- One quiet line on the vendor window counts them. No popup, no chat, no
-- sound, nothing bought: the same verdict as the Gear tab (EvaluateLink).
--
-- UNVERIFIED ON FOREVER: the merchant frame names (MerchantItem<N>ItemButton,
-- MerchantFrame.page / selectedTab) are Mainline's. Every lookup is guarded;
-- what was found is recorded in ToonAgeDB.vendorProbe on the first visit so a
-- silent no-show can be diagnosed.

local MERCHANT_PER_PAGE = tonumber(_G.MERCHANT_ITEMS_PER_PAGE) or 10
local vendorPending = false

local function MerchantLink(index)
    if C_MerchantFrame and C_MerchantFrame.GetItemLink then
        local l = Try(C_MerchantFrame.GetItemLink, index)
        if l then return l end
    end
    return Try(_G.GetMerchantItemLink, index)
end

--- Merchant slot metadata: { price = copper|nil, isUsable = bool|nil }.
local function MerchantMeta(index)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = Try(C_MerchantFrame.GetItemInfo, index)
        if type(info) == "table" then
            local price = (not info.hasExtendedCost) and tonumber(info.price) or nil
            local usable = (info.isUsable ~= nil) and (info.isUsable == true) or nil
            return { price = price, isUsable = usable }
        end
    end
    local r = { Try(_G.GetMerchantItemInfo, index) }
    -- name, texture, price, quantity, numAvailable, isPurchasable, isUsable, extendedCost
    if r[1] == nil then return nil end
    local price = (not r[8]) and tonumber(r[3]) or nil
    local usable = (r[7] ~= nil) and (r[7] == true or r[7] == 1) or nil
    return { price = price, isUsable = usable }
end

--- True when the item's tooltip carries Blizzard's "Already known" line
--- (recipes, patterns, schematics, formulas, books, scrolls, mounts, pets).
local function IsKnownItem(link, linesOverride)
    local knownStr = string.lower(tostring(_G.ITEM_SPELL_KNOWN or "Already known"))
    if type(linesOverride) == "table" then
        for _, line in ipairs(linesOverride) do
            if type(line) == "string" then
                local clean = line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("%s+$", "")
                if string.lower(clean) == knownStr then return true end
            end
        end
        return false
    end
    if type(link) ~= "string" or link == "" then return false end
    if C_TooltipInfo and type(C_TooltipInfo.GetHyperlink) == "function" then
        local tip = Try(C_TooltipInfo.GetHyperlink, link)
        if type(tip) == "table" and type(tip.lines) == "table" then
            for _, ln in ipairs(tip.lines) do
                if type(ln) == "table" and type(ln.leftText) == "string"
                    and not (issecretvalue and issecretvalue(ln.leftText)) then
                    local clean = ln.leftText:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("%s+$", "")
                    if string.lower(clean) == knownStr then return true end
                end
            end
        end
    end
    return false
end

--- Classify a merchant item into one of:
---   "known"    — already learned recipe / pattern / book / scroll / mount
---   "unusable" — armor/weapon/class item this character cannot wear or use
---   "upgrade"  — strictly better equippable item you can wear
---   "trade"    — equippable trade-off (non-downgrade)
---   "normal"   — standard consumable, reagent, or wearable downgrade
function M.ClassifyVendorItem(index, link, ctx, money, metaOverride, linesOverride)
    if type(link) ~= "string" or link == "" then return { kind = "normal" } end
    if IsKnownItem(link, linesOverride) then
        return { kind = "known", reason = "already known" }
    end

    local meta = metaOverride
    if meta == nil and type(index) == "number" then
        meta = MerchantMeta(index)
    end
    local info = FullInfo(link)
    local isEquippable = info and info.equipLoc and EQUIP_SLOTS[info.equipLoc] ~= nil

    if isEquippable and ctx then
        local hasSkills = type(ctx.skills) == "table" and next(ctx.skills) ~= nil
        local canEq, why = CanEquip(info, ctx.level, ctx.skills)
        if not canEq then
            -- Grey out level-locked gear always, and unwearable armor/weapons
            -- when skill lines were actually loaded. Leave lighter-but-wearable
            -- armor (e.g. Cloth on a healer) visible.
            if (type(why) == "string" and why:find("^requires level"))
                or (hasSkills and (why == "armour type you cannot wear" or why == "untrained weapon type")) then
                return { kind = "unusable", reason = why }
            end
        end
        if meta and meta.isUsable == false then
            return { kind = "unusable", reason = "cannot use" }
        end

        local r = EvaluateLink(link, ctx)
        if r and r.verdict == "unchecked" then r = nil end
        if not r and canEq and TA.GearAdvice and type(TA.GearAdvice.IsUpgrade) == "function" then
            local okU, isUp = pcall(TA.GearAdvice.IsUpgrade, TA.GearAdvice, link)
            if okU and isUp == true then
                local slotList = SlotsFor(info.equipLoc, ctx.equipped, ctx.dualWield)
                local slotID = slotList and slotList[1]
                local cur = slotID and ctx.equipped and ctx.equipped[slotID]
                r = {
                    slot = (slotID and SLOT_NAME[slotID]) or tostring(info.equipLoc),
                    name = info.name, quality = info.quality, ilvl = info.ilvl or 0,
                    curName = cur and cur.info and cur.info.name,
                    verdict = "better",
                }
            end
        end
        if r then
            local price = meta and meta.price or nil
            r.short = (price and money and price > money) and (price - money) or nil
            return { kind = (r.verdict == "better") and "upgrade" or "trade", verdict = r }
        end
        return { kind = "normal" }
    end

    if meta and meta.isUsable == false then
        return { kind = "unusable", reason = "cannot use" }
    end
    return { kind = "normal" }
end

local function EnsureGlow(btn)
    if btn._taGlow then return btn._taGlow end
    local g = CreateFrame("Frame", nil, btn)
    g:SetPoint("TOPLEFT", btn, "TOPLEFT", -2, 2)
    g:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -2)
    g:SetFrameLevel((btn:GetFrameLevel() or 1) + 4)
    local edges = {}
    local top = g:CreateTexture(nil, "OVERLAY")
    top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(2)
    edges[1] = top
    local bot = g:CreateTexture(nil, "OVERLAY")
    bot:SetPoint("BOTTOMLEFT"); bot:SetPoint("BOTTOMRIGHT"); bot:SetHeight(2)
    edges[2] = bot
    local left = g:CreateTexture(nil, "OVERLAY")
    left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(2)
    edges[3] = left
    local right = g:CreateTexture(nil, "OVERLAY")
    right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT"); right:SetWidth(2)
    edges[4] = right
    g._edges = edges
    g:Hide()
    btn._taGlow = g
    return g
end

local function SetGlow(btn, r, gCol, bCol, aCol)
    local glow = btn._taGlow
    if r then
        glow = glow or EnsureGlow(btn)
        for _, edge in ipairs(glow._edges or {}) do
            if edge.SetColorTexture then edge:SetColorTexture(r, gCol, bCol, aCol or 0.95) end
        end
        glow:Show()
    elseif glow then
        glow:Hide()
    end
end

local function Badge(btn)
    if btn._taBadge then return btn._taBadge end
    local f = CreateFrame("Frame", nil, btn)
    f:SetSize(24, 12)
    f:SetPoint("TOPLEFT", btn, "TOPLEFT", -2, 2)
    f:SetFrameLevel((btn:GetFrameLevel() or 1) + 6)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(0.04, 0.06, 0.09, 0.88)
    f.text = f:CreateFontString(nil, "OVERLAY")
    f.text:SetFont(STANDARD_TEXT_FONT, 8, "OUTLINE")
    f.text:SetPoint("CENTER")
    f:Hide()
    btn._taBadge = f
    -- Tooltip line, added after Blizzard has drawn the item tooltip. HookScript
    -- runs after the original handler and never replaces it.
    btn:HookScript("OnEnter", function(self)
        local r = self._taVerdict
        if not (r and GameTooltip and GameTooltip:IsOwned(self)) then return end
        local head = (r.verdict == "better") and "|cFF4AE07AToonAge: upgrade|r"
            or "|cFFFFA633ToonAge: trade-off|r"
        local nameFS = _G["GameTooltipTextLeft1"]
        if nameFS and nameFS.GetText and nameFS.SetText then
            nameFS:SetText(U.MarkItemName(nameFS:GetText() or "",
                (r.verdict == "better") and "upgrade" or "sidegrade", true))
        end
        local ga = TA.GearAdvice
        local adviceTooltipOn = ga and ga.TooltipsOn and ga:TooltipsOn()
        if not adviceTooltipOn then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(head .. "  (" .. r.slot .. (r.curName and (", vs " .. r.curName) or ", empty slot") .. ")")
        end
        if r.diff then GameTooltip:AddLine(r.diff, 0.85, 0.85, 0.85, true) end
        if r.short then
            GameTooltip:AddLine("Not affordable yet: " .. (Try(GetMoneyString, r.short) or (r.short .. "c"))
                .. " short.", 1, 0.45, 0.4)
        end
        GameTooltip:Show()
    end)
    return f
end

local function VendorSlotVisual(i, btn, state)
    local row = _G["MerchantItem" .. i]
    local icon = (btn and btn.icon) or _G["MerchantItem" .. i .. "ItemButtonIconTexture"]
    if state == "known" then
        if row and row.SetAlpha then row:SetAlpha(0.38) end
        if icon and icon.SetDesaturated then icon:SetDesaturated(true) end
        SetGlow(btn, nil)
        local b = Badge(btn)
        b:SetSize(38, 12)
        b.text:SetText("|cFFB0BAC9KNOWN|r")
        b:Show()
    elseif state == "unusable" then
        if row and row.SetAlpha then row:SetAlpha(0.35) end
        if icon and icon.SetDesaturated then icon:SetDesaturated(true) end
        SetGlow(btn, nil)
        local b = Badge(btn)
        b:Hide()
    elseif state == "upgrade" then
        if row and row.SetAlpha then row:SetAlpha(1.0) end
        if icon and icon.SetDesaturated then icon:SetDesaturated(false) end
        SetGlow(btn, 0.29, 0.88, 0.48, 0.95)
        local b = Badge(btn)
        b:SetSize(22, 12)
        b.text:SetText("|cFF4AE07AUP|r")
        b:Show()
    elseif state == "trade" then
        if row and row.SetAlpha then row:SetAlpha(1.0) end
        if icon and icon.SetDesaturated then icon:SetDesaturated(false) end
        SetGlow(btn, 1.00, 0.65, 0.20, 0.85)
        local b = Badge(btn)
        b:SetSize(16, 12)
        b.text:SetText("|cFFFFA633~|r")
        b:Show()
    else
        if row and row.SetAlpha then row:SetAlpha(1.0) end
        if icon and icon.SetDesaturated then icon:SetDesaturated(false) end
        SetGlow(btn, nil)
        if btn and btn._taBadge then btn._taBadge:Hide() end
    end
end

local function MerchantNote()
    local mf = _G.MerchantFrame
    if not mf then return nil end
    if not mf._taNote then
        local fs = mf:CreateFontString(nil, "OVERLAY")
        fs:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
        fs:SetPoint("BOTTOMLEFT", mf, "BOTTOMLEFT", 16, 34)
        mf._taNote = fs
    end
    return mf._taNote
end

local function VendorHighlightsOn()
    return not (TA.db and TA.db.vendorHighlights == false)
end

local HideVendorFlags

function M:FlagVendor()
    vendorPending = false
    if not VendorHighlightsOn() then
        if HideVendorFlags then HideVendorFlags() end
        return
    end
    local mf = _G.MerchantFrame
    -- Only the buyback tab (2) is excluded. MEASURED on Forever 70205: the buy
    -- view does not report selectedTab == 1, so "== 1" skipped every vendor.
    local onBuyTab = mf and mf:IsShown() and mf.selectedTab ~= 2
    local page = (mf and tonumber(mf.page)) or 1
    local ctx = onBuyTab and JudgeContext() or nil
    local money = tonumber(Try(GetMoney)) or nil
    -- Counts for the window line AND for vendorProbe, so a silent vendor can
    -- be told apart: no buttons (frame names differ -> code fix) vs. links not
    -- read vs. scanned and nothing qualified (working as intended).
    local c = { buttons = 0, links = 0, better = 0, trade = 0, short = 0, known = 0, unusable = 0, none = 0 }
    for i = 1, MERCHANT_PER_PAGE do
        local btn = _G["MerchantItem" .. i .. "ItemButton"]
        if btn then
            c.buttons = c.buttons + 1
            local res = { kind = "normal" }
            if ctx then
                local index = (page - 1) * MERCHANT_PER_PAGE + i
                local link = MerchantLink(index)
                if link then
                    c.links = c.links + 1
                    res = M.ClassifyVendorItem(index, link, ctx, money)
                    if res.kind == "normal" then c.none = c.none + 1 end
                end
            end
            local r = res.verdict
            btn._taVerdict = r
            VendorSlotVisual(i, btn, onBuyTab and res.kind or "normal")
            local nameFS = _G["MerchantItem" .. i .. "Name"]
            if nameFS and nameFS.GetText and nameFS.SetText then
                local plain = (nameFS:GetText() or ""):gsub("|T.-|t", "")
                local mark = ""
                if r then
                    mark = U.GearMarkForVerdict((r.verdict == "better") and "upgrade" or "sidegrade", true)
                end
                nameFS:SetText(plain .. mark)
            end
            if res.kind == "upgrade" then
                c.better = c.better + 1
                if r and r.short then c.short = c.short + 1 end
            elseif res.kind == "trade" then
                c.trade = c.trade + 1
                if r and r.short then c.short = c.short + 1 end
            elseif res.kind == "known" then
                c.known = c.known + 1
            elseif res.kind == "unusable" then
                c.unusable = c.unusable + 1
            end
        end
    end
    local note = MerchantNote()
    if note then
        local dimmed = c.known + c.unusable
        if c.better + c.trade + dimmed > 0 then
            local parts = {}
            if c.better > 0 then
                parts[#parts + 1] = string.format("|cFF4AE07A%d upgrade%s|r", c.better, c.better == 1 and "" or "s")
            end
            if c.trade > 0 then
                parts[#parts + 1] = string.format("|cFFFFA633%d trade-off%s|r", c.trade, c.trade == 1 and "" or "s")
            end
            if dimmed > 0 then
                parts[#parts + 1] = string.format("|cFF9EA8B8%d dimmed|r", dimmed)
            end
            local tail = (c.short > 0) and string.format(" (%d not affordable yet)", c.short) or ""
            note:SetText("|cFFFFD100ToonAge|r: " .. table.concat(parts, ", ") .. tail)
            note:Show()
        else
            note:Hide()
        end
    end
    if TA.db then
        local why
        if not onBuyTab then why = "not on the buy tab"
        elseif c.buttons == 0 then why = "NO merchant buttons found -- frame names differ on this client (code fix)"
        elseif c.links == 0 then why = "buttons found but no item links read -- link API differs (code fix)"
        elseif c.better + c.trade + c.known + c.unusable == 0 then why = "working: scanned, nothing qualified"
        else why = "working: flagged items" end
        TA.db.vendorProbe = string.format("%s | %s | tab=%s page=%s buttons=%d links=%d better=%d trade=%d known=%d unusable=%d "
            .. "notAffordable=%d notOffered=%d | C_MerchantFrame.GetItemLink=%s GetMerchantItemLink=%s price=%s",
            date and date("%Y-%m-%d %H:%M") or "?", why, tostring(mf and mf.selectedTab), tostring(mf and mf.page),
            c.buttons, c.links, c.better, c.trade, c.known, c.unusable, c.short, c.none,
            tostring(C_MerchantFrame and C_MerchantFrame.GetItemLink ~= nil),
            tostring(_G.GetMerchantItemLink ~= nil),
            (C_MerchantFrame and C_MerchantFrame.GetItemInfo) and "C_MerchantFrame.GetItemInfo"
                or (_G.GetMerchantItemInfo and "GetMerchantItemInfo" or "none"))
    end
end

local function QueueVendor()
    if vendorPending then return end
    vendorPending = true
    C_Timer.After(0.1, function() pcall(M.FlagVendor, M) end)
end

HideVendorFlags = function()
    for i = 1, MERCHANT_PER_PAGE do
        local btn = _G["MerchantItem" .. i .. "ItemButton"]
        if btn then
            btn._taVerdict = nil
            VendorSlotVisual(i, btn, "normal")
        end
        local nameFS = _G["MerchantItem" .. i .. "Name"]
        if nameFS and nameFS.GetText and nameFS.SetText then
            nameFS:SetText((nameFS:GetText() or ""):gsub("|T.-|t", ""))
        end
    end
    local mf = _G.MerchantFrame
    if mf and mf._taNote then mf._taNote:Hide() end
end

local CACHE_INVALIDATE_EVENTS = {
    BAG_UPDATE                    = true,
    BAG_UPDATE_DELAYED            = true,
    PLAYER_EQUIPMENT_CHANGED      = true,
    UNIT_INVENTORY_CHANGED        = true,
    SOCKET_INFO_UPDATE            = true,
    UPDATE_INVENTORY_ALERTS       = true,
    PLAYER_TALENT_UPDATE          = true,
    TRAIT_CONFIG_UPDATED          = true,
    ACTIVE_TALENT_GROUP_CHANGED   = true,
    PLAYER_SPECIALIZATION_CHANGED = true,
    CHARACTER_POINTS_CHANGED      = true,
    PLAYER_LEVEL_UP               = true,
    SKILL_LINES_CHANGED           = true,
    GET_ITEM_INFO_RECEIVED        = true,
    ITEM_DATA_LOAD_RESULT         = true,
    QUEST_TURNED_IN               = true,
    PLAYER_ENTERING_WORLD         = true,
}

function M:OnEvent(event)
    if CACHE_INVALIDATE_EVENTS[event] then
        local hadUnchecked = self._scanCache and self._scanCache.hasUnchecked
        self:InvalidateCache(event)
        if event == "BAG_UPDATE" then
            return
        end
        if event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
            if _G.MerchantFrame and _G.MerchantFrame:IsShown() then QueueVendor() end
            if TA.GearAdvice and TA.GearAdvice.OnGearEvent then
                pcall(TA.GearAdvice.OnGearEvent, TA.GearAdvice, event)
            end
            if hadUnchecked and TA.QueueUIRefresh then TA:QueueUIRefresh(event) end
            return
        end
    end
    if TA.GearAdvice and TA.GearAdvice.OnGearEvent then
        pcall(TA.GearAdvice.OnGearEvent, TA.GearAdvice, event)
    end
    if event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
        -- Page turns and the buy/buyback tabs redraw through MerchantFrame_Update
        -- / MerchantFrame_UpdateMerchantInfo; hooked once, after the fact.
        if not self._merchantHooked then
            self._merchantHooked = true
            if type(_G.MerchantFrame_Update) == "function" then
                hooksecurefunc("MerchantFrame_Update", QueueVendor)
            end
            if type(_G.MerchantFrame_UpdateMerchantInfo) == "function" then
                hooksecurefunc("MerchantFrame_UpdateMerchantInfo", QueueVendor)
            end
        end
        QueueVendor()
        return
    elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" or event == "TRADE_SKILL_UPDATE"
        or event == "CRAFT_SHOW" or event == "CRAFT_UPDATE" then
        QueueRecipes()
        return
    elseif event == "PLAYER_MONEY" then
        if _G.MerchantFrame and _G.MerchantFrame:IsShown() then QueueVendor() end
        return
    elseif event == "MERCHANT_CLOSED" then
        HideVendorFlags()
        return
    end
    -- Gear or skills changed with the vendor open: the verdicts changed too.
    if _G.MerchantFrame and _G.MerchantFrame:IsShown() then QueueVendor() end
    if TA.QueueUIRefresh then TA:QueueUIRefresh(event) end
end

M.Events = {
    -- PLAYER_AVG_ITEM_LEVEL_UPDATE is gone on purpose: this tab computes its
    -- own average from the equipped slots, so the client's figure changing is
    -- not news, and the event fires often enough to be felt as the view
    -- jumping while you read.
    "PLAYER_EQUIPMENT_CHANGED",
    "UNIT_INVENTORY_CHANGED",
    "SOCKET_INFO_UPDATE",
    "UPDATE_INVENTORY_ALERTS",
    -- Bag contents feed the "in your bags" check.
    "BAG_UPDATE",
    "BAG_UPDATE_DELAYED",
    "SKILL_LINES_CHANGED",
    "PLAYER_LEVEL_UP",
    "PLAYER_TALENT_UPDATE",
    "TRAIT_CONFIG_UPDATED",
    "ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_SPECIALIZATION_CHANGED",
    "CHARACTER_POINTS_CHANGED",
    "QUEST_TURNED_IN",
    "PLAYER_ENTERING_WORLD",
    -- Vendor flags.
    "MERCHANT_SHOW", "MERCHANT_UPDATE", "MERCHANT_CLOSED", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT",
    "PLAYER_MONEY",   -- selling junk can make a flagged item affordable
    -- Suggestion arrows. Missing events are recorded, not thrown.
    "LOOT_OPENED", "LOOT_SLOT_CHANGED", "LOOT_CLOSED",
    "QUEST_COMPLETE", "QUEST_ITEM_UPDATE", "QUEST_FINISHED",
    "PLAYER_REGEN_ENABLED",
    -- Recipe recording (absorbed if this client lacks any of them).
    "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_UPDATE", "CRAFT_SHOW", "CRAFT_UPDATE",
}

return M
