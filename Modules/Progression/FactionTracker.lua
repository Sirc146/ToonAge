-- Faction progress toward max.
--
-- reputations.lua marks each faction renown, standing (or standard), or
-- friendship. That field picks the read on Retail and on Forever.
-- Mists, TBC and Era use GetFactionInfoByID only: no Renown, no paragon.
-- Forever calls the same functions as Retail, each one guarded, and labels
-- the result unverified until Harvest probes them.
--
-- The bar is the existing stat bar. Neutral fill, gold while that faction's
-- route is the active guide, green only at max. Paragon past max stays
-- neutral. The number is never a colored standing name.

local TA = ToonAge

local FT = {}
TA.FactionTracker = FT
TA:RegisterModule("FactionTracker", FT)

local function Secret(v)
    if v == nil or type(issecretvalue) ~= "function" then return false end
    local ok, res = pcall(issecretvalue, v)
    if not ok then return true end
    return res == true
end

local function CleanNum(v)
    if Secret(v) then return nil, "secret" end
    if type(v) ~= "number" then return nil, nil end
    return v, nil
end

function FT.Flavor()
    return TA.flavor or "retail"
end

function FT.Family(flavor)
    flavor = flavor or FT.Flavor()
    if flavor == "mists" or flavor == "tbc" or flavor == "vanilla" then return "classic" end
    if flavor == "forever" then return "forever" end
    return "retail"
end

function FT.System(faction)
    local system = type(faction) == "table" and faction.system or nil
    if system == "renown" then return "renown" end
    if system == "friendship" then return "friendship" end
    return "standing"
end

function FT.RouteID(faction)
    local id = type(faction) == "table" and faction.factionID or nil
    if type(id) ~= "number" then return nil end
    return "midnight_rep_" .. tostring(id)
end

local function Invoke(path, arg)
    local fn
    if FT._fn then fn = FT._fn(path) end
    if type(fn) ~= "function" then
        local Caps = TA.Caps
        if Caps and Caps.Fn then fn = Caps.Fn(path) end
    end
    if type(fn) ~= "function" then return false, "missing" end
    return pcall(fn, arg)
end

local function Unavailable(unverified, system)
    return {
        current = nil,
        cap = nil,
        atMax = false,
        paragon = false,
        unverified = unverified and true or false,
        text = "n/a",
        system = system,
        secret = false,
    }
end

local function Hidden(unverified, system)
    local row = Unavailable(unverified, system)
    row.secret = true
    return row
end

local function ParagonID(faction)
    local para = faction.paragon
    if type(para) == "table" and type(para.factionID) == "number" then
        return para.factionID
    end
    return faction.factionID
end

--- nil when this faction is not paragon. A table when the bar should show
--- paragon progress (neutral, including when the numbers are missing).
local function ReadParagon(faction, unverified)
    local pid = ParagonID(faction)
    local okFlag, flag = Invoke("C_Reputation.IsFactionParagon", pid)
    if not okFlag then flag = nil end
    if Secret(flag) then return Hidden(unverified, "paragon") end
    if flag ~= true and pid ~= faction.factionID then
        local ok2, flag2 = Invoke("C_Reputation.IsFactionParagon", faction.factionID)
        if ok2 and Secret(flag2) then return Hidden(unverified, "paragon") end
        if ok2 and flag2 == true then
            flag = true
            pid = faction.factionID
        end
    end
    if flag ~= true then return nil end

    local ok, currentValue, threshold = Invoke("C_Reputation.GetFactionParagonInfo", pid)
    if not ok or Secret(currentValue) or Secret(threshold) then
        if Secret(currentValue) or Secret(threshold) then
            local row = Hidden(unverified, "paragon")
            row.paragon = true
            return row
        end
        local row = Unavailable(unverified, "paragon")
        row.paragon = true
        return row
    end
    local cur = type(currentValue) == "number" and currentValue or nil
    local cap = type(threshold) == "number" and threshold or nil
    local shown = cur
    if cur and cap and cap > 0 then shown = cur % cap end
    local text = "n/a"
    if shown and cap then text = string.format("%d/%d", shown, cap) end
    return {
        current = shown,
        cap = cap,
        atMax = false,
        paragon = true,
        unverified = unverified and true or false,
        text = text,
        system = "paragon",
        scale = "paragon",
        secret = false,
    }
