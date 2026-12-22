-- ToonAge/Modules/Character/BagTriage.lua  (SHARED — all 5 live flavors)
--
-- Answers "keep, auction/alt, outleveled, or safe to vendor?" for bag Trade
-- Goods, reagents, and junk across Forever, Retail, TBC, Classic Era, and Mists.
--
-- Design rules:
--   * Never auto-sells Trade Goods or green/blue items. Read-only verdicts only.
--   * Never guesses "sell" for unknown/unmapped items (returns nil -> untouched).
--   * Live recipe learning (C_TradeSkillUI + legacy GetTradeSkillReagentItemLink)
--     always overrides generic tier rules so a known recipe's reagent stays KEEP.
--   * Account-wide alt profession memory (ToonAgeDB.altProfessions) spots mats
--     an alt on this account can use ("ALT: Name (Leatherworking)").
--   * Optional read-only Auctionator bridge compares AH price vs vendor value.
--   * All bag overlays are non-secure, combat-guarded, and zero-taint.

local TA = ToonAge
local BT = {}
TA.BagTriage = BT
TA:RegisterModule("BagTriage", BT)

-- ── Colours ─────────────────────────────────────────────────────────────────

local C_KEEP     = { 0.30, 0.90, 0.45 }
local C_NEXT     = { 0.40, 0.80, 1.00 }
local C_OLD      = { 0.96, 0.72, 0.24 }
local C_AH       = { 1.00, 0.82, 0.25 }
local C_ALT      = { 0.38, 0.86, 0.96 }
local C_VENDOR   = { 0.72, 0.72, 0.72 }

-- ── Safe helpers ────────────────────────────────────────────────────────────

local function Try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local res = { pcall(fn, ...) }
    if not res[1] then return nil end
    return select(2, unpack(res))
end

local function Secret(v)
    if v == nil then return false end
    if TA.Utils and TA.Utils.IsSecret and TA.Utils.IsSecret(v) then return true end
    if type(issecretvalue) == "function" then
        local ok, s = pcall(issecretvalue, v)
        if ok and s == true then return true end
    end
    return false
end

local function InCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

local function ItemIDFromLink(link)
    if Secret(link) or type(link) ~= "string" then return nil end
    return tonumber(link:match("item:(%d+)"))
end

local function FormatCopper(copper)
    copper = math.floor(tonumber(copper) or 0)
    if copper <= 0 then return nil end
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    if g > 0 then
        return (s > 0) and string.format("%dg %ds", g, s) or string.format("%dg", g)
    elseif s > 0 then
        return string.format("%ds", s)
    end
    return string.format("%dc", c)
end

-- ── Class reagents (kept ONLY for the matching class) ───────────────────────

local CLASS_REAGENTS = {
    [17056] = "MAGE",     -- Light Feather (also Priest Levitate)
    [17031] = "MAGE",     -- Rune of Teleportation
    [17032] = "MAGE",     -- Rune of Portals
    [17020] = "MAGE",     -- Arcane Powder
    [17028] = "PRIEST",   -- Holy Candle
    [17029] = "PRIEST",   -- Sacred Candle
    [21177] = "PALADIN",  -- Symbol of Kings
    [17033] = "PALADIN",  -- Symbol of Divinity
    [17030] = "SHAMAN",   -- Ankh
    [17057] = "SHAMAN",   -- Shiny Fish Scales
    [17058] = "SHAMAN",   -- Fish Oil
    [17021] = "DRUID",    -- Wild Berries
    [17026] = "DRUID",    -- Wild Thornroot
    [17034] = "DRUID",    -- Maple Seed
    [17035] = "DRUID",    -- Stranglethorn Seed
    [17036] = "DRUID",    -- Ashwood Seed
    [17037] = "DRUID",    -- Hornbeam Seed
    [17038] = "DRUID",    -- Ironwood Seed
    [5140]  = "ROGUE",    -- Flash Powder
    [5530]  = "ROGUE",    -- Blinding Powder
    [6265]  = "WARLOCK",  -- Soul Shard
    [5565]  = "WARLOCK",  -- Infernal Stone
    [16583] = "WARLOCK",  -- Demonic Figurine
}

-- Light Feather is shared by Mage (Slow Fall) and Priest (Levitate).
local SHARED_CLASS_REAGENTS = {
    [17056] = { MAGE = true, PRIEST = true },
}

