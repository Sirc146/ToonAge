-- ToonAge/Modules/Gear.lua
-- Caching, PvP/PvE persistence, tooltip injection, bag-claim logic, enchant audit

local TA   = ToonAge

local U    = TA.Utils
local SW   = TA.Data.StatWeights
local EMap = TA.Data.EnchantProfessionMap or {}

local Gear = {}
TA:RegisterModule("Gear", Gear)

-- Midnight Season 2 upgrade currencies (Mistcrests). These replaced The War
-- Within's Harbinger Crests, which this panel still listed until 2026-09-17.
-- IDs: Adventurer 3442 (Wowhead, Warcraft Wiki); Veteran-Myth 3443-3446
-- (conquestcapped.com Season 2 crest guide). /ta spellaudit checks every ID
-- and name against the live client.
Gear.UPGRADE_CURRENCIES = {
    { id = 3442, name = "Adventurer Mistcrest", color = "|cFF9D9D9D" },
    { id = 3443, name = "Veteran Mistcrest",    color = "|cFF1EFF00" },
    { id = 3444, name = "Champion Mistcrest",   color = "|cFF0070DD" },
    { id = 3445, name = "Hero Mistcrest",       color = "|cFFA335EE" },
    { id = 3446, name = "Myth Mistcrest",       color = "|cFFFF8000" },
}

-- ── State ─────────────────────────────────────────────────────────────
Gear.frames       = {}
Gear.sideFrames   = {}
Gear.viewMode     = "player"
Gear.selectedSlot = nil
Gear.pvpIlvlCache     = {}
Gear.heirloomCapCache = {}
Gear.bagCache         = { time = 0, items = {} }

local HEIRLOOM_QUALITY = 7

-- ── Slot definitions (canonical WoW inventory slot IDs) ───────────────
-- Head=1 Neck=2 Shoulder=3 Shirt=4 Chest=5 Waist=6 Legs=7 Feet=8
-- Wrist=9 Hands=10 Ring1=11 Ring2=12 Trinket1=13 Trinket2=14
-- Back=15 MainHand=16 OffHand=17 Tabard=19
local CORE_GRID_SLOTS = {
    { slotID = 1,  name = "Head",      isEnchantable = true },
    { slotID = 2,  name = "Neck" },
    { slotID = 3,  name = "Shoulder",  isEnchantable = true },
    { slotID = 15, name = "Back" },
    { slotID = 5,  name = "Chest",     isEnchantable = true },
    { slotID = 4,  name = "Shirt",     isCosmetic = true },
    { slotID = 19, name = "Tabard",    isCosmetic = true },
    { slotID = 9,  name = "Wrist" },
    { slotID = 10, name = "Hands" },
    { slotID = 6,  name = "Waist" },
    { slotID = 7,  name = "Legs",      isEnchantable = true },
    { slotID = 8,  name = "Feet",      isEnchantable = true },
    { slotID = 11, name = "Ring 1",    isRing = true,    ringIdx = 1, isEnchantable = true },
    { slotID = 12, name = "Ring 2",    isRing = true,    ringIdx = 2, isEnchantable = true },
    { slotID = 13, name = "Trinket 1", isTrinket = true, triIdx  = 1 },
    { slotID = 14, name = "Trinket 2", isTrinket = true, triIdx  = 2 },
    { slotID = 16, name = "Main Hand", isEnchantable = true },
    { slotID = 17, name = "Off Hand",  isEnchantable = true },
}

-- ── Armor proficiency ─────────────────────────────────────────────────
-- Resolved in Gear:Init() after PLAYER_ENTERING_WORLD guarantees UnitClass
-- returns real data. Accessing it at file-load scope is unsafe because the
-- player unit may not yet be fully initialised during the TOC load phase.
local PRIMARY_ARMOR_TYPE = 1   -- default (Cloth); overwritten in Init()

local function ResolveArmorType()
    local _, cls = UnitClass("player")
    if     cls == "WARRIOR" or cls == "PALADIN" or cls == "DEATHKNIGHT" then return 4   -- Plate
    elseif cls == "HUNTER"  or cls == "SHAMAN"  or cls == "EVOKER"      then return 3   -- Mail
    elseif cls == "ROGUE"   or cls == "DRUID"   or cls == "MONK"
        or cls == "DEMONHUNTER"                                          then return 2   -- Leather
    end
    return 1  -- Cloth
end

-- ── Helpers ───────────────────────────────────────────────────────────
local function CleanProxyValue(val)
    if not val then return 0 end
    if type(val) == "number" then return val end
    return tonumber(tostring(val):match("([%d%.%-]+)")) or 0
end

-- ── Tooltip scanner for PvP iLvl detection ────────────────────────────
local ScanTT = CreateFrame("GameTooltip", "TAGearScannerTT", nil, "GameTooltipTemplate")
ScanTT:SetOwner(WorldFrame, "ANCHOR_NONE")

local function GetItemIlvls(itemLink)
    if not itemLink then return 0, nil, nil end
    local worldIlvl = U.GetItemIlvl(itemLink) or 0

    if Gear.pvpIlvlCache[itemLink] and Gear.heirloomCapCache[itemLink] ~= nil then
        local cap = Gear.heirloomCapCache[itemLink]
        return worldIlvl, Gear.pvpIlvlCache[itemLink], (cap ~= false) and cap or nil
    end

    local pvpIlvl, heirloomCap = nil, nil
    local isHeirloom = U.GetItemQuality(itemLink) == HEIRLOOM_QUALITY

    ScanTT:ClearLines()
    ScanTT:SetHyperlink(itemLink)
    for i = 2, ScanTT:NumLines() do
        local line = _G["TAGearScannerTTTextLeft" .. i]
        if line then
            local text = line:GetText()
            if text then
                local m = text:match("PvP Item Level (%d+)")
                       or text:match("Equips to (%d+)")
                       or text:match("Increases item level.-(%d+) in")
                if m then pvpIlvl = tonumber(m) end

                -- Heirloom scaling cap. NOTE: exact tooltip wording for this
                -- expansion isn't verified — these patterns match historically
                -- common phrasings ("Scales with your level up to level X" /
                -- "Scales to level X"). Adjust if the real tooltip text differs.
                if isHeirloom and not heirloomCap then
                    local cap = text:match("[Ss]cales with your level up to level (%d+)")
                             or text:match("[Ss]cales to level (%d+)")
                             or text:match("[Uu]p to level (%d+)")
                    if cap then heirloomCap = tonumber(cap) end
                end
            end
        end
    end

    if pvpIlvl then Gear.pvpIlvlCache[itemLink] = pvpIlvl end
    -- Cache `false` (not nil) for "checked, not a capped heirloom" so the
    -- cache-hit branch above can distinguish "not scanned yet" from "scanned,
    -- no cap found".
    Gear.heirloomCapCache[itemLink] = heirloomCap or false

    return worldIlvl, pvpIlvl, heirloomCap
end

-- ── Item scoring ──────────────────────────────────────────────────────
-- Which equipped item a candidate would replace, for the DR baseline below.
-- Rings and trinkets: the copy of this item if it's worn, else the weaker slot.
local SCORE_SLOT = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 },
    INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 },
    INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 },
    INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16 }, INVTYPE_2HWEAPON = { 16 },
    INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_RANGED = { 16 }, INVTYPE_RANGEDRIGHT = { 16 },
    INVTYPE_SHIELD = { 17 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_HOLDABLE = { 17 },
}

--- Stats of the equipped item this one would replace. Subtracted from the
--- player's live ratings before DR is applied, so the candidate and the item
--- it replaces are measured from the SAME starting point. Without this the
--- equipped item's own stats were counted twice (once in the live rating,
--- once as "added"), pushing it deeper into DR than any alternative.
--- itemID, itemType, itemSubType, equipLoc. Nil when Retail has removed the
--- global and Compat has no function. Never calls a nil.
local function ReadItemInstant(item)
    local fn = TA.Compat and TA.Compat.GetItemInfoInstant
    if type(fn) ~= "function" or item == nil then return nil end
    local ok, itemID, itemType, itemSubType, equipLoc = pcall(fn, item)
    if not ok then return nil end
    return itemID, itemType, itemSubType, equipLoc
end

local function ReplacedItemStats(itemLink)
    local _, _, _, equipLoc = ReadItemInstant(itemLink)
    local slots = equipLoc and SCORE_SLOT[equipLoc]
    if not slots then return nil end
    local itemID = ReadItemInstant(itemLink)
    local chosen
    for _, s in ipairs(slots) do
        local link = GetInventoryItemLink("player", s)
        if link and ReadItemInstant(link) == itemID then chosen = link; break end
    end
    if not chosen then
        local weakest, weakestSum
        for _, s in ipairs(slots) do
            local link = GetInventoryItemLink("player", s)
            if not link then weakest, weakestSum = nil, -1; break end
            local st = U.ReadItemStats(link)
            local sum = st.CRIT + st.HASTE + st.MASTERY + st.VERS
            if not weakestSum or sum < weakestSum then weakest, weakestSum = link, sum end
        end
        chosen = weakest
    end
    return chosen and U.ReadItemStats(chosen) or nil
end

local function CalculateItemScore(itemLink, specID, mode)
    if not itemLink then return 0 end
    local stats = U.ReadItemStats(itemLink)
    local total = stats.INT + stats.AGI + stats.STR + stats.STAM
                + stats.CRIT + stats.HASTE + stats.MASTERY + stats.VERS

    if total == 0 then
        -- No recognized stat budget on this item (common for pure on-use/proc
        -- trinkets, or occasionally an item whose data hasn't finished caching).
        local wIlvl, pIlvl = GetItemIlvls(itemLink)
        local baseIlvl = (mode == "pvp" and pIlvl) or wIlvl or 0
        return baseIlvl * 3
    end

    local src = TA.charDB and TA.charDB.weightSource or "built-in"
    if src == "pawn" and Pawn and Pawn.GetSingleItemValue then
        local ok, val = pcall(function() return Pawn.GetSingleItemValue(itemLink, false) end)
        if ok and val then return CleanProxyValue(val) end
    end

    -- DR-aware scoring: route through StatEngine so two items that both add
    -- the same secondary are no longer scored identically once the player is
    -- past that stat's soft cap. StatEngine also applies pet-inheritance and
    -- tank survival leans. It reads live combat ratings, so it's only used for
    -- the PLAYER's active spec (specID == player's spec); for off-spec/other-
    -- spec scoring (specID passed in differs) the live DR read wouldn't apply,
    -- so we fall back to the static directional weights in that case.
    -- mode == "pvp" is also excluded from the live engine (DR curves shown are
    -- PvE breakpoints; PvP has its own scaling handled by the ilvl uplift below).
    local baseScore
    local playerSpecID = U.GetPlayerSpecID and U.GetPlayerSpecID()
    if TA.StatEngine and mode ~= "pvp" and specID == playerSpecID then
        baseScore = CleanProxyValue(TA.StatEngine:ScoreItem(stats, specID, nil, ReplacedItemStats(itemLink)))
    else
        baseScore = CleanProxyValue(SW:ScoreItem(stats, specID, mode))
    end

    -- PvP ilvl scaling: In instanced PvP (arena/BG), items with a PvP ilvl
    -- receive a proportional stat budget increase.  C_Item.GetItemStats() only
    -- returns world-mode stats, so we approximate the PvP effective score by
    -- scaling the weighted score proportionally to the ilvl uplift.
    -- This ensures PvP-intended gear (Gladiator, Aspirant etc.) is correctly
    -- recommended over PvE gear of equal world ilvl when pvxMode == "pvp".
    if mode == "pvp" then
        local wIlvl, pIlvl = GetItemIlvls(itemLink)
        if pIlvl and wIlvl and wIlvl > 0 and pIlvl > wIlvl then
            -- Stat budgets scale roughly linearly with ilvl in Midnight.
            -- A PvP item at world ilvl 217 with PvP ilvl 233 gets ~7.4% more
            -- effective stats in PvP content: (233/217) = 1.074
            baseScore = math.floor(baseScore * (pIlvl / wIlvl))
        end
    end

    return baseScore
