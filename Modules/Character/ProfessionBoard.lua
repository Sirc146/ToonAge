-- ToonAge/Modules/Character/ProfessionBoard.lua
-- The professions tab: one card per profession. The bar on the card is the
-- only thing that changes between versions, and ProfessionSkills decides
-- which bar from the calls that exist.

local TA = ToonAge

local B = {}
TA:RegisterModule("ProfessionBoard", B)

local DrawLearned
local RankOf

local CLASS_PROF_RECS = {
    DRUID = {
        main = { pair = { "Herbalism", "Alchemy" }, why = "Self-sufficient elixirs and mana/stat pots; natural herb gatherer." },
        alt  = { pair = { "Herbalism", "Mining" }, why = "Top open-world gatherer (travel/flight forms) to fund your faction roster." },
    },
    MAGE = {
        main = { pair = { "Tailoring", "Enchanting" }, why = "Cloth armor + bags while disenchanting drops; zero gathering slot conflict." },
        alt  = { pair = { "Herbalism", "Alchemy" }, why = "Fast mob clearing fuels potions/elixirs or easy AH gold." },
    },
    WARRIOR = {
        main = { pair = { "Mining", "Engineering" }, why = "Self-supplied ore for bombs, goggles, and utility gadgets while leveling/raiding." },
        alt  = { pair = { "Mining", "Skinning" }, why = "Steady dual-gather income feeding Engineering/Blacksmithing alts." },
    },
    HUNTER = {
        main = { pair = { "Skinning", "Leatherworking" }, why = "Fast beast clearing feeds leather gear, armor kits, and camping tents." },
        alt  = { pair = { "Skinning", "Herbalism" }, why = "Low-downtime dual gatherer for steady faction mats and gold." },
    },
    PRIEST = {
        main = { pair = { "Tailoring", "Enchanting" }, why = "Self-crafted cloth + bags and easy disenchanting without a gathering profession." },
        alt  = { pair = { "Herbalism", "Alchemy" }, why = "Steady consumable and mana-potion supply for your faction roster." },
    },
    WARLOCK = {
        main = { pair = { "Tailoring", "Enchanting" }, why = "Self-crafted cloth + bags and disenchanting from quest rewards/drops." },
        alt  = { pair = { "Herbalism", "Skinning" }, why = "Minimal downtime farming to funnel materials and gold to mains." },
    },
    ROGUE = {
        main = { pair = { "Skinning", "Leatherworking" }, why = "Natural leather/armor-kit synergy while leveling and farming beasts." },
        alt  = { pair = { "Mining", "Herbalism" }, why = "Stealth-friendly node gathering with strong gold-per-hour potential." },
    },
    PALADIN = {
        main = { pair = { "Mining", "Blacksmithing" }, why = "Self-supplied mail/plate upgrades and weapon sharpening/stones." },
        alt  = { pair = { "Mining", "Herbalism" }, why = "Durable dual gatherer to feed Blacksmithing/Engineering/Alchemy alts." },
    },
    SHAMAN = {
        main = { pair = { "Herbalism", "Alchemy" }, why = "Versatile potions/elixirs for solo leveling, dungeons, and raids." },
        alt  = { pair = { "Skinning", "Herbalism" }, why = "Balanced open-world gathering to supply your same-faction roster." },
    },
    DEATHKNIGHT = {
        main = { pair = { "Mining", "Engineering" }, why = "Strong utility gadgets and self-supplied ore." },
        alt  = { pair = { "Mining", "Herbalism" }, why = "Fast open-world dual gatherer for roster income." },
    },
    MONK = {
        main = { pair = { "Skinning", "Leatherworking" }, why = "Matches leather gear needs cleanly." },
        alt  = { pair = { "Herbalism", "Mining" }, why = "Mobile dual gatherer for steady gold." },
    },
    DEMONHUNTER = {
        main = { pair = { "Skinning", "Leatherworking" }, why = "Fast melee clearing feeds leather armor and kits." },
        alt  = { pair = { "Herbalism", "Skinning" }, why = "High-mobility dual gatherer for mats and gold." },
    },
    EVOKER = {
        main = { pair = { "Herbalism", "Alchemy" }, why = "Self-supplied consumables paired with natural gathering." },
        alt  = { pair = { "Herbalism", "Mining" }, why = "High-speed dual gatherer for roster gold." },
    },
}

local PROF_COMPLEMENT = {
    Skinning       = { name = "Leatherworking", why = "Turns your hides into armor, kits, and gold (or Herbalism for pure gathering)." },
    Leatherworking = { name = "Skinning",       why = "Self-supplies leather instead of relying on the AH or alts." },
    Mining         = { name = "Engineering",    why = "Uses your ore for bombs, utility gadgets, and armor (or Blacksmithing/JC)." },
    Engineering    = { name = "Mining",         why = "Self-supplies ore and stone to keep leveling affordable." },
    Blacksmithing  = { name = "Mining",         why = "Self-supplies bars and stone directly." },
    Jewelcrafting  = { name = "Mining",         why = "Prospects your own ore for gems." },
    Herbalism      = { name = "Alchemy",        why = "Converts herbs into potions/elixirs (or Mining for dual-gather gold)." },
    Alchemy        = { name = "Herbalism",      why = "Self-supplies herbs for crafting and buffs." },
    Inscription    = { name = "Herbalism",      why = "Mills your own herbs for pigments and inks." },
    Tailoring      = { name = "Enchanting",     why = "Classic cloth + disenchant pair needing no gathering slot." },
    Enchanting     = { name = "Tailoring",      why = "Disenchants crafted greens and quest drops with zero gathering conflict." },
}

local function PlainRecStr(v)
    if v == nil then return nil end
    if type(issecretvalue) == "function" then
        local ok, sec = pcall(issecretvalue, v)
        if ok and sec then return nil end
    end
    return (type(v) == "string" and v ~= "") and v or nil
end