-- ── Verified Trade Good tier table (Classic / Forever / TBC / MoP) ──────────
-- { profs = { ... }, min = skillMin, max = skillMax, label = "Tier" }
-- Only well-known canonical materials are listed here; unlisted Trade Goods
-- fall back cleanly to their Trade Good subclass without guessing a skill tier.
local ITEM_RULES = {
    -- Cloth (Tailoring + First Aid)
    [2589]  = { profs = { "Tailoring", "First Aid" }, min = 1,   max = 80,  label = "Linen" },      -- Linen Cloth
    [2996]  = { profs = { "Tailoring" },              min = 1,   max = 80,  label = "Linen" },      -- Bolt of Linen Cloth
    [2592]  = { profs = { "Tailoring", "First Aid" }, min = 75,  max = 135, label = "Wool" },       -- Wool Cloth
    [2997]  = { profs = { "Tailoring" },              min = 75,  max = 135, label = "Wool" },       -- Bolt of Woolen Cloth
    [4306]  = { profs = { "Tailoring", "First Aid" }, min = 125, max = 185, label = "Silk" },       -- Silk Cloth
    [4305]  = { profs = { "Tailoring" },              min = 125, max = 185, label = "Silk" },       -- Bolt of Silk Cloth
    [4338]  = { profs = { "Tailoring", "First Aid" }, min = 175, max = 235, label = "Mageweave" },  -- Mageweave Cloth
    [4339]  = { profs = { "Tailoring" },              min = 175, max = 235, label = "Mageweave" },  -- Bolt of Mageweave
    [14047] = { profs = { "Tailoring", "First Aid" }, min = 225, max = 310, label = "Runecloth" },  -- Runecloth
    [14048] = { profs = { "Tailoring" },              min = 225, max = 310, label = "Runecloth" },  -- Bolt of Runecloth
    [21877] = { profs = { "Tailoring", "First Aid" }, min = 300, max = 380, label = "Netherweave" },-- Netherweave Cloth
    [21840] = { profs = { "Tailoring" },              min = 300, max = 380, label = "Netherweave" },-- Bolt of Netherweave
    [72988] = { profs = { "Tailoring", "First Aid" }, min = 500, max = 600, label = "Windwool" },   -- Windwool Cloth

    -- Thread & Tailor vendor mats
    [2320]  = { profs = { "Tailoring", "Leatherworking" }, min = 1,   max = 110, label = "Coarse Thread" },
    [2321]  = { profs = { "Tailoring", "Leatherworking" }, min = 60,  max = 180, label = "Fine Thread" },
    [4291]  = { profs = { "Tailoring", "Leatherworking" }, min = 125, max = 240, label = "Silken Thread" },
    [8343]  = { profs = { "Tailoring", "Leatherworking" }, min = 185, max = 300, label = "Heavy Silken Thread" },
    [14341] = { profs = { "Tailoring", "Leatherworking" }, min = 240, max = 375, label = "Rune Thread" },

    -- Leather, Hides, Scales (Leatherworking primary; low Leather also used by a few Tailoring/BS recipes via live recipe scan)
    [2934]  = { profs = { "Leatherworking" }, min = 1,   max = 60,  label = "Ruined Leather" },
    [2318]  = { profs = { "Leatherworking" }, min = 1,   max = 110, label = "Light Leather" },
    [783]   = { profs = { "Leatherworking" }, min = 1,   max = 110, label = "Light Hide" },
    [2319]  = { profs = { "Leatherworking" }, min = 90,  max = 165, label = "Medium Leather" },
    [4232]  = { profs = { "Leatherworking" }, min = 90,  max = 165, label = "Medium Hide" },
    [4234]  = { profs = { "Leatherworking" }, min = 145, max = 220, label = "Heavy Leather" },
    [4235]  = { profs = { "Leatherworking" }, min = 145, max = 220, label = "Heavy Hide" },
    [4304]  = { profs = { "Leatherworking" }, min = 200, max = 265, label = "Thick Leather" },
    [8169]  = { profs = { "Leatherworking" }, min = 200, max = 265, label = "Thick Hide" },
    [8170]  = { profs = { "Leatherworking" }, min = 250, max = 310, label = "Rugged Leather" },
    [8171]  = { profs = { "Leatherworking" }, min = 250, max = 310, label = "Rugged Hide" },
    [6470]  = { profs = { "Leatherworking" }, min = 85,  max = 160, label = "Deviate Scale" },
    [6471]  = { profs = { "Leatherworking" }, min = 115, max = 185, label = "Perfect Deviate Scale" },
    [21887] = { profs = { "Leatherworking" }, min = 300, max = 380, label = "Knothide Leather" },

    -- Ore, Bars & Stone (Blacksmithing, Engineering, Jewelcrafting)
    [2770]  = { profs = { "Mining", "Blacksmithing", "Engineering", "Jewelcrafting" }, min = 1,   max = 100, label = "Copper" },
    [2840]  = { profs = { "Blacksmithing", "Engineering", "Jewelcrafting" },           min = 1,   max = 100, label = "Copper" },
    [2835]  = { profs = { "Blacksmithing", "Engineering" },                            min = 1,   max = 85,  label = "Rough Stone" },
    [2771]  = { profs = { "Mining", "Blacksmithing", "Engineering", "Jewelcrafting" }, min = 65,  max = 145, label = "Tin" },
    [2841]  = { profs = { "Blacksmithing", "Engineering", "Jewelcrafting" },           min = 65,  max = 145, label = "Bronze" },
    [2836]  = { profs = { "Blacksmithing", "Engineering" },                            min = 65,  max = 140, label = "Coarse Stone" },
    [2772]  = { profs = { "Mining", "Blacksmithing", "Engineering", "Jewelcrafting" }, min = 125, max = 210, label = "Iron" },
    [3575]  = { profs = { "Blacksmithing", "Engineering", "Jewelcrafting" },           min = 125, max = 210, label = "Iron" },
    [2838]  = { profs = { "Blacksmithing", "Engineering" },                            min = 125, max = 200, label = "Heavy Stone" },
    [3858]  = { profs = { "Mining", "Blacksmithing", "Engineering", "Jewelcrafting" }, min = 175, max = 265, label = "Mithril" },
    [3860]  = { profs = { "Blacksmithing", "Engineering", "Jewelcrafting" },           min = 175, max = 265, label = "Mithril" },
    [7912]  = { profs = { "Blacksmithing", "Engineering" },                            min = 175, max = 255, label = "Solid Stone" },
    [10620] = { profs = { "Mining", "Blacksmithing", "Engineering", "Jewelcrafting" }, min = 245, max = 315, label = "Thorium" },
    [12359] = { profs = { "Blacksmithing", "Engineering", "Jewelcrafting" },           min = 245, max = 315, label = "Thorium" },
    [12365] = { profs = { "Blacksmithing", "Engineering" },                            min = 245, max = 310, label = "Dense Stone" },
    [23424] = { profs = { "Mining", "Blacksmithing", "Engineering", "Jewelcrafting" }, min = 300, max = 365, label = "Fel Iron" },

    -- Herbs (Alchemy + Inscription)
    [2447]  = { profs = { "Alchemy", "Inscription" }, min = 1,   max = 80,  label = "Peacebloom" },
    [765]   = { profs = { "Alchemy", "Inscription" }, min = 1,   max = 80,  label = "Silverleaf" },
    [2449]  = { profs = { "Alchemy", "Inscription" }, min = 15,  max = 100, label = "Earthroot" },
    [785]   = { profs = { "Alchemy", "Inscription" }, min = 50,  max = 135, label = "Mageroyal" },
    [2450]  = { profs = { "Alchemy", "Inscription" }, min = 70,  max = 150, label = "Briarthorn" },
    [2452]  = { profs = { "Alchemy", "Inscription" }, min = 60,  max = 160, label = "Swiftthistle" },
    [2453]  = { profs = { "Alchemy", "Inscription" }, min = 100, max = 175, label = "Bruiseweed" },
    [3820]  = { profs = { "Alchemy", "Inscription" }, min = 85,  max = 170, label = "Stranglekelp" },
    [3356]  = { profs = { "Alchemy", "Inscription" }, min = 125, max = 210, label = "Kingsblood" },
    [3357]  = { profs = { "Alchemy", "Inscription" }, min = 150, max = 225, label = "Liferoot" },
    [3818]  = { profs = { "Alchemy", "Inscription" }, min = 160, max = 240, label = "Fadeleaf" },
    [3821]  = { profs = { "Alchemy", "Inscription" }, min = 170, max = 250, label = "Goldthorn" },

    -- Enchanting mats
    [10940] = { profs = { "Enchanting" }, min = 1,   max = 120, label = "Strange Dust" },
    [10938] = { profs = { "Enchanting" }, min = 1,   max = 100, label = "Lesser Magic Essence" },
    [10939] = { profs = { "Enchanting" }, min = 50,  max = 135, label = "Greater Magic Essence" },
    [11083] = { profs = { "Enchanting" }, min = 100, max = 185, label = "Soul Dust" },
    [11137] = { profs = { "Enchanting" }, min = 150, max = 235, label = "Vision Dust" },
    [11176] = { profs = { "Enchanting" }, min = 200, max = 275, label = "Dream Dust" },
    [16204] = { profs = { "Enchanting" }, min = 250, max = 310, label = "Illusion Dust" },
}

