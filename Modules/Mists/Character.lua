-- ToonAge/Modules/Mists/Character.lua (Mists of Pandaria Classic — 50504)
-- Character tab: pooled Core/Layout.lua stat breakdown matching Forever/TBC/Era.
-- Preserves all MoP stat rules:
--   - Primary stat + Stamina / Max HP via horizontal StatBars
--   - Hit (spell vs melee/ranged + Spirit->Hit casters), Expertise, Crit, Haste, Mastery
--   - No Versatility (added in Warlords)
--   - Zero frame/region leaks on re-render via pooled TA.Layout widgets

local TA = ToonAge
local U  = TA.Utils
local SW = TA.Data.StatWeights

local Character = {}
TA:RegisterModule("Character", Character)

Character.pvxMode = "pve"

Character.Events = { "UNIT_STATS", "COMBAT_RATING_UPDATE", "PLAYER_SPECIALIZATION_CHANGED" }

-- ── Events ────────────────────────────────────────────────────────────
function Character:OnEvent(event)
    if not (TA.UI and TA.UI.activeTab == "character") then return end
    if event == "PLAYER_TALENT_UPDATE"
        or event == "ACTIVE_TALENT_GROUP_CHANGED"
        or event == "PLAYER_SPECIALIZATION_CHANGED"
        or event == "UNIT_STATS"
        or event == "COMBAT_RATING_UPDATE"
        or event == "PLAYER_LEVEL_UP"
        or event == "UNIT_INVENTORY_CHANGED"
        or event == "PLAYER_EQUIPMENT_CHANGED" then
        if TA.QueueUIRefresh then
            TA:QueueUIRefresh(event)
        elseif TA.UI and TA.UI.SetTab then
            TA.UI:SetTab("character")
        end
    end
end

-- ── Numeric helpers ───────────────────────────────────────────────────
local function SafeNum(v)
    if not v then return 0 end
    local ok, n = pcall(function() return v + 0 end)
    return (ok and type(n) == "number") and n or 0
end

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return 0 end
    local ok, v = pcall(fn, ...)
    return ok and SafeNum(v) or 0
end

-- ── Sidebar: shared 3D character portrait ─────────────────────────────
function Character:RenderSidebar(sideChild)
    if not sideChild then return end
    if TA.Layout and TA.Layout.CharacterSidebar then
        TA.Layout:CharacterSidebar(sideChild)
    end
end