end

-- Expose for tooltip hook usage
Gear.CalculateItemScore = CalculateItemScore

-- ── Throttled bag scan with claim tracking ────────────────────────────
-- Returns bestLink, bestScore, bestBag, bestSlot, claimedBy, claimedLink, claimedBag, claimedSlot
-- claimedBy/claimedLink/Bag/Slot describe the best item that was already claimed by another slot.
local function ScanBagsForUpgrades(slotID, specID, mode, currentScore, itemDef, claimedBags, twoHandBaseline)
    local bestLink, bestBag, bestSlot = nil, nil, nil
    local bestScore = currentScore or 0
    local claimedLink, claimedBag, claimedSlot, claimedBy = nil, nil, nil, nil
    local bestClaimedScore = currentScore or 0

    if GetTime() - Gear.bagCache.time > 2.0 then
        Gear.bagCache.items = {}
        for bag = 0, 4 do
            for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.hyperlink then
                    -- Decode once, here, rather than per slot below.
                    --
                    -- RenderPlayerGrid calls this function once for each of the
                    -- 18 grid slots, and the loop underneath used to call
                    -- GetItemInfo on every cached bag item every time. Those
                    -- three fields describe the item, not the slot being
                    -- considered, so they cannot change between iterations --
                    -- with 100 items in bags that was ~1800 calls per render to
                    -- recompute 100 answers.
                    --
                    -- Safe to decode at build time only because GetItemInfo
                    -- returning nil for an uncached item is self-correcting
                    -- here: OnEvent zeroes bagCache.time on
                    -- GET_ITEM_INFO_RECEIVED, so the entry is rebuilt and
                    -- re-decoded as soon as the server delivers the data.
                    -- Until then equipLoc stays nil and the item is skipped,
                    -- which is what the old per-slot call did anyway.
                    local _, _, _, _, _, _, _, _, eLoc, _, _, cID, scID = U.GetItemInfo(info.hyperlink)
                    table.insert(Gear.bagCache.items, {
                        bag  = bag,
                        slot = slot,
                        link = info.hyperlink,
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
        local bagSlotKey = item.bag .. "_" .. item.slot
        local equipLoc, itemClassID, itemSubClassID = item.equipLoc, item.itemClassID, item.itemSubClassID

        if equipLoc then
            local isValid = false
            if     slotID == 1  and equipLoc == "INVTYPE_HEAD"     then isValid = true
            elseif slotID == 2  and equipLoc == "INVTYPE_NECK"     then isValid = true
            elseif slotID == 3  and equipLoc == "INVTYPE_SHOULDER"  then isValid = true
            elseif slotID == 15 and equipLoc == "INVTYPE_CLOAK"    then isValid = true
            elseif slotID == 5  and (equipLoc == "INVTYPE_CHEST" or equipLoc == "INVTYPE_ROBE") then isValid = true
            elseif slotID == 9  and equipLoc == "INVTYPE_WRIST"    then isValid = true
            elseif slotID == 10 and equipLoc == "INVTYPE_HAND"     then isValid = true
            elseif slotID == 6  and equipLoc == "INVTYPE_WAIST"    then isValid = true
            elseif slotID == 7  and equipLoc == "INVTYPE_LEGS"     then isValid = true
            elseif slotID == 8  and equipLoc == "INVTYPE_FEET"     then isValid = true
            elseif itemDef.isRing    and equipLoc == "INVTYPE_FINGER"  then isValid = true
            elseif itemDef.isTrinket and equipLoc == "INVTYPE_TRINKET" then isValid = true
            elseif slotID == 16 and (equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_2HWEAPON"
                                  or equipLoc == "INVTYPE_WEAPONMAINHAND"
                                  or equipLoc == "INVTYPE_RANGED"  or equipLoc == "INVTYPE_RANGEDRIGHT") then isValid = true
            elseif slotID == 17 and (equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONOFFHAND"
                                  or equipLoc == "INVTYPE_SHIELD" or equipLoc == "INVTYPE_HOLDABLE") then isValid = true
            end

            -- Reject wrong armor types (accessories bypass this check)
            if isValid and itemClassID == 4 then
                local isAccessory = equipLoc == "INVTYPE_NECK"    or equipLoc == "INVTYPE_CLOAK"
                                 or equipLoc == "INVTYPE_FINGER"  or equipLoc == "INVTYPE_TRINKET"
                                 or equipLoc == "INVTYPE_SHIELD"  or equipLoc == "INVTYPE_HOLDABLE"
                if not isAccessory and itemSubClassID ~= PRIMARY_ARMOR_TYPE then isValid = false end
            end

            if isValid then
                local score = CalculateItemScore(item.link, specID, mode)

                -- Fix (2026-09-13): a two-handed candidate replaces BOTH Main
                -- Hand and Off Hand, so it only counts as a real upgrade if it
                -- beats what's currently equipped in both hands COMBINED --
                -- not just the Main Hand score alone (all `bestScore`
                -- reflects here). Without this, a 2H weapon could out-score a
                -- dual-wielder's Main Hand by itself while still being an
                -- overall downgrade once the Off Hand's stats are lost.
                local meetsUpgradeBar = score > bestScore
                if twoHandBaseline and equipLoc == "INVTYPE_2HWEAPON" then
                    meetsUpgradeBar = meetsUpgradeBar and score > twoHandBaseline
                end

                if meetsUpgradeBar then
                    if claimedBags[bagSlotKey] then
                        if score > bestClaimedScore then
                            bestClaimedScore = score
                            claimedLink = item.link; claimedBag = item.bag; claimedSlot = item.slot
                            claimedBy = claimedBags[bagSlotKey]
                        end
                    else
                        bestScore = score; bestLink = item.link; bestBag = item.bag; bestSlot = item.slot
                    end
                end
            end
        end
    end
    return bestLink, bestScore, bestBag, bestSlot, claimedBy, claimedLink, claimedBag, claimedSlot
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

-- ── Profession cache ───────────────────────────────────────────────────
local PlayerProfessionsCache = {}
local function RebuildProfessionsCache()
    wipe(PlayerProfessionsCache)
    local p1, p2, arch, fish, cook, fa = GetProfessions()
    local profs = { p1, p2, arch, fish, cook, fa }
    for i = 1, 6 do
        local idx = profs[i]
        if idx then
            local name = GetProfessionInfo(idx)
            if name then PlayerProfessionsCache[name:upper()] = true end
        end
    end
end

-- ── Enchantable slots (Midnight) ───────────────────────────────────────
-- Midnight moved enchants back to Head/Shoulder and dropped Back/Wrist:
-- Head, Shoulder, Chest, Legs (spellthread / armor kit), Feet, both Rings and
-- weapons (method.gg "List of all Midnight Consumables, Enchants and Gems",
-- 2026-09-06). The grid previously used The War Within's set, so every cloak
-- and bracer showed "Missing Enchant" while helms and shoulders were never
-- checked. Off Hand only counts when it is actually a weapon.
local ENCHANTABLE_SLOT = { [1]=true, [3]=true, [5]=true, [7]=true, [8]=true,
                           [11]=true, [12]=true, [16]=true, [17]=true }
local OFFHAND_WEAPON_LOC = { INVTYPE_WEAPON=true, INVTYPE_WEAPONOFFHAND=true,
                             INVTYPE_WEAPONMAINHAND=true, INVTYPE_2HWEAPON=true }
local function IsEnchantableSlot(slotID, itemLink)
    if not ENCHANTABLE_SLOT[slotID] then return false end
    if slotID == 17 and itemLink then
        local ok, _, _, _, equipLoc = pcall(TA.Compat.GetItemInfoInstant, itemLink)
        if ok and equipLoc and not OFFHAND_WEAPON_LOC[equipLoc] then return false end
    end
    return true
end

-- ── Enchant audit (profession + recipe ownership) ─────────────────────
local function AuditItemEnchants(itemLink, isEnchantable)
    if not itemLink or not isEnchantable then return true, "" end
    local itemString = string.match(itemLink, "item[%-?%d:]+")
    if not itemString then return true, "" end
    local _, _, enchantID = strsplit(":", itemString)
    enchantID = tonumber(enchantID) or 0

    if enchantID == 0 then
        -- Don't nag about enchants that aren't worth the gold. While leveling,
        -- gear is replaced every few levels; at max level, anything below the
        -- current season's Champion track is transitional. Only a max-level
        -- item at Champion ilvl or above is flagged, and a missing weapon
        -- enchant is called out as the costliest gap.
        local level    = UnitLevel("player") or 1
        local maxLevel = (GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion())
                      or (GetMaxPlayerLevel and GetMaxPlayerLevel()) or level
        if level < maxLevel then
            return true, "|cFF888780No enchant (skip while leveling)|r"
        end
        local Z = TA.Data and TA.Data.Zones
        local floor = Z and Z.TRACKS and Z.TRACKS.champion and Z.TRACKS.champion.ilvlMin
        local okI, ilvl = pcall(TA.Compat.GetDetailedItemLevelInfo, itemLink)
        if floor and okI and type(ilvl) == "number" and ilvl < floor then
            return true, "|cFF888780No enchant (optional below ilvl " .. floor .. ")|r"
        end
        local okL, _, _, _, equipLoc = pcall(TA.Compat.GetItemInfoInstant, itemLink)
        if okL and equipLoc and equipLoc:find("WEAPON") then
            return false, "|cFFFF4444Missing Weapon Enchant|r"
        end
        return false, "|cFFFF4444Missing Enchant|r"
    end

    local eInfo = EMap[enchantID]
    if eInfo and eInfo.profession then
        local pKey = eInfo.profession:upper()
        if not PlayerProfessionsCache[pKey] then
            return false, "|cFFFF4444Needs " .. eInfo.profession .. "|r"
        end
        if eInfo.spellID and not U.IsSpellKnown(eInfo.spellID) then
            return false, "|cFFFF4444Recipe not learned|r"
        end
    end
    return true, "|cFF888780Enchanted|r"
end

-- ── Socket & Jewelcrafting audit (empty sockets + BoP / farmed gem sourcing) ──
local SOCKET_KEYS = {
    { key = "EMPTY_SOCKET_META",      label = "Meta" },
    { key = "EMPTY_SOCKET_PRISMATIC", label = "Prismatic" },
    { key = "EMPTY_SOCKET_RED",       label = "Red" },
    { key = "EMPTY_SOCKET_YELLOW",    label = "Yellow" },
    { key = "EMPTY_SOCKET_BLUE",      label = "Blue" },
}

local GEM_STAT_LABELS = {
    { key = "CRIT",    label = "Critical Strike" },
    { key = "HASTE",   label = "Haste" },
    { key = "MASTERY", label = "Mastery" },
    { key = "VERS",    label = "Versatility" },
}

local function BestGemStatForSpec(specID)
    if not (SW and type(SW.GetWeights) == "function") then return nil end
    local ok, w = pcall(SW.GetWeights, SW, specID)
    if not ok or type(w) ~= "table" then return nil end
    local bestLabel, bestVal = nil, 0
    for _, s in ipairs(GEM_STAT_LABELS) do
        local v = tonumber(w[s.key]) or 0
        if v > bestVal then
            bestVal = v
            bestLabel = s.label
        end
    end
    return bestLabel
end

local function AuditItemSockets(itemLink, specID, opts)
    opts = opts or {}
    if not itemLink then
        return { total = 0, filled = 0, empty = 0, types = {}, hasJC = false }
    end
    local statsFn = opts.getStats or (TA.Compat and TA.Compat.GetItemStats)
    local raw = nil
    if type(statsFn) == "function" then
        local ok, tbl = pcall(statsFn, itemLink)
        if ok and type(tbl) == "table" then raw = tbl end
    end
    local total = 0
    local types = {}
    if type(raw) == "table" then
        for _, sk in ipairs(SOCKET_KEYS) do
            local n = tonumber(raw[sk.key]) or 0
            if n > 0 then
                total = total + n
                types[#types + 1] = (n > 1) and (tostring(n) .. "x " .. sk.label) or sk.label
            end
        end
    end
    local filled = 0
    local gemFn = opts.getGem or (C_Item and C_Item.GetItemGem) or GetItemGem
    if total > 0 and type(gemFn) == "function" then
        for i = 1, total do
            local okG, gName = pcall(gemFn, itemLink, i)
            if okG and type(gName) == "string" and gName ~= "" then
                filled = filled + 1
            end
        end
    end
    local empty = math.max(0, total - filled)
    local hasJC = (opts.hasJC ~= nil) and (opts.hasJC == true)
        or (PlayerProfessionsCache["JEWELCRAFTING"] == true)
    local topStat = opts.topStat or BestGemStatForSpec(specID)
    local advice = nil
    local howToGet = nil
    if empty > 0 then
        advice = topStat and ("Prioritize " .. topStat .. " gem(s) for your spec.")
            or "Match your spec's top stat priority."
        if hasJC then
            howToGet = "You have Jewelcrafting: cut/socket your own gems (including BoP JC-only gems that cannot be bought on AH)."
        else
            howToGet = "Tradeable gems: Auction House or Jewelcrafting Crafting Orders. BoP/unique gems cannot be bought -- farm via Reputation vendors, Dungeon/Heroic badges, or PvP vendors."
        end
    end
    return {
        total = total,
        filled = filled,
        empty = empty,
        types = types,
        hasJC = hasJC,
        topStat = topStat,
        advice = advice,
        howToGet = howToGet,
    }
end

Gear.AuditItemSockets = AuditItemSockets

-- Debounced re-render for the bag-change events, which can fire many times
-- in a single loot/vendor action — each full render rescans every bag slot
-- against all 18 grid slots, so batching avoids repeating that scan per event.
-- Mirrors the same C_Timer.After debounce pattern Talents.lua already uses.
local bagRenderTimer = nil
local function ScheduleBagRender()
    if bagRenderTimer then return end
    bagRenderTimer = C_Timer.After(0.3, function()
        bagRenderTimer = nil
        if TA.UI and TA.UI.activeTab == "gear" and Gear.viewMode == "player" then
            if TA.QueueUIRefresh then
                TA:QueueUIRefresh()
            else
                if TA.Layout and TA.Layout.ReleasePane then
                    TA.Layout:ReleasePane(TA.UI.contentChild)
                    TA.Layout:ReleasePane(TA.UI.sideChild)
                end
                Gear:Render(TA.UI.contentChild, TA.UI.sideChild)
            end
        end
    end)
end

local function RefreshGearTab(self)
    if not (TA.UI and TA.UI.activeTab == "gear") then return end
    if TA.QueueUIRefresh then
        TA:QueueUIRefresh()
    else
        if TA.Layout and TA.Layout.ReleasePane then
            TA.Layout:ReleasePane(TA.UI.contentChild)
            TA.Layout:ReleasePane(TA.UI.sideChild)
        end
        self:Render(TA.UI.contentChild, TA.UI.sideChild)
    end
end

-- ── Events ────────────────────────────────────────────────────────────
function Gear:OnEvent(event, ...)
    if event == "PLAYER_EQUIPMENT_CHANGED" or event == "BAG_UPDATE" or event == "UNIT_INVENTORY_CHANGED" or event == "GET_ITEM_INFO_RECEIVED" then
        self.bagCache.time = 0
        ScheduleBagRender()
    elseif event == "PLAYER_TARGET_CHANGED" then
        if self.viewMode == "target" then
            if UnitIsPlayer("target") and CanInspect("target") then NotifyInspect("target") end
            RefreshGearTab(self)
        end
    elseif event == "INSPECT_READY" then
        local guid = ...
        local tGuid = UnitGUID("target")
        local secret = U.IsSecret and (U.IsSecret(guid) or U.IsSecret(tGuid))
        if self.viewMode == "target" and not secret and tGuid and tGuid == guid then
            RefreshGearTab(self)
        end
    elseif event == "SKILL_LINES_CHANGED" then
        RebuildProfessionsCache()
    end
end

function Gear:Init()
    -- Resolve class-dependent armor type now that the player unit is ready
    PRIMARY_ARMOR_TYPE = ResolveArmorType()
    TA:RegisterEvent("PLAYER_TARGET_CHANGED")
    TA:RegisterEvent("INSPECT_READY")
    -- SKILL_LINES_CHANGED is already registered globally in Core/Init.lua's
    -- PERSISTENT_EVENTS list; no need to register it again here.
    if TA.charDB then
        TA.charDB.pvxMode      = TA.charDB.pvxMode      or "pve"
        TA.charDB.weightSource = TA.charDB.weightSource or "built-in"
    end
    RebuildProfessionsCache()
end

-- ── Render ────────────────────────────────────────────────────────────
function Gear:Render(content, sidebar)
    for _, f in ipairs(self.frames) do if not f._laKind and not f._laRegion then f:Hide(); f:SetParent(nil) end end
    self.frames = {}
    for _, f in ipairs(self.sideFrames) do if not f._laKind and not f._laRegion then f:Hide(); f:SetParent(nil) end end
    self.sideFrames = {}

    local L = TA.Layout
    local function SideFS(layer)
        local f = (L and L.AcquireFontString)
            and L:AcquireFontString(sidebar, layer or "OVERLAY")
            or sidebar:CreateFontString(nil, layer or "OVERLAY", "GameFontNormal")
        if not f._laRegion then table.insert(self.sideFrames, f) end
        return f
    end
    local function SideTex(layer)
        local t = (L and L.AcquireTexture)
            and L:AcquireTexture(sidebar, layer or "ARTWORK")
            or sidebar:CreateTexture(nil, layer or "ARTWORK")
        if not t._laRegion then table.insert(self.sideFrames, t) end
        return t
    end
    local function ContentFS(layer)
        local f = (L and L.AcquireFontString)
            and L:AcquireFontString(content, layer or "OVERLAY")
            or content:CreateFontString(nil, layer or "OVERLAY", "GameFontNormal")
        if not f._laRegion then table.insert(self.frames, f) end
        return f
    end

    -- Place a hint in the sidebar so the dynamic resizing logic doesn't
    -- hide the sidebar (Gear uses on-demand sidebar via click).
    local hint = SideFS("OVERLAY")
    hint:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    hint:SetText("Click a gear slot\nfor details")
    hint:SetTextColor(0.50, 0.47, 0.42, 1)
    hint:SetPoint("TOP", sidebar, "TOP", 0, -20)
    hint:SetWidth(sidebar:GetWidth() - 12)
    hint:SetJustifyH("CENTER")

    -- ── GearSets UI ───────────────────────────────────────────────────
    local sideY = -60
    local sideW = sidebar:GetWidth() - 12

    local gsHeader = SideFS("OVERLAY")
    gsHeader:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
    gsHeader:SetText("|cFF8B7040GEAR SETS|r")
    gsHeader:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 6, sideY)
    gsHeader:SetWidth(sideW)
    sideY = sideY - 14

    -- Divider line
    local gsLine = SideTex("ARTWORK")
    gsLine:SetHeight(1)
    gsLine:SetPoint("TOPLEFT",  sidebar, "TOPLEFT",  4, sideY)
    gsLine:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -4, sideY)
    gsLine:SetColorTexture(0.30, 0.30, 0.35, 0.4)
    sideY = sideY - 8

    -- "Save Current" button
    local function BuildSaveBtn()
        local b = CreateFrame("Button", nil, sidebar, "BackdropTemplate")
        b:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
        b:SetBackdropColor(0.06, 0.10, 0.04, 1)
        b:SetBackdropBorderColor(0.20, 0.72, 0.30, 0.7)
        local lbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        lbl:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
        lbl:SetText("|cFF4AFF7A+|r Save Current Gear")
        lbl:SetPoint("LEFT", b, "LEFT", 8, 0)
        lbl:SetTextColor(0.82, 0.80, 0.75, 1)
        b._lbl = lbl
        return b
    end
    local saveBtn = (L and L.Acquire)
        and L:Acquire("retail_gear_save_btn", sidebar, BuildSaveBtn)
        or BuildSaveBtn()
    saveBtn:SetHeight(22)
    saveBtn:SetPoint("TOPLEFT",  sidebar, "TOPLEFT",  4, sideY)
    saveBtn:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -4, sideY)
    saveBtn:SetScript("OnClick", function()
        local GS = TA:GetModule("GearSets")
        if not GS then return end
        local _, specName = U.GetPlayerSpec()
        local defaultName = specName or "Set"
        if TA.charDB.gearSets and TA.charDB.gearSets[defaultName] then
            defaultName = defaultName .. " " .. date("%H%M")
        end
        GS:SaveSet(defaultName)
        C_Timer.After(0.1, function()
            RefreshGearTab(Gear)
        end)
    end)
    sideY = sideY - 26
    if not saveBtn._laKind then table.insert(self.sideFrames, saveBtn) end

    -- List existing sets as clickable rows
    local GS = TA:GetModule("GearSets")
    local gearSets = TA.charDB and TA.charDB.gearSets or {}
    local setCount = 0
    for setName, setData in pairs(gearSets) do
        setCount = setCount + 1
        local function BuildSetRow()
            local r = CreateFrame("Button", nil, sidebar, "BackdropTemplate")
            r:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
            r:SetBackdropColor(0.05, 0.05, 0.05, 1)
            r:SetBackdropBorderColor(0.40, 0.32, 0.08, 0.4)
            r._rowLbl = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            r._rowLbl:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
            r._rowLbl:SetPoint("LEFT", r, "LEFT", 6, 0)
            r._rowLbl:SetJustifyH("LEFT")
            r._rowLbl:SetWordWrap(false)
            r._rowLbl:SetTextColor(0.80, 0.78, 0.70, 1)
            r._countLbl = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            r._countLbl:SetFont(STANDARD_TEXT_FONT, 8, "OUTLINE")
            r._countLbl:SetPoint("RIGHT", r, "RIGHT", -6, 0)
            return r
        end
        local row = (L and L.Acquire)
            and L:Acquire("retail_gear_set_row", sidebar, BuildSetRow)
            or BuildSetRow()
        row:SetHeight(20)
        row:SetPoint("TOPLEFT",  sidebar, "TOPLEFT",  4, sideY)
        row:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -4, sideY)
        row:SetBackdropColor(0.05, 0.05, 0.05, 1)
        row:SetBackdropBorderColor(0.40, 0.32, 0.08, 0.4)

        local itemCount = 0
        if setData.slots then for _ in pairs(setData.slots) do itemCount = itemCount + 1 end end

        row._rowLbl:SetText(setName)
        row._rowLbl:SetWidth(math.max(40, (sidebar:GetWidth() or 180) - 58))
        row._countLbl:SetText("|cFF888780" .. itemCount .. " pc|r")

        row:SetScript("OnClick", function(_, button)
            if button == "RightButton" then
                if GS then
                    GS:DeleteSet(setName)
                    C_Timer.After(0.1, function()
                        RefreshGearTab(Gear)
                    end)
                end
            else
                if GS then GS:EquipSet(setName) end
            end
        end)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

        row:SetScript("OnEnter", function(self2)
            self2:SetBackdropBorderColor(1, 0.82, 0, 0.8)
            GameTooltip:SetOwner(self2, "ANCHOR_RIGHT")
            GameTooltip:SetText(setName, 1, 0.82, 0)
            GameTooltip:AddLine("Left-click: Equip this set", 1, 1, 1)
            GameTooltip:AddLine("Right-click: Delete this set", 0.7, 0.3, 0.3)
            if setData.specID then
                local _, sn = GetSpecializationInfoByID(setData.specID)
                GameTooltip:AddLine("Auto-equip: " .. (sn or "spec change"), 0.5, 0.8, 1)
            end
            if setData.pvp then
                GameTooltip:AddLine("Auto-equip: PvP instances", 0.5, 0.8, 1)
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function(self2)
            self2:SetBackdropBorderColor(0.40, 0.32, 0.08, 0.4)
            GameTooltip:Hide()
        end)

        sideY = sideY - 22
        if not row._laKind then table.insert(self.sideFrames, row) end
    end

    if setCount == 0 then
        local emptyLbl = SideFS("OVERLAY")
        emptyLbl:SetFont(STANDARD_TEXT_FONT, 9, "")
        emptyLbl:SetText("No saved sets yet")
        emptyLbl:SetTextColor(0.45, 0.42, 0.38, 1)
        emptyLbl:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 6, sideY)
        sideY = sideY - 14
    end

    sidebar:SetHeight(math.abs(sideY) + 10)

    -- Auto-detect PvP mode: if the player is in a PvP instance (arena/BG)
    -- or has War Mode enabled, default to PvP scoring unless manually toggled.
    local inInstance, instanceType = IsInInstance()
    local isPvPContext = (instanceType == "pvp" or instanceType == "arena")
                      or (C_PvP and C_PvP.IsWarModeDesired and C_PvP.IsWarModeDesired())
    if isPvPContext and TA.charDB and not TA.charDB.pvxModeManual then
        TA.charDB.pvxMode = "pvp"
    end

    local pvxMode      = (TA.charDB and TA.charDB.pvxMode)      or "pve"
    local weightSource = (TA.charDB and TA.charDB.weightSource) or "built-in"
    local padL, y     = 20, -10
    local w           = content:GetWidth() - 40

    -- Header (keep title crisp on one line so buttons never collide with it)
    local hdr = ContentFS("OVERLAY")
    hdr:SetFont(STANDARD_TEXT_FONT, 14, "")
    hdr:SetText(self.viewMode == "player" and "GEAR ADVISOR" or "TARGET SCOUTER")
    hdr:SetTextColor(1, 0.82, 0, 1)
    hdr:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    hdr:SetJustifyH("LEFT")
    hdr:SetWordWrap(false)

    local function MakeHeaderBtn(label, bw, active)
        local b = (L and L.Acquire)
            and L:Acquire("retail_gear_hdr_btn", content, function()
                local btn = CreateFrame("Button", nil, content, "BackdropTemplate")
                local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                fs:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
                fs:SetAllPoints(btn)
                fs:SetJustifyH("CENTER")
                btn._fs = fs
                return btn
            end)
            or CreateFrame("Button", nil, content, "BackdropTemplate")
        b:SetSize(bw, 22)
        if TA._ApplyBackdrop then
            if active then
                TA._ApplyBackdrop(b, 0.14, 0.12, 0.04, 0.96, 1.00, 0.82, 0.00, 0.78)
            else
                TA._ApplyBackdrop(b, 0.07, 0.09, 0.12, 0.96, 0.34, 0.32, 0.28, 0.90)
            end
        end
        local fs = b._fs
        if fs then
            fs:SetText(label)
            fs:SetTextColor(active and 1.00 or 0.86, active and 0.84 or 0.84, active and 0.22 or 0.80, 1)
        end
        b:SetScript("OnEnter", function(s)
            if TA._ApplyBackdrop then
                TA._ApplyBackdrop(s, 0.14, 0.16, 0.20, 0.98, 1.00, 0.82, 0.00, 0.88)
            end
            if fs then fs:SetTextColor(1, 0.92, 0.55, 1) end
        end)
        b:SetScript("OnLeave", function(s)
            if TA._ApplyBackdrop then
                if active then
                    TA._ApplyBackdrop(s, 0.14, 0.12, 0.04, 0.96, 1.00, 0.82, 0.00, 0.78)
                else
                    TA._ApplyBackdrop(s, 0.07, 0.09, 0.12, 0.96, 0.34, 0.32, 0.28, 0.90)
                end
            end
            if fs then fs:SetTextColor(active and 1.00 or 0.86, active and 0.84 or 0.84, active and 0.22 or 0.80, 1) end
        end)
        return b
    end

    -- View Mode toggle
    local viewBtn = MakeHeaderBtn(self.viewMode == "player" and "Scan Target" or "View Player", 96, self.viewMode == "target")
    viewBtn:SetPoint("TOPRIGHT", content, "TOPRIGHT", -padL, y + 4)
    viewBtn:SetScript("OnClick", function()
        self.viewMode = self.viewMode == "player" and "target" or "player"
        if self.viewMode == "target" and UnitIsPlayer("target") and CanInspect("target") then
            NotifyInspect("target")
        end
        RefreshGearTab(self)
    end)
    table.insert(self.frames, viewBtn)

    -- PvP toggle
    local pvpBtn = MakeHeaderBtn(pvxMode == "pvp" and "PvP: ON" or "PvP: OFF", 78, pvxMode == "pvp")
    pvpBtn:SetPoint("TOPRIGHT", viewBtn, "TOPLEFT", -4, 0)
    pvpBtn:SetScript("OnClick", function()
        local next = (pvxMode == "pve") and "pvp" or "pve"
        if TA.charDB then
            TA.charDB.pvxMode = next
            TA.charDB.pvxModeManual = true
        end
        RefreshGearTab(self)
    end)
    table.insert(self.frames, pvpBtn)

    -- Weight source cycling
    local srcBtn = MakeHeaderBtn("Src: " .. weightSource, 92, false)
    srcBtn:SetPoint("TOPRIGHT", pvpBtn, "TOPLEFT", -4, 0)
    srcBtn:SetScript("OnClick", function()
        local next = weightSource == "built-in" and "pawn"
                  or weightSource == "pawn"     and "custom"
                  or "built-in"
        if TA.charDB then TA.charDB.weightSource = next end
        RefreshGearTab(self)
    end)
    table.insert(self.frames, srcBtn)

    hdr:SetPoint("RIGHT", srcBtn, "LEFT", -8, 0)

    y = y - 24
    local disc = ContentFS("OVERLAY")
    disc:SetFont(STANDARD_TEXT_FONT, 10, "")
    disc:SetText("|cFFAAAAAAWeights: " .. weightSource:upper() .. " · PvP gear shows world + PvP ilvl (green). Click any slot for score details.|r")
    disc:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    y = y - 20

    local heirlooms = TA:GetModule("Heirlooms")
    if self.viewMode ~= "target" then
        local pLvl = (type(UnitLevel) == "function" and UnitLevel("player")) or 1
        local skipEmptyMaxHeirlooms = (TA.IsRetail or TA.flavor == "retail")
            and pLvl >= 80
            and heirlooms and heirlooms._scanned
            and (#(heirlooms._suggestions or {}) == 0)
        if heirlooms and heirlooms.Draw and not skipEmptyMaxHeirlooms then
            if (TA.IsRetail or TA.flavor == "retail") and pLvl >= 80 and not heirlooms._scanned and heirlooms.Scan then
                pcall(heirlooms.Scan, heirlooms)
            end
            if not ((TA.IsRetail or TA.flavor == "retail") and pLvl >= 80 and #(heirlooms._suggestions or {}) == 0) then
                y = heirlooms:Draw(content, y, w) or y
            else
                if heirlooms.ReleaseSecureButtons then heirlooms:ReleaseSecureButtons() end
                if heirlooms.ReleaseDrawn then heirlooms:ReleaseDrawn() end
            end
        elseif heirlooms then
            if heirlooms.ReleaseSecureButtons then heirlooms:ReleaseSecureButtons() end
            if heirlooms.ReleaseDrawn then heirlooms:ReleaseDrawn() end
        end
    elseif heirlooms then
        if heirlooms.ReleaseSecureButtons then heirlooms:ReleaseSecureButtons() end
        if heirlooms.ReleaseDrawn then heirlooms:ReleaseDrawn() end
    end

    if self.viewMode == "target" then
        if not UnitIsPlayer("target") then
            local errF = ContentFS("OVERLAY")
            errF:SetFont(STANDARD_TEXT_FONT, 12, "")
            errF:SetText("|cFF888780No valid player targeted for inspection.|r")
            errF:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y - 20)
            content:SetHeight(math.abs(y) + 60)
            return
        end
        self:RenderTargetGrid(content, sidebar, padL, y, w)
    else
        self:RenderPlayerGrid(content, sidebar, padL, y, w, pvxMode)
    end
end

-- ── Player Grid ───────────────────────────────────────────────────────
function Gear:RenderPlayerGrid(content, sidebar, padL, y, w, pvxMode)
    local specID = U.GetPlayerSpec()
    if not specID then
        content:SetHeight(math.abs(y) + 40)
        return
    end
    local colW, col = math.floor((w - 8) / 2), 0
    local claimedBags = {}
    local playerLevel = UnitLevel("player") or 1
    local pendingUpgrades = {}  -- collected for "Equip All" button

    -- Tracks the currently-equipped Main Hand state. CORE_GRID_SLOTS always
    -- lists Main Hand (16) immediately before Off Hand (17), so this is set
    -- before the Off Hand iteration reads it. Off Hand is meaningless without
    -- checking Main Hand first — a two-handed weapon makes it physically
    -- unusable, and an EMPTY Main Hand means gearing Off Hand is putting the
    -- cart before the horse. Without this, Main Hand and Off Hand were scored
    -- as fully independent slots and would perpetually suggest swapping into
    -- each other (equip an Off Hand "upgrade" -> game auto-unequips the 2H,
    -- or sits oddly next to an empty Main Hand -> next render flags Main Hand
    -- as needing attention -> repeat).
    local twoHandEquipped = false
    local mainHandEmpty   = false

    -- Fetched up front, independent of the grid loop's Main-Hand-before-
    -- Off-Hand ordering, so it's already known when Main Hand itself is
    -- being scanned below (a two-handed candidate for Main Hand replaces
    -- BOTH hands, so its true baseline is Main Hand + Off Hand combined,
    -- not Main Hand alone -- see twoHandBaseline below).
    local prefetchOHLink  = GetInventoryItemLink("player", 17)
    local prefetchOHScore = CalculateItemScore(prefetchOHLink, specID, pvxMode)

    for _, slotDef in ipairs(CORE_GRID_SLOTS) do
        local currentLink  = GetLiveEquippedLink(slotDef, "player")
        local currentScore = CalculateItemScore(currentLink, specID, pvxMode)
        local wIlvl, pIlvl, heirloomCap = GetItemIlvls(currentLink)
        local heirloomWarn = heirloomCap and playerLevel >= (heirloomCap - 2)
        local twoHandBaseline = nil

        if slotDef.slotID == 16 then
            local _, _, _, _, _, _, _, _, mhEquipLoc = currentLink and TA.Compat.GetItemInfo(currentLink)
            twoHandEquipped = (mhEquipLoc == "INVTYPE_2HWEAPON")
            mainHandEmpty   = (currentLink == nil)
            -- A 2H candidate must beat Main Hand + Off Hand combined (both
            -- get replaced) -- unless Main Hand is already 2H, in which case
            -- Off Hand is already empty/unusable and there's nothing extra
            -- to lose.
            twoHandBaseline = currentScore + (twoHandEquipped and 0 or prefetchOHScore)
        end

        local bestBagLink, bestBagScore, bBag, bSlot, claimedBy, claimedLink, claimedBag, claimedSlot =
            ScanBagsForUpgrades(slotDef.slotID, specID, pvxMode, currentScore, slotDef, claimedBags, twoHandBaseline)
        local hasUpgrade = bestBagLink ~= nil and (bestBagScore - currentScore) > 0.0001

        -- Off Hand is inert while a two-handed weapon is equipped, and
        -- premature while Main Hand is empty — don't suggest swapping it in
        -- either case, and don't flag its own empty state as a problem.
        local offHandBlockedByTwoHand = (slotDef.slotID == 17 and twoHandEquipped)
        local offHandBlockedByEmptyMH = (slotDef.slotID == 17 and mainHandEmpty)
        if offHandBlockedByTwoHand or offHandBlockedByEmptyMH then
            hasUpgrade = false
        end

        if hasUpgrade and bBag and bSlot then
            claimedBags[bBag .. "_" .. bSlot] = slotDef.name
        end

        local targetSlotID = slotDef.slotID
        if slotDef.isRing    then targetSlotID = (slotDef.ringIdx == 1 and 11 or 12) end
        if slotDef.isTrinket then targetSlotID = (slotDef.triIdx  == 1 and 13 or 14) end

        local cx = padL + col * (colW + 8)
        local L = TA.Layout
        local function BuildSlotRow()
            local r = CreateFrame("Button", nil, content, "BackdropTemplate")
            r:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })

            r._slNameF = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            r._slNameF:SetFont("Fonts\\FRIZQT__.TTF", 9, "")
            r._slNameF:SetPoint("TOPLEFT", r, "TOPLEFT", 10, -6)

            r._slIlvlF = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            r._slIlvlF:SetFont(STANDARD_TEXT_FONT, 9, "")
            r._slIlvlF:SetPoint("TOPRIGHT", r, "TOPRIGHT", -10, -6)

            r._nameF = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            r._nameF:SetFont(STANDARD_TEXT_FONT, 11, "")
            r._nameF:SetPoint("TOPLEFT", r, "TOPLEFT", 10, -18)

            r._statusF = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            r._statusF:SetFont(STANDARD_TEXT_FONT, 10, "")
            r._statusF:SetPoint("TOPLEFT", r, "TOPLEFT", 10, -34)
            r._statusF:SetPoint("RIGHT", r, "RIGHT", -54, 0)
            r._statusF:SetJustifyH("LEFT")

            local eb = CreateFrame("Button", nil, r, "BackdropTemplate")
            eb:SetSize(42, 16)
            eb:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -6, 4)
            eb:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
            eb:SetBackdropColor(0.08, 0.20, 0.08, 1)
            eb:SetBackdropBorderColor(0.20, 0.80, 0.30, 0.8)
            local eqLbl = eb:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            eqLbl:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
            eqLbl:SetText("Equip")
            eqLbl:SetTextColor(0.30, 0.92, 0.40, 1)
            eqLbl:SetAllPoints(eb)
            eqLbl:SetJustifyH("CENTER")
            eb:Hide()
            r._equipBtn = eb
            return r
        end
        local row = (L and L.Acquire)
            and L:Acquire("retail_gear_slot_row", content, BuildSlotRow)
            or BuildSlotRow()
        row:SetSize(colW, 52)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", cx, y)
        if not row._laKind then table.insert(self.frames, row) end

        -- Reset recycled overlays and optional child button before styling
        if TA.Modern and TA.Modern.ClearGlowBorder then TA.Modern:ClearGlowBorder(row) end
        if row._statusStrip then row._statusStrip:Hide() end
        if row._equipBtn then row._equipBtn:Hide() end

        local isEnchantWarning = false

        if hasUpgrade then
            row:SetBackdropColor(0.02, 0.06, 0.02, 0.9)
            row:SetBackdropBorderColor(0.12, 1.00, 0.00, 0.5)
        else
            row:SetBackdropColor(0.02, 0.02, 0.02, 0.9)
            row:SetBackdropBorderColor(0.35, 0.28, 0.06, 0.4)
        end

        local slNameF = row._slNameF
        slNameF:SetText(slotDef.name:upper())
        slNameF:SetTextColor(0.62, 0.59, 0.55, 1)

        local slIlvlF = row._slIlvlF
        if currentLink and wIlvl > 0 then
            if pIlvl then
                slIlvlF:SetText(wIlvl .. " |cFF00FF00(PvP " .. pIlvl .. ")|r")
            else
                slIlvlF:SetText(wIlvl .. " |cFF555555(no PvP)|r")
            end
            slIlvlF:Show()
        else
            slIlvlF:SetText("")
            slIlvlF:Hide()
        end

        local nameF = row._nameF
        if currentLink then
            local itemName, _, quality = TA.Compat.GetItemInfo(currentLink)
            local r, g, b = TA.Compat.GetItemQualityColor(quality or 1)
            nameF:SetText(U.Truncate(itemName or "Loading...", 24))
            if r and g and b then nameF:SetTextColor(r, g, b, 1) end
        elseif slotDef.isCosmetic then
            nameF:SetText("|cFF666666Cosmetic Slot|r")
        else
            nameF:SetText("|cFFFF4444Empty Slot|r")
        end

        local statusF = row._statusF
        statusF:SetText("")

        local M = TA.Modern  -- may be nil if UIModern not loaded

        if hasUpgrade then
            local pct = currentScore > 0 and math.floor(((bestBagScore - currentScore) / currentScore) * 100) or 0
            statusF:SetText("|cFF1EFF00Ready to Swap (+" .. pct .. "% score)|r")
            if M then
                M:ApplyGlowBorder(row, 0.12, 1.00, 0.00, 0.6)
                M:ApplyStatusStrip(row, "upgrade")
            end
        elseif claimedBy then
            statusF:SetText("|cFFAAAAAAClaimed by " .. claimedBy .. "|r")
            if M then M:ApplyStatusStrip(row, "warning") end
        elseif currentLink then
            if IsEnchantableSlot(slotDef.slotID, currentLink) then
                local ok, auditStr = AuditItemEnchants(currentLink, true)
                if not ok then
                    isEnchantWarning = true
                    -- Modern: red glow border + danger strip
                    statusF:SetText(auditStr)
                    row:SetBackdropColor(0.06, 0.02, 0.02, 0.9)
                    row:SetBackdropBorderColor(1.0, 0.27, 0.27, 0.6)
                    if M then
                        M:ApplyGlowBorder(row, 1.0, 0.30, 0.25, 0.7)
                        M:ApplyStatusStrip(row, "danger")
                    end
                else
                    statusF:SetText("|cFF888780Enchanted|r")
                    if M then M:ApplyStatusStrip(row, "ok") end
                end
            else
                statusF:SetText("|cFF888780Equipped|r")
                if M then M:ApplyStatusStrip(row, "ok") end
            end
        elseif offHandBlockedByTwoHand then
            -- Empty Off Hand is correct, not a problem, while wielding a 2H weapon.
            statusF:SetText("|cFF888780Two-Handed weapon equipped|r")
            if M then M:ApplyStatusStrip(row, "ok") end
        elseif offHandBlockedByEmptyMH then
            -- Off Hand isn't the real problem here — Main Hand being empty is.
            statusF:SetText("|cFFFF9A1AEquip a Main Hand weapon first|r")
            row:SetBackdropBorderColor(1.0, 0.60, 0.10, 0.5)
            if M then M:ApplyStatusStrip(row, "warning") end
        elseif slotDef.isCosmetic then
            -- Shirt and Tabard are purely cosmetic; never flag them as missing gear.
            statusF:SetText("|cFF666666Optional (Cosmetic)|r")
        else
            statusF:SetText("|cFFFF4444Missing Item|r")
            row:SetBackdropBorderColor(1.0, 0.27, 0.27, 0.6)
            if M then
                M:ApplyGlowBorder(row, 1.0, 0.30, 0.25, 0.8)
                M:ApplyStatusStrip(row, "danger")
            end
        end

        -- Tooltip injection
        local capScore       = currentScore
        local capBestScore   = bestBagScore
        local capHasUp       = hasUpgrade
        local capPvxMode     = pvxMode
        local capHeirloomCap = heirloomCap
        local capHeirloomWarn= heirloomWarn
        row:SetScript("OnEnter", function(s)
            row:SetBackdropBorderColor(1, 0.82, 0, 0.8)
            if currentLink then
                GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(currentLink)
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("ToonAge:", 1, 0.82, 0)
                GameTooltip:AddLine("Mode: " .. capPvxMode:upper(), 0.55, 0.44, 0.25)
                GameTooltip:AddLine("Score: " .. capScore, 1, 1, 1)
                if capHasUp then
                    GameTooltip:AddLine("Bag upgrade: +" .. math.floor(capBestScore - capScore) .. " score", 0.12, 1.0, 0.0)
                end
                if capHeirloomCap then
                    if capHeirloomWarn then
                        GameTooltip:AddLine("[!] Heirloom scales to level " .. capHeirloomCap .. " — upgrade soon", 1.0, 0.53, 0.0)
                    else
                        GameTooltip:AddLine("Heirloom — scales to level " .. capHeirloomCap, 0.05, 0.96, 0.93)
                    end
                end
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function()
            if capHasUp then
                row:SetBackdropBorderColor(0.12, 1.00, 0.00, 0.5)
            elseif isEnchantWarning then
                row:SetBackdropBorderColor(1.0, 0.27, 0.27, 0.6)
            else
                row:SetBackdropBorderColor(0.35, 0.28, 0.06, 0.4)
            end
            GameTooltip:Hide()
        end)

        local capSlotID       = targetSlotID
        local capCurLink      = currentLink
        local capUpLink       = bestBagLink
        local capCurScore     = currentScore
        local capUpScore      = bestBagScore
        local capBBag         = bBag
        local capBSlot        = bSlot
        local capClaimedBy    = claimedBy
        local capClaimedLink  = claimedLink
        local capClaimedBag   = claimedBag
        local capClaimedSlot  = claimedSlot
        row:SetScript("OnClick", function()
            self.selectedSlot = capSlotID
            self:RenderSidebarDetails(
                sidebar, capSlotID, capCurLink, capUpLink,
                capCurScore, capUpScore, false,
                capBBag, capBSlot, capClaimedBy,
                capClaimedLink, capClaimedBag, capClaimedSlot
            )
        end)

        -- Inline Equip button (only shown when an upgrade is available)
        if hasUpgrade and bBag and bSlot and row._equipBtn then
            local eqBag, eqSlot, eqTargetSlot = bBag, bSlot, targetSlotID
            local equipBtn = row._equipBtn
            equipBtn:SetBackdropColor(0.08, 0.20, 0.08, 1)
            equipBtn:SetBackdropBorderColor(0.20, 0.80, 0.30, 0.8)
            equipBtn:SetScript("OnClick", function(_, btn2)
                if btn2 == "LeftButton" or btn2 == nil then
                    local ok, why = U.SafeEquip(eqBag, eqSlot, eqTargetSlot, { allowPrompt = true })
                    if not ok then TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[TA]|r Not equipped: " .. why .. ".") end
                end
            end)
            equipBtn:SetScript("OnEnter", function(f)
                f:SetBackdropColor(0.12, 0.30, 0.12, 1)
            end)
            equipBtn:SetScript("OnLeave", function(f)
                f:SetBackdropColor(0.08, 0.20, 0.08, 1)
            end)
            equipBtn:Show()

            table.insert(pendingUpgrades, { bag = eqBag, slot = eqSlot, target = eqTargetSlot, name = slotDef.name })
        end

        col = col + 1
        if col >= 2 then col = 0; y = y - 58 end
    end

    local L = TA.Layout
    local function ContentFS(layer)
        local f = (L and L.AcquireFontString)
            and L:AcquireFontString(content, layer or "OVERLAY")
            or content:CreateFontString(nil, layer or "OVERLAY", "GameFontNormal")
        if not f._laRegion then table.insert(self.frames, f) end
        return f
    end
    local function ContentTex(layer)
        local t = (L and L.AcquireTexture)
            and L:AcquireTexture(content, layer or "ARTWORK")
            or content:CreateTexture(nil, layer or "ARTWORK")
        if not t._laRegion then table.insert(self.frames, t) end
        return t
    end

    -- ── Equip All Upgrades button ─────────────────────────────────────
    if #pendingUpgrades > 0 then
        y = y - 12
        local function BuildEquipAllBtn()
            local b = CreateFrame("Button", nil, content, "BackdropTemplate")
            b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
            b:SetBackdropColor(0.06, 0.18, 0.06, 1)
            b:SetBackdropBorderColor(0.20, 0.80, 0.30, 0.9)
            local lbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            lbl:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
            lbl:SetTextColor(0.30, 0.92, 0.40, 1)
            lbl:SetAllPoints(b)
            lbl:SetJustifyH("CENTER")
            b._lbl = lbl
            return b
        end
        local equipAllBtn = (L and L.Acquire)
            and L:Acquire("retail_gear_equip_all_btn", content, BuildEquipAllBtn)
            or BuildEquipAllBtn()
        equipAllBtn:SetSize(w, 26)
        equipAllBtn:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        equipAllBtn:SetBackdropColor(0.06, 0.18, 0.06, 1)
        equipAllBtn:SetBackdropBorderColor(0.20, 0.80, 0.30, 0.9)
        equipAllBtn._lbl:SetText((ToonAge.Utils.Glyph("check") .. " Equip All Upgrades (") .. #pendingUpgrades .. ")")

        equipAllBtn:SetScript("OnClick", function()
            local left = {}
            for _, up in ipairs(pendingUpgrades) do
                local ok, why = U.SafeEquip(up.bag, up.slot, up.target, { skipUnbound = true })
                if not ok then
                    left[#left + 1] = (up.name or "?") .. " (" .. why .. ")"
                    if why == "in combat" then break end
                end
            end
            if #left > 0 then
                TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[TA]|r Not equipped: " .. table.concat(left, ", ")
                    .. ". Use each slot's Equip button for bind-on-equip items.")
            end
            C_Timer.After(0.5, function()
                RefreshGearTab(self)
            end)
        end)
        equipAllBtn:SetScript("OnEnter", function(f)
            f:SetBackdropColor(0.10, 0.28, 0.10, 1)
            GameTooltip:SetOwner(f, "ANCHOR_TOP")
            GameTooltip:SetText("Equip All Upgrades", 0.30, 0.92, 0.40)
            for _, up in ipairs(pendingUpgrades) do
                GameTooltip:AddLine("  " .. up.name, 0.8, 0.8, 0.8)
            end
            GameTooltip:Show()
        end)
        equipAllBtn:SetScript("OnLeave", function(f)
            f:SetBackdropColor(0.06, 0.18, 0.06, 1)
            GameTooltip:Hide()
        end)
        if not equipAllBtn._laKind then table.insert(self.frames, equipAllBtn) end
        y = y - 32
    end

    -- Currency section
    y = y - 10
    local curHdr = ContentFS("OVERLAY")
    curHdr:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    curHdr:SetText("MIDNIGHT UPGRADE CURRENCIES")
    curHdr:SetTextColor(0.62, 0.59, 0.55, 1)
    curHdr:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    y = y - 20

    local currencies = Gear.UPGRADE_CURRENCIES

    local cx = padL
    for _, c in ipairs(currencies) do
        local info  = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(c.id)
        local count = info and info.quantity or 0
        local max   = info and info.maxQuantity and info.maxQuantity > 0 and info.maxQuantity or nil

        local function BuildCurBox()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
            f:SetBackdropColor(0.02, 0.02, 0.02, 0.9)
            f:SetBackdropBorderColor(0.35, 0.28, 0.06, 0.4)
            f._val = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._val:SetFont(STANDARD_TEXT_FONT, 12, "")
            f._val:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -6)
            f._name = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._name:SetFont(STANDARD_TEXT_FONT, 8, "")
            f._name:SetTextColor(0.7, 0.7, 0.7, 1)
            f._name:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -20)
            return f
        end
        local curBox = (L and L.Acquire)
            and L:Acquire("retail_gear_currency_box", content, BuildCurBox)
            or BuildCurBox()
        curBox:SetSize(115, 36)
        curBox:SetPoint("TOPLEFT", content, "TOPLEFT", cx, y)
        if not curBox._laKind then table.insert(self.frames, curBox) end
        curBox._val:SetText(c.color .. count .. "|r" .. (max and (" / " .. max) or ""))
        curBox._name:SetText(U.Truncate(c.name, 22))
        cx = cx + 122
    end
    y = y - 44
    -- ── Dungeon Gear Suggestions ─────────────────────────────────────────────
    local DG = TA:GetModule("DungeonGear")
    if DG and DG.GetFormattedSuggestions then
        local suggestions = DG:GetFormattedSuggestions()
        if #suggestions > 0 then
            y = y - 16
            local dgHdr = ContentFS("OVERLAY")
            dgHdr:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
            dgHdr:SetText("DUNGEON UPGRADES — Your weakest slots")
            dgHdr:SetTextColor(0.55, 0.40, 0.08, 1)
            dgHdr:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
            y = y - 4

            local dgLine = ContentTex("ARTWORK")
            dgLine:SetHeight(1)
            dgLine:SetPoint("TOPLEFT",  content, "TOPLEFT",  padL, y)
            dgLine:SetPoint("TOPRIGHT", content, "TOPRIGHT", -padL, y)
            dgLine:SetColorTexture(0.40, 0.32, 0.08, 0.5)
            y = y - 8

            for _, line in ipairs(suggestions) do
                local sF = ContentFS("OVERLAY")
                sF:SetFont(STANDARD_TEXT_FONT, 10, "")
                sF:SetText("  " .. line)
                sF:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
                sF:SetWidth(w)
                sF:SetJustifyH("LEFT")
                y = y - 14
            end
        end
    end

    content:SetHeight(math.abs(y) + 60)