-- Trade Good (classID == 7) subclass fallback when itemID is not in ITEM_RULES.
local SUBCLASS_PROFS = {
    [1]  = { profs = { "Engineering" },                                   label = "Engineering parts" },
    [2]  = { profs = { "Engineering" },                                   label = "Explosives" },
    [3]  = { profs = { "Engineering" },                                   label = "Devices" },
    [4]  = { profs = { "Jewelcrafting" },                                 label = "Jewelcrafting" },
    [5]  = { profs = { "Tailoring", "First Aid" },                        label = "Cloth" },
    [6]  = { profs = { "Leatherworking" },                                label = "Leather" },
    [7]  = { profs = { "Blacksmithing", "Engineering", "Jewelcrafting" }, label = "Metal & Stone" },
    [8]  = { profs = { "Cooking" },                                       label = "Cooking" },
    [9]  = { profs = { "Alchemy", "Inscription" },                        label = "Herbs" },
    [12] = { profs = { "Enchanting" },                                    label = "Enchanting" },
    [16] = { profs = { "Inscription" },                                   label = "Inscription" },
}

-- ── Settings ────────────────────────────────────────────────────────────────

function BT:TooltipsEnabled()
    return not (TA.db and TA.db.bagTriageTooltip == false)
end

function BT:OverlaysEnabled()
    return not (TA.db and TA.db.bagTriageOverlay == false)
end

-- ── Player professions + account-wide alt memory ────────────────────────────

local function CharKey()
    local name = (TA.Utils and TA.Utils.GetPlayerName and Try(TA.Utils.GetPlayerName))
        or Try(UnitName, "player") or "Unknown"
    local realm = Try(GetRealmName) or ""
    return tostring(name) .. "-" .. tostring(realm)
end

--- Live map of { [professionName] = rank } for the current character.
function BT:PlayerProfessions()
    local profs = {}
    local PS = TA.ProfessionSkills
    if PS and type(PS.Collect) == "function" then
        local ok, res = pcall(PS.Collect)
        if ok and type(res) == "table" and type(res.cards) == "table" then
            for _, card in ipairs(res.cards) do
                if type(card) == "table" and type(card.name) == "string" and card.name ~= "" then
                    local rank = tonumber(card.rank) or 0
                    if type(card.segments) == "table" then
                        for _, seg in ipairs(card.segments) do
                            if seg.current and tonumber(seg.rank) then
                                rank = math.max(rank, tonumber(seg.rank))
                            end
                        end
                    end
                    profs[card.name] = rank
                end
            end
        end
    end
    -- Fallback when ProfessionSkills hasn't collected yet
    if not next(profs) and type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
        local p1, p2, p3, p4, p5, p6 = Try(GetProfessions)
        local slots = { p1, p2, p3, p4, p5, p6 }
        for i = 1, 6 do
            local idx = slots[i]
            if idx then
                local name, _, rank = Try(GetProfessionInfo, idx)
                if type(name) == "string" and name ~= "" then
                    profs[name] = tonumber(rank) or 0
                end
            end
        end
    end
    return profs
end

function BT:SaveAltProfessions()
    if type(TA.db) ~= "table" then return end
    local profs = self:PlayerProfessions()
    if not next(profs) then return end
    local fac = Try(UnitFactionGroup, "player")
    if not Secret(fac) and type(fac) == "string" and fac ~= "" then
        profs._faction = fac
    end
    local realm = Try(GetRealmName)
    if not Secret(realm) and type(realm) == "string" and realm ~= "" then
        profs._realm = realm
    end
    if type(TA.flavor) == "string" and TA.flavor ~= "" then
        profs._flavor = TA.flavor
    end
    TA.db.altProfessions = TA.db.altProfessions or {}
    local key = CharKey()
    TA.db.altProfessions[key] = profs
end

