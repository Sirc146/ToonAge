-- ToonAge/Modules/Progression/WorldQuests.lua
-- World quest scanner and filter for the Weekly tab sidebar.
-- Surfaces active WQs filtered by reward type, sorted by value.
--
-- Uses C_TaskQuest.GetQuestsOnMap (preferred, 11.0.5+) with fallback to
-- C_TaskQuest.GetQuestsForPlayerByMapID (deprecated but present on 12.0.x).

local TA = ToonAge
local U  = TA.Utils

local WQ = {}
TA:RegisterModule("WorldQuests", WQ)

-- ── Constants ─────────────────────────────────────────────────────────────────
local FILTER = {
    ALL   = "all",
    GEAR  = "gear",
    GOLD  = "gold",
    REP   = "rep",
    MATS  = "mats",
}

local COL_GOLD  = "|cFFFFD100"
local COL_GREEN = "|cFF4AFF7A"
local COL_GREY  = "|cFF888780"
local COL_BLUE  = "|cFF0070DD"
local CLOSE     = "|r"

-- ── API detection ─────────────────────────────────────────────────────────────
local function GetQuestsOnMap(mapID)
    if C_TaskQuest and C_TaskQuest.GetQuestsOnMap then
        local ok, result = pcall(C_TaskQuest.GetQuestsOnMap, mapID)
        if ok and result then return result end
    end
    -- Fallback to deprecated API
    if C_TaskQuest and C_TaskQuest.GetQuestsForPlayerByMapID then
        local ok, result = pcall(C_TaskQuest.GetQuestsForPlayerByMapID, mapID)
        if ok and result then return result end
    end
    return nil
end

-- ── Reward detection ──────────────────────────────────────────────────────────
-- Returns: { type = "gear"|"gold"|"rep"|"mats"|"other", value, text, types = { gear=true, ... } }
-- `type` is the headline reward shown on the row; `types` is every reward kind the
-- quest pays, so a quest with gold AND reputation appears under both filters.
local function ClassifyReward(questID)
    local out = { type = "other", value = 0, text = "", types = {} }
    if not questID then return out end

    -- Ask the client to load reward data; rows fill in on the next refresh.
    if C_TaskQuest and C_TaskQuest.RequestPreloadRewardData then
        pcall(C_TaskQuest.RequestPreloadRewardData, questID)
    end

    -- Gold
    local money = 0
    if GetQuestLogRewardMoney then
        local ok, val = pcall(GetQuestLogRewardMoney, questID)
        if ok and val then money = val end
    end

    -- Items: gear (equippable) and profession materials (item class 7, Tradeskill)
    local gearIlvl, gearName, matsName, matsCount = 0, nil, nil, 0
    local numItems = 0
    if GetNumQuestLogRewards then
        local ok, n = pcall(GetNumQuestLogRewards, questID)
        if ok and n then numItems = n end
    end
    for i = 1, numItems do
        if GetQuestLogRewardInfo then
            local ok, name, _, count, _, _, itemID = pcall(GetQuestLogRewardInfo, i, questID)
            if ok and itemID then
                local equipLoc, classID
                if C_Item and C_Item.GetItemInfoInstant then
                    local _, _, _, eLoc, _, cID = C_Item.GetItemInfoInstant(itemID)
                    equipLoc, classID = eLoc, cID
                elseif GetItemInfoInstant then
                    local _, _, _, eLoc, _, cID = GetItemInfoInstant(itemID)
                    equipLoc, classID = eLoc, cID
                end
                if equipLoc and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE" then
                    local ilvl = 0
                    if C_Item and C_Item.GetDetailedItemLevelInfo then
                        local okL, lv = pcall(C_Item.GetDetailedItemLevelInfo, itemID)
                        if okL and lv then ilvl = lv end
                    end
                    if ilvl >= gearIlvl then gearIlvl, gearName = ilvl, name or "Gear" end
                elseif classID == 7 then
                    matsName, matsCount = name or "Materials", matsCount + (count or 1)
                end
            end
        end
    end

    -- Reputation (Major Factions / renown), then any other currency
    local repText
    if C_QuestLog and C_QuestLog.GetQuestLogMajorFactionReputationRewards then
        local ok, reps = pcall(C_QuestLog.GetQuestLogMajorFactionReputationRewards, questID)
        if ok and type(reps) == "table" and #reps > 0 then
            local r = reps[1]
            local factionName
            if r.factionID and C_MajorFactions and C_MajorFactions.GetMajorFactionData then
                local okF, data = pcall(C_MajorFactions.GetMajorFactionData, r.factionID)
                factionName = okF and data and data.name
            end
            repText = (r.rewardAmount and (r.rewardAmount .. " ") or "") .. (factionName or "Reputation")
        end
    end
    local currText
    local currFn = (C_QuestInfoSystem and C_QuestInfoSystem.GetQuestRewardCurrencies)
        or (C_QuestLog and C_QuestLog.GetQuestRewardCurrencies)
    if type(currFn) == "function" then
        local ok, currencies = pcall(currFn, questID)
        if ok and type(currencies) == "table" and #currencies > 0 then
            local first = currencies[1]
            currText = (first.totalRewardAmount and (first.totalRewardAmount .. " ") or "") .. (first.name or "Currency")
        end
    end

    if gearName then out.types.gear = true end
    if money >= 10000 then out.types.gold = true end
    if repText then out.types.rep = true end
    if matsName then out.types.mats = true end

    -- Headline: gear > rep > gold > mats > other currency
    if gearName then
        out.type, out.value, out.text = "gear", gearIlvl, gearName .. (gearIlvl > 0 and (" (" .. gearIlvl .. ")") or "")
    elseif repText then
        out.type, out.value, out.text = "rep", 1, repText
    elseif money >= 10000 then
        local goldAmt = math.floor(money / 10000)
        out.type, out.value, out.text = "gold", goldAmt, goldAmt .. "g"
    elseif matsName then
        out.type, out.value, out.text = "mats", matsCount, matsName
    elseif currText then
        out.type, out.value, out.text = "other", 0, currText
    end
    return out