end

-- ── Target Grid ───────────────────────────────────────────────────────
function Gear:RenderTargetGrid(content, sidebar, padL, y, w)
    local L = TA.Layout
    local function ContentFS(layer)
        local f = (L and L.AcquireFontString)
            and L:AcquireFontString(content, layer or "OVERLAY")
            or content:CreateFontString(nil, layer or "OVERLAY", "GameFontNormal")
        if not f._laRegion then table.insert(self.frames, f) end
        return f
    end

    local headerRowY = y
    local rawName  = UnitName("target")
    local _, rawClass = UnitClass("target")
    local rawLevel = UnitLevel("target")
    local tName  = (rawName ~= nil and not (U.IsSecret and U.IsSecret(rawName))) and tostring(rawName) or "Target"
    local tClass = (rawClass ~= nil and not (U.IsSecret and U.IsSecret(rawClass))) and tostring(rawClass) or "UNKNOWN"
    local tLevel = (U.SafeNum and U.SafeNum(rawLevel)) or tonumber(rawLevel) or 0

    local statText = ContentFS("OVERLAY")
    statText:SetFont(STANDARD_TEXT_FONT, 12, "")
    statText:SetText(string.format("Inspecting: |cFFFFFFFF%s|r  |cFF888780(Level %d %s)|r",
        tName, tLevel, tClass:lower():gsub("^%l", string.upper)))
    statText:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)

    y = y - 30
    local colW, col = math.floor((w - 8) / 2), 0
    local totalIlvl, count = 0, 0

    for _, slotDef in ipairs(CORE_GRID_SLOTS) do
        local currentLink = GetLiveEquippedLink(slotDef, "target")
        local isEnchanted, auditStr = AuditItemEnchants(currentLink, IsEnchantableSlot(slotDef.slotID, currentLink))

        if currentLink then
            local ilvl = U.GetItemIlvl(currentLink)
            totalIlvl = totalIlvl + ilvl
            count = count + 1
        end

        local cx = padL + col * (colW + 8)
        local function BuildTargetSlotRow()
            local r = CreateFrame("Button", nil, content, "BackdropTemplate")
            r:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
            r._slNameF = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            r._slNameF:SetFont(STANDARD_TEXT_FONT, 9, "")
            r._slNameF:SetTextColor(0.55, 0.44, 0.25, 1)
            r._slNameF:SetPoint("TOPLEFT", r, "TOPLEFT", 10, -6)
            r._nameF = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            r._nameF:SetFont(STANDARD_TEXT_FONT, 11, "")
            r._nameF:SetPoint("TOPLEFT", r, "TOPLEFT", 10, -18)
            r._statusF = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            r._statusF:SetFont(STANDARD_TEXT_FONT, 10, "")
            r._statusF:SetPoint("TOPLEFT", r, "TOPLEFT", 10, -34)
            return r
        end
        local row = (L and L.Acquire)
            and L:Acquire("retail_gear_target_slot_row", content, BuildTargetSlotRow)
            or BuildTargetSlotRow()
        row:SetSize(colW, 52)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", cx, y)
        if not row._laKind then table.insert(self.frames, row) end

        if currentLink and not isEnchanted then
            row:SetBackdropColor(0.06, 0.02, 0.02, 0.9)
            row:SetBackdropBorderColor(1.0, 0.27, 0.27, 0.6)
        else
            row:SetBackdropColor(0.02, 0.02, 0.02, 0.9)
            row:SetBackdropBorderColor(0.35, 0.28, 0.06, 0.4)
        end

        row._slNameF:SetText(slotDef.name:upper())
        if currentLink then
            local itemName, _, quality = TA.Compat.GetItemInfo(currentLink)
            local r, g, b = TA.Compat.GetItemQualityColor(quality or 1)
            row._nameF:SetText(U.Truncate(itemName or "Loading...", 24))
            if r and g and b then row._nameF:SetTextColor(r, g, b, 1) end
        else
            row._nameF:SetText("|cFF888780Empty Slot|r")
        end
        row._statusF:SetText(auditStr)

        local capLink = currentLink
        row:SetScript("OnEnter", function(s)
            row:SetBackdropBorderColor(1, 0.82, 0, 0.8)
            if capLink then GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(capLink); GameTooltip:Show() end
        end)
        row:SetScript("OnLeave", function()
            row:SetBackdropBorderColor(0.35, 0.28, 0.06, 0.4)
            GameTooltip:Hide()
        end)
        row:SetScript("OnClick", function()
            self:RenderSidebarDetails(sidebar, slotDef.slotID, capLink, nil, 0, 0, true)
        end)

        col = col + 1
        if col >= 2 then col = 0; y = y - 58 end
    end

    local ilvlBox = ContentFS("OVERLAY")
    ilvlBox:SetFont(STANDARD_TEXT_FONT, 13, "")
    ilvlBox:SetText("True Average iLvl: " .. (count > 0 and math.floor(totalIlvl / count) or 0))
    ilvlBox:SetTextColor(0.64, 0.21, 0.93, 1)
    ilvlBox:SetPoint("TOPRIGHT", content, "TOPRIGHT", -padL, headerRowY)

    content:SetHeight(math.abs(y) + 20)