--- Eligible alts on this account (same-faction + same-realm on non-Retail flavors).
--- Entries with unknown/missing faction are skipped on non-Retail so cross-faction
--- mail is never falsely suggested.
function BT:SameFactionAltProfessions(opts)
    local out = {}
    local store = TA.db and TA.db.altProfessions
    if type(store) ~= "table" then return out end
    opts = type(opts) == "table" and opts or {}

    local myFaction = opts.faction
    if myFaction == nil then myFaction = Try(UnitFactionGroup, "player") end
    if Secret(myFaction) or type(myFaction) ~= "string" then myFaction = nil end

    local myRealm = opts.realm
    if myRealm == nil then myRealm = Try(GetRealmName) end
    if Secret(myRealm) or type(myRealm) ~= "string" then myRealm = "" end

    local allowCrossFaction = (TA.IsRetail == true or TA.flavor == "retail")
    local selfKey = opts.selfKey or CharKey()
    local captures = TA.db and TA.db.harvest and TA.db.harvest.captures

    local keys = {}
    for k in pairs(store) do keys[#keys + 1] = k end
    table.sort(keys)

    for _, charKey in ipairs(keys) do
        local pMap = store[charKey]
        if charKey ~= selfKey and type(pMap) == "table" then
            local altFaction = pMap._faction
            if (altFaction == nil or altFaction == "") and type(captures) == "table" then
                local cap = captures[charKey]
                if type(cap) == "table" and type(cap.faction) == "string" and cap.faction ~= "" then
                    altFaction = cap.faction
                end
            end
            if Secret(altFaction) or type(altFaction) ~= "string" or altFaction == "" then
                altFaction = nil
            end

            local altRealm = pMap._realm
            if Secret(altRealm) or type(altRealm) ~= "string" or altRealm == "" then
                altRealm = tostring(charKey):match("%-(.+)$") or ""
            end

            local factionOk = allowCrossFaction
                or (myFaction ~= nil and altFaction ~= nil and altFaction:lower() == myFaction:lower())
            local realmOk = allowCrossFaction
                or (myRealm == "" or altRealm == "" or altRealm:lower() == myRealm:lower())

            if factionOk and realmOk then
                local cleanProfs = {}
                for pName, rank in pairs(pMap) do
                    if type(pName) == "string" and pName:sub(1, 1) ~= "_"
                        and type(rank) == "number" and rank > 0 then
                        cleanProfs[pName] = rank
                    end
                end
                if next(cleanProfs) then
                    local shortName = tostring(charKey):match("^([^%-]+)") or tostring(charKey)
                    out[#out + 1] = {
                        charKey = charKey,
                        name    = shortName,
                        faction = altFaction,
                        realm   = altRealm,
                        profs   = cleanProfs,
                    }
                end
            end
        end
    end
    return out
end

--- Find an eligible alt on this account that has one of `profList`.
function BT:FindAltMatch(profList, opts)
    if type(profList) ~= "table" then return nil end
    local alts = self:SameFactionAltProfessions(opts)
    for _, alt in ipairs(alts) do
        for _, pName in ipairs(profList) do
            local rank = alt.profs[pName]
            if type(rank) == "number" and rank > 0 then
                return alt.name, pName, rank
            end
        end
    end
    return nil
end

-- ── Live learned-recipe reagent scanner ─────────────────────────────────────

function BT:ScanKnownRecipes()
    if type(TA.charDB) ~= "table" then return end
    local reagents = TA.charDB.knownReagents
    if type(reagents) ~= "table" then
        reagents = {}
        TA.charDB.knownReagents = reagents
    end

    -- Modern API (Retail / Forever / Mists)
    local ts = _G.C_TradeSkillUI
    if type(ts) == "table" and type(ts.GetAllRecipeIDs) == "function"
        and type(ts.GetRecipeSchematic) == "function" then
        local profName
        if type(ts.GetBaseProfessionInfo) == "function" then
            local info = Try(ts.GetBaseProfessionInfo)
            if type(info) == "table" and type(info.professionName) == "string" and info.professionName ~= "" then
                profName = info.professionName
            end
        end
        local ids = Try(ts.GetAllRecipeIDs)
        if type(ids) == "table" and #ids > 0 then
            local prof = profName or "Profession"
            for _, rid in ipairs(ids) do
                local rInfo = type(ts.GetRecipeInfo) == "function" and Try(ts.GetRecipeInfo, rid) or nil
                if not rInfo or rInfo.learned ~= false then
                    local sch = Try(ts.GetRecipeSchematic, rid, false)
                    if type(sch) == "table" and type(sch.reagentSlotSchematics) == "table" then
                        for _, slot in ipairs(sch.reagentSlotSchematics) do
                            if type(slot) == "table" and type(slot.reagents) == "table" then
                                for _, r in ipairs(slot.reagents) do
                                    local itemID = type(r) == "table" and tonumber(r.itemID)
                                    if itemID and itemID > 0 then
                                        reagents[itemID] = prof
                                    end
                                end
                            end
                        end
                    end
                end
            end
            return
        end
    end

    -- Legacy Classic / TBC API
    if type(GetNumTradeSkills) == "function" and type(GetTradeSkillNumReagents) == "function"
        and type(GetTradeSkillReagentItemLink) == "function" then
        local profName = (type(GetTradeSkillLine) == "function" and Try(GetTradeSkillLine)) or "Profession"
        local n = tonumber(Try(GetNumTradeSkills)) or 0
        for i = 1, n do
            local _, skillType = Try(GetTradeSkillInfo, i)
            if skillType and skillType ~= "header" then
                local rCount = tonumber(Try(GetTradeSkillNumReagents, i)) or 0
                for r = 1, rCount do
                    local rLink = Try(GetTradeSkillReagentItemLink, i, r)
                    local itemID = ItemIDFromLink(rLink)
                    if itemID and itemID > 0 then
                        reagents[itemID] = tostring(profName)
                    end
                end
            end
        end
    end
end

-- ── Optional read-only Auctionator bridge ───────────────────────────────────

local function AuctionPrice(link)
    local auc = _G.Auctionator
    local fn = auc and auc.API and auc.API.v1 and auc.API.v1.GetAuctionPriceByItemLink
    if type(fn) ~= "function" then return nil end
    local price = Try(fn, "ToonAge", link)
    if Secret(price) then return nil end
    price = tonumber(price)
    return (price and price > 0) and price or nil
end

-- ── Core Classifier (pure, testable) ────────────────────────────────────────

--- Read normalized item info across all 5 flavors.
local function ReadItemMeta(link)
    local itemID = ItemIDFromLink(link)
    if not itemID then return nil end
    local name, quality, sellPrice, classID, subClassID
    local C = TA.Compat
    if C and type(C.GetItemInfo) == "function" then
        local n, _, q, _, _, _, _, _, _, _, sp, cid, scid = Try(C.GetItemInfo, link)
        name, quality, sellPrice, classID, subClassID = n, q, sp, cid, scid
    elseif C_Item and type(C_Item.GetItemInfo) == "function" then
        local n, _, q, _, _, _, _, _, _, _, sp, cid, scid = Try(C_Item.GetItemInfo, link)
        name, quality, sellPrice, classID, subClassID = n, q, sp, cid, scid
    elseif type(GetItemInfo) == "function" then
        local n, _, q, _, _, _, _, _, _, _, sp, cid, scid = Try(GetItemInfo, link)
        name, quality, sellPrice, classID, subClassID = n, q, sp, cid, scid
    end
    if classID == nil then
        local fn = (C and C.GetItemInfoInstant) or (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        if type(fn) == "function" then
            local _, _, _, _, _, cid, scid = Try(fn, itemID)
            classID, subClassID = cid, scid
        end
    end
    if Secret(quality) then quality = nil end
    if Secret(sellPrice) then sellPrice = nil end
    if Secret(classID) then classID = nil end
    if Secret(subClassID) then subClassID = nil end
    return {
        itemID = itemID,
        name = (not Secret(name) and type(name) == "string") and name or nil,
        quality = tonumber(quality),
        sellPrice = tonumber(sellPrice) or 0,
        classID = tonumber(classID),
        subClassID = tonumber(subClassID),
    }
end

--- Classify one item link.
--- @param link string
--- @param ctx table|nil  optional test override { profs, classToken, knownReagents, meta, ahPrice, altLookup }
--- @return table|nil  { code, badge, text, color, dim }
function BT:Classify(link, ctx)
    if Secret(link) or type(link) ~= "string" or link == "" then return nil end
    ctx = ctx or {}
    local meta = ctx.meta or ReadItemMeta(link)
    if not meta or not meta.itemID then return nil end
    local itemID = meta.itemID

    -- 1. Poor-quality (grey) junk with vendor value -> SAFE TO VENDOR
    if meta.quality == 0 then
        if meta.sellPrice and meta.sellPrice > 0 then
            local val = FormatCopper(meta.sellPrice)
            return {
                code = "vendor",
                badge = "$",
                dim = 0.50,
                color = C_VENDOR,
                text = "ToonAge: SAFE TO VENDOR — Junk" .. (val and (" (" .. val .. ")") or ""),
            }
        end
        return nil
    end

    -- 2. Quest items (classID 12) -> never flag for sale
    if meta.classID == 12 then return nil end

    -- 3. Class reagents
    local classToken = ctx.classToken
    if not classToken then
        if TA.Utils and TA.Utils.GetPlayerClass then
            classToken = Try(TA.Utils.GetPlayerClass)
        elseif type(UnitClass) == "function" then
            local _, tok = Try(UnitClass, "player")
            classToken = tok
        end
    end
    local sharedCls = SHARED_CLASS_REAGENTS[itemID]
    local singleCls = CLASS_REAGENTS[itemID]
    if sharedCls or singleCls then
        local isMine = (sharedCls and classToken and sharedCls[classToken] == true)
            or (singleCls and classToken == singleCls)
        if isMine then
            return {
                code = "keep_active",
                badge = nil,
                dim = 0,
                color = C_KEEP,
                text = "ToonAge: KEEP — Class spell reagent",
            }
        else
            return {
                code = "ah_alt",
                badge = "AH",
                dim = 0.28,
                color = C_AH,
                text = "ToonAge: AH / SELL — Reagent for another class",
            }
        end
    end

    -- 4. Known learned recipe reagent ALWAYS wins as KEEP
    local knownReagents = ctx.knownReagents or (TA.charDB and TA.charDB.knownReagents)
    if type(knownReagents) == "table" and knownReagents[itemID] then
        return {
            code = "keep_active",
            badge = nil,
            dim = 0,
            color = C_KEEP,
            text = "ToonAge: KEEP — Needed by a learned " .. tostring(knownReagents[itemID]) .. " recipe",
        }
    end

    -- 5. Trade Goods classification (item rule first, then subclass fallback)
    local rule = ITEM_RULES[itemID]
    local subRule = (not rule and meta.classID == 7 and meta.subClassID) and SUBCLASS_PROFS[meta.subClassID] or nil
    if not rule and not subRule then
        return nil
    end

    local profs = ctx.profs or self:PlayerProfessions()
    local targetProfs = (rule and rule.profs) or (subRule and subRule.profs) or {}
    local matchedProf, matchedRank
    for _, pName in ipairs(targetProfs) do
        local r = profs[pName]
        if type(r) == "number" and r > 0 then
            if not matchedRank or r < matchedRank then
                matchedProf, matchedRank = pName, r
            end
        end
    end

    -- Price comparison suffix when Auctionator is present
    local ahPrice = (ctx.ahPrice ~= nil) and ctx.ahPrice or AuctionPrice(link)
    local priceHint = ""
    if ahPrice and ahPrice > 0 then
        local ahStr = FormatCopper(ahPrice)
        local vStr = FormatCopper(meta.sellPrice)
        if meta.sellPrice and meta.sellPrice > 0 and ahPrice <= meta.sellPrice then
            priceHint = string.format(" · Vendor %s >= AH %s", vStr or "", ahStr or "")
        else
            priceHint = string.format(" · AH ~%s%s", ahStr or "", vStr and (" vs Vendor " .. vStr) or "")
        end
    end

    if matchedProf then
        -- Player HAS a profession that uses this material!
        if rule and rule.min and rule.max then
            if matchedRank < rule.min then
                -- Upcoming next tier (keep if within ~75 skill points or any higher tier)
                return {
                    code = "keep_next",
                    badge = nil,
                    dim = 0,
                    color = C_NEXT,
                    text = string.format("ToonAge: KEEP (next tier) — %s %d+ (%s)",
                        matchedProf, rule.min, rule.label),
                }
            elseif matchedRank <= rule.max then
                return {
                    code = "keep_active",
                    badge = nil,
                    dim = 0,
                    color = C_KEEP,
                    text = string.format("ToonAge: KEEP — Active %s tier (%s)",
                        matchedProf, rule.label),
                }
            else
                -- Check if a SECOND learned profession still actively needs this tier!
                for _, pName in ipairs(targetProfs) do
                    local r = profs[pName]
                    if type(r) == "number" and r > 0 and r <= rule.max then
                        if r < rule.min then
                            return {
                                code = "keep_next",
                                badge = nil,
                                dim = 0,
                                color = C_NEXT,
                                text = string.format("ToonAge: KEEP (next tier) — %s %d+ (%s)",
                                    pName, rule.min, rule.label),
                            }
                        end
                        return {
                            code = "keep_active",
                            badge = nil,
                            dim = 0,
                            color = C_KEEP,
                            text = string.format("ToonAge: KEEP — Active %s tier (%s)",
                                pName, rule.label),
                        }
                    end
                end
                return {
                    code = "outleveled",
                    badge = "OLD",
                    dim = 0.28,
                    color = C_OLD,
                    text = string.format("ToonAge: OUTLEVELED — %s (%d) past %s tier; AH or clear%s",
                        matchedProf, matchedRank, rule.label, priceHint),
                }
            end
        end
        return {
            code = "keep_active",
            badge = nil,
            dim = 0,
            color = C_KEEP,
            text = "ToonAge: KEEP — Used by " .. matchedProf,
        }
    end

    -- None of THIS character's professions use this Trade Good -> check Alts first!
    local altName, altProf, altRank
    if type(ctx.altLookup) == "function" then
        altName, altProf, altRank = ctx.altLookup(targetProfs)
    else
        altName, altProf, altRank = self:FindAltMatch(targetProfs, ctx)
    end
    local profLabel = table.concat(targetProfs, " / ")
    if altName then
        return {
            code = "ah_alt",
            badge = "ALT",
            dim = 0.28,
            color = C_ALT,
            text = string.format("ToonAge: MAIL TO ALT — %s (%s %d) · or AH%s",
                altName, altProf, altRank, priceHint),
        }
    end

    return {
        code = "ah_alt",
        badge = "AH",
        dim = 0.28,
        color = C_AH,
        text = string.format("ToonAge: AH / SELL — %s (not your profession)%s",
            profLabel, priceHint),
    }
end

-- ── Tooltip hook ────────────────────────────────────────────────────────────

local HOOKED_TIPS = {
    GameTooltip = true,
    ItemRefTooltip = true,
    ShoppingTooltip1 = true,
    ShoppingTooltip2 = true,
}

local function LinkFromTooltip(tooltip, data)
    if type(data) == "table" then
        if type(data.hyperlink) == "string" and data.hyperlink ~= "" then
            return data.hyperlink
        end
        if data.id ~= nil and TA.Compat and type(TA.Compat.GetItemInfo) == "function" then
            local _, itemLink = Try(TA.Compat.GetItemInfo, data.id)
            if type(itemLink) == "string" and itemLink ~= "" then return itemLink end
        end
    end
    if tooltip and type(tooltip.GetItem) == "function" then
        local _, itemLink = Try(tooltip.GetItem, tooltip)
        if type(itemLink) == "string" and itemLink ~= "" then return itemLink end
    end
    return nil
end

local function OnTooltipItem(tooltip, data)
    if not BT:TooltipsEnabled() then return end
    if not tooltip or type(tooltip.AddLine) ~= "function" then return end
    local tname = tooltip.GetName and Try(tooltip.GetName, tooltip)
    if tname and not HOOKED_TIPS[tname] then return end
    local link = LinkFromTooltip(tooltip, data)
    if not link then return end
    local verdict = BT:Classify(link)
    if not verdict or not verdict.text then return end
    local c = verdict.color or C_AH
    pcall(tooltip.AddLine, tooltip, verdict.text, c[1], c[2], c[3], true)
end

local function HookTooltips()
    if BT._tipHooked then return end
    if type(TooltipDataProcessor) == "table"
        and type(TooltipDataProcessor.AddTooltipPostCall) == "function"
        and type(Enum) == "table" and type(Enum.TooltipDataType) == "table"
        and Enum.TooltipDataType.Item ~= nil then
        local ok = pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tip, data)
            pcall(OnTooltipItem, tip, data)
        end)
        if ok then
            BT._tipHooked = "TooltipDataProcessor"
            return
        end
    end
    if GameTooltip and type(GameTooltip.HookScript) == "function" then
        for name in pairs(HOOKED_TIPS) do
            local tip = _G[name]
            if tip and type(tip.HookScript) == "function" then
                pcall(tip.HookScript, tip, "OnTooltipSetItem", function(s)
                    pcall(OnTooltipItem, s, nil)
                end)
            end
        end
        BT._tipHooked = "OnTooltipSetItem"
    end