-- ── Pooled Render (Forever / Classic unified look & feel) ─────────────
function Character:Render(content, sidebar)
    if not content then return end
    self:RenderSidebar(sidebar)

    local L = TA.Layout
    if not L then
        content:SetHeight(80)
        return
    end

    local specID, specName = U.GetPlayerSpec()
    -- MoP "Initial" unchosen spec IDs (1444..1454) are not real specs in SW;
    -- treat them as unspecialized so UI shows "No spec chosen yet" + class primary stat.
    local isInitialSpec = (type(specID) == "number" and SW and not SW[specID])
    local displaySpec = (isInitialSpec or not specName or specName == "" or specName == "Initial")
        and "No spec chosen yet" or specName
    local pvxMode = (TA.charDB and TA.charDB.pvxMode) or self.pvxMode or "pve"
    self.pvxMode = pvxMode
    local modeLabel = (pvxMode == "pvp") and "PvP" or "PvE"
    local y = -8

    -- Header + Mode switch
    y = L:SectionHeader(content, y, "Your Toon Right Now",
        string.format("Mists Classic · %s · %s", displaySpec, modeLabel))

    y = L:ButtonRow(content, y, {
        {
            label = "PvE",
            active = (pvxMode == "pve"),
            onClick = function()
                self.pvxMode = "pve"
                if TA.charDB then TA.charDB.pvxMode = "pve" end
                if L.RefreshUI then L:RefreshUI() else self:Render(content, sidebar) end
            end,
        },
        {
            label = "PvP",
            active = (pvxMode == "pvp"),
            onClick = function()
                self.pvxMode = "pvp"
                if TA.charDB then TA.charDB.pvxMode = "pvp" end
                if L.RefreshUI then L:RefreshUI() else self:Render(content, sidebar) end
            end,
        },
    }, { label = "Mode:" })

    -- Primary attributes (horizontal StatBars matching Forever / TBC / Era)
    local primaryKey
    if SW and SW.GetPrimary then
        primaryKey = SW:GetPrimary(specID)
    else
        local best, bestKey = -1, "STR"
        for _, row in ipairs({ { "STR", 1 }, { "AGI", 2 }, { "INT", 4 } }) do
            local _, eff = UnitStat("player", row[2])
            eff = SafeNum(eff)
            if eff > best then best, bestKey = eff, row[1] end
        end
        primaryKey = bestKey
    end

    local weights = (SW and SW.GetWeights and SW:GetWeights(specID, pvxMode)) or {}
    local primWeight = weights[primaryKey] or 1.0

    local STAT_LIST = {
        { key = "STR", idx = 1, name = "Strength"  },
        { key = "AGI", idx = 2, name = "Agility"   },
        { key = "STA", idx = 3, name = "Stamina"   },
        { key = "INT", idx = 4, name = "Intellect" },
        { key = "SPI", idx = 5, name = "Spirit"    },
    }
    local statRows, maxStat, effPrimary = {}, 1, 0
    for _, s in ipairs(STAT_LIST) do
        local base, eff = UnitStat("player", s.idx)
        local bNum = SafeNum(base)
        local eNum = SafeNum(eff)
        if eNum > maxStat then maxStat = eNum end
        if s.key == primaryKey then effPrimary = eNum end
        statRows[#statRows + 1] = { key = s.key, name = s.name, base = bNum, eff = eNum }
    end

    y = L:Divider(content, y)
    y = L:SectionHeader(content, y, "Primary Attributes",
        string.format("Primary: %s (w%.2f) · Max HP %s",
            primaryKey, primWeight, U.FormatNumber and U.FormatNumber(SafeCall(UnitHealthMax, "player")) or tostring(SafeCall(UnitHealthMax, "player"))))

    for _, r in ipairs(statRows) do
        local isPrim = (r.key == primaryKey)
        y = L:StatBar(content, y, {
            label = r.name,
            value = r.eff,
            base = math.min(r.base, r.eff),
            scale = maxStat,
            barHeight = 16,
            rowGap = 4,
            color = isPrim and { 0.88, 0.72, 0.24 } or nil,
            badge = isPrim and "Primary" or nil,
            badgeColor = isPrim and { 1.00, 0.82, 0.00 } or nil,
            displayText = tostring(math.floor(r.eff)),
            valueWidth = 88,
        })
    end

    -- Secondary stats (Crit, Haste, Mastery, Hit, Expertise — sorted by MoP weight)
    local _, classToken = UnitClass and UnitClass("player")
    local isHunter = (classToken == "HUNTER")
    local isCasterOrHealer = (primaryKey == "INT")
    local isSpellHit = (specID and SW and SW.IsSpellHitSpec and SW:IsSpellHitSpec(specID)) and true or false
    local critPct
    if isCasterOrHealer then
        critPct = 0
        for school = 2, 7 do
            local sc = SafeCall(GetSpellCritChance, school)
            if sc > critPct then critPct = sc end
        end
    elseif isHunter and type(GetRangedCritChance) == "function" then
        critPct = SafeCall(GetRangedCritChance)
    else
        critPct = SafeCall(GetCritChance)
    end
    local critRatingID = isCasterOrHealer and 11 or (isHunter and 10 or 9)
    local hastePct = (isCasterOrHealer and type(UnitSpellHaste) == "function" and SafeCall(UnitSpellHaste, "player"))
        or (isHunter and type(GetRangedHaste) == "function" and SafeCall(GetRangedHaste))
        or SafeCall(GetHaste)
    local hasteRatingID = isCasterOrHealer and 20 or (isHunter and 19 or 18)
    local hitRatingID = isSpellHit and 8 or (isHunter and 7 or 6)
    local secondaries = {
        {
            key = "CRIT", name = "Critical Strike",
            pct = critPct,
            rating = SafeCall(GetCombatRating, critRatingID),
            scale = 40,
        },
        {
            key = "HASTE", name = "Haste",
            pct = hastePct,
            rating = SafeCall(GetCombatRating, hasteRatingID),
            scale = 40,
        },
        {
            key = "MASTERY", name = "Mastery",
            pct = (type(GetMasteryEffect) == "function") and SafeCall(GetMasteryEffect) or SafeCall(GetMastery),
            rating = SafeCall(GetCombatRating, 26),
            scale = 40,
        },
        {
            key = "HIT", name = "Hit",
            pct = isSpellHit
                and (SafeCall(GetCombatRatingBonus, 8) + SafeCall(GetSpellHitModifier))
                or  (SafeCall(GetCombatRatingBonus, hitRatingID) + SafeCall(GetHitModifier)),
            rating = SafeCall(GetCombatRating, hitRatingID),
            scale = isSpellHit and 15 or 7.5,
        },
        {
            key = "EXP", name = "Expertise",
            pct = SafeCall(GetCombatRatingBonus, 24),
            rating = SafeCall(GetCombatRating, 24),
            scale = 15,
        },
    }

    local hitPct, expPct = 0, 0
    for _, s in ipairs(secondaries) do
        if s.key == "HIT" then hitPct = s.pct end
        if s.key == "EXP" then expPct = s.pct end
    end
    local capLevel = (pvxMode == "pvp") and 0 or (UnitLevel("player") or 0)
    for _, s in ipairs(secondaries) do
        s.weight = weights[s.key] or 0.5
        s.capped = false
        if specID and SW then
            if s.key == "HIT" and SW.IsHitCapped and SW:IsHitCapped(hitPct, specID, expPct, capLevel) then
                s.capped = true
            elseif s.key == "EXP" and SW.IsExpCapped and SW:IsExpCapped(expPct, specID, hitPct, capLevel) then
                s.capped = true
            end
        end
    end
    table.sort(secondaries, function(a, b) return a.weight > b.weight end)

    local RANK_COLORS = {
        [1] = { 0.72, 0.45, 0.96 },
        [2] = { 0.27, 0.78, 0.42 },
        [3] = { 0.25, 0.72, 0.88 },
        [4] = { 0.75, 0.68, 0.48 },
        [5] = { 0.55, 0.52, 0.46 },
    }

    y = L:Divider(content, y)
    y = L:SectionHeader(content, y, "Secondary Stats", "Ranked by " .. modeLabel .. " stat priority")

    local totalScore = primWeight * (effPrimary / 500)
    for i, s in ipairs(secondaries) do
        totalScore = totalScore + s.weight * s.pct
        local col = s.capped and { 0.27, 0.78, 0.42 } or (RANK_COLORS[i] or RANK_COLORS[5])
        local badge = s.capped and "Capped" or string.format("#%d w%.2f", i, s.weight)
        local tip = {
            string.format("Rating: %d", math.floor(s.rating)),
            string.format("Percent: %.2f%%", s.pct),
            string.format("Weight (%s): %.2f", modeLabel, s.weight),
        }
        if s.capped then
            tip[#tip + 1] = "Capped — reforge excess rating into higher-priority stats."
        end

        y = L:StatBar(content, y, {
            label = s.name,
            value = s.pct,
            scale = s.scale,
            barHeight = 16,
            rowGap = 4,
            color = col,
            badge = badge,
            badgeColor = col,
            barText = string.format("%.2f%%", s.pct),
            displayText = string.format("%d rating", math.floor(s.rating)),
            valueWidth = 88,
            tooltip = tip,
        })
    end

    -- Weighted score summary
    y = L:Divider(content, y)
    y = L:SectionHeader(content, y, "Weighted Score", modeLabel)
    y = L:DataRow(content, y, {
        label = "Relative stat value for " .. displaySpec,
        value = string.format("%.1f", totalScore),
        bold = true,
        status = "good",
    })

    L:Finish(content, y)
end

-- Backwards-compatible alias for any caller invoking UpdateData directly.
function Character:UpdateData()
    if TA.UI and TA.UI.contentChild and TA.UI.activeTab == "character" then
        self:Render(TA.UI.contentChild, TA.UI.sideChild)
    end
end