end

-- ── Sidebar details ───────────────────────────────────────────────────
function Gear:RenderSidebarDetails(parent, slotID, curLink, upLink, curScore, upScore, isTarget,
                                    bag, slot, claimedBy, claimedLink, claimedBag, claimedSlot)
    local L = TA.Layout
    if L and L.ReleasePane then L:ReleasePane(parent) end
    for _, f in ipairs(self.sideFrames) do if not f._laKind and not f._laRegion then f:Hide(); f:SetParent(nil) end end
    self.sideFrames = {}
    local y, w = -8, parent:GetWidth() - 12

    local function SLabel(text, size, r, g, b)
        local f = (L and L.AcquireFontString)
            and L:AcquireFontString(parent, "OVERLAY")
            or parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f:SetFont(STANDARD_TEXT_FONT, size or 10, "")
        f:SetText(text)
        f:SetTextColor(r or 0.78, g or 0.73, b or 0.48, 1)
        f:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, y)
        f:SetWidth(w)
        y = y - (f:GetStringHeight() or 14) - 6
        if not f._laRegion then table.insert(self.sideFrames, f) end
    end

    local function SButton(label, onClick)
        local function BuildSideBtn()
            local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
            local lbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            lbl:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
            lbl:SetAllPoints(b)
            lbl:SetJustifyH("CENTER")
            b._fs = lbl
            return b
        end
        local btn = (L and L.Acquire)
            and L:Acquire("retail_gear_side_btn", parent, BuildSideBtn)
            or BuildSideBtn()
        btn:SetSize(w - 6, 24)
        btn:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, y)
        if TA._ApplyBackdrop then
            TA._ApplyBackdrop(btn, 0.08, 0.14, 0.10, 0.96, 0.24, 0.62, 0.30, 0.88)
        end
        local fs = btn._fs
        fs:SetText(label)
        fs:SetTextColor(0.86, 0.96, 0.86, 1)
        btn:SetScript("OnEnter", function(s)
            if TA._ApplyBackdrop then
                TA._ApplyBackdrop(s, 0.12, 0.22, 0.14, 0.98, 1.00, 0.82, 0.00, 0.90)
            end
            fs:SetTextColor(1, 0.92, 0.55, 1)
        end)
        btn:SetScript("OnLeave", function(s)
            if TA._ApplyBackdrop then
                TA._ApplyBackdrop(s, 0.08, 0.14, 0.10, 0.96, 0.24, 0.62, 0.30, 0.88)
            end
            fs:SetTextColor(0.86, 0.96, 0.86, 1)
        end)
        btn:SetScript("OnClick", onClick)
        if not btn._laKind then table.insert(self.sideFrames, btn) end
        y = y - 30
    end

    if isTarget then
        SLabel("TARGET INSPECTION", 11, 1, 0.82, 0)
        SLabel(curLink and (TA.Compat.GetItemInfo(curLink) or "Equipped Item") or "Empty Slot",
               10, curLink and 1 or 0.5, curLink and 1 or 0.5, curLink and 1 or 0.5)
        parent:SetHeight(math.abs(y) + 10)
        return
    end

    SLabel("GEAR SCORE COMPARISON", 11, 1, 0.82, 0)
    if curLink then
        local wI, pI = GetItemIlvls(curLink)
        SLabel("|cFF8B7040Score:|r " .. curScore, 10)
        SLabel("iLvl: " .. wI .. (pI and ("  |cFF00FF00PvP: " .. pI .. "|r") or "  |cFF555555(no PvP)|r"), 9)
        local equippedName = TA.Compat.GetItemInfo(curLink) or "Equipped Item"
        if upLink and upScore > curScore then
            equippedName = U.MarkItemName(equippedName, "downgrade", true)
        end
        SLabel(equippedName, 9, 0.55, 0.44, 0.25)
    else
        SLabel("|cFF8B7040Score:|r 0 (Empty)", 10)
    end

    y = y - 4
    if upLink then
        SLabel("|cFF1EFF00[+] Upgrade Ready|r", 10, 0.12, 1.0, 0.0)
        SLabel(U.MarkItemName(TA.Compat.GetItemInfo(upLink) or "Upgrade Item", "upgrade", true), 10, 1, 1, 1)
        SLabel("Score: " .. upScore .. "  |cFF1EFF00(+" .. math.floor(upScore - curScore) .. ")|r", 9, 0.12, 1.0, 0.0)
        SButton("Equip Now", function()
            local ok, why = U.SafeEquip(bag, slot, slotID, { allowPrompt = true })
            if not ok then TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[TA]|r Not equipped: " .. why .. ".") end
        end)
    elseif claimedBy then
        SLabel("|cFFAAAAAA[!] Best upgrade claimed by " .. claimedBy .. "|r", 10)
        if claimedLink and claimedBag and claimedSlot then
            SLabel(TA.Compat.GetItemInfo(claimedLink) or "Claimed Item", 9, 0.8, 0.8, 0.8)
            SButton("Force Override", function()
                local ok, why = U.SafeEquip(claimedBag, claimedSlot, slotID, { allowPrompt = true })
                if not ok then TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[TA]|r Not equipped: " .. why .. ".") end
            end)
        end
    else
        SLabel("[OK] Slot is optimized.", 10, 0.5, 0.5, 0.5)
    end

    -- Enchant & Socket sidebar audit (connects Gear <-> Professions)
    if curLink then
        y = y - 4
        local isOk, auditStr = AuditItemEnchants(curLink, IsEnchantableSlot(slotID, curLink))
        SLabel(auditStr ~= "" and auditStr or "|cFF555555[OK] No enchant slot|r", 9)
        local activeSpecID = (U.GetPlayerSpec and U.GetPlayerSpec()) or nil
        local sock = AuditItemSockets(curLink, activeSpecID)
        if sock.total > 0 then
            if sock.empty > 0 then
                local typeStr = (#sock.types > 0) and (" (" .. table.concat(sock.types, ", ") .. ")") or ""
                SLabel("|cFFFFAA33[!] " .. sock.empty .. "/" .. sock.total .. " empty socket(s)" .. typeStr .. "|r", 9)
                if sock.advice then SLabel(sock.advice, 9, 0.85, 0.90, 0.95) end
                if sock.howToGet then SLabel(sock.howToGet, 9, 0.65, 0.68, 0.72) end
            else
                SLabel("|cFF888780[OK] Sockets filled (" .. sock.filled .. "/" .. sock.total .. ")|r", 9)
            end
        end
        if (not isOk and auditStr:find("Needs")) or (sock.empty > 0) then
            SButton("Open Professions", function()
                if TA.UI and TA.UI.SetTab then
                    TA.UI:SetTab("professions")
                else
                    pcall(ToggleSpellBook, BOOKTYPE_PROFESSION)
                end
            end)
        end
    end

    parent:SetHeight(math.abs(y) + 10)
end


-- =============================================================================
-- TOOLTIP INJECTION — ToonAge Score + Upgrade Arrow
-- =============================================================================
-- Hooks GameTooltip to show the item's ToonAge weighted score and whether
-- it's an upgrade over the currently equipped item in that slot.
-- Inspired by Pawn's approach but using ToonAge's own stat weight system.

local TOOLTIP_INJECTED_KEY = "TA_INJECTED"  -- prevent double-injection

-- Slot ID lookup from equip location strings returned by GetItemInfoInstant
local EQUIP_LOC_TO_SLOT = {
    INVTYPE_HEAD      = 1,  INVTYPE_NECK      = 2,  INVTYPE_SHOULDER  = 3,
    INVTYPE_BODY      = 4,  INVTYPE_CHEST     = 5,  INVTYPE_ROBE      = 5,
    INVTYPE_WAIST     = 6,  INVTYPE_LEGS      = 7,  INVTYPE_FEET      = 8,
    INVTYPE_WRIST     = 9,  INVTYPE_HAND      = 10,
    INVTYPE_FINGER    = 11, INVTYPE_TRINKET   = 13,
    INVTYPE_CLOAK     = 15, INVTYPE_WEAPON    = 16,
    INVTYPE_SHIELD    = 17, INVTYPE_2HWEAPON  = 16,
    INVTYPE_WEAPONMAINHAND = 16, INVTYPE_WEAPONOFFHAND = 17,
    INVTYPE_HOLDABLE  = 17, INVTYPE_RANGED    = 16,
    INVTYPE_RANGEDRIGHT = 16,
}

local function InjectTooltipScore(tooltip, itemLink)
    if not itemLink then return end
    if not TA.charDB then return end

    -- Prevent double injection (tooltip can fire multiple times for same item)
    if tooltip[TOOLTIP_INJECTED_KEY] == itemLink then return end
    tooltip[TOOLTIP_INJECTED_KEY] = itemLink

    local specID = U.GetPlayerSpec()
    if not specID then return end

    local pvxMode = (TA.charDB and TA.charDB.pvxMode) or "pve"
    local score   = CalculateItemScore(itemLink, specID, pvxMode)
    if not score or score <= 0 then return end

    -- Retail removed the GetItemInfoInstant global. The TooltipDataProcessor
    -- hook (below) lands here. ReadItemInstant does not call a nil.
    local _, _, _, equipLoc = ReadItemInstant(itemLink)
    if not equipLoc or equipLoc == "" then return end
    local slotID = EQUIP_LOC_TO_SLOT[equipLoc]
    if not slotID then return end

    -- Get currently equipped item score for comparison
    local equippedLink = GetInventoryItemLink("player", slotID)
    local equippedScore = 0
    if equippedLink then
        equippedScore = CalculateItemScore(equippedLink, specID, pvxMode)
    end

    -- Fix (2026-09-13): weapon slots need hand-aware comparisons, not a flat
    -- "what's in this slot right now":
    --   * A two-handed candidate replaces BOTH hands, so it must beat Main
    --     Hand + Off Hand combined, not Main Hand alone -- otherwise a 2H
    --     could show as a big upgrade over just the Main Hand while actually
    --     being a net loss once the Off Hand's stats are given up too.
    --   * An off-hand-only item (shield/holdable/off-hand weapon) can't
    --     physically be equipped while a two-handed weapon occupies Main
    --     Hand -- doing so unequips the 2H entirely. GetInventoryItemLink for
    --     Off Hand returns nothing in that case, so equippedScore was 0 and
    --     the diff below always showed a false "upgrade" for any off-hand
    --     item hovered while wielding a 2H (the "dual wield" bug report).
    --     Compare against the 2H's own score instead, since that's what
    --     equipping this item would actually cost.
    if equipLoc == "INVTYPE_2HWEAPON" or equipLoc == "INVTYPE_WEAPONOFFHAND"
        or equipLoc == "INVTYPE_HOLDABLE" or equipLoc == "INVTYPE_SHIELD" then
        local mhLink = GetInventoryItemLink("player", 16)
        local _, _, _, _, _, _, _, _, mhEquipLoc = mhLink and TA.Compat.GetItemInfo(mhLink)
        local mhTwoHand = (mhEquipLoc == "INVTYPE_2HWEAPON")
        local mhScore = CalculateItemScore(mhLink, specID, pvxMode)

        if equipLoc == "INVTYPE_2HWEAPON" then
            local ohLink = GetInventoryItemLink("player", 17)
            local ohScore = (not mhTwoHand) and CalculateItemScore(ohLink, specID, pvxMode) or 0
            equippedScore = mhScore + ohScore
        elseif mhTwoHand then
            -- Off-hand-only item, but Main Hand is already a 2H: equipping
            -- this sacrifices the 2H's full value, not a free addition.
            equippedScore = mhScore
        end
    end

    -- For rings/trinkets, check both slots and use the lower score
    if equipLoc == "INVTYPE_FINGER" then
        local link2 = GetInventoryItemLink("player", 12)
        if link2 then
            local score2 = CalculateItemScore(link2, specID, pvxMode)
            equippedScore = math.min(equippedScore, score2)
        end
    elseif equipLoc == "INVTYPE_TRINKET" then
        local link2 = GetInventoryItemLink("player", 14)
        if link2 then
            local score2 = CalculateItemScore(link2, specID, pvxMode)
            equippedScore = math.min(equippedScore, score2)
        end
    end

    -- Build the tooltip line
    tooltip:AddLine(" ")
    tooltip:AddLine("ToonAge Score", 0.40, 0.75, 1.00)

    local diff = score - equippedScore
    local kind
    if equippedScore > 0 and diff > 0 then kind = "upgrade"
    elseif equippedScore > 0 and diff < 0 then kind = "downgrade" end
    if kind then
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
            0.92, 0.90, 0.87,
            0.30, 0.92, 0.40
        )
    elseif equippedScore > 0 and diff < 0 then
        local pct = math.floor((math.abs(diff) / equippedScore) * 100)
        tooltip:AddDoubleLine(
            string.format("Score: %d", math.floor(score)),
            "|cFFFF6666-" .. pct .. "%|r",
            0.92, 0.90, 0.87,
            1.00, 0.40, 0.40
        )
    else
        tooltip:AddDoubleLine(
            string.format("Score: %d", math.floor(score)),
            equippedScore > 0 and "|cFFAAAAAAAAequal|r" or "|cFFAAAAAAAAno comparison|r",
            0.92, 0.90, 0.87,
            0.60, 0.60, 0.60
        )
    end

    tooltip:Show()