end

-- ── Non-secure Bag Slot Overlays (Blizzard + MelloUI/ElvUI compatible) ──────

local function BagItemLink(bag, slot)
    if type(bag) ~= "number" or type(slot) ~= "number" then return nil end
    local C = TA.Compat
    if C and type(C.GetContainerItemLink) == "function" then
        local link = Try(C.GetContainerItemLink, bag, slot)
        if type(link) == "string" and link ~= "" then return link end
    end
    if C_Container and type(C_Container.GetContainerItemLink) == "function" then
        local link = Try(C_Container.GetContainerItemLink, bag, slot)
        if type(link) == "string" and link ~= "" then return link end
    end
    if type(GetContainerItemLink) == "function" then
        local link = Try(GetContainerItemLink, bag, slot)
        if type(link) == "string" and link ~= "" then return link end
    end
    return nil
end

local function FrameSafe(btn)
    if type(btn) ~= "table" and type(btn) ~= "userdata" then return false end
    if type(btn.IsForbidden) == "function" then
        local ok, forb = pcall(btn.IsForbidden, btn)
        if not ok or forb then return false end
    end
    return true
end

local function EnsureOverlay(btn)
    if btn._taTriageDim then return btn._taTriageDim, btn._taTriageTag end
    if not FrameSafe(btn) or type(btn.CreateTexture) ~= "function" then return nil, nil end
    local okT, dim = pcall(btn.CreateTexture, btn, nil, "OVERLAY")
    if not okT or not dim then return nil, nil end
    pcall(function()
        dim:SetAllPoints(btn)
        dim:SetColorTexture(0, 0, 0, 0.40)
        dim:Hide()
    end)
    local tag
    if type(btn.CreateFontString) == "function" then
        local okF, fs = pcall(btn.CreateFontString, btn, nil, "OVERLAY", "GameFontNormalSmall")
        if okF and fs then
            pcall(function()
                fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
                fs:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
                fs:Hide()
            end)
            tag = fs
        end
    end
    btn._taTriageDim = dim
    btn._taTriageTag = tag
    return dim, tag