end

local function ReadRenown(faction, unverified)
    local ok, data = Invoke("C_MajorFactions.GetMajorFactionData", faction.factionID)
    if not ok or Secret(data) or type(data) ~= "table" then
        if Secret(data) then return Hidden(unverified, "renown") end
        return Unavailable(unverified, "renown")
    end
    local level, badL = CleanNum(data.renownLevel)
    if badL == "secret" then return Hidden(unverified, "renown") end
    local earned, badE = CleanNum(data.renownReputationEarned)
    if badE == "secret" then return Hidden(unverified, "renown") end
    local apiMax, badM = CleanNum(data.maxLevel)
    if badM == "secret" then return Hidden(unverified, "renown") end

    local info = type(faction.renown) == "table" and faction.renown or {}
    local per, badP = CleanNum(info.repPerLevel)
    if badP == "secret" then return Hidden(unverified, "renown") end
    local maxLevel = CleanNum(info.maxLevel)
    if not maxLevel then maxLevel = apiMax end

    local current, cap, scale
    if per and per > 0 and maxLevel and level then
        current = (level - 1) * per + (earned or 0)
        cap = maxLevel * per
        scale = "rep"
    elseif level and maxLevel then
        current = level
        cap = maxLevel
        scale = "levels"
    end
    local atMax = (level and maxLevel and level >= maxLevel) and true or false
    local text = "n/a"
    if current and cap then text = string.format("%d/%d", current, cap) end

    local para = ReadParagon(faction, unverified)
    if para then
        para.system = "renown"
        return para
    end
    return {
        current = current,
        cap = cap,
        atMax = atMax,
        paragon = false,
        unverified = unverified and true or false,
        text = text,
        system = "renown",
        scale = scale,
        secret = false,
    }
end

local function ExaltedMin(faction)
    local rows = faction.standings
    if type(rows) ~= "table" then return nil end
    for _, row in ipairs(rows) do
        if type(row) == "table" and row.standing == "Exalted" then
            local n, bad = CleanNum(row.min)
            if bad == "secret" then return nil, "secret" end
            return n, nil
        end
    end
    return nil, nil
end

local function ReadStanding(faction, unverified)
    local ok, data = Invoke("C_Reputation.GetFactionDataByID", faction.factionID)
    if not ok or Secret(data) or type(data) ~= "table" then
        if Secret(data) then return Hidden(unverified, "standing") end
        return Unavailable(unverified, "standing")
    end
    local reaction, badR = CleanNum(data.reaction)
    if badR == "secret" then return Hidden(unverified, "standing") end
    local current, badC = CleanNum(data.currentStanding)
    if badC == "secret" then return Hidden(unverified, "standing") end
    local exalted, badX = ExaltedMin(faction)
    if badX == "secret" then return Hidden(unverified, "standing") end
    local cap = exalted
    if not cap then
        local nxt, badN = CleanNum(data.nextReactionThreshold)
        if badN == "secret" then return Hidden(unverified, "standing") end
        cap = nxt
    end
    local atMax = ((reaction and reaction >= 8) or (current and exalted and current >= exalted)) and true or false
    local text = "n/a"
    if current and cap then text = string.format("%d/%d", current, cap) end
    local para = ReadParagon(faction, unverified)
    if para then
        para.system = "standing"
        return para
    end
    return {
        current = current,
        cap = cap,
        atMax = atMax,
        paragon = false,
        unverified = unverified and true or false,
        text = text,
        system = "standing",
        scale = "rep",
        secret = false,
    }
end

local function ReadFriendship(faction, unverified)
    local ok, info = Invoke("C_GossipInfo.GetFriendshipReputation", faction.factionID)
    if not ok or Secret(info) or type(info) ~= "table" then
        if Secret(info) then return Hidden(unverified, "friendship") end
        return Unavailable(unverified, "friendship")
    end
    local standing, badS = CleanNum(info.standing)
    if badS == "secret" then return Hidden(unverified, "friendship") end
    local maxRep, badM = CleanNum(info.maxRep)
    if badM == "secret" then return Hidden(unverified, "friendship") end
    local _, badN = CleanNum(info.nextThreshold)
    if badN == "secret" then return Hidden(unverified, "friendship") end
    local atMax = false
    if standing and maxRep and standing >= maxRep then atMax = true end
    if standing and info.nextThreshold == nil then atMax = true end
    local text = "n/a"
    if standing and maxRep then text = string.format("%d/%d", standing, maxRep) end
    return {
        current = standing,
        cap = maxRep,
        atMax = atMax,
        paragon = false,
        unverified = unverified and true or false,
        text = text,
        system = "friendship",
        scale = "rep",
        secret = false,
    }
