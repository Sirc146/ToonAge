-- ToonAge/Core/TooltipScan.lua (Anniversary — TBC Classic / 20506)
-- Reads item tooltip lines to find the value GetItemStats cannot see.
--
-- ─── THE BUG THIS EXISTS TO FIX ─────────────────────────────────────────────
--
-- GetItemStats returns STATIC stats only. It returns nothing at all for:
--
--     "Use: Increases attack power by 278 for 20 sec."
--     "Chance on hit: Increases haste rating by 325 for 10 sec."
--     "Equip: Your melee attacks have a chance to ..."
--
-- Which is to say: it returns nothing for the part of a TBC trinket that makes
-- it a TBC trinket. Bloodlust Brooch, Icon of the Silver Crescent, Dragonspine
-- Trophy and Darkmoon Card: Crusade all carry little or no static stat budget —
-- their entire power is in a line GetItemStats never reports.
--
-- Before this file existed, Modules/Gear/Gear.lua scored those at or near zero
-- and would rank a best-in-slot trinket BELOW a green with +8 Stamina, then
-- offer the green as an upgrade. That is not a cosmetic ranking error; it is the
-- addon confidently recommending a downgrade, with no error and no warning.
--
-- The fix is NOT to guess what an on-use is worth. Estimating "278 attack power
-- for 20 seconds on a 2 minute cooldown" requires knowing your rotation, your
-- other cooldowns and the fight length, and a made-up number would be worse than
-- no number because it would look authoritative.
--
-- The fix is to DETECT that unscoreable value is present, mark the item, and
-- refuse to rank it against items that were scored fully. An honest "cannot
-- compare this" beats a confident wrong answer.
--
-- ─── LOCALE ─────────────────────────────────────────────────────────────────
--
-- Matching is done against Blizzard's own localized globals — ITEM_SPELL_TRIGGER_ONUSE
-- and friends — not against hardcoded English. Those globals hold "Use:" on an
-- English client and the correct translation elsewhere, so this works in any
-- locale. English strings appear only as a fallback if a global is missing.

local TA = ToonAge
local U  = TA.Utils

local T = {}
TA.TooltipScan = T

-- ── The scanning tooltip ─────────────────────────────────────────────
-- A hidden tooltip of our own. Using GameTooltip directly would flicker the
-- player's real tooltip and fight with any other addon that hooks it.
local scanner

local function GetScanner()
    if scanner then return scanner end
    local ok, frame = pcall(CreateFrame, "GameTooltip", "ToonAgeScanTooltip", nil, "GameTooltipTemplate")
    if not ok or not frame then return nil end
    frame:SetOwner(WorldFrame, "ANCHOR_NONE")
    scanner = frame
    return scanner
end

-- Localized trigger strings, with English fallbacks.
local function Trigger(globalName, fallback)
    local v = _G[globalName]
    if type(v) == "string" and v ~= "" then return v end
    return fallback
end

local ON_USE   = Trigger("ITEM_SPELL_TRIGGER_ONUSE",  "Use:")
local ON_PROC  = Trigger("ITEM_SPELL_TRIGGER_ONPROC", "Chance on hit:")
-- Added 2026-09-23 for the Forever gear tab. An "Equip:" line is not always
-- unscoreable the way a Use: or a proc is -- modern clients fold some of them
-- into ITEM_MOD_SPELL_POWER and friends -- so it is captured as TEXT and
-- reported separately, and HasHiddenValue below deliberately does not treat it
-- as hidden value. Displaying it twice is a cosmetic bug; counting it twice
-- would be a wrong number.
local ON_EQUIP = Trigger("ITEM_SPELL_TRIGGER_ONEQUIP", "Equip:")
local UNIQUE   = Trigger("ITEM_UNIQUE",               "Unique")
local UNIQUE_EQ= Trigger("ITEM_UNIQUE_EQUIPPABLE",    "Unique-Equipped")
local BIND_BOE = Trigger("ITEM_BIND_ON_EQUIP",       "Binds when equipped")
local BIND_SOUL= Trigger("ITEM_SOULBOUND",            "Soulbound")
local BIND_BOP = Trigger("ITEM_BIND_ON_PICKUP",       "Binds when picked up")

local function IsSecretVal(v)
    if v == nil then return false end
    if U and type(U.IsSecret) == "function" then
        local ok, s = pcall(U.IsSecret, v)
        if ok and s == true then return true end
    end
    if type(issecretvalue) == "function" then
        local ok, s = pcall(issecretvalue, v)
        if ok and s == true then return true end
    end
    return false
end