end

local function PaintSlotButton(btn, verdict)
    if not FrameSafe(btn) then return end
    if not verdict or not verdict.badge then
        if btn._taTriageDim and btn._taTriageDim.Hide then pcall(btn._taTriageDim.Hide, btn._taTriageDim) end
        if btn._taTriageTag and btn._taTriageTag.Hide then pcall(btn._taTriageTag.Hide, btn._taTriageTag) end
        return
    end
    local dim, tag = EnsureOverlay(btn)
    if dim then
        pcall(function()
            dim:SetColorTexture(0, 0, 0, verdict.dim or 0.32)
            dim:Show()
        end)
    end
    if tag then
        local c = verdict.color or C_AH
        pcall(function()
            tag:SetText(verdict.badge)
            tag:SetTextColor(c[1], c[2], c[3], 1)
            tag:Show()
        end)
    end
end

local function ApplyToButton(btn, bag, slot, enabled)
    if not FrameSafe(btn) then return end
    if not enabled then
        PaintSlotButton(btn, nil)
        return
    end
    local link = BagItemLink(bag, slot)
    if not link then
        PaintSlotButton(btn, nil)
        return
    end
    PaintSlotButton(btn, BT:Classify(link))
end

local function BagAndSlotOf(btn)
    if not FrameSafe(btn) then return nil, nil end
    local bag, slot
    if type(btn.GetBagID) == "function" then bag = Try(btn.GetBagID, btn) end
    if type(btn.GetID) == "function" then slot = Try(btn.GetID, btn) end
    if bag == nil and type(btn) == "table" then
        bag = btn.bagID or btn.bag
        slot = slot or btn.slotID or btn.slot
    end
    if bag == nil and type(btn.GetParent) == "function" then
        local parent = Try(btn.GetParent, btn)
        if parent and FrameSafe(parent) and type(parent.GetID) == "function" then
            bag = Try(parent.GetID, parent)
        end
    end
    bag, slot = tonumber(bag), tonumber(slot)
    if bag and slot and bag >= 0 and bag <= 5 and slot >= 1 and slot <= 64 then
        return bag, slot
    end
    return nil, nil