end

--- Classic standings. barValue/barMax are the numbers. The standing name
--- from the client is not shown and is not colored.
local function ReadClassic(faction)
    local ok, _, _, standingID, barMin, barMax, barValue =
        Invoke("GetFactionInfoByID", faction.factionID)
    if not ok then return Unavailable(false, "standing") end
    if Secret(standingID) or Secret(barMin) or Secret(barMax) or Secret(barValue) then
        return Hidden(false, "standing")
    end
    local standing = type(standingID) == "number" and standingID or nil
    local lo = type(barMin) == "number" and barMin or nil
    local hi = type(barMax) == "number" and barMax or nil
    local value = type(barValue) == "number" and barValue or nil
    local span = (lo and hi) and (hi - lo) or nil
    local into = (value and lo and span and span > 0) and (value - lo) or nil
    local text = "n/a"
    if value and hi then text = string.format("%d/%d", value, hi) end
    return {
        current = into or value,
        cap = (span and span > 0) and span or hi,
        atMax = (standing and standing >= 8) and true or false,
        paragon = false,
        unverified = false,
        text = text,
        system = "standing",
        scale = "rep",
        secret = false,
    }
end

function FT.Read(faction, flavor)
    flavor = flavor or FT.Flavor()
    local family = FT.Family(flavor)
    local unverified = family == "forever"
    if type(faction) ~= "table" or type(faction.factionID) ~= "number" then
        return Unavailable(unverified, nil)
    end
    if family == "classic" then return ReadClassic(faction) end
    local system = FT.System(faction)
    local read
    if system == "renown" then
        read = ReadRenown(faction, unverified)
    elseif system == "friendship" then
        read = ReadFriendship(faction, unverified)
    else
        read = ReadStanding(faction, unverified)
    end
    if unverified then read.unverified = true end
    return read
end

function FT.FillColor(read, active)
    if type(read) == "table" and read.paragon then return "neutral" end
    if type(read) == "table" and read.atMax then return "good" end
    if active then
        local L = TA.Layout
        if L and L.C_HEADER then return L.C_HEADER end
        return { 1.00, 0.82, 0.00 }
    end
    return "neutral"
end

function FT.QuestDone(questID)
    if type(questID) ~= "number" then return false end
    local fn
    if FT._fn then fn = FT._fn("C_QuestLog.IsQuestFlaggedCompleted") end
    if type(fn) ~= "function" then
        local Caps = TA.Caps
        if Caps and Caps.Fn then fn = Caps.Fn("C_QuestLog.IsQuestFlaggedCompleted") end
    end
    if type(fn) ~= "function" and type(C_QuestLog) == "table" then
        fn = C_QuestLog.IsQuestFlaggedCompleted
    end
    if type(fn) ~= "function" then return false end
    local ok, res = pcall(fn, questID)
    if not ok or Secret(res) then return false end
    return res == true
end

function FT.QuestsLeft(faction, read, doneFn)
    local out = { count = nil, covered = 0, gap = nil, short = false }
    if type(read) ~= "table" then return out end
    if read.secret then return out end
    if read.paragon or read.atMax then
        out.count = 0
        out.gap = 0
        return out
    end
    if read.scale ~= "rep" or type(read.current) ~= "number" or type(read.cap) ~= "number" then
        out.note = "Per-level renown is not in the data, so quests left are not estimated."
        return out
    end
    local gap = read.cap - read.current
    out.gap = gap
    if gap <= 0 then
        out.count = 0
        return out
    end
    local quests = type(faction) == "table" and faction.earn and faction.earn.quests or nil
    if type(quests) ~= "table" then
        out.count = 0
        out.short = true
        return out
    end
    if not doneFn then doneFn = FT.QuestDone end
    local covered, count = 0, 0
    for _, quest in ipairs(quests) do
        if type(quest) == "table" and quest.frequency == "once" and covered < gap then
            local done = false
            if quest.questID and doneFn then done = doneFn(quest.questID) and true or false end
            if not done then
                if Secret(quest.amount) then
                    out.note = "A rep amount is hidden, so quests left are not estimated."
                    out.count = nil
                    return out
                end
                local amt = type(quest.amount) == "number" and quest.amount or 0
                count = count + 1
                covered = covered + amt
            end
        end
    end
    out.count = count
    out.covered = covered
    out.short = covered < gap
    return out
