-- ToonAge/Modules/Gear.lua (Classic — MoP 5.4.x / Interface 50504)
-- Gear scoring with stat weights. Core gear evaluation.
-- Adapted from Retail version:
--   - No corruption/domination sockets (retail-only systems)
--   - No C_Container (uses Classic globals)
--   - No C_Item.GetItemStats (uses GetItemStats global)
--   - No C_CurrencyInfo (MoP currencies handled differently)
--   - No Versatility stat
--   - Added Hit/Expertise to stat scoring
--   - No TooltipDataProcessor (uses legacy tooltip hooks)
--   - Uses TA.Data.StatWeights for weights

local TA   = ToonAge
local U    = TA.Utils
local SW   = TA.Data.StatWeights

local Gear = {}
TA:RegisterModule("Gear", Gear)

-- ── State ─────────────────────────────────────────────────────────────
Gear.frames       = {}
Gear.sideFrames   = {}
Gear.viewMode     = "player"
Gear.selectedSlot = nil
Gear.bagCache     = { time = 0, items = {} }

-- ── Slot definitions (canonical WoW inventory slot IDs) ───────────────
local CORE_GRID_SLOTS = {
    { slotID = 1,  name = "Head" },
    { slotID = 2,  name = "Neck" },
    { slotID = 3,  name = "Shoulder" },
    { slotID = 15, name = "Back",      isEnchantable = true },
    { slotID = 5,  name = "Chest",     isEnchantable = true },
    { slotID = 9,  name = "Wrist",     isEnchantable = true },
    { slotID = 10, name = "Hands",     isEnchantable = true },
    { slotID = 6,  name = "Waist" },
    { slotID = 7,  name = "Legs",      isEnchantable = true },
    { slotID = 8,  name = "Feet",      isEnchantable = true },
    { slotID = 11, name = "Ring 1",    isRing = true,    ringIdx = 1 },
    { slotID = 12, name = "Ring 2",    isRing = true,    ringIdx = 2 },
    { slotID = 13, name = "Trinket 1", isTrinket = true, triIdx  = 1 },
    { slotID = 14, name = "Trinket 2", isTrinket = true, triIdx  = 2 },
    { slotID = 16, name = "Main Hand", isEnchantable = true },
    { slotID = 17, name = "Off Hand",  isEnchantable = true },
}

-- ── Armor proficiency ─────────────────────────────────────────────────
local PRIMARY_ARMOR_TYPE = 1

-- Armor proficiency in MoP (armor subclass IDs: 1 Cloth, 2 Leather, 3 Mail, 4 Plate):
--   Warrior/Paladin wear Mail until they learn Plate at 40; Hunter/Shaman wear
--   Leather until Mail at 40 (Wowhead MoP Classic spell 8737); Death Knights
--   start at 55 in Plate. Armor Specialization (+5% primary stat for wearing
--   only your class armor type) is learned at 50, so below 50 lighter armor
--   with better stats is a legitimate upgrade.
local ARMOR_SPEC_LEVEL = 50
local function MaxArmorType(cls, level)
    level = level or 90
    if cls == "DEATHKNIGHT" then return 4 end
    if cls == "WARRIOR" or cls == "PALADIN" then return level >= 40 and 4 or 3 end
    if cls == "HUNTER"  or cls == "SHAMAN"  then return level >= 40 and 3 or 2 end
    if cls == "ROGUE"   or cls == "DRUID"   or cls == "MONK" then return 2 end
    return 1  -- Cloth (Mage, Warlock, Priest)
end

local function ResolveArmorType()
    local _, cls = UnitClass("player")
    return MaxArmorType(cls, UnitLevel("player"))
end

-- true if an armor piece (itemClassID 4, body slot) of this subclass should be
-- considered for the player at their current level.
local function ArmorSubclassAllowed(subClassID, cls, level)
    if not subClassID or subClassID < 1 or subClassID > 4 then return true end
    if not cls then cls = select(2, UnitClass("player")) end
    level = level or UnitLevel("player") or 1
    local maxType = MaxArmorType(cls, level)
    if subClassID > maxType then return false end
    if level >= ARMOR_SPEC_LEVEL then return subClassID == maxType end
    return true