end

function BT:RefreshBags()
    if InCombat() then return end
    local enabled = self:OverlaysEnabled()

    -- 1. Blizzard standard ContainerFrame1..13
    local nFrames = (type(_G.NUM_CONTAINER_FRAMES) == "number" and _G.NUM_CONTAINER_FRAMES > 0)
        and _G.NUM_CONTAINER_FRAMES or 13
    for i = 1, nFrames do
        local frame = _G["ContainerFrame" .. i]
        if frame and FrameSafe(frame) and type(frame.IsShown) == "function" and Try(frame.IsShown, frame) then
            if type(frame.EnumerateValidItems) == "function" then
                local ok, iter, state, init = pcall(frame.EnumerateValidItems, frame)
                if ok and type(iter) == "function" then
                    for _, btn in iter, state, init do
                        local bag, slot = BagAndSlotOf(btn)
                        if bag and slot then ApplyToButton(btn, bag, slot, enabled) end
                    end
                end
            else
                local size = (type(frame.size) == "number" and frame.size) or 36
                for j = 1, size do
                    local btn = _G["ContainerFrame" .. i .. "Item" .. j]
                    if btn then
                        local bag, slot = BagAndSlotOf(btn)
                        if bag and slot then ApplyToButton(btn, bag, slot, enabled) end
                    end
                end
            end
        end
    end

    -- 2. Blizzard Combined Bags
    local combined = _G.ContainerFrameCombinedBags
    if combined and FrameSafe(combined) and type(combined.IsShown) == "function"
        and Try(combined.IsShown, combined) and type(combined.EnumerateValidItems) == "function" then
        local ok, iter, state, init = pcall(combined.EnumerateValidItems, combined)
        if ok and type(iter) == "function" then
            for _, btn in iter, state, init do
                local bag, slot = BagAndSlotOf(btn)
                if bag and slot then ApplyToButton(btn, bag, slot, enabled) end
            end
        end
    end

    -- 3. Custom bag addons (e.g. MelloUI / ElvUI / Baganator / BetterBags)
    -- Only scan frames whose name starts with a known bag-button prefix so we
    -- never walk unrelated UI frames.
    if type(_G.EnumerateFrames) == "function" then
        local f = _G.EnumerateFrames()
        local guard = 0
        while f and guard < 4000 do
            guard = guard + 1
            if FrameSafe(f) and type(f.GetName) == "function" then
                local n = Try(f.GetName, f)
                if type(n) == "string" and (
                    n:find("^ElvUI_ContainerFrame")
                    or n:find("^Mello")
                    or n:find("^Baganator")
                    or n:find("^BetterBags")
                ) and type(f.IsShown) == "function" and Try(f.IsShown, f) then
                    local bag, slot = BagAndSlotOf(f)
                    if bag and slot then
                        ApplyToButton(f, bag, slot, enabled)
                    end
                end
            end
            f = _G.EnumerateFrames(f)
        end
    end
end

function BT:QueueRefresh()
    if self._pending then return end
    self._pending = true
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.15, function()
            self._pending = false
            pcall(self.RefreshBags, self)
        end)
    else
        self._pending = false
        pcall(self.RefreshBags, self)
    end
end

-- ── Bag Triage Summary (for Professions tab — pooled Layout.lua) ────────────