local function SafePairRec(fn, ...)
    if type(fn) ~= "function" then return nil, nil end
    local ok, a, b = pcall(fn, ...)
    if not ok then return nil, nil end
    return PlainRecStr(a), PlainRecStr(b)
end

local function SafeSingleRec(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a = pcall(fn, ...)
    if not ok then return nil end
    return PlainRecStr(a)
end

local function RaceProfNote(raceDisplay, raceToken)
    local d = (raceDisplay or ""):upper():gsub("[^A-Z]", "")
    local t = (raceToken or ""):upper():gsub("[^A-Z]", "")
    local both = d .. " " .. t
    if t == "GNOME" or d == "GNOME" then
        return "+15 Engineering racial"
    elseif t == "TAUREN" or d == "TAUREN" then
        return "+15 Herbalism racial"
    elseif t == "BLOODELF" or d == "BLOODELF" then
        return "+10 Enchanting racial"
    elseif t == "DRAENEI" or d == "DRAENEI" then
        return "+5 Jewelcrafting racial"
    elseif t == "WORGEN" or d == "WORGEN" then
        return "+15 Skinning racial"
    elseif t == "GOBLIN" or d == "GOBLIN" then
        return "+15 Alchemy racial"
    elseif both:find("HIGHORDER", 1, true) or both:find("WINDSHAPER", 1, true) or both:find("SKYBORNE", 1, true) then
        return "Skyborne profession racials: UNVERIFIED -- pick by class & roster role"
    end
    return "No profession skill racial -- pick by class & roster role"
end

--- Pure helper: recommends starter/open-slot professions by class, race, and
--- same-faction alt roster. Never suggests opposing-faction alts on Classic/Forever.
function B.RecommendProfessions(ctx)
    ctx = type(ctx) == "table" and ctx or {}
    local classToken = PlainRecStr(ctx.classToken)
    if not classToken then
        local _, tok = SafePairRec(UnitClass, "player")
        classToken = tok
    end
    classToken = classToken and classToken:upper() or "WARRIOR"

    local rDisp = PlainRecStr(ctx.raceDisplay)
    local rTok  = PlainRecStr(ctx.raceToken)
    if not rDisp and not rTok then
        rDisp, rTok = SafePairRec(UnitRace, "player")
    end

    local faction = PlainRecStr(ctx.faction) or SafeSingleRec(UnitFactionGroup, "player")

    local learnedPrimaries = {}
    local learnedPrimaryList = {}
    local learnedSecondaries = {}
    if type(ctx.learnedPrimaries) == "table" then
        for k, v in pairs(ctx.learnedPrimaries) do
            local nm = (type(k) == "number") and v or (v and k or nil)
            if type(nm) == "string" and nm ~= "" and not learnedPrimaries[nm] then
                learnedPrimaries[nm] = true
                learnedPrimaryList[#learnedPrimaryList + 1] = nm
            end
        end
    end
    if type(ctx.learnedSecondaries) == "table" then
        for k, v in pairs(ctx.learnedSecondaries) do
            local nm = (type(k) == "number") and v or (v and k or nil)
            if type(nm) == "string" and nm ~= "" then
                learnedSecondaries[nm] = true
            end
        end
    end

    local alts = ctx.sameFactionAlts
    if type(alts) ~= "table" then
        local BT = TA.BagTriage
        if BT and type(BT.SameFactionAltProfessions) == "function" then
            local okA, res = pcall(BT.SameFactionAltProfessions, BT, { faction = faction })
            if okA and type(res) == "table" then alts = res end
        end
    end
    alts = type(alts) == "table" and alts or {}

    local primaryCount = #learnedPrimaryList
    local rec = CLASS_PROF_RECS[classToken] or CLASS_PROF_RECS.WARRIOR
    local mainRec = rec.main
    local altRec  = rec.alt

    -- Summarize same-faction roster coverage only (opposing faction excluded upstream).
    local coveredSet, coveredList = {}, {}
    for _, alt in ipairs(alts) do
        if type(alt) == "table" and type(alt.profs) == "table" then
            for pName, rank in pairs(alt.profs) do
                if type(pName) == "string" and pName:sub(1, 1) ~= "_"
                    and pName ~= "First Aid" and pName ~= "Cooking"
                    and pName ~= "Fishing" and pName ~= "Comprehension"
                    and type(rank) == "number" and rank > 0 and not coveredSet[pName] then
                    coveredSet[pName] = true
                    coveredList[#coveredList + 1] = pName
                end
            end
        end
    end
    table.sort(coveredList)

    local rosterNote
    if #coveredList == 0 then
        rosterNote = "No other same-faction characters recorded yet -- Main/solo pair recommended."
    else
        rosterNote = "Same-faction roster covers: " .. table.concat(coveredList, ", ") .. "."
        if coveredSet[mainRec.pair[1]] and coveredSet[mainRec.pair[2]] then
            rosterNote = rosterNote .. " Main crafter pair already covered -- consider Alt/Supply."
        end
    end

    local pairComplement = nil
    if primaryCount == 1 then
        local only = learnedPrimaryList[1]
        pairComplement = PROF_COMPLEMENT[only]
    end

    local missingSecondaries = {}
    for _, sec in ipairs({ "First Aid", "Cooking", "Fishing" }) do
        if not learnedSecondaries[sec] then
            missingSecondaries[#missingSecondaries + 1] = sec
        end
    end

    local pinProfs, pinSeen = {}, {}
    local function addPin(nm)
        if type(nm) == "string" and nm ~= "" and not learnedPrimaries[nm] and not pinSeen[nm] and #pinProfs < 4 then
            pinSeen[nm] = true
            pinProfs[#pinProfs + 1] = nm
        end
    end
    if pairComplement then addPin(pairComplement.name) end
    addPin(mainRec.pair[1])
    addPin(mainRec.pair[2])
    addPin(altRec.pair[1])
    addPin(altRec.pair[2])

    return {
        show               = (primaryCount < 2),
        primaryCount       = primaryCount,
        classToken         = classToken,
        raceNote           = RaceProfNote(rDisp, rTok),
        rosterNote         = rosterNote,
        mainRec            = mainRec,
        altRec             = altRec,
        pairComplement     = pairComplement,
        missingSecondaries = missingSecondaries,
        pinProfessions     = pinProfs,
    }
end

local GATHERING_SET = {
    Skinning = true,
    Herbalism = true,
    Mining = true,
}

local SECONDARY_BOOK_SET = {
    Cooking = true,
    ["First Aid"] = true,
    Fishing = true,
}

-- Classic / Forever / TBC profession tier thresholds:
-- triggers right when the next tier first opens so you never cap out.
function B.TrainerReminder(card, rank, max, playerLevel)
    if type(card) ~= "table" then return nil end
    rank = tonumber(rank) or 0
    max  = tonumber(max) or 0
    if max <= 0 or rank <= 0 then return nil end
    -- Retail segmented professions (Dragonflight/TWW/Midnight) don't use 75/150/225 caps.
    if type(card.segments) == "table" and #card.segments > 1 then return nil end

    local name = tostring(card.name or "")
    -- Mage-only Comprehension is a Forever scroll skill, not a Classic book/quest profession.
    if name == "Comprehension" then return nil end
    local isGather = GATHERING_SET[name] == true
    local isBookSec = SECONDARY_BOOK_SET[name] == true
    local isMists = (TA.IsMists or TA.flavor == "mists")
    local isTBC = (TA.IsTBC or TA.flavor == "tbc")
    local lv = tonumber(playerLevel)
    local nextTier, nextCap, openAt, reqLv, how

    if max == 75 then
        nextTier, nextCap, openAt = "Journeyman", 150, 50
        reqLv = (isGather or isBookSec) and 1 or 10
        how = "Visit your " .. name .. " trainer"
    elseif max == 150 then
        nextTier, nextCap, openAt = "Expert", 225, 125
        reqLv = isGather and 10 or 20
        how = (isBookSec and not isMists)
            and ("Buy the Expert " .. name .. " book from a vendor")
            or ("Visit an Expert " .. name .. " trainer")
    elseif max == 225 then
        nextTier, nextCap, openAt = "Artisan", 300, 200
        reqLv = isGather and 25 or 35
        how = (isBookSec and not isMists)
            and ("Complete the Artisan " .. name .. " quest (Lv 35)")
            or ("Visit an Artisan " .. name .. " trainer")
    elseif max == 300 and (isTBC or isMists) then
        nextTier, nextCap, openAt = "Master", 375, 275
        reqLv = 50
        how = isMists and ("Visit a " .. name .. " trainer") or ("Visit an Outland Master " .. name .. " trainer")
    elseif max == 375 and isMists then
        nextTier, nextCap, openAt = "Grand Master", 450, 350
        reqLv = 65
        how = "Visit a " .. name .. " trainer"
    elseif max == 450 and isMists then
        nextTier, nextCap, openAt = "Illustrious", 525, 425
        reqLv = 75
        how = "Visit a " .. name .. " trainer"
    elseif max == 525 and isMists then
        nextTier, nextCap, openAt = "Zen Master", 600, 500
        reqLv = 80
        how = "Visit a Pandaria " .. name .. " trainer"
    else
        return nil
    end

    if rank < openAt then return nil end

    local capped = (rank >= max)
    local levelBlocked = (lv ~= nil and reqLv and lv < reqLv)
    if capped then
        if levelBlocked then
            return {
                capped = true,
                readyNow = false,
                status = "warn",
                badge = "Capped (" .. tostring(rank) .. "/" .. tostring(max) .. ")",
                note = nextTier .. " (" .. tostring(nextCap) .. " cap) requires Lv " .. tostring(reqLv) .. ".",
            }
        end
        return {
            capped = true,
            readyNow = true,
            status = "bad",
            badge = "CAPPED -- Train " .. nextTier .. "!",
            note = how .. " to unlock " .. tostring(nextCap) .. " cap so skillups aren't wasted.",
        }
    end

    if levelBlocked then
        return {
            capped = false,
            readyNow = false,
            status = "neutral",
            badge = nextTier .. " at Lv " .. tostring(reqLv),
            note = "Skill " .. tostring(rank) .. "/" .. tostring(max) .. " reached " .. tostring(openAt)
                .. "; " .. nextTier .. " (" .. tostring(nextCap) .. " cap) unlocks at Lv " .. tostring(reqLv) .. ".",
        }
    end

    return {
        capped = false,
        readyNow = true,
        status = "warn",
        badge = "Train " .. nextTier .. " (" .. tostring(nextCap) .. " cap)",
        note = how .. " now (opens at " .. tostring(openAt) .. ") so you don't cap out at " .. tostring(max) .. ".",
    }
end

--- Collect all active profession tier reminders (used by Now tab for cross-tab briefing).
function B.GetTrainerReminders(playerLevel)
    local PS = TA.ProfessionSkills
    local result = (PS and PS.Collect and PS.Collect()) or { cards = {} }
    local lv = playerLevel
    if lv == nil and type(UnitLevel) == "function" then
        local ok, raw = pcall(UnitLevel, "player")
        if ok and type(raw) == "number" then lv = raw end
    end
    local out = {}
    for _, card in ipairs(result.cards or {}) do
        local rank, max = RankOf(card)
        local rem = B.TrainerReminder(card, rank, max, lv)
        if rem and rem.readyNow then
            rem.name = card.name
            rem.rank = rank
            rem.max = max
            out[#out + 1] = rem
        end
    end
    return out
end

RankOf = function(card)
    local rank, max = card.rank, card.max
    if type(card.segments) == "table" then
        for _, seg in ipairs(card.segments) do
            if seg.current then
                if (seg.rank and seg.rank > 0) or not (rank and rank > 0) then
                    return seg.rank, seg.max
                end
                return rank, (max and max > 0) and max or seg.max
            end
        end
    end
    return rank, max
end

local PROF_BAR_COLORS = {
    Skinning       = { 0.80, 0.34, 0.34 },
    Tailoring      = { 0.38, 0.56, 0.92 },
    Herbalism      = { 0.28, 0.78, 0.44 },
    Mining         = { 0.78, 0.54, 0.26 },
    Alchemy        = { 0.56, 0.44, 0.88 },
    Blacksmithing  = { 0.72, 0.56, 0.40 },
    Enchanting     = { 0.68, 0.42, 0.88 },
    Engineering    = { 0.85, 0.62, 0.24 },
    Leatherworking = { 0.74, 0.48, 0.30 },
    Jewelcrafting  = { 0.36, 0.78, 0.86 },
    Inscription    = { 0.60, 0.54, 0.86 },
    Comprehension  = { 0.34, 0.56, 0.76 },
    Cooking        = { 0.86, 0.68, 0.26 },
    ["First Aid"]  = { 0.76, 0.82, 0.86 },
    Fishing        = { 0.28, 0.66, 0.88 },
}

--- Tier badge shown next to each profession bar (matches Reputation standing column).
function B.TierLabel(card, rank, max)
    local nm = card and card.name or ""
    if nm == "Comprehension" or (card and card.skillID == 3012) then
        return "Scaled"
    end
    local r = tonumber(rank) or 0
    local m = tonumber(max) or 0
    local isRetail = (TA.IsRetail == true or TA.flavor == "retail"
        or (type(card) == "table" and type(card.segments) == "table" and #card.segments > 1))
    if isRetail then
        if m > 0 and r >= m then return "Max" end
        if type(card) == "table" and type(card.segments) == "table" then
            for _, seg in ipairs(card.segments) do
                if seg.current and type(seg.label) == "string" and seg.label ~= "" then
                    return seg.label
                end
            end
        end
        return (m > 0 and r > 0) and "Active" or "Skilled"
    end
    local flavorMax = (TA.IsMists or TA.flavor == "mists") and 600
        or ((TA.IsTBC or TA.flavor == "tbc") and 375 or 300)
    if m > 0 and r >= m then
        return (m < flavorMax) and "CAPPED" or "Max"
    end
    if m <= 75 then return "Apprentice" end
    if m <= 150 then return "Journeyman" end
    if m <= 225 then return "Expert" end
    if m <= 300 then return "Artisan" end
    if m <= 375 then return "Master" end
    if m <= 450 then return "Grand Master" end
    if m <= 525 then return "Illustrious" end
    if m <= 600 then return "Zen Master" end
    return "Skilled"
end

--- Compact gather breakdown omitting zero counts so it never truncates.
function B.FormatGatherBreakdown(sum)
    if type(sum) ~= "table" then return "" end
    local parts = {}
    if (sum.herbs or 0) > 0 then
        parts[#parts + 1] = string.format("%d %s", sum.herbs, sum.herbs == 1 and "herb" or "herbs")
    end
    if (sum.ore or 0) > 0 then
        parts[#parts + 1] = string.format("%d ore", sum.ore)
    end
    if (sum.skin or 0) > 0 then
        parts[#parts + 1] = string.format("%d skinned", sum.skin)
    end
    if #parts == 0 then
        return string.format("%d nodes", sum.total or 0)
    end
    return table.concat(parts, " · ")
end

function B:Render(content, side)
    local L = TA.Layout
    if not L then return end
    local function Retire(pane)
        if not pane or not pane._laPane then return end
        if L.ReleasePane then L:ReleasePane(pane) end
        if pane.GetRegions then
            for _, region in ipairs({ pane:GetRegions() }) do
                if region.Hide then region:Hide() end
                if region.SetText then region:SetText("") end
            end
        end
        local PB = TA.ProfessionBatch
        if pane.GetChildren then
            for _, child in ipairs({ pane:GetChildren() }) do
                local keep = false
                if PB and PB.boxes then
                    for _, box in pairs(PB.boxes) do
                        if box == child then keep = true end
                    end
                end
                if not keep then
                    if child.Hide then child:Hide() end
                    if child.SetParent then child:SetParent(nil) end
                end
            end
        end
    end
    Retire(content)
    Retire(side)
    local FC = TA.GetModule and TA:GetModule("ForeverCharacter")
    if FC and FC.RenderSidebarPublic then
        pcall(FC.RenderSidebarPublic, FC, side)
    elseif L.CharacterSidebar then
        L:CharacterSidebar(side)
    end
    -- Retail gear lives in its own file. Older clients never load it, and a
    -- client without profession slot calls draws no row.
    local gear = TA.ProfessionGear
    if gear and gear.Begin then gear:Begin() end

    local PS = TA.ProfessionSkills
    local result = (PS and PS.Collect and PS.Collect()) or { cards = {} }
    local cards = result.cards or {}

    local y = -8
    local summaryRight = (#cards > 0) and string.format("%d learned", #cards) or nil
    y = L:SectionHeader(content, y, "Professions", summaryRight)

    if result.unverified and #cards == 0 then
        y = L:Paragraph(content, y,
            "Some profession skill IDs on this client remain unverified until probed; learned skills still read live.",
            { color = L.C_DIM })
    end

    local function DrawGathering(at)
        local GT = TA.GetModule and TA:GetModule("GatherTracker")
        if not (GT and type(GT.GetSummary) == "function") then return at end
        local okG, sum = pcall(GT.GetSummary, GT)
        if not (okG and type(sum) == "table") then return at end
        at = L:Divider(content, at)
        at = L:SectionHeader(content, at, "Gathering log",
            sum.total > 0 and string.format("%d nodes across %d %s", sum.total, sum.zones, sum.zones == 1 and "zone" or "zones")
                or "Records herb, ore, and skinning spots automatically on loot")
        if sum.total == 0 then
            at = L:Paragraph(content, at, "No gather nodes logged yet on this character.", { color = L.C_DIM })
        else
            at = L:DataRow(content, at, {
                label = "Logged nodes",
                value = B.FormatGatherBreakdown(sum),
                note = (sum.hereNodes and sum.hereNodes > 0)
                    and string.format("%d %s recorded in your current zone.", sum.hereNodes, sum.hereNodes == 1 and "node" or "nodes")
                    or nil,
            })
        end
        return at
    end
    local function BuildRecommendation()
        local learnedP, learnedS = {}, {}
        for _, card in ipairs(cards) do
            if type(card) == "table" and type(card.name) == "string" and card.name ~= "" then
                if card.secondary or card.name == "Comprehension" then
                    learnedS[#learnedS + 1] = card.name
                else
                    learnedP[#learnedP + 1] = card.name
                end
            end
        end
        return B.RecommendProfessions({
            learnedPrimaries   = learnedP,
            learnedSecondaries = learnedS,
        })
    end

    local function DrawRecommendations(at, rec)
        if not (rec and rec.show and type(L.DataRow) == "function") then return at end
        local slotsText = string.format("%d / 2 primary slots filled", rec.primaryCount or 0)
        if type(L.Divider) == "function" then at = L:Divider(content, at) end
        at = L:SectionHeader(content, at, "Recommended Professions", slotsText)
        at = L:DataRow(content, at, {
            label = "Main / Solo",
            value = rec.mainRec.pair[1] .. " + " .. rec.mainRec.pair[2],
            status = "good",
            note = rec.mainRec.why,
        })
        at = L:DataRow(content, at, {
            label = "Alt / Supply",
            value = rec.altRec.pair[1] .. " + " .. rec.altRec.pair[2],
            status = "info",
            note = rec.altRec.why,
        })
        if rec.primaryCount == 1 and rec.pairComplement then
            at = L:DataRow(content, at, {
                label = "Open 2nd Slot",
                value = rec.pairComplement.name,
                status = "good",
                note = rec.pairComplement.why,
            })
        end
        at = L:DataRow(content, at, {
            label = "Race & Roster",
            value = rec.raceNote,
            status = "neutral",
            note = rec.rosterNote,
        })
        if type(rec.missingSecondaries) == "table" and #rec.missingSecondaries > 0 then
            local secNote = (TA.IsForever or TA.flavor == "forever")
                and "Do not use primary slots. Cooking unlocks Well-Fed (+5% kill XP) while leveling."
                or "Free secondary skills that do not use primary profession slots."
            at = L:DataRow(content, at, {
                label = "Free Secondaries",
                value = table.concat(rec.missingSecondaries, ", "),
                status = "neutral",
                note = secNote,
            })
        end
        return at
    end

    local function DrawProfessionPins(at, rec)
        local Pins = TA.GetModule and TA:GetModule("ForeverPins")
        if not (Pins and type(Pins.NextProfessionPin) == "function") then return at end

        local btns = {}
        local seen = {}
        local tierPretty = {
            journeyman = "Journeyman (150)",
            expert     = "Expert (225)",
            artisan    = "Artisan (300)",
            all        = "Trainer / Hub",
        }
        local function addPinButton(nm, maxCap)
            if #btns >= 4 or type(nm) ~= "string" or nm == "" or seen[nm] then return end
            seen[nm] = true
            local place, tierTag = Pins.NextProfessionPin(nm, maxCap)
            if type(place) == "table" then
                local tag = "prof:" .. nm
                local isPinned = Pins.IsPinned and Pins:IsPinned(tag) or false
                local shortWho = place.npc or place.name or place.zone
                local lbl = isPinned
                    and ("Clear " .. nm .. " pin")
                    or (nm .. " · " .. shortWho)
                local tip = {
                    nm .. " — " .. (tierPretty[tierTag] or "Next stop"),
                    string.format("%s, %s (%.1f, %.1f)", shortWho, tostring(place.zone or ""), place.x or 0, place.y or 0),
                }
                if place.detail then tip[#tip + 1] = place.detail end
                tip[#tip + 1] = isPinned and "Click to clear active pin." or "Click to pin waypoint."
                local capCopy = maxCap
                local nmCopy = nm
                btns[#btns + 1] = {
                    label = lbl,
                    active = isPinned,
                    tooltip = tip,
                    onClick = function()
                        Pins:ToggleProfessionPin(nmCopy, capCopy)
                        if TA.QueueUIRefresh then TA:QueueUIRefresh("PIN_TOGGLE") end
                    end,
                }
            end
        end
        for _, card in ipairs(cards) do
            local nm = card and card.name
            if type(nm) == "string" and nm ~= "" then
                local _, maxCap = RankOf(card)
                addPinButton(nm, maxCap)
            end
        end
        if rec and rec.show and (TA.IsForever or TA.flavor == "forever") then
            for _, nm in ipairs(rec.pinProfessions or {}) do
                addPinButton(nm, 0)
            end
        end

        if type(Pins.LibraryBookList) == "function" and type(Pins.ToggleBookPin) == "function" then
            local needed = Pins.LibraryBookList()
            local nextBook = needed and needed[1]
            if nextBook then
                local bTag = "book:" .. nextBook.key
                local bPinned = Pins.IsPinned and Pins:IsPinned(bTag) or false
                btns[#btns + 1] = {
                    label = bPinned
                        and "Clear book pin"
                        or ("Library Book · " .. tostring(nextBook.zone)),
                    active = bPinned,
                    gold = not bPinned,
                    tooltip = {
                        "Library Treasure: " .. tostring(nextBook.title),
                        string.format("%s (%.1f, %.1f)", tostring(nextBook.zone), nextBook.x or 0, nextBook.y or 0),
                        tostring(nextBook.spot or "Collect and turn in at your faction Library."),
                    },
                    onClick = function()
                        Pins:ToggleBookPin(nextBook)
                        if TA.QueueUIRefresh then TA:QueueUIRefresh("PIN_TOGGLE") end
                    end,
                }
            end
        end

        if #btns == 0 then return at end
        at = L:Divider(content, at)
        at = L:SectionHeader(content, at, "Profession pins", "Trainers, skill books, quests, and library treasures")
        at = L:ButtonRow(content, at, btns)
        return at
    end

    local function DrawLegacyPerks(at)
        local Leg = TA.Legacy
        if not (Leg and type(Leg.HasPerk) == "function") then return at end
        local active = {}
        for _, name in ipairs({ "Bountiful Harvest", "Working Overtime", "Bartering", "Dedicated Study", "Performance Bonus", "Master Chef", "Luremaster" }) do
            local ok, has, rank = pcall(Leg.HasPerk, Leg, name)
            if ok and has then
                active[#active + 1] = string.format("%s (%d)", name, tonumber(rank) or 1)
            end
        end
        if #active == 0 then return at end
        at = L:Paragraph(content, at,
            "Active Legacy perks: " .. table.concat(active, " · "),
            { color = L.C_DIM, size = 9 })
        return at
    end

    local function finish(at)
        local rec = BuildRecommendation()
        at = DrawRecommendations(at, rec)
        at = DrawLegacyPerks(at)
        at = DrawProfessionPins(at, rec)
        at = DrawGathering(at)
        if TA.BagTriage and type(TA.BagTriage.DrawSummary) == "function" then
            at = TA.BagTriage:DrawSummary(L, content, at)
        end
        at = DrawLearned(content, at, cards)
        L:Finish(content, at)
    end
    if not result.reader then
        y = L:Paragraph(content, y, "This client has no profession skill API this tab can read.")
        finish(y)
        return
    end
    if #cards == 0 then
        y = L:Paragraph(content, y, "No professions learned.")
        finish(y)
        return
    end

    local playerLvl = nil
    if type(UnitLevel) == "function" then
        local okL, rawLv = pcall(UnitLevel, "player")
        if okL and type(rawLv) == "number" then playerLvl = rawLv end
    end

    -- Group into Primary Professions and Secondary Skills (matching Reputation layout).
    local primaryCards, secondaryCards = {}, {}
    for _, card in ipairs(cards) do
        if card.secondary then
            secondaryCards[#secondaryCards + 1] = card
        else
            primaryCards[#primaryCards + 1] = card
        end
    end

    local useStatBar = type(L.StatBar) == "function"
    local function DrawGroup(groupTitle, groupCards, addSpacer)
        if #groupCards == 0 then return end
        if addSpacer and L.Spacer then y = L:Spacer(y, 6) end
        if useStatBar then
            y = L:SectionHeader(content, y, groupTitle)
        end
        for _, card in ipairs(groupCards) do
            local rank, max = RankOf(card)
            local rNum = tonumber(rank) or 0
            local mNum = tonumber(max) or 0
            local rem = B.TrainerReminder(card, rNum, mNum, playerLvl)
            if useStatBar then
                local pct = (mNum > 0) and math.floor(math.min(math.max(rNum / mNum, 0), 1) * 100 + 0.5) or 0
                local tier = B.TierLabel(card, rNum, mNum)
                local col = (rem and rem.capped) and { 0.90, 0.34, 0.30 }
                    or ((mNum > 0 and rNum >= mNum) and { 0.27, 0.78, 0.42 }
                    or PROF_BAR_COLORS[card.name] or { 0.35, 0.65, 0.90 })
                local tipLines = {
                    string.format("%s: %d / %d (%d%%)", tostring(card.name or "Profession"), rNum, mNum, pct),
                    "Tier: " .. tier,
                }
                if rem and rem.note then
                    tipLines[#tipLines + 1] = rem.note
                end
                if type(card.segments) == "table" and #card.segments > 1 then
                    for _, seg in ipairs(card.segments) do
                        if seg.label then
                            tipLines[#tipLines + 1] = string.format("%s: %d / %d",
                                tostring(seg.label), tonumber(seg.rank) or 0, tonumber(seg.max) or 0)
                        end
                    end
                end
                y = L:StatBar(content, y, {
                    label = card.name or "Profession",
                    labelWidth = 126,
                    value = rNum,
                    scale = (mNum > 0) and mNum or 1,
                    barHeight = 16,
                    rowGap = 4,
                    color = col,
                    badge = tier,
                    barText = string.format("%d%%", pct),
                    displayText = string.format("%d / %d", rNum, mNum),
                    valueWidth = 88,
                    status = (rem and rem.capped) and "bad" or "neutral",
                    tooltip = tipLines,
                })
            else
                local text = string.format("%d / %d", rNum, mNum)
                if card.secondary then text = text .. "  Secondary" end
                y = L:ProfessionCard(content, y, {
                    name     = card.name,
                    icon     = card.icon,
                    rankText = text,
                    rank     = rNum,
                    max      = mNum,
                    segments = card.segments,
                })
            end
            if rem then
                y = L:DataRow(content, y, {
                    label  = card.name .. " — Next tier open",
                    value  = rem.badge,
                    note   = rem.note,
                    status = rem.status,
                })
            end
            if gear and gear.Draw then
                y = gear:Draw(content, y, card)
            end
        end
    end

    DrawGroup("Primary Professions", primaryCards, false)
    DrawGroup("Secondary Skills", secondaryCards, #primaryCards > 0)
    finish(y)
end

function DrawLearned(content, y, cards)
    local L = TA.Layout
    if not L then return y end
    if not (TA.IsForever or TA.flavor == "forever") then return y end
    local PB = TA.ProfessionBatch
    if not (PB and type(PB.Refresh) == "function" and type(PB.CompareBatch) == "function" and type(PB.InputFromForm) == "function") then
        return y
    end
    PB.form = PB.form or { outputs = 1, reagents = 1, text = {} }
    PB.form.text = PB.form.text or {}
    PB.boxes = PB.boxes or {}
    for _, box in pairs(PB.boxes) do
        if box and box.GetText then
            local ok, text = pcall(box.GetText, box)
            local secret = false
            if ok and type(issecretvalue) == "function" then
                local okSecret, isSecret = pcall(issecretvalue, text)
                secret = (not okSecret) or isSecret == true
            end
            if ok and not secret and type(text) == "string" then PB.form.text[box.fieldKey] = text end
        end
    end
    local function rerender()
        if B.Render and TA.UI and TA.UI.contentChild then
            B:Render(TA.UI.contentChild, TA.UI.sideChild)
        end
    end
    local function markStale()
        if PB.lastResult ~= nil then
            PB.lastResult = { ok = false, reason = "outdated" }
        end
    end
    local function changeRows(apply)
        return function()
            local beforeR, beforeO = PB.form.reagents, PB.form.outputs
            apply()
            if PB.form.reagents ~= beforeR or PB.form.outputs ~= beforeO then
                markStale()
            end
            rerender()
        end
    end
    local function sections()
        local out = {
            {
                title = "Batch & Fees",
                fields = {
                    { key = "n",         short = "Batch size (crafts)",          full = "Batch size: number of crafts" },
                    { key = "cut",       short = "Auction cut (e.g. 0.05)",      full = "Auction cut as a fraction of the sale price, for example 0.05" },
                    { key = "vendor",    short = "Vendor buy (gold, whole batch)", full = "Vendor buy for the whole batch, in gold. Enter 0 when there is no vendor material." },
                    { key = "seconds",   short = "Active crafting seconds",      full = "Active crafting seconds for the batch. Leave blank to withhold the hour rate." },
                    { key = "lostCraft", short = "Lost deposit: crafted (gold)", full = "Known lost deposit on the crafted listings, in gold. Leave blank if unknown." },
                    { key = "lostRaw",   short = "Lost deposit: raw avoided (g)", full = "Known lost deposit on the raw listings this craft avoids, in gold. Leave blank if unknown." },
                    { key = "refund",    short = "Refundable deposit tied up (g)", full = "Refundable deposit tied up, in gold. It is not subtracted. Leave blank if none." },
                },
            },
        }
        for i = 1, PB.form.reagents do
            local p = "Reagent " .. i .. " "
            out[#out + 1] = {
                title = "Reagent " .. i,
                fields = {
                    { key = "reag" .. i .. "need",     short = "Need per craft",      full = p .. "need per craft, in items. The batch size multiplies this." },
                    { key = "reag" .. i .. "owned",    short = "Owned (items)",       full = p .. "owned, in items. This is not multiplied again." },
                    { key = "reag" .. i .. "price",    short = "Listing price (g ea)", full = p .. "listing price, in gold each. Not a completed sale." },
                    { key = "reag" .. i .. "buyQty",   short = "Quantity bought",     full = p .. "quantity bought, in items. The full quantity is the cash paid." },
                    { key = "reag" .. i .. "buyPrice", short = "Price paid (g ea)",   full = p .. "price paid, in gold each." },
                },
            }
        end
        for i = 1, PB.form.outputs do
            local p = "Output " .. i .. " "
            out[#out + 1] = {
                title = "Output " .. i,
                fields = {
                    { key = "out" .. i .. "count", short = "Count per craft",     full = p .. "count per craft, in items. The batch size multiplies this." },
                    { key = "out" .. i .. "price", short = "Listing price (g ea)", full = p .. "listing price, in gold each. Not realized profit." },
                },
            }
        end
        return out
    end

    y = L:SectionHeader(content, y, "Learned recipes", "Manual batch estimator")
    y = L:Paragraph(content, y, PB.lastNote or
        "Learned recipes are not enabled from the open profession window. Ownership of that window is not a verified field. The calculator below uses only the numbers you type.",
        { color = L.C_DIM })
    local shown = PB.CurrentView and PB.CurrentView(PB.LiveIdentity and PB.LiveIdentity() or nil) or {}
    if #shown == 0 then
        y = L:Paragraph(content, y, "No saved learned recipes are shown for this character.", { color = L.C_DIM })
    end
    for _, rec in ipairs(shown) do
        y = L:Paragraph(content, y, tostring(rec.professionID) .. " " .. tostring(rec.profession) .. ": " .. rec.name
            .. " (previously saved, not a complete current read)")
    end
    y = L:ButtonRow(content, y, {
        { label = "Calculate batch", gold = true, onClick = function()
            PB.lastResult = PB.CompareBatch(PB.InputFromForm())
            rerender()
        end },
        { label = "Add reagent", onClick = changeRows(function() PB.form.reagents = PB.form.reagents + 1 end) },
        { label = "Remove reagent", onClick = changeRows(function()
            if PB.form.reagents > 1 then PB.form.reagents = PB.form.reagents - 1 end
        end) },
        { label = "Add output", onClick = changeRows(function() PB.form.outputs = PB.form.outputs + 1 end) },
        { label = "Remove output", onClick = changeRows(function()
            if PB.form.outputs > 1 then PB.form.outputs = PB.form.outputs - 1 end
        end) },
        { label = "Refresh learned recipes", onClick = function() PB:Refresh(cards); rerender() end },
    })
    y = L:Paragraph(content, y,
        "Gold means the number you type. Result is a conditional listing estimate, not realized profit. Hover any input for details.",
        { color = L.C_DIM })

    local usable = (L.Width and L:Width(content)) or 600
    if type(usable) ~= "number" or usable <= 0 then usable = 600 end
    local twoCol = usable >= 460
    local pad = L.PAD or 14
    local colGap = 16
    local colW = twoCol and math.floor((usable - colGap) / 2) or usable

    local function PlaceBox(field, x, at, maxW)
        local box = PB.boxes[field.key]
        if not (box and box.SetText) then
            box = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
            box.fieldKey = field.key
            PB.boxes[field.key] = box
        end
        -- Kept in PB.boxes and re-parented after RebuildChild. The self-test
        -- (TestHarness.lua CountDescendants) still counts them as orphaned
        -- unless they carry _laKind. Layout does not pool them: an edit box
        -- must not be handed out later as a button.
        box._laKind = "ProfessionField"
        local detached = box.GetParent and box:GetParent() ~= content
        if box.SetParent then box:SetParent(content) end
        if box.ClearAllPoints then box:ClearAllPoints() end
        if box.SetFontObject then box:SetFontObject(ChatFontNormal or "ChatFontNormal") end
        if box.SetFont then
            local fontFile = STANDARD_TEXT_FONT
            if type(fontFile) ~= "string" or fontFile == "" then fontFile = "Fonts\\FRIZQT__.TTF" end
            box:SetFont(fontFile, 11, "")
        end
        if box.SetTextInsets then box:SetTextInsets(5, 5, 2, 2) end
        if box.SetMultiLine then box:SetMultiLine(false) end
        if box.SetAutoFocus then box:SetAutoFocus(false) end
        if box.SetScript then
            box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
            box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
            box:SetScript("OnEnter", function(self)
                if GameTooltip then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText(field.short or field.key, 1, 0.82, 0)
                    GameTooltip:AddLine(field.full or "", 0.85, 0.87, 0.90, true)
                    GameTooltip:Show()
                end
            end)
            box:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)
            -- userInput is true only for typing. SetText during a redraw
            -- passes false and must not invalidate or draw again.
            box:SetScript("OnTextChanged", function(self, userInput)
                if userInput ~= true then return end
                local result = PB.lastResult
                if type(result) ~= "table" or result.reason == "outdated" then return end
                -- The estimate is no longer current, but the fields stay as
                -- they are. Rebuilding the pane would SetText every box and
                -- move the caret. A second keystroke finds this reason and
                -- does not draw again.
                PB.lastResult = { ok = false, reason = "outdated" }
                local line = PB.resultLine
                if line and line.SetText then
                    line:SetText("Batch comparison withheld: outdated. The numbers above were kept.")
                end
            end)
        end
        local boxW, boxH = 148, 22
        if type(maxW) == "number" and maxW > 0 and maxW < boxW then boxW = maxW end
        if box.SetSize then box:SetSize(boxW, boxH) end
        if box.SetPoint then box:SetPoint("TOPLEFT", content, "TOPLEFT", x, at) end
        if content.GetFrameLevel and box.SetFrameLevel then
            box:SetFrameLevel((content:GetFrameLevel() or 0) + 2)
        end
        if content.GetFrameStrata and box.SetFrameStrata then
            local strata = content:GetFrameStrata()
            if type(strata) == "string" then box:SetFrameStrata(strata) end
        end
        if box.SetText then box:SetText(PB.form.text[field.key] or "") end
        box.hidden = false
        if detached and box.ClearFocus then box:ClearFocus() end
        if box.Show then box:Show() end
        return box, at - boxH - 8
    end

    local order = {}
    local activeKeys = {}
    for _, sec in ipairs(sections()) do
        y = L:SectionHeader(content, y, sec.title)
        local fields = sec.fields
        if twoCol then
            local i = 1
            while i <= #fields do
                local leftF = fields[i]
                local rightF = fields[i + 1]
                local xL = pad
                local xR = pad + colW + colGap
                local yL = L:Paragraph(content, y, leftF.short, { x = xL, width = colW, color = L.C_SECONDARY, gap = 3 })
                local yR = yL
                if rightF then
                    yR = L:Paragraph(content, y, rightF.short, { x = xR, width = colW, color = L.C_SECONDARY, gap = 3 })
                end
                local boxTop = math.min(yL, yR)
                local bL, nextL = PlaceBox(leftF, xL, boxTop, colW)
                order[#order + 1] = bL
                activeKeys[leftF.key] = true
                local nextR = nextL
                if rightF then
                    local bR
                    bR, nextR = PlaceBox(rightF, xR, boxTop, colW)
                    order[#order + 1] = bR
                    activeKeys[rightF.key] = true
                end
                y = math.min(nextL, nextR)
                i = i + 2
            end
        else
            for _, field in ipairs(fields) do
                y = L:Paragraph(content, y, field.full, { color = L.C_SECONDARY, gap = 3 })
                local box
                box, y = PlaceBox(field, pad, y, usable)
                order[#order + 1] = box
                activeKeys[field.key] = true
            end
        end
    end
    for i = 1, #order do
        local nxt = order[i + 1]
        if order[i].SetScript then
            order[i]:SetScript("OnTabPressed", function()
                if nxt and nxt.SetFocus then nxt:SetFocus() end
            end)
        end
    end
    for key, box in pairs(PB.boxes) do
        if not activeKeys[key] then
            box.hidden = true
            if box.Hide then box:Hide() end
        end
    end
    local result = PB.lastResult
    if type(result) == "table" then
        local text
        if result.ok then
            text = string.format("Conditional listing estimate %.4f gold. This is not realized profit.", result.net)
            if result.incomplete then text = text .. " Incomplete: an unknown listing loss was omitted." end
            if result.rate then
                text = text .. string.format(" Active crafting hour %.4f gold, from measured seconds only.", result.rate)
            else
                text = text .. " No hour rate: active crafting seconds were not entered."
            end
            if result.tiedUp and result.tiedUp > 0 then
                text = text .. string.format(" Tied-up deposit %.4f gold is not subtracted.", result.tiedUp)
            end
        else
            text = "Batch comparison withheld: " .. tostring(result.reason) .. ". The numbers above were kept."
        end
        y = L:Paragraph(content, y, text)
        PB.resultLine = nil
        if content.GetRegions then
            for _, region in ipairs({ content:GetRegions() }) do
                if region.GetText and region:GetText() == text then
                    PB.resultLine = region
                end
            end
        end
    else
        PB.resultLine = nil
    end
    return y
end

B.Events = { "SKILL_LINES_CHANGED" }

function B:OnEvent(event)
    if event ~= "SKILL_LINES_CHANGED" then return end
    if not (TA.UI and TA.UI.activeTab == "professions" and TA.UI.contentChild) then return end
    if TA.QueueUIRefresh then TA:QueueUIRefresh(event) else self:Render(TA.UI.contentChild, TA.UI.sideChild) end
end