end

Gear.MaxArmorType = MaxArmorType
Gear.ArmorSubclassAllowed = ArmorSubclassAllowed

-- ── Helpers ───────────────────────────────────────────────────────────
local function CleanProxyValue(val)
    if not val then return 0 end
    if type(val) == "number" then return val end
    return tonumber(tostring(val):match("([%d%.%-]+)")) or 0
end


-- ── Item scoring ──────────────────────────────────────────────────────
-- MoP stats: STR, AGI, INT, SPI, STAM, HIT, EXP, CRIT, HASTE, MASTERY
-- No Versatility, no Corruption, no Domination sockets.
local function CalculateItemScore(itemLink, specID, mode)
    if not itemLink then return 0 end
    -- Callers such as AutoEquip pass only the link: default to the active
    -- spec and the character's PvE/PvP mode instead of returning 0.
    specID = specID or U.GetPlayerSpec()
    mode   = mode or (TA.charDB and TA.charDB.pvxMode) or "pve"
    if not specID then return 0 end

    -- GetItemStats is a global in Classic, returns a table of stat keys
    local rawStats = GetItemStats(itemLink) or {}
    local stats = {
        INT     = CleanProxyValue(rawStats["ITEM_MOD_INTELLECT_SHORT"]),
        AGI     = CleanProxyValue(rawStats["ITEM_MOD_AGILITY_SHORT"]),
        STR     = CleanProxyValue(rawStats["ITEM_MOD_STRENGTH_SHORT"]),
        SPI     = CleanProxyValue(rawStats["ITEM_MOD_SPIRIT_SHORT"]),
        STAM    = CleanProxyValue(rawStats["ITEM_MOD_STAMINA_SHORT"]),
        CRIT    = CleanProxyValue(rawStats["ITEM_MOD_CRIT_RATING_SHORT"]),
        HASTE   = CleanProxyValue(rawStats["ITEM_MOD_HASTE_RATING_SHORT"]),
        MASTERY = CleanProxyValue(rawStats["ITEM_MOD_MASTERY_RATING_SHORT"]),
        HIT     = CleanProxyValue(rawStats["ITEM_MOD_HIT_RATING_SHORT"]),
        EXP     = CleanProxyValue(rawStats["ITEM_MOD_EXPERTISE_RATING_SHORT"]),
        DODGE   = CleanProxyValue(rawStats["ITEM_MOD_DODGE_RATING_SHORT"]),
        PARRY   = CleanProxyValue(rawStats["ITEM_MOD_PARRY_RATING_SHORT"]),
        RESIL    = CleanProxyValue(rawStats["ITEM_MOD_RESILIENCE_RATING_SHORT"]),
        PVPPOWER = CleanProxyValue(rawStats["ITEM_MOD_PVP_POWER_SHORT"]),
        SP       = CleanProxyValue(rawStats["ITEM_MOD_SPELL_POWER_SHORT"]),
        DPS      = CleanProxyValue(rawStats["ITEM_MOD_DAMAGE_PER_SECOND_SHORT"]),
    }

    local total = 0
    for _, v in pairs(stats) do total = total + v end

    if total == 0 then
        -- No recognized stat budget (proc trinkets, etc.) — fall back to ilvl
        local ilvl = U.GetItemIlvl(itemLink) or 0
        return ilvl * 3
    end

    return CleanProxyValue(SW:ScoreItem(stats, specID, mode))
end

-- Expose for tooltip hook
Gear.CalculateItemScore = CalculateItemScore