function BT:ScanBagsSummary()
    local counts = { keep = 0, nextTier = 0, outleveled = 0, alt = 0, ah = 0, ahAlt = 0, vendor = 0 }
    local lists  = { outleveled = {}, alt = {}, ah = {}, vendor = {} }
    local seen   = { outleveled = {}, alt = {}, ah = {}, vendor = {} }
    for bag = 0, 4 do
        local nSlots = (C_Container and C_Container.GetContainerNumSlots and tonumber(Try(C_Container.GetContainerNumSlots, bag)))
            or (type(GetContainerNumSlots) == "function" and tonumber(Try(GetContainerNumSlots, bag))) or 0
        for slot = 1, nSlots do
            local link = BagItemLink(bag, slot)
            if link then
                local v = self:Classify(link)
                if v then
                    local name = link:match("%[(.-)%]") or "Item"
                    if v.code == "keep_active" then
                        counts.keep = counts.keep + 1
                    elseif v.code == "keep_next" then
                        counts.nextTier = counts.nextTier + 1
                    elseif v.code == "outleveled" then
                        counts.outleveled = counts.outleveled + 1
                        if not seen.outleveled[name] then
                            seen.outleveled[name] = true
                            lists.outleveled[#lists.outleveled + 1] = name
                        end
                    elseif v.code == "ah_alt" then
                        counts.ahAlt = counts.ahAlt + 1
                        if v.badge == "ALT" then
                            counts.alt = counts.alt + 1
                            local altName = type(v.text) == "string" and v.text:match("MAIL TO ALT — ([^%(]+)") or nil
                            local label = altName and (name .. " (-> " .. altName:gsub("%s+$", "") .. ")") or name
                            if not seen.alt[label] then
                                seen.alt[label] = true
                                lists.alt[#lists.alt + 1] = label
                            end
                        else
                            counts.ah = counts.ah + 1
                            if not seen.ah[name] then
                                seen.ah[name] = true
                                lists.ah[#lists.ah + 1] = name
                            end
                        end
                    elseif v.code == "vendor" then
                        counts.vendor = counts.vendor + 1
                        if not seen.vendor[name] then
                            seen.vendor[name] = true
                            lists.vendor[#lists.vendor + 1] = name
                        end
                    end
                end
            end
        end
    end
    return counts, lists
end

local function JoinPreview(list)
    if #list == 0 then return nil end
    local shown = {}
    for i = 1, math.min(#list, 4) do shown[i] = list[i] end
    local tail = (#list > 4) and (" +" .. tostring(#list - 4) .. " more") or ""
    return table.concat(shown, ", ") .. tail
end

function BT:DrawSummary(L, content, y)
    if not (L and content) then return y end
    local counts, lists = self:ScanBagsSummary()
    local totalFlagged = counts.outleveled + counts.alt + counts.ah + counts.vendor
    if totalFlagged == 0 and counts.keep == 0 and counts.nextTier == 0 then
        return y
    end

    y = L:Divider(content, y)
    y = L:SectionHeader(content, y, "Bag Triage",
        string.format("%d keep · %d next tier · %d clearable",
            counts.keep, counts.nextTier, totalFlagged))

    if counts.alt > 0 then
        y = L:DataRow(content, y, {
            label = "Mail to Alt",
            value = tostring(counts.alt) .. " slot" .. (counts.alt == 1 and "" or "s"),
            status = "info",
            note = JoinPreview(lists.alt),
        })
    end
    if counts.ah > 0 then
        y = L:DataRow(content, y, {
            label = "AH / Sell (Off-Profession)",
            value = tostring(counts.ah) .. " slot" .. (counts.ah == 1 and "" or "s"),
            status = "warn",
            note = JoinPreview(lists.ah),
        })
    end
    if counts.outleveled > 0 then
        y = L:DataRow(content, y, {
            label = "Outleveled Mats",
            value = tostring(counts.outleveled) .. " slot" .. (counts.outleveled == 1 and "" or "s"),
            status = "warn",
            note = JoinPreview(lists.outleveled),
        })
    end
    if counts.vendor > 0 then
        y = L:DataRow(content, y, {
            label = "Safe to Vendor (Junk)",
            value = tostring(counts.vendor) .. " slot" .. (counts.vendor == 1 and "" or "s"),
            status = "dim",
            note = JoinPreview(lists.vendor),
        })
    end
    if totalFlagged == 0 then
        y = L:Paragraph(content, y,
            "No outleveled mats, off-profession Trade Goods, or grey junk in your bags.",
            { color = L.C_DIM })
    end
    return y
end

-- ── Init & Events ───────────────────────────────────────────────────────────

BT.Events = {
    "PLAYER_ENTERING_WORLD",
    "BAG_UPDATE_DELAYED",
    "SKILL_LINES_CHANGED",
    "TRADE_SKILL_SHOW",
    "TRADE_SKILL_LIST_UPDATE",
    "TRADE_SKILL_DATA_SOURCE_CHANGED",
    "CRAFT_SHOW",
    "PLAYER_REGEN_ENABLED",
}

function BT:OnEvent(event)
    if event == "PLAYER_ENTERING_WORLD" or event == "SKILL_LINES_CHANGED" then
        self:SaveAltProfessions()
        self:QueueRefresh()
    elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE"
        or event == "TRADE_SKILL_DATA_SOURCE_CHANGED" or event == "CRAFT_SHOW" then
        self:ScanKnownRecipes()
        self:SaveAltProfessions()
        self:QueueRefresh()
    elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYER_REGEN_ENABLED" then
        self:QueueRefresh()
    end
end

function BT:Init()
    HookTooltips()
    self:SaveAltProfessions()
    if type(hooksecurefunc) == "function" then
        if type(_G.ContainerFrame_Update) == "function" then
            pcall(hooksecurefunc, "ContainerFrame_Update", function() self:QueueRefresh() end)
        end
        if type(_G.ToggleAllBags) == "function" then
            pcall(hooksecurefunc, "ToggleAllBags", function() self:QueueRefresh() end)
        end
        if _G.ContainerFrameCombinedBags and type(_G.ContainerFrameCombinedBags.UpdateItems) == "function" then
            pcall(hooksecurefunc, _G.ContainerFrameCombinedBags, "UpdateItems", function() self:QueueRefresh() end)
        end
    end
end

return BT