--- Read every left-hand tooltip line for an item link.
--- Uses zero-taint C_TooltipInfo.GetHyperlink first when present, falling back
--- to the hidden ToonAgeScanTooltip scanner.
--- @return table lines, boolean ok
function T:ReadLines(link)
    if not link then return {}, false end

    if type(C_TooltipInfo) == "table" and type(C_TooltipInfo.GetHyperlink) == "function" then
        local okInfo, info = pcall(C_TooltipInfo.GetHyperlink, link)
        if okInfo and type(info) == "table" and type(info.lines) == "table" and #info.lines > 0 then
            local lines = {}
            for i = 1, #info.lines do
                local row = info.lines[i]
                local text = type(row) == "table" and row.leftText or nil
                if not IsSecretVal(text) and type(text) == "string" and text ~= "" then
                    lines[#lines + 1] = text
                end
            end
            if #lines > 1 then
                return lines, true
            end
        end
    end

    local tip = GetScanner()
    if not tip then return {}, false end

    local ok = pcall(function()
        tip:ClearLines()
        tip:SetOwner(WorldFrame, "ANCHOR_NONE")
        tip:SetHyperlink(link)
    end)
    if not ok then return {}, false end

    local lines = {}
    local n = tip:NumLines() or 0
    for i = 1, n do
        local fs = _G["ToonAgeScanTooltipTextLeft" .. i]
        local text = fs and fs:GetText()
        if not IsSecretVal(text) and type(text) == "string" and text ~= "" then
            lines[#lines + 1] = text
        end
    end

    -- A tooltip with one line means the item is not in the client's cache yet.
    -- Report that rather than concluding "this item has no effects".
    -- WARN: this heuristic assumes every cached item tooltip has 2+ left lines.
    -- A genuinely minimal item (no bind text, no item level/type line shown,
    -- nothing but the name) would report n == 1 while fully cached, and gets
    -- permanently misread as "not cached yet" here — GetItemFlags then returns
    -- all-false with cached=false, and HasHiddenValue reports "the client has
    -- not cached this item yet" forever for that item, never re-checking since
    -- nothing about a truly 1-line tooltip changes on a later scan.
    return lines, (n > 1)
end

--- Flags describing value the stat scorer cannot see, plus bind state and live
--- set-bonus info parsed directly from the item tooltip (no static set DB).
--- @return table {hasUse, hasProc, hasEquip, unique, uniqueEquipped, isBoE, isSoulbound, setName, setEquipped, setMax, setBonuses, cached, effectLines}
function T:GetItemFlags(link)
    local result = {
        hasUse = false, hasProc = false, hasEquip = false,
        unique = false, uniqueEquipped = false,
        isBoE = false, isSoulbound = false,
        setName = nil, setEquipped = nil, setMax = nil, setBonuses = {},
        cached = false, effectLines = {},
    }
    if not link then return result end

    local lines, cached = self:ReadLines(link)
    result.cached = cached
    if not cached then return result end

    for _, text in ipairs(lines) do
        if ON_USE ~= "" and text:find(ON_USE, 1, true) then
            result.hasUse = true
            result.effectLines[#result.effectLines + 1] = text
        elseif ON_PROC ~= "" and text:find(ON_PROC, 1, true) then
            result.hasProc = true
            result.effectLines[#result.effectLines + 1] = text
        elseif ON_EQUIP ~= "" and text:find(ON_EQUIP, 1, true) then
            result.hasEquip = true
            result.effectLines[#result.effectLines + 1] = text
        end

        if UNIQUE_EQ ~= "" and text:find(UNIQUE_EQ, 1, true) then
            result.uniqueEquipped = true
        elseif UNIQUE ~= "" and text == UNIQUE then
            result.unique = true
        end

        if BIND_BOE ~= "" and text:find(BIND_BOE, 1, true) then
            result.isBoE = true
        elseif (BIND_SOUL ~= "" and text:find(BIND_SOUL, 1, true))
            or (BIND_BOP ~= "" and text:find(BIND_BOP, 1, true)) then
            result.isSoulbound = true
        end

        if not result.setName then
            local sName, sCur, sMax = text:match("^(.+) %((%d+)/(%d+)%)$")
            if sName and sCur and sMax then
                result.setName = sName
                result.setEquipped = tonumber(sCur)
                result.setMax = tonumber(sMax)
            end
        end
        local need = text:match("^%((%d+)%) Set:") or text:match("^Set %((%d+)%):")
        if need then
            result.setBonuses[#result.setBonuses + 1] = {
                count = tonumber(need),
                text = text,
            }
        end
    end

    return result
end

--- Does this item carry value the stat scorer provably cannot account for?
---
--- Two independent signals, because either alone misses cases:
---   1. An explicit Use: or Chance on hit: line. Definitive.
---   2. A trinket that scored zero. Trinkets with genuinely no value do not
---      exist at usable quality, so a zero score on a trinket IS the evidence
---      that its worth lives somewhere GetItemStats does not look — including
---      "Equip:" proc lines, which carry no static stats and are easy to miss.
--- @return boolean unscoreable, string|nil reason
function T:HasHiddenValue(link, score, equipLoc)
    local flags = self:GetItemFlags(link)

    if not flags.cached then
        return true, "the client has not cached this item yet"
    end
    if flags.hasUse then
        return true, "it has an on-use effect, which no stat weight can price"
    end
    if flags.hasProc then
        return true, "it has a proc, whose value depends on your rotation and weapon speed"
    end
    if equipLoc == "INVTYPE_TRINKET" and (score or 0) <= 0 then
        return true, "it is a trinket with no static stats — its value is entirely in an effect"
    end

    return false, nil
end