local CLASS_USES_SHIELD = { WARRIOR = true, PALADIN = true, SHAMAN = true }
local CLASS_DUAL_WIELD  = { WARRIOR = true, ROGUE = true, DEATHKNIGHT = true, SHAMAN = true, MONK = true }
local CLASS_WEAPONS = {
    WARRIOR     = { ["One-Handed Axes"]=1, ["Two-Handed Axes"]=1, ["One-Handed Swords"]=1, ["Two-Handed Swords"]=1, ["One-Handed Maces"]=1, ["Two-Handed Maces"]=1, ["Daggers"]=1, ["Fist Weapons"]=1, ["Polearms"]=1, ["Staves"]=1 },
    PALADIN     = { ["One-Handed Axes"]=1, ["Two-Handed Axes"]=1, ["One-Handed Swords"]=1, ["Two-Handed Swords"]=1, ["One-Handed Maces"]=1, ["Two-Handed Maces"]=1, ["Polearms"]=1 },
    DEATHKNIGHT = { ["One-Handed Axes"]=1, ["Two-Handed Axes"]=1, ["One-Handed Swords"]=1, ["Two-Handed Swords"]=1, ["One-Handed Maces"]=1, ["Two-Handed Maces"]=1, ["Polearms"]=1 },
    HUNTER      = { ["Bows"]=1, ["Crossbows"]=1, ["Guns"]=1 },
    ROGUE       = { ["One-Handed Axes"]=1, ["One-Handed Swords"]=1, ["One-Handed Maces"]=1, ["Daggers"]=1, ["Fist Weapons"]=1 },
    PRIEST      = { ["One-Handed Maces"]=1, ["Daggers"]=1, ["Staves"]=1, ["Wands"]=1 },
    SHAMAN      = { ["One-Handed Axes"]=1, ["Two-Handed Axes"]=1, ["One-Handed Maces"]=1, ["Two-Handed Maces"]=1, ["Daggers"]=1, ["Fist Weapons"]=1, ["Staves"]=1 },
    MAGE        = { ["One-Handed Swords"]=1, ["Daggers"]=1, ["Staves"]=1, ["Wands"]=1 },
    WARLOCK     = { ["One-Handed Swords"]=1, ["Daggers"]=1, ["Staves"]=1, ["Wands"]=1 },
    DRUID       = { ["One-Handed Maces"]=1, ["Two-Handed Maces"]=1, ["Daggers"]=1, ["Fist Weapons"]=1, ["Polearms"]=1, ["Staves"]=1 },
    MONK        = { ["One-Handed Axes"]=1, ["One-Handed Swords"]=1, ["One-Handed Maces"]=1, ["Fist Weapons"]=1, ["Polearms"]=1, ["Staves"]=1 },
}

