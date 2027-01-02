-- ToonAge/Modules/Vanilla/Gear.lua  (Classic Era / Hardcore / SoD — 11509)
--
-- Anniversary-style Gear advisor for Classic Era, Classic Hardcore, and Season
-- of Discovery: equipped slots, enchants via TooltipScan, Lv 60 role stat
-- summary, armor-type check (skipping Cloaks/Shirts/Tabards), and bag upgrade scan.

local TA = ToonAge
local U  = TA.Utils

local M = {}
TA:RegisterModule("Gear", M)

local SLOTS = {
    { id = 1,  label = "Head" },
    { id = 2,  label = "Neck" },
    { id = 3,  label = "Shoulder" },
    { id = 15, label = "Back" },
    { id = 5,  label = "Chest" },
    { id = 9,  label = "Wrist" },
    { id = 10, label = "Hands" },
    { id = 6,  label = "Waist" },
    { id = 7,  label = "Legs" },
    { id = 8,  label = "Feet" },
    { id = 11, label = "Finger 1" },
    { id = 12, label = "Finger 2" },
    { id = 13, label = "Trinket 1" },
    { id = 14, label = "Trinket 2" },
    { id = 16, label = "Main Hand" },
    { id = 17, label = "Off Hand" },
    { id = 18, label = "Ranged / Relic" },
}

local EQUIP_MAP = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 },
    INVTYPE_CLOAK = { 15 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_WAIST = { 6 },
    INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_FINGER = { 11, 12 },
    INVTYPE_TRINKET = { 13, 14 }, INVTYPE_WEAPON = { 16, 17 },
    INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 },
    INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 },
    INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}

local function Try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local res = { pcall(fn, ...) }
    if not res[1] then return nil end
    return select(2, unpack(res))
end

local function ItemStats(link)
    if not link then return {} end
    local fn = (C_Item and C_Item.GetItemStats) or GetItemStats
    if type(fn) ~= "function" then return {} end
    local tbl = Try(fn, link)
    return type(tbl) == "table" and tbl or {}
end

local function ScoreLink(link, weights)
    if not link or type(weights) ~= "table" then return 0 end
    local stats = ItemStats(link)
    local total = 0
    for k, v in pairs(stats) do
        local w = weights[k]
        if w and type(v) == "number" then
            total = total + (v * w)
        end
    end
    return total
end

local CLASS_MAX_ARMOR = {
    MAGE = 1, PRIEST = 1, WARLOCK = 1,
    ROGUE = 2, DRUID = 2,
    HUNTER = 3, SHAMAN = 3,
    WARRIOR = 4, PALADIN = 4,
}
local CLASS_SHIELDS    = { WARRIOR = true, PALADIN = true, SHAMAN = true }
local CLASS_DUAL_WIELD = { WARRIOR = true, ROGUE = true, HUNTER = true }
local CLASS_RELIC_SUB  = { [7] = "PALADIN", [8] = "DRUID", [9] = "SHAMAN" }
local CLASS_WEAPONS = {
    WARRIOR = { ["One-Handed Axes"]=1, ["Two-Handed Axes"]=1, ["One-Handed Swords"]=1, ["Two-Handed Swords"]=1, ["One-Handed Maces"]=1, ["Two-Handed Maces"]=1, ["Daggers"]=1, ["Fist Weapons"]=1, ["Polearms"]=1, ["Staves"]=1, ["Bows"]=1, ["Crossbows"]=1, ["Guns"]=1, ["Thrown"]=1 },
    PALADIN = { ["One-Handed Axes"]=1, ["Two-Handed Axes"]=1, ["One-Handed Swords"]=1, ["Two-Handed Swords"]=1, ["One-Handed Maces"]=1, ["Two-Handed Maces"]=1, ["Polearms"]=1 },
    HUNTER  = { ["One-Handed Axes"]=1, ["Two-Handed Axes"]=1, ["One-Handed Swords"]=1, ["Two-Handed Swords"]=1, ["Daggers"]=1, ["Fist Weapons"]=1, ["Polearms"]=1, ["Staves"]=1, ["Bows"]=1, ["Crossbows"]=1, ["Guns"]=1, ["Thrown"]=1 },
    ROGUE   = { ["One-Handed Swords"]=1, ["One-Handed Maces"]=1, ["Daggers"]=1, ["Fist Weapons"]=1, ["Bows"]=1, ["Crossbows"]=1, ["Guns"]=1, ["Thrown"]=1 },
    PRIEST  = { ["One-Handed Maces"]=1, ["Daggers"]=1, ["Staves"]=1, ["Wands"]=1 },
    SHAMAN  = { ["One-Handed Axes"]=1, ["Two-Handed Axes"]=1, ["One-Handed Maces"]=1, ["Two-Handed Maces"]=1, ["Daggers"]=1, ["Fist Weapons"]=1, ["Staves"]=1 },
    MAGE    = { ["One-Handed Swords"]=1, ["Daggers"]=1, ["Staves"]=1, ["Wands"]=1 },
    WARLOCK = { ["One-Handed Swords"]=1, ["Daggers"]=1, ["Staves"]=1, ["Wands"]=1 },
    DRUID   = { ["One-Handed Maces"]=1, ["Two-Handed Maces"]=1, ["Daggers"]=1, ["Fist Weapons"]=1, ["Staves"]=1 },
}