end

function FT.LeftLine(read, left)
    if type(read) == "table" and read.paragon then return "Paragon." end
    if type(read) == "table" and read.atMax then return "At max." end
    if type(left) ~= "table" or left.count == nil then
        return left and left.note or nil
    end
    if left.short then
        return string.format("Listed one-time quests cover %d of %d.", left.covered or 0, left.gap or 0)
    end
    if left.count == 1 then return "1 quest left." end
    return string.format("%d quests left.", left.count)
end

function FT.IsActive(faction)
    local QT = TA.GetModule and TA:GetModule("QuestTracker")
    local route = FT.RouteID(faction)
    return QT and route and QT.guideID == route or false
end

function FT.Run(faction)
    local QT = TA.GetModule and TA:GetModule("QuestTracker")
    if not QT or type(QT.SetGuide) ~= "function" then return false end
    local route = FT.RouteID(faction)
    if not route then return false end
    QT:SetGuide(route)
    return true
end

--- Factions currently shown in the reputation list. Nil when the count
--- cannot be read. An empty table means the displayed list had no faction
--- rows. Headers are not factions.
--- GetFactionInfo's index, and C_Reputation.GetFactionDataByIndex's sort
--- index, omit factions hidden by a collapsed parent. ExpandAllFactionHeaders
--- opens those headers, including nested ones that were not visible to
--- snapshot, and CollapseFactionHeader has no success return. This walk
--- does not call either. list.collapsed is true when a displayed header
--- is collapsed. list.unreadable is true when a row, its header flag, or
--- its name cannot be read. list.capped is true when the client count was
--- above 200 and the rest was not read. None of these open or close a header.
local STANDING_INFO = {
    [1] = { name = "Hated",      nextName = "Hostile",    color = { 0.80, 0.25, 0.25 } },
    [2] = { name = "Hostile",    nextName = "Unfriendly", color = { 0.85, 0.32, 0.26 } },
    [3] = { name = "Unfriendly", nextName = "Neutral",    color = { 0.86, 0.52, 0.24 } },
    [4] = { name = "Neutral",    nextName = "Friendly",   color = { 0.85, 0.70, 0.30 } },
    [5] = { name = "Friendly",   nextName = "Honored",    color = { 0.27, 0.78, 0.42 } },
    [6] = { name = "Honored",    nextName = "Revered",    color = { 0.18, 0.76, 0.62 } },
    [7] = { name = "Revered",    nextName = "Exalted",    color = { 0.25, 0.78, 0.92 } },
    [8] = { name = "Exalted",    nextName = nil,          color = { 0.42, 0.92, 0.94 } },
}

local function FormatComma(n)
    if type(n) ~= "number" then return tostring(n or "") end
    local s = tostring(math.floor(n + 0.5))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