end

-- ── Hook GameTooltip methods ──────────────────────────────────────────────────
-- We hook after the tooltip is populated (hooksecurefunc runs AFTER the
-- original), extract the item link, and inject our score line.

local function OnTooltipSetItem(tooltip)
    if not tooltip or not tooltip.GetItem then return end
    local _, itemLink = tooltip:GetItem()
    if itemLink then
        InjectTooltipScore(tooltip, itemLink)
    end
end

-- Clear injection flag when tooltip is cleared
local function OnTooltipCleared(tooltip)
    if tooltip then
        tooltip[TOOLTIP_INJECTED_KEY] = nil
    end
end

-- Register hooks on Gear:Init() — deferred so we don't hook before the game
-- has fully loaded tooltip infrastructure.
local origInit = Gear.Init
function Gear:Init()
    origInit(self)

    -- Hook the primary GameTooltip (stand down when TooltipScorer is active to avoid duplicate lines)
    local function ShouldInject()
        return not (TA.GetModule and TA:GetModule("TooltipScorer"))
    end
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall then
        -- Retail 10.0.2+ tooltip data system
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if not ShouldInject() then return end
            if tooltip == GameTooltip or tooltip == ItemRefTooltip then
                local _, itemLink = tooltip:GetItem()
                if itemLink then
                    InjectTooltipScore(tooltip, itemLink)
                end
            end
        end)
    else
        -- Legacy hook path
        hooksecurefunc(GameTooltip, "SetBagItem", function(tt, bag, slot)
            if not ShouldInject() then return end
            local itemLink = C_Container and C_Container.GetContainerItemLink(bag, slot)
                          or GetContainerItemLink(bag, slot)
            if itemLink then InjectTooltipScore(tt, itemLink) end
        end)
        hooksecurefunc(GameTooltip, "SetInventoryItem", function(tt, unit, slot)
            if not ShouldInject() then return end
            local itemLink = GetInventoryItemLink(unit, slot)
            if itemLink then InjectTooltipScore(tt, itemLink) end
        end)
        hooksecurefunc(GameTooltip, "SetHyperlink", function(tt, link)
            if not ShouldInject() then return end
            if link and link:match("^item:") then
                InjectTooltipScore(tt, link)
            end
        end)
        hooksecurefunc(GameTooltip, "SetMerchantItem", function(tt, index)
            if not ShouldInject() then return end
            local itemLink = GetMerchantItemLink(index)
            if itemLink then InjectTooltipScore(tt, itemLink) end
        end)
        hooksecurefunc(GameTooltip, "SetQuestItem", function(tt, type, index)
            if not ShouldInject() then return end
            local itemLink = GetQuestItemLink(type, index)
            if itemLink then InjectTooltipScore(tt, itemLink) end
        end)
        hooksecurefunc(GameTooltip, "SetQuestLogItem", function(tt, type, index)
            local itemLink = GetQuestLogItemLink(type, index)
            if itemLink then InjectTooltipScore(tt, itemLink) end
        end)
    end

    -- Clear flag on tooltip hide
    GameTooltip:HookScript("OnTooltipCleared", OnTooltipCleared)
    if ItemRefTooltip then
        ItemRefTooltip:HookScript("OnTooltipCleared", OnTooltipCleared)
    end
end