end

-- ── Public API ────────────────────────────────────────────────────────────────

--- Scan world quests on the current map (or specified map).
--- Returns sorted array of { questID, title, x, y, timeLeft, reward, tagType }
--- @param mapID number|nil — defaults to player's current map
--- @param filter string|nil — "all", "gear", "gold", "rep", "mats"
--- @return table[] quests
function WQ:GetFilteredQuests(mapID, filter)
    mapID = mapID or (C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
    if not mapID then return {} end

    filter = filter or FILTER.ALL

    local raw = GetQuestsOnMap(mapID)
    if not raw or #raw == 0 then return {} end

    local results = {}
    for _, poi in ipairs(raw) do
        local qid = poi.questID
        if qid and not poi.inProgress then
            -- Get title
            local title = ""
            if C_TaskQuest and C_TaskQuest.GetQuestInfoByQuestID then
                local ok, t = pcall(C_TaskQuest.GetQuestInfoByQuestID, qid)
                if ok and t then title = t end
            elseif C_QuestLog and C_QuestLog.GetTitleForQuestID then
                local ok, t = pcall(C_QuestLog.GetTitleForQuestID, qid)
                if ok and t then title = t end
            end

            -- Get time remaining
            local timeLeft = 0
            if C_TaskQuest and C_TaskQuest.GetQuestTimeLeftMinutes then
                local ok, mins = pcall(C_TaskQuest.GetQuestTimeLeftMinutes, qid)
                if ok and mins then timeLeft = mins end
            end

            -- Classify reward
            local reward = ClassifyReward(qid)

            -- Apply filter
            local passFilter = (filter == FILTER.ALL)
                            or (reward.types and reward.types[filter])
                            or (filter == reward.type)
            if passFilter then
                table.insert(results, {
                    questID  = qid,
                    title    = title ~= "" and title or ("World Quest #" .. qid),
                    x        = poi.x or 0,
                    y        = poi.y or 0,
                    timeLeft = timeLeft,
                    reward   = reward,
                    tagType  = poi.questTagType,
                    mapID    = poi.mapID or mapID,
                })
            end
        end
    end

    -- Sort by value descending (best rewards first)
    table.sort(results, function(a, b)
        return (a.reward.value or 0) > (b.reward.value or 0)
    end)

    return results
end

--- Get a count summary per reward type for the current zone.
function WQ:GetZoneSummary(mapID)
    local summary = { gear = 0, gold = 0, rep = 0, mats = 0, other = 0, total = 0 }
    mapID = mapID or (C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
    if not mapID then return summary end

    local raw = GetQuestsOnMap(mapID)
    if not raw then return summary end

    for _, poi in ipairs(raw) do
        if poi.questID and not poi.inProgress then
            local reward = ClassifyReward(poi.questID)
            for kind in pairs(reward.types) do
                summary[kind] = (summary[kind] or 0) + 1
            end
            if not next(reward.types) then summary.other = summary.other + 1 end
            summary.total = summary.total + 1
        end
    end
    return summary
end

local _wqPool = { header = {}, btn = {}, row = {}, empty = {}, more = {} }
WQ._sideWidgets = WQ._sideWidgets or {}

local function ReleaseWQWidgets()
    for i = #WQ._sideWidgets, 1, -1 do
        local f = WQ._sideWidgets[i]
        WQ._sideWidgets[i] = nil
        if f and not f._laKind then
            if f.Hide then f:Hide() end
            if f.ClearAllPoints then f:ClearAllPoints() end
            if f._wqPool then f._wqPool[#f._wqPool + 1] = f end
        end
    end
end

local function AcquireWQ(kind, parent, creator)
    local L = TA.Layout
    if L and L.Acquire then
        return L:Acquire("wq_" .. kind, parent, function() return creator(parent) end)
    end
    local list = _wqPool[kind]
    if not list then list = {}; _wqPool[kind] = list end
    local f = table.remove(list)
    if f then
        f:SetParent(parent)
        f:ClearAllPoints()
        f:Show()
    else
        f = creator(parent)
        f._wqPool = list
        f._laKind = "wq_" .. kind
    end
    WQ._sideWidgets[#WQ._sideWidgets + 1] = f
    return f
end

-- ── Render (called from Weekly tab's sidebar) ─────────────────────────────────
function WQ:RenderSidebar(sidebar, filter)
    if not sidebar then return end
    ReleaseWQWidgets()
    filter = filter or (TA.charDB and TA.charDB.wqFilter) or FILTER.ALL

    local y = -10
    local w = sidebar:GetWidth() - 16
    if not w or w <= 40 then w = 186 end

    local summary = self:GetZoneSummary()
    local hdrBox = AcquireWQ("header", sidebar, function(p)
        local box = CreateFrame("Frame", nil, p)
        local hdr = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        hdr:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
        hdr:SetText(COL_GOLD .. "WORLD QUESTS" .. CLOSE)
        hdr:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
        box._hdr = hdr
        local sumText = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        sumText:SetFont(STANDARD_TEXT_FONT, 9, "")
        sumText:SetPoint("TOPLEFT", box, "TOPLEFT", 0, -16)
        box._sum = sumText
        return box
    end)
    hdrBox:SetSize(w, 30)
    hdrBox:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 8, y)
    hdrBox._sum:SetText(COL_GREY .. summary.total .. " available" .. CLOSE)
    y = y - 30

    -- Filter buttons (pooled; click to filter; choice is remembered per character)
    local filters = {
        { id = FILTER.ALL,  label = "All",  count = summary.total },
        { id = FILTER.GEAR, label = "Gear", count = summary.gear },
        { id = FILTER.GOLD, label = "Gold", count = summary.gold },
        { id = FILTER.REP,  label = "Rep",  count = summary.rep },
        { id = FILTER.MATS, label = "Mats", count = summary.mats },
    }
    local gap = 3
    local bw = math.floor((w - gap * (#filters - 1)) / #filters)
    local bx = 8
    for _, filt in ipairs(filters) do
        local btn = AcquireWQ("btn", sidebar, function(p)
            local b = CreateFrame("Button", nil, p, "BackdropTemplate")
            b:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Buttons\\WHITE8X8", edgeSize=1})
            local lbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            lbl:SetFont(STANDARD_TEXT_FONT, 8, "")
            lbl:SetAllPoints(b)
            lbl:SetJustifyH("CENTER")
            b._lbl = lbl
            return b
        end)
        btn:SetSize(bw, 18)
        btn:SetPoint("TOPLEFT", sidebar, "TOPLEFT", bx, y)
        local active = (filt.id == filter)
        if active then
            btn:SetBackdropColor(0.55, 0.40, 0.08, 0.8)
            btn:SetBackdropBorderColor(1, 0.82, 0, 0.9)
        else
            btn:SetBackdropColor(0.06, 0.06, 0.06, 1)
            btn:SetBackdropBorderColor(0.25, 0.25, 0.25, 0.6)
        end
        local lbl = btn._lbl
        lbl:SetText(filt.label)
        if not active and (filt.count or 0) == 0 and filt.id ~= FILTER.ALL then
            lbl:SetTextColor(0.45, 0.45, 0.45, 1)
        else
            lbl:SetTextColor(1, 0.82, 0, 1)
        end
        btn:SetScript("OnClick", function()
            if TA.charDB then TA.charDB.wqFilter = filt.id end
            if TA.UI and TA.UI.Refresh then TA.UI:Refresh() end
        end)
        btn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(filt.label, 1, 0.82, 0)
            GameTooltip:AddLine(string.format("%d world quest%s in this zone", filt.count or 0,
                (filt.count or 0) == 1 and "" or "s"), 0.9, 0.9, 0.9)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        bx = bx + bw + gap
    end
    y = y - 24

    -- Quest list (pooled)
    local quests = self:GetFilteredQuests(nil, filter)
    if #quests == 0 then
        local emptyBox = AcquireWQ("empty", sidebar, function(p)
            local box = CreateFrame("Frame", nil, p)
            local fs = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            fs:SetFont(STANDARD_TEXT_FONT, 9, "")
            fs:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
            fs:SetJustifyH("LEFT")
            box._fs = fs
            return box
        end)
        emptyBox:SetSize(w, 30)
        emptyBox:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 8, y)
        emptyBox._fs:SetWidth(w)
        emptyBox._fs:SetText(COL_GREY .. ((filter ~= FILTER.ALL and summary.total > 0)
            and "No world quests with that reward here.\nPick another filter or zone."
            or  "No world quests found.\nTravel to a max-level zone.") .. CLOSE)
        y = y - 30
    else
        local maxShow = math.min(#quests, 8)
        for i = 1, maxShow do
            local q = quests[i]
            local row = AcquireWQ("row", sidebar, function(p)
                local r = CreateFrame("Frame", nil, p)
                local titleF = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                titleF:SetFont(STANDARD_TEXT_FONT, 9, "")
                titleF:SetTextColor(0.88, 0.83, 0.65, 1)
                titleF:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
                titleF:SetJustifyH("LEFT")
                titleF:SetWordWrap(false)
                r._title = titleF
                local rewardF = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                rewardF:SetFont(STANDARD_TEXT_FONT, 8, "")
                rewardF:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, 0)
                rewardF:SetJustifyH("RIGHT")
                rewardF:SetWordWrap(false)
                r._reward = rewardF
                titleF:SetPoint("RIGHT", rewardF, "LEFT", -4, 0)
                local timeF = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                timeF:SetFont(STANDARD_TEXT_FONT, 8, "")
                timeF:SetPoint("TOPLEFT", r, "TOPLEFT", 0, -12)
                r._time = timeF
                return r
            end)
            local displayTitle = #q.title > 28 and q.title:sub(1, 28) .. "..." or q.title
            row._title:SetText(displayTitle)
            local rCol = q.reward.type == "gear" and COL_BLUE
                      or q.reward.type == "gold" and COL_GOLD
                      or q.reward.type == "rep"  and COL_GREEN
                      or COL_GREY
            row._reward:SetText(rCol .. q.reward.text .. CLOSE)
            local rowH = 16
            if q.timeLeft and q.timeLeft > 0 then
                local timeStr
                if q.timeLeft > 1440 then
                    timeStr = math.floor(q.timeLeft / 1440) .. "d"
                elseif q.timeLeft > 60 then
                    timeStr = math.floor(q.timeLeft / 60) .. "h"
                else
                    timeStr = q.timeLeft .. "m"
                end
                row._time:SetText(COL_GREY .. "  " .. timeStr .. " left" .. CLOSE)
                row._time:Show()
                rowH = 26
            else
                row._time:SetText("")
                row._time:Hide()
            end
            row:SetSize(w, rowH)
            row:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 8, y)
            y = y - rowH
        end

        if #quests > maxShow then
            local moreBox = AcquireWQ("more", sidebar, function(p)
                local box = CreateFrame("Frame", nil, p)
                local fs = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                fs:SetFont(STANDARD_TEXT_FONT, 8, "")
                fs:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
                box._fs = fs
                return box
            end)
            moreBox:SetSize(w, 12)
            moreBox:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 8, y)
            moreBox._fs:SetText(COL_GREY .. "+" .. (#quests - maxShow) .. " more..." .. CLOSE)
            y = y - 12
        end
    end

    sidebar:SetHeight(math.abs(y) + 10)
end

-- ── Slash commands ────────────────────────────────────────────────────────────
WQ.SlashCommands = {
    wq = function(self, args)
        local filter = args ~= "" and args or "all"
        local quests = self:GetFilteredQuests(nil, filter)
        TA:Raw(TA.LOG.OUTPUT, COL_GOLD .. "[ToonAge World Quests]" .. CLOSE
            .. " " .. #quests .. " found (filter: " .. filter .. ")")
        for i, q in ipairs(quests) do
            if i > 10 then
                TA:Raw(TA.LOG.OUTPUT, COL_GREY .. "  +" .. (#quests - 10) .. " more..." .. CLOSE)
                break
            end
            local timeStr = ""
            if q.timeLeft and q.timeLeft > 0 then
                if q.timeLeft > 1440 then timeStr = " (" .. math.floor(q.timeLeft / 1440) .. "d)"
                elseif q.timeLeft > 60 then timeStr = " (" .. math.floor(q.timeLeft / 60) .. "h)"
                else timeStr = " (" .. q.timeLeft .. "m)" end
            end
            TA:Raw(TA.LOG.OUTPUT, string.format("  %s%s%s — %s",
                q.title, COL_GREY .. timeStr .. CLOSE,
                "",
                q.reward.text ~= "" and q.reward.text or q.reward.type))
        end
        TA:Raw(TA.LOG.OUTPUT, COL_GREY .. "Filters: all, gear, gold, rep, mats" .. CLOSE)
    end,
}