local function CanWear(classToken, level, equipLoc, itemSubType, classID, subClassID)
    if not classToken then return true end
    if classID == 4 and type(subClassID) == "number" then
        if subClassID == 6 then return CLASS_SHIELDS[classToken] == true end
        if CLASS_RELIC_SUB[subClassID] then return CLASS_RELIC_SUB[subClassID] == classToken end
        if subClassID >= 1 and subClassID <= 4 and equipLoc ~= "INVTYPE_CLOAK" then
            local maxSub = CLASS_MAX_ARMOR[classToken] or 4
            if (classToken == "WARRIOR" or classToken == "PALADIN") and level < 40 then maxSub = 3 end
            if (classToken == "HUNTER"  or classToken == "SHAMAN")  and level < 40 then maxSub = 2 end
            if subClassID > maxSub then return false end
        end
    elseif classID == 2 and type(itemSubType) == "string" then
        local allowed = CLASS_WEAPONS[classToken]
        if allowed and not allowed[itemSubType] then return false end
        if equipLoc == "INVTYPE_WEAPONOFFHAND" and not CLASS_DUAL_WIELD[classToken] then return false end
    end
    return true
end

function M:Render(content, side)
    local L = TA.Layout
    if not L then return end
    if L.CharacterSidebar then L:CharacterSidebar(side) end

    local D = TA.Data and TA.Data.VanillaStats
    local role = (U and U.InferRole) and U.InferRole() or "MELEE"
    local rInfo = (D and D.roles and (D.roles[role] or D.roles.MELEE)) or { label = role, summary = "", weights = {} }
    local _, classToken = Try(UnitClass, "player")
    local playerLv = tonumber(Try(UnitLevel, "player")) or 60

    local y = -8
    y = L:SectionHeader(content, y, "Gear & Scoring", "Role: " .. rInfo.label)
    if rInfo.summary and rInfo.summary ~= "" then
        y = L:Paragraph(content, y, rInfo.summary, { size = 9, color = L.C_SECONDARY })
    end

    -- Equipped slots + score cache for bag comparison
    local slotScores = {}
    local slotHidden = {}
    local wearing2H = false
    local equippedRows = {}
    for _, s in ipairs(SLOTS) do
        local link = Try(GetInventoryItemLink, "player", s.id)
        local score = ScoreLink(link, rInfo.weights)
        slotScores[s.id] = score
        local _, _, _, ilvl, _, _, _, _, equipLoc = link and Try(GetItemInfo, link) or nil
        if s.id == 16 and equipLoc == "INVTYPE_2HWEAPON" then wearing2H = true end
        if link and TA.TooltipScan and TA.TooltipScan.HasHiddenValue then
            local okH, hidden = pcall(TA.TooltipScan.HasHiddenValue, TA.TooltipScan, link, score, equipLoc)
            if okH and hidden then slotHidden[s.id] = true end
        end
        equippedRows[#equippedRows + 1] = {
            slot = s,
            link = link,
            ilvl = tonumber(ilvl),
            score = score,
            hidden = slotHidden[s.id],
        }
    end

    -- Scan bags for clear stat upgrades (enforcing class usability, 2H vs MH+OH, and hidden procs)
    local upgrades = {}
    local numSlotsFn = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    local itemLinkFn = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink
    if type(numSlotsFn) == "function" and type(itemLinkFn) == "function" then
        for bag = 0, 4 do
            local n = tonumber(Try(numSlotsFn, bag)) or 0
            for slot = 1, n do
                local link = Try(itemLinkFn, bag, slot)
                if link then
                    local _, _, _, _, reqLv, _, itemSubType, _, equipLoc, _, _, classID, subClassID = Try(GetItemInfo, link)
                    local targets = equipLoc and EQUIP_MAP[equipLoc]
                    if targets and (not reqLv or reqLv <= playerLv)
                        and CanWear(classToken, playerLv, equipLoc, itemSubType, classID, subClassID) then
                        local bagScore = ScoreLink(link, rInfo.weights)
                        local bagHidden = false
                        if TA.TooltipScan and TA.TooltipScan.HasHiddenValue then
                            local okH, h = pcall(TA.TooltipScan.HasHiddenValue, TA.TooltipScan, link, bagScore, equipLoc)
                            if okH and h then bagHidden = true end
                        end
                        if bagScore > 0 and not bagHidden then
                            local baseline
                            if equipLoc == "INVTYPE_2HWEAPON" then
                                if not (slotHidden[16] or slotHidden[17]) then
                                    baseline = (slotScores[16] or 0) + (slotScores[17] or 0)
                                end
                            else
                                for _, sid in ipairs(targets) do
                                    local skipOH = (sid == 17) and (wearing2H
                                        or (equipLoc == "INVTYPE_WEAPON" and classToken and not CLASS_DUAL_WIELD[classToken]))
                                    if not skipOH and not slotHidden[sid] then
                                        local sc = slotScores[sid] or 0
                                        if baseline == nil or sc < baseline then baseline = sc end
                                    end
                                end
                            end
                            if baseline ~= nil then
                                local delta = bagScore - baseline
                                if delta >= 1 then
                                    upgrades[#upgrades + 1] = { link = link, delta = delta }
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    if #upgrades > 0 then
        table.sort(upgrades, function(a, b) return a.delta > b.delta end)
        y = L:Divider(content, y)
        y = L:SectionHeader(content, y, "Upgrades in Your Bags", string.format("%d found", #upgrades))
        for i = 1, math.min(#upgrades, 8) do
            y = L:DataRow(content, y, {
                label = upgrades[i].link,
                value = string.format("+%.1f", upgrades[i].delta),
                status = "good",
            })
        end
    end

    y = L:Divider(content, y)
    y = L:SectionHeader(content, y, "Equipped Gear")
    for _, r in ipairs(equippedRows) do
        local val = r.link
            and (r.ilvl and string.format("ilvl %d · %.1f", r.ilvl, r.score) or string.format("%.1f", r.score))
            or "Empty"
        y = L:DataRow(content, y, {
            label = r.slot.label .. " — " .. (r.link or "|cFF777777(empty)|r"),
            value = val,
            status = r.link and "neutral" or "dim",
        })
    end

    L:Finish(content, y)
end

return M