function FT.WalkClientFactions()
    local C = TA.Compat
    if not (C and type(C.GetNumFactions) == "function" and type(C.GetFactionDataByIndex) == "function") then
        return nil
    end

    local capped = false
    local function count()
        local ok, n = pcall(C.GetNumFactions)
        if not ok or Secret(n) or type(n) ~= "number" then return nil end
        if n > 200 then
            capped = true
            return 200
        end
        return n
    end

    local function rowAt(i)
        local ok, row = pcall(C.GetFactionDataByIndex, i)
        if not ok or type(row) ~= "table" then return nil end
        return row
    end

    -- Nil means the name cannot be shown. Secret and non-strings are
    -- rejected before any comparison. A blank check that throws is the
    -- same refusal.
    local function plainName(name)
        if Secret(name) then return nil end
        if type(name) ~= "string" then return nil end
        local ok, blank = pcall(function() return name == "" end)
        if not ok or blank then return nil end
        return name
    end

    local n = count()
    if not n then return nil end

    local list = {}
    local collapsed, unreadable = false, false
    local currentGroup = nil
    for i = 1, n do
        local row = rowAt(i)
        if not row then
            unreadable = true
        elseif Secret(row.isHeader) or Secret(row.isCollapsed) then
            unreadable = true
        elseif row.isHeader == true then
            if row.isCollapsed == true then collapsed = true end
            local gname = plainName(row.name)
            if gname then currentGroup = gname end
        else
            local name = plainName(row.name)
            if name then
                row.name = name
                row.group = currentGroup
                row.observed = true
                list[#list + 1] = row
            else
                unreadable = true
            end
        end
    end
    list.collapsed = collapsed
    list.unreadable = unreadable
    list.capped = capped
    return list
end

local function ReadObserved(row)
    local value, badV = CleanNum(row.currentStanding)
    local hi, badH = CleanNum(row.nextReactionThreshold)
    local lo = CleanNum(row.currentReactionThreshold)
    local reaction = CleanNum(row.reaction)
    if badV == "secret" or badH == "secret" then
        return Hidden(true, "standing")
    end
    local text = "n/a"
    if value and hi then text = string.format("%d/%d", value, hi) end
    local span = (type(lo) == "number" and type(hi) == "number") and (hi - lo) or nil
    local into = value
    if value and type(lo) == "number" and span and span > 0 then into = value - lo end
    local cap = (span and span > 0) and span or hi
    local atMax = (reaction and reaction >= 8) and true or false
    local st = reaction and STANDING_INFO[reaction] or nil

    local displayText = text
    local barText = nil
    local remaining = nil
    if atMax then
        displayText = "Max"
        barText = "Exalted"
        if not cap or cap <= 0 or not into or into <= 0 then
            into = 1
            cap = 1
        end
    elseif type(into) == "number" and type(cap) == "number" and cap > 0 then
        local pct = math.floor(math.min(math.max(into / cap, 0), 1) * 100 + 0.5)
        displayText = string.format("%s / %s", FormatComma(into), FormatComma(cap))
        barText = string.format("%d%%", pct)
        if cap > into then remaining = cap - into end
    end

    return {
        current = into,
        cap = cap,
        atMax = atMax,
        paragon = false,
        unverified = true,
        text = text,
        displayText = displayText,
        barText = barText,
        standingName = st and st.name or nil,
        standingColor = st and st.color or nil,
        nextStanding = st and st.nextName or nil,
        remaining = remaining,
        system = "standing",
        scale = "rep",
        secret = false,
    }
end

local function SortedFactions()
    local bag = TA.Reputations and TA.Reputations.midnight
    if type(bag) ~= "table" then return nil end
    local list = {}
    for _, faction in pairs(bag) do
        if type(faction) == "table" then list[#list + 1] = faction end
    end
    table.sort(list, function(a, b)
        return tostring(a.name or "") < tostring(b.name or "")
    end)
    return list
end

-- Forever notable faction reward helpers (pure data lookups; nil-safe when
-- Data/Forever/FactionRewards.lua is not loaded).
local NEXT_REWARD_TIER = {
    Hated      = "Friendly",
    Hostile    = "Friendly",
    Unfriendly = "Friendly",
    Neutral    = "Friendly",
    Friendly   = "Honored",
    Honored    = "Revered",
    Revered    = "Exalted",
}

function FT.LookupForeverFaction(name)
    local data = TA.Data and TA.Data.ForeverFactionRewards
    if type(data) ~= "table" or type(data.factions) ~= "table" then return nil end
    if type(name) ~= "string" or name == "" then return nil end
    local needle = name:lower()
    for _, entry in ipairs(data.factions) do
        if type(entry) == "table" and type(entry.name) == "string" and entry.name:lower() == needle then
            return entry
        end
    end
    return nil
end

function FT.NextRewardTier(entry, standingName)
    if type(entry) ~= "table" or type(entry.tiers) ~= "table" then return nil end
    if standingName == "Exalted" then
        return { tier = "Exalted", reward = entry.tiers.Exalted, maxed = true }
    end
    local nextTier = (type(standingName) == "string" and NEXT_REWARD_TIER[standingName]) or "Friendly"
    local reward = entry.tiers[nextTier]
    if not reward then return nil end
    return { tier = nextTier, reward = reward, maxed = false }
end

function FT.FilterForeverFactions(playerSide)
    local data = TA.Data and TA.Data.ForeverFactionRewards
    if type(data) ~= "table" or type(data.factions) ~= "table" then return {} end
    local side = (type(playerSide) == "string" and playerSide ~= "") and playerSide or nil
    local out = {}
    for _, entry in ipairs(data.factions) do
        if type(entry) == "table" then
            if not side or entry.side == "Both" or entry.side == side then
                out[#out + 1] = entry
            end
        end
    end
    return out
end

local function PlayerSide()
    if type(_G.UnitFactionGroup) == "function" then
        local ok, side = pcall(_G.UnitFactionGroup, "player")
        if ok and type(side) == "string" and (side == "Horde" or side == "Alliance") then
            return side
        end
    end
    return nil
end

local function RenderForeverRewards(content, y, L, observedByName)
    local data = TA.Data and TA.Data.ForeverFactionRewards
    if type(data) ~= "table" or type(data.factions) ~= "table" then return y end
    local side = PlayerSide()
    local filtered = FT.FilterForeverFactions(side)
    if #filtered == 0 then return y end
    if L.Divider then y = L:Divider(content, y) end
    local sub = side
        and ("Key Forever PvP & PvE unlocks (" .. side .. " + Neutral) · Hover for all tiers")
        or "Key Forever PvP & PvE unlocks · Hover for all tiers"
    y = L:SectionHeader(content, y, "Forever Faction Rewards", sub)
    local tierOrder = (data.meta and data.meta.tierOrder) or { "Friendly", "Honored", "Revered", "Exalted" }
    for _, entry in ipairs(filtered) do
        local obs = observedByName and observedByName[entry.name:lower()] or nil
        local standing = obs and obs.standingName or nil
        local nxt = FT.NextRewardTier(entry, standing)
        local badge, status, note
        if standing and nxt and nxt.maxed then
            badge = "Exalted"
            status = "neutral"
            note = "Unlocked: " .. tostring(nxt.reward or "")
        elseif standing and nxt then
            badge = standing .. " -> " .. nxt.tier
            status = "warn"
            note = "Next (" .. nxt.tier .. "): " .. tostring(nxt.reward or "")
        else
            badge = entry.category or "Faction"
            status = "neutral"
            note = (entry.activity or "") .. (entry.tiers and entry.tiers.Friendly and (" · Friendly: " .. entry.tiers.Friendly) or "")
        end
        local tip = {}
        if entry.activity then tip[#tip + 1] = "Source: " .. entry.activity end
        if entry.quartermaster then tip[#tip + 1] = "Quartermaster: " .. entry.quartermaster end
        for _, t in ipairs(tierOrder) do
            if entry.tiers and entry.tiers[t] then
                tip[#tip + 1] = t .. ": " .. entry.tiers[t]
            end
        end
        if L.DataRow then
            y = L:DataRow(content, y, {
                label = entry.name,
                value = badge,
                note = note,
                status = status,
                tooltip = tip,
            })
        else
            y = L:Paragraph(content, y, entry.name .. " (" .. badge .. ") — " .. note)
        end
    end
    return y
end

function FT:Render(content, side)
    local L = TA.Layout
    if not L then return end

    if side then
        local FC = TA.GetModule and TA:GetModule("ForeverCharacter")
        if FC and FC.RenderSidebarPublic then
            pcall(FC.RenderSidebarPublic, FC, side)
        elseif L.CharacterSidebar then
            pcall(L.CharacterSidebar, L, side)
        end
    end

    local y = -8
    local list = SortedFactions()
    local observed = false
    local fl = FT.Flavor()
    if FT.Family() == "forever" or ((fl == "tbc" or fl == "vanilla" or fl == "mists") and not list) then
        local walked = FT.WalkClientFactions()
        if type(walked) == "table" then
            list = walked
            observed = true
        end
    end

    -- Pre-read observed Forever/Classic factions so the header can summarize closest progress
    local preRead = {}
    local subtitle = nil
    if observed and type(list) == "table" and #list > 0 then
        local closestName, closestRem, closestNext
        for i, faction in ipairs(list) do
            local r = ReadObserved(faction)
            preRead[i] = r
            if r.remaining and r.remaining > 0 and (not closestRem or r.remaining < closestRem) then
                closestRem = r.remaining
                closestName = faction.name
                closestNext = r.nextStanding
            end
        end
        if closestName and closestRem then
            local target = closestNext and (" to " .. closestNext) or " to next standing"
            subtitle = string.format("%d tracked · Closest: %s (%s%s)",
                #list, tostring(closestName), FormatComma(closestRem), target)
        else
            subtitle = string.format("%d tracked", #list)
        end
    elseif (not observed) and type(list) == "table" and #list > 0 then
        subtitle = string.format("%d tracked", #list)
    end

    y = L:SectionHeader(content, y, "Reputation", subtitle)
    if not list then
        local missing = FT.Family() == "forever"
            and "This client did not return a faction list."
            or  "No reputation routes on this client."
        y = L:Paragraph(content, y, missing)
        L:Finish(content, y)
        return
    end
    if observed and #list == 0 then
        if list.collapsed then
            y = L:Paragraph(content, y,
                "Faction headers are collapsed, so their factions were not read. "
                .. "The reputation window was not changed.")
        end
        if list.unreadable then
            y = L:Paragraph(content, y,
                "The faction list could not be read. The reputation window was not changed.")
        end
        if list.capped then
            y = L:Paragraph(content, y,
                "The faction list was longer than 200 rows. No faction was in the rows "
                .. "that were read, and the rest was not read.")
        end
        if not list.collapsed and not list.unreadable and not list.capped then
            y = L:Paragraph(content, y, "The client returned an empty faction list.")
        end
        L:Finish(content, y)
        return
    end

    local lastGroup = nil
    local observedByName = {}
    for i, faction in ipairs(list) do
        if observed and faction.group and faction.group ~= lastGroup then
            lastGroup = faction.group
            if i > 1 and L.Spacer then y = L:Spacer(y, 6) end
            y = L:SectionHeader(content, y, faction.group)
        end
        local read = observed and (preRead[i] or ReadObserved(faction)) or FT.Read(faction)
        local active = (not observed) and FT.IsActive(faction)
        local left = observed and nil or FT.QuestsLeft(faction, read)

        local tipLines
        if observed then
            if type(faction.name) == "string" and faction.name ~= "" then
                observedByName[faction.name:lower()] = read
            end
            tipLines = {}
            if read.standingName then
                tipLines[#tipLines + 1] = "Standing: " .. read.standingName
            end
            if read.displayText then
                tipLines[#tipLines + 1] = "In current tier: " .. read.displayText
            end
            if read.remaining and read.nextStanding then
                tipLines[#tipLines + 1] = string.format("%s rep to %s", FormatComma(read.remaining), read.nextStanding)
            end
            local rew = FT.LookupForeverFaction(faction.name)
            if rew then
                if rew.quartermaster then
                    tipLines[#tipLines + 1] = "Quartermaster: " .. rew.quartermaster
                end
                local nxt = FT.NextRewardTier(rew, read.standingName)
                if nxt then
                    if nxt.maxed then
                        tipLines[#tipLines + 1] = "Exalted unlocked: " .. tostring(nxt.reward or "")
                    else
                        tipLines[#tipLines + 1] = "Next unlock (" .. nxt.tier .. "): " .. tostring(nxt.reward or "")
                    end
                end
            end
        end

        local isRetailCurated = (not observed) and FT.Family() == "retail"
        local line = (not observed) and FT.LeftLine(read, left) or nil
        local curatedBadge, curatedBadgeColor, curatedBarText, curatedDisplay
        local fillColor = (observed and read.standingColor) or FT.FillColor(read, active)

        if not observed then
            if type(read.current) == "number" and type(read.cap) == "number" and read.cap > 0 then
                local pct = math.floor((math.min(math.max(read.current, 0), read.cap) / read.cap) * 100 + 0.5)
                curatedBarText = tostring(pct) .. "%"
                curatedDisplay = FormatComma(read.current) .. " / " .. FormatComma(read.cap)
            else
                curatedDisplay = read.text
            end
            if isRetailCurated then
                if read.paragon then
                    curatedBadge = "Paragon"
                    curatedBadgeColor = { 0.72, 0.56, 0.96 }
                elseif read.atMax then
                    curatedBadge = "Max"
                    curatedBadgeColor = { 0.27, 0.78, 0.42 }
                elseif read.system == "renown" then
                    if read.scale == "levels" and type(read.current) == "number" then
                        curatedBadge = "Renown " .. tostring(math.floor(read.current))
                    else
                        curatedBadge = "Renown"
                    end
                    curatedBadgeColor = { 0.25, 0.78, 0.92 }
                elseif read.system == "friendship" then
                    curatedBadge = "Friend"
                    curatedBadgeColor = { 0.27, 0.78, 0.42 }
                elseif read.text == "n/a" then
                    curatedBadge = "Locked"
                    curatedBadgeColor = { 0.55, 0.52, 0.48 }
                end
                if fillColor == "neutral" then
                    if read.paragon then
                        fillColor = { 0.62, 0.46, 0.90 }
                    elseif read.text == "n/a" then
                        fillColor = { 0.36, 0.38, 0.42 }
                    else
                        fillColor = { 0.25, 0.72, 0.88 }
                    end
                end
                tipLines = {}
                if curatedBadge then
                    tipLines[#tipLines + 1] = "Status: " .. curatedBadge
                end
                if curatedDisplay then
                    tipLines[#tipLines + 1] = "Progress: " .. curatedDisplay
                end
                if line then
                    tipLines[#tipLines + 1] = line
                end
            end
        end

        y = L:StatBar(content, y, {
            label = faction.name or "Faction",
            labelWidth = observed and 126 or (isRetailCurated and 140 or nil),
            value = read.current,
            scale = read.cap,
            barHeight = (observed or isRetailCurated) and 16 or nil,
            rowGap = (observed or isRetailCurated) and 4 or nil,
            color = fillColor,
            badge = observed and read.standingName or curatedBadge,
            badgeColor = curatedBadgeColor,
            barText = observed and read.barText or (isRetailCurated and curatedBarText or nil),
            text = read.text,
            displayText = observed and read.displayText or (isRetailCurated and curatedDisplay or nil),
            valueWidth = (observed or isRetailCurated) and 104 or nil,
            status = "neutral",
            tooltip = tipLines,
        })
        local showInlineLine = line ~= nil
        if isRetailCurated and line then
            -- Paragon / Max are shown as crisp badges; missing-data notes live in the tooltip.
            if read.paragon or read.atMax or (left and left.count == nil) then
                showInlineLine = false
            end
        end
        if showInlineLine then y = L:Paragraph(content, y, line) end
        if not observed then
            local showRunBtn = true
            if isRetailCurated then
                local route = FT.RouteID(faction)
                local g = route and TA.Guides and TA.Guides[route]
                showRunBtn = (type(g) == "table" and type(g.steps) == "table" and #g.steps > 0)
            end
            if showRunBtn then
                local captured = faction
                y = L:ButtonRow(content, y, {
                    { label = "Run this faction", onClick = function() FT.Run(captured) end },
                })
            end
        end
    end
    if observed and list.collapsed then
        y = L:Paragraph(content, y,
            "Collapsed faction headers were left closed, so factions under them are not listed.")
    end
    if observed and list.unreadable then
        y = L:Paragraph(content, y,
            "A faction row could not be read and was skipped. The reputation window was not changed.")
    end
    if observed and list.capped then
        y = L:Paragraph(content, y,
            "The faction list was longer than 200 rows. Only the first 200 were read.")
    end
    if observed and FT.Family() == "forever" then
        y = RenderForeverRewards(content, y, L, observedByName)
    end
    if observed and L.ButtonRow and L.OpenTab then
        local btns = {}
        if TA:GetModule("ForeverNow") then
            btns[#btns + 1] = { label = "Open Now", onClick = function() L:OpenTab("now") end }
        end
        if TA.IsDevMode and TA:IsDevMode() and TA:GetModule("DataHarvester") and TA.IsForever then
            btns[#btns + 1] = { label = "Open Harvest", onClick = function() L:OpenTab("harvest") end }
        end
        if #btns > 0 then
            if L.Divider then y = L:Divider(content, y) end
            y = L:ButtonRow(content, y, btns, { label = "Next steps:" })
        end
    end
    L:Finish(content, y)
end

FT.Events = { "UPDATE_FACTION" }

function FT:OnEvent(event)
    if event == "UPDATE_FACTION" and TA.QueueUIRefresh then
        TA:QueueUIRefresh(event)
    end
end