-- ── Bag scan for upgrades ─────────────────────────────────────────────
-- Classic uses global GetContainerNumSlots/GetContainerItemLink/GetContainerItemInfo
local function ScanBagsForUpgrades(slotID, specID, mode, currentScore, itemDef, claimedBags)
    local bestLink, bestBag, bestSlot = nil, nil, nil
    local bestScore = currentScore or 0
    local _, playerClass = UnitClass and UnitClass("player")
    local playerLevel = (UnitLevel and UnitLevel("player")) or 90

    -- Check if currently wielding a 2H weapon in slot 16
    local mhLink = GetInventoryItemLink and GetInventoryItemLink("player", 16)
    local wearing2H = false
    if mhLink then
        local _, _, _, _, _, _, _, _, mhLoc = GetItemInfo(mhLink)
        wearing2H = (mhLoc == "INVTYPE_2HWEAPON" or mhLoc == "INVTYPE_RANGED" or mhLoc == "INVTYPE_RANGEDRIGHT")
    end

    if GetTime() - Gear.bagCache.time > 2.0 then
        Gear.bagCache.items = {}
        for bag = 0, 4 do
            local numSlots = U.GetContainerNumSlots(bag)
            for slot = 1, numSlots do
                local link = U.GetContainerItemLink(bag, slot)
                if link then
                    local _, _, _, _, minLevel, _, itemSubType, _, eLoc, _, _, cID, scID = GetItemInfo(link)
                    table.insert(Gear.bagCache.items, {
                        bag  = bag,
                        slot = slot,
                        link = link,
                        minLevel       = minLevel or 0,
                        itemSubType    = itemSubType,
                        equipLoc       = eLoc,
                        itemClassID    = cID,
                        itemSubClassID = scID,
                    })
                end
            end
        end
        Gear.bagCache.time = GetTime()
    end

    for _, item in ipairs(Gear.bagCache.items) do
        local bagSlotKey = item.bag .. ":" .. item.slot
        local equipLoc = item.equipLoc

        if equipLoc and (item.minLevel or 0) <= playerLevel then
            local isValid = false
            if     slotID == 1  and equipLoc == "INVTYPE_HEAD"      then isValid = true
            elseif slotID == 2  and equipLoc == "INVTYPE_NECK"      then isValid = true
            elseif slotID == 3  and equipLoc == "INVTYPE_SHOULDER"  then isValid = true
            elseif slotID == 15 and equipLoc == "INVTYPE_CLOAK"     then isValid = true
            elseif slotID == 5  and (equipLoc == "INVTYPE_CHEST" or equipLoc == "INVTYPE_ROBE") then isValid = true
            elseif slotID == 9  and equipLoc == "INVTYPE_WRIST"     then isValid = true
            elseif slotID == 10 and equipLoc == "INVTYPE_HAND"      then isValid = true
            elseif slotID == 6  and equipLoc == "INVTYPE_WAIST"     then isValid = true
            elseif slotID == 7  and equipLoc == "INVTYPE_LEGS"      then isValid = true
            elseif slotID == 8  and equipLoc == "INVTYPE_FEET"      then isValid = true
            elseif itemDef.isRing    and equipLoc == "INVTYPE_FINGER"  then isValid = true
            elseif itemDef.isTrinket and equipLoc == "INVTYPE_TRINKET" then isValid = true
            elseif slotID == 16 and (equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_2HWEAPON"
                                  or equipLoc == "INVTYPE_WEAPONMAINHAND"
                                  or equipLoc == "INVTYPE_RANGED" or equipLoc == "INVTYPE_RANGEDRIGHT") then isValid = true
            elseif slotID == 17 and not wearing2H and (equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONOFFHAND"
                                  or equipLoc == "INVTYPE_SHIELD" or equipLoc == "INVTYPE_HOLDABLE") then isValid = true
            end

            -- Reject wrong armor/shield/weapon types for the player's class
            if isValid and item.itemClassID == 4 then
                if equipLoc == "INVTYPE_SHIELD" or item.itemSubClassID == 6 then
                    if playerClass and not CLASS_USES_SHIELD[playerClass] then isValid = false end
                else
                    local isAccessory = equipLoc == "INVTYPE_NECK"    or equipLoc == "INVTYPE_CLOAK"
                                     or equipLoc == "INVTYPE_FINGER"  or equipLoc == "INVTYPE_TRINKET"
                                     or equipLoc == "INVTYPE_HOLDABLE"
                    if not isAccessory and not ArmorSubclassAllowed(item.itemSubClassID) then isValid = false end
                end
            elseif isValid and item.itemClassID == 2 and playerClass then
                local allowed = CLASS_WEAPONS[playerClass]
                if allowed and type(item.itemSubType) == "string" and not allowed[item.itemSubType] then
                    isValid = false
                end
                if slotID == 17 and (equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONOFFHAND")
                    and not CLASS_DUAL_WIELD[playerClass] then
                    isValid = false
                end
            end

            if isValid then
                local score = CalculateItemScore(item.link, specID, mode)
                if score > bestScore and not claimedBags[bagSlotKey] then
                    bestScore = score
                    bestLink  = item.link
                    bestBag   = item.bag
                    bestSlot  = item.slot
                end
            end
        end
    end
    return bestLink, bestScore, bestBag, bestSlot
end

local function GetLiveEquippedLink(itemDef, unit)
    unit = unit or "player"
    if itemDef.isRing then
        return GetInventoryItemLink(unit, itemDef.ringIdx == 1 and 11 or 12)
    elseif itemDef.isTrinket then
        return GetInventoryItemLink(unit, itemDef.triIdx == 1 and 13 or 14)
    else
        return GetInventoryItemLink(unit, itemDef.slotID)
    end
end


-- ── Events ────────────────────────────────────────────────────────────
local bagRenderTimer = false
local function ScheduleBagRender()
    if bagRenderTimer then return end
    bagRenderTimer = true
    C_Timer.After(0.3, function()
        bagRenderTimer = false
        if TA.UI and TA.UI.activeTab == "gear" and Gear.viewMode == "player" then
            if TA.QueueUIRefresh then
                TA:QueueUIRefresh("BAG_UPDATE")
            elseif TA.UI.SetTab then
                TA.UI:SetTab("gear")
            end
        end
    end)
end

function Gear:OnEvent(event, ...)
    if event == "PLAYER_EQUIPMENT_CHANGED" or event == "BAG_UPDATE"
       or event == "UNIT_INVENTORY_CHANGED" or event == "GET_ITEM_INFO_RECEIVED" then
        self.bagCache.time = 0
        ScheduleBagRender()
    end
end

function Gear:Init()
    PRIMARY_ARMOR_TYPE = ResolveArmorType()
    if TA.charDB then
        TA.charDB.pvxMode = TA.charDB.pvxMode or "pve"
    end

    -- Legacy tooltip hooks (no TooltipDataProcessor in MoP)
    hooksecurefunc(GameTooltip, "SetBagItem", function(tt, bag, slot)
        local itemLink = U.GetContainerItemLink(bag, slot)
        if itemLink then self:InjectTooltipScore(tt, itemLink) end
    end)
    hooksecurefunc(GameTooltip, "SetInventoryItem", function(tt, unit, slot)
        local itemLink = GetInventoryItemLink(unit, slot)
        if itemLink then self:InjectTooltipScore(tt, itemLink) end
    end)
    hooksecurefunc(GameTooltip, "SetHyperlink", function(tt, link)
        if link and link:match("^item:") then
            self:InjectTooltipScore(tt, link)
        end
    end)
    hooksecurefunc(GameTooltip, "SetMerchantItem", function(tt, index)
        local itemLink = GetMerchantItemLink(index)
        if itemLink then self:InjectTooltipScore(tt, itemLink) end
    end)
    GameTooltip:HookScript("OnTooltipCleared", function(tt)
        tt._taInjected = nil
    end)
end


-- ── Tooltip Injection ──────────────────────────────────────────────────
local EQUIP_LOC_TO_SLOT = {
    INVTYPE_HEAD      = 1,  INVTYPE_NECK      = 2,  INVTYPE_SHOULDER  = 3,
    INVTYPE_CHEST     = 5,  INVTYPE_ROBE      = 5,
    INVTYPE_WAIST     = 6,  INVTYPE_LEGS      = 7,  INVTYPE_FEET      = 8,
    INVTYPE_WRIST     = 9,  INVTYPE_HAND      = 10,
    INVTYPE_FINGER    = 11, INVTYPE_TRINKET   = 13,
    INVTYPE_CLOAK     = 15, INVTYPE_WEAPON    = 16,
    INVTYPE_SHIELD    = 17, INVTYPE_2HWEAPON  = 16,
    INVTYPE_WEAPONMAINHAND = 16, INVTYPE_WEAPONOFFHAND = 17,
    INVTYPE_HOLDABLE  = 17, INVTYPE_RANGED    = 16,
    INVTYPE_RANGEDRIGHT = 16,
}

function Gear:InjectTooltipScore(tooltip, itemLink)
    if not itemLink then return end
    if not TA.charDB then return end
    if tooltip._taInjected == itemLink then return end
    tooltip._taInjected = itemLink

    local specID = U.GetPlayerSpec()
    if not specID then return end

    local pvxMode = (TA.charDB and TA.charDB.pvxMode) or "pve"
    local score   = CalculateItemScore(itemLink, specID, pvxMode)
    if not score or score <= 0 then return end

    local _, _, _, equipLoc = GetItemInfoInstant(itemLink)
    if not equipLoc or equipLoc == "" then return end
    local slotID = EQUIP_LOC_TO_SLOT[equipLoc]
    if not slotID then return end

    local equippedLink = GetInventoryItemLink("player", slotID)
    local equippedScore = 0
    if equippedLink then
        equippedScore = CalculateItemScore(equippedLink, specID, pvxMode)
    end

    -- For rings/trinkets, compare against the lower-scored (or empty = 0) slot
    if equipLoc == "INVTYPE_FINGER" then
        local link2 = GetInventoryItemLink("player", 12)
        local score2 = link2 and CalculateItemScore(link2, specID, pvxMode) or 0
        equippedScore = math.min(equippedScore, score2)
    elseif equipLoc == "INVTYPE_TRINKET" then
        local link2 = GetInventoryItemLink("player", 14)
        local score2 = link2 and CalculateItemScore(link2, specID, pvxMode) or 0
        equippedScore = math.min(equippedScore, score2)
    end

    tooltip:AddLine(" ")
    tooltip:AddLine("ToonAge Score", 0.40, 0.75, 1.00)

    local diff = score - equippedScore
    local kind
    if equippedScore > 0 and diff > 0 then kind = "upgrade"
    elseif equippedScore > 0 and diff < 0 then kind = "downgrade" end
    -- A skinned host tooltip already owns the name line. Append the score
    -- underneath it. Standalone still rewrites the name the way it does today.
    local hostTip = false
    local bridge = TA.AddonBridge
    if bridge and type(bridge.HostOwnsTooltip) == "function" then
        local okHost, owned = pcall(bridge.HostOwnsTooltip, bridge)
        hostTip = okHost and owned and true or false
    end
    if kind and not hostTip then
        local nameFS = _G[(tooltip:GetName() or "GameTooltip") .. "TextLeft1"]
        if nameFS and nameFS.GetText and nameFS.SetText then
            nameFS:SetText(U.MarkItemName(nameFS:GetText() or "", kind, true))
        end
    end

    if equippedScore > 0 and diff > 0 then
        local pct = math.floor((diff / equippedScore) * 100)
        tooltip:AddDoubleLine(
            string.format("Score: %d", math.floor(score)),
            "|cFF4AFF7A+" .. pct .. "%|r",
            0.92, 0.90, 0.87, 0.30, 0.92, 0.40)
    elseif equippedScore > 0 and diff < 0 then
        local pct = math.floor((math.abs(diff) / equippedScore) * 100)
        tooltip:AddDoubleLine(
            string.format("Score: %d", math.floor(score)),
            "|cFFFF6666-" .. pct .. "%|r",
            0.92, 0.90, 0.87, 1.00, 0.40, 0.40)
    else
        tooltip:AddDoubleLine(
            string.format("Score: %d", math.floor(score)),
            equippedScore > 0 and "|cFFAAAAAAAAequal|r" or "|cFFAAAAAAAAno comparison|r",
            0.92, 0.90, 0.87, 0.60, 0.60, 0.60)
    end

    tooltip:Show()
end


-- ══════════════════════════════════════════════════════════════════════════════
-- ── Render (Gear tab in the ToonAge panel) ────────────────────────────────────
-- ══════════════════════════════════════════════════════════════════════════════

local SLOT_LABEL_BY_ID = {}
for _, def in ipairs(CORE_GRID_SLOTS) do
    SLOT_LABEL_BY_ID[def.slotID] = def.name
end

function Gear:Render(content, sidebar)
    if not content then return end
    local L = TA.Layout
    if sidebar and L and L.CharacterSidebar then
        L:CharacterSidebar(sidebar)
    end

    local specID, specName = U.GetPlayerSpec()
    local pvxMode = (TA.charDB and TA.charDB.pvxMode) or "pve"
    local modeLabel = (pvxMode == "pvp") and "PvP" or "PvE"
    local subtitle = "Mode: " .. modeLabel .. (specName and (" · " .. specName) or (specID and (" · Spec " .. specID) or ""))

    if not L then
        content:SetHeight(80)
        return
    end

    local y = -8

    local heirlooms = TA:GetModule("Heirlooms")
    if heirlooms and heirlooms.Draw then
        local hasHeirlooms = (heirlooms._owned and heirlooms._owned > 0)
            or (heirlooms._suggestions and #heirlooms._suggestions > 0)
        if not heirlooms._scanned and heirlooms.Scan then
            pcall(heirlooms.Scan, heirlooms)
            hasHeirlooms = (heirlooms._owned and heirlooms._owned > 0)
                or (heirlooms._suggestions and #heirlooms._suggestions > 0)
        end
        if hasHeirlooms then
            y = heirlooms:Draw(content, y, L:Width(content)) or y
        end
    end

    local bagUpgrades = {}
    local claimedBags = {}
    local equippedRows = {}
    for _, def in ipairs(CORE_GRID_SLOTS) do
        local link = GetLiveEquippedLink(def, "player")
        local score = link and CalculateItemScore(link, specID, pvxMode) or 0
        local upgLink, upgScore, upgBag, upgSlot = ScanBagsForUpgrades(
            def.slotID, specID, pvxMode, score, def, claimedBags)
        if upgLink and upgScore and upgScore > score then
            if upgBag and upgSlot then
                claimedBags[upgBag .. ":" .. upgSlot] = true
            end
            local pct = (score > 0) and math.floor(((upgScore - score) / score) * 100 + 0.5) or 100
            bagUpgrades[#bagUpgrades + 1] = {
                slotName = def.name,
                link = upgLink,
                score = upgScore,
                gain = upgScore - score,
                pct = pct,
            }
        end
        if link then
            local name, _, quality = GetItemInfo(link)
            if name then
                local ilvl = U.GetItemIlvl and U.GetItemIlvl(link) or 0
                equippedRows[#equippedRows + 1] = {
                    def = def, name = name, quality = quality,
                    score = score, ilvl = ilvl,
                }
            end
        end
    end

    if #bagUpgrades > 0 then
        table.sort(bagUpgrades, function(a, b) return a.gain > b.gain end)
        y = L:SectionHeader(content, y, "Upgrades in Your Bags", string.format("%d found", #bagUpgrades))
        for _, upg in ipairs(bagUpgrades) do
            y = L:DataRow(content, y, {
                label = string.format("|cFF888780%-9s|r  %s", upg.slotName, upg.link),
                value = string.format("|cFF4AFF7A+%d%%|r  |cFF888780(%d)|r", upg.pct, math.floor(upg.score)),
                status = "good",
            })
        end
        y = L:Divider(content, y)
    end

    y = L:SectionHeader(content, y, "Equipped Gear", subtitle)

    local count = #equippedRows
    for _, r in ipairs(equippedRows) do
        local colour = U.QualityColour and U.QualityColour(r.quality or 1) or "|cFFFFFFFF"
        local valStr = (r.ilvl and r.ilvl > 0)
            and string.format("iLvl %d  |cFF888780(%d)|r", r.ilvl, r.score and math.floor(r.score) or 0)
            or string.format("Score %d", r.score and math.floor(r.score) or 0)

        y = L:DataRow(content, y, {
            label = string.format("|cFF888780%-9s|r  %s%s|r", r.def.name, colour, r.name),
            value = valStr,
            status = "neutral",
            tooltipTitle = r.name,
            tooltip = {
                "Slot: " .. r.def.name,
                "Item Level: " .. tostring(r.ilvl or 0),
                "ToonAge Score (" .. modeLabel .. "): " .. tostring(r.score and math.floor(r.score) or 0),
            },
        })
    end

    if count == 0 then
        y = L:Paragraph(content, y, "No gear equipped.", { color = L.C_DIM })
    end
    L:Finish(content, y)
end
