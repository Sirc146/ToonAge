-- ToonAge/Modules/Forever/LevelingHelper.lua  (FOREVER ONLY — read-only helper)
--
-- Advisory 1-60 leveling route lookup and XP / rested buff stack readout.
-- No tab of its own: consumed by ForeverNow, ForeverCharacter, and /ta route.
-- Returns nil from route/buff queries at level 60+ so max-level UI stays clean.

local TA = ToonAge
local U = TA and TA.Utils

local M = {}
TA.LevelingHelper = M
TA:RegisterModule("ForeverLevelingHelper", M)

local function IsSecret(v)
    if v == nil then return false end
    if U and U.IsSecret and U.IsSecret(v) then return true end
    if issecretvalue and issecretvalue(v) then return true end
    return false
end

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local res = { pcall(fn, ...) }
    if not res[1] then return nil end
    return select(2, unpack(res))
end

local function SafePair(fn, ...)
    if type(fn) ~= "function" then return nil, nil end
    local ok, a, b = pcall(fn, ...)
    if not ok then return nil, nil end
    return a, b
end

local function PlainStr(v)
    if v == nil or IsSecret(v) or type(v) ~= "string" then return nil end
    return v
end

local function PlainNum(v)
    if v == nil or IsSecret(v) then return nil end
    local n = tonumber(v)
    if type(n) == "number" and not IsSecret(n) then return n end
    return nil
end

local function NormKey(s)
    local p = PlainStr(s)
    if not p then return "" end
    return (p:upper():gsub("[^A-Z]", ""))
end

local function GetRoutesData()
    return TA and TA.Data and TA.Data.ForeverLevelingRoutes or nil
end

local function NormalizeFaction(faction)
    local f = NormKey(faction)
    if f == "HORDE" then return "Horde" end
    if f == "ALLIANCE" then return "Alliance" end
    return nil
end

--- Resolve a character's race entry from display name, internal token, and faction.
--- Returns (entry, raceKey, isFallback).
function M:ResolveRaceEntry(raceDisplay, raceToken, faction)
    local data = GetRoutesData()
    if not data or type(data.races) ~= "table" then return nil, nil, false end

    local races = data.races
    local dispKey = NormKey(raceDisplay)
    local tokKey  = NormKey(raceToken)
    local fac     = NormalizeFaction(faction)

    -- Direct token match (plus UNDEAD -> SCOURGE alias).
    for _, k in ipairs({ tokKey, dispKey }) do
        if k ~= "" then
            if k == "UNDEAD" and races.SCOURGE then
                return races.SCOURGE, "SCOURGE", false
            end
            if races[k] then
                return races[k], k, false
            end
        end
    end

    -- Skyborne display/token matching (UnitRace return tokens are unverified on Forever).
    local combined = (dispKey .. " " .. tokKey)
    if combined:find("HIGHORDER", 1, true) then
        return races.HIGHORDER, "HIGHORDER", false
    end
    if combined:find("WINDSHAPER", 1, true) then
        return races.WINDSHAPER, "WINDSHAPER", false
    end
    if combined:find("SKYBORNE", 1, true) then
        if fac == "Horde" and races.WINDSHAPER then
            return races.WINDSHAPER, "WINDSHAPER", false
        elseif races.HIGHORDER then
            return races.HIGHORDER, "HIGHORDER", false
        end
    end

    -- Faction fallback for any unknown/future race token.
    if fac == "Horde" and races.ORC then
        return races.ORC, "ORC", true
    end
    if races.HUMAN then
        return races.HUMAN, "HUMAN", true
    end
    return nil, nil, true
end

--- Return the advisory 1-60 route summary for the player (or given overrides).
--- Returns nil at level 60+ or when level/data is unavailable.
function M:GetRouteForPlayer(level, raceDisplay, raceToken, faction)
    local data = GetRoutesData()
    if not data or type(data.routes) ~= "table" then return nil end

    local lvl = PlainNum(level)
    if lvl == nil and type(UnitLevel) == "function" then
        lvl = PlainNum(SafeCall(UnitLevel, "player"))
    end
    if not lvl or lvl <= 0 or lvl >= 60 then return nil end

    local rDisp = PlainStr(raceDisplay)
    local rTok  = PlainStr(raceToken)
    if (rDisp == nil and rTok == nil) and type(UnitRace) == "function" then
        local d, t = SafePair(UnitRace, "player")
        rDisp = PlainStr(d)
        rTok  = PlainStr(t)
    end

    local fac = NormalizeFaction(faction)
    if not fac and type(UnitFactionGroup) == "function" then
        local f = SafeCall(UnitFactionGroup, "player")
        fac = NormalizeFaction(f)
    end

    local entry, raceKey, isFallback = self:ResolveRaceEntry(rDisp, rTok, fac)
    if not entry then return nil end

    local spine = data.routes[entry.spine]
    local brackets = {}
    for _, b in ipairs(entry.opener or {}) do
        brackets[#brackets + 1] = b
    end
    if type(spine) == "table" then
        for _, b in ipairs(spine) do
            brackets[#brackets + 1] = b
        end
    end
    if #brackets == 0 then return nil end

    local curIdx = #brackets
    for i, b in ipairs(brackets) do
        if lvl >= (b.min or 0) and lvl < (b.max or 60) then
            curIdx = i
            break
        end
    end

    local current = brackets[curIdx]
    local nextBracket = brackets[curIdx + 1]

    return {
        level           = lvl,
        raceKey         = raceKey,
        raceLabel       = entry.label or raceKey or "Unknown",
        faction         = fac or entry.faction or "Unknown",
        region          = entry.region or "Unknown",
        fallback        = isFallback == true,
        unverifiedToken = entry.unverifiedToken == true,
        raceNote        = entry.note,
        caveat          = data.caveat,
        current         = current,
        next            = nextBracket,
        brackets        = brackets,
    }
end

--- Inspect live XP, rested state, XP/damage buffs, and Well Rested Legacy perk.
--- Returns nil at level 60+.
function M:GetXPBuffStatus(level)
    local lvl = PlainNum(level)
    if lvl == nil and type(UnitLevel) == "function" then
        lvl = PlainNum(SafeCall(UnitLevel, "player"))
    end
    if not lvl or lvl <= 0 or lvl >= 60 then return nil end

    local xpCur = (type(UnitXP) == "function") and PlainNum(SafeCall(UnitXP, "player")) or nil
    local xpMax = (type(UnitXPMax) == "function") and PlainNum(SafeCall(UnitXPMax, "player")) or nil
    local exh   = (type(GetXPExhaustion) == "function") and PlainNum(SafeCall(GetXPExhaustion)) or nil
    local isResting = false
    if type(IsResting) == "function" then
        local r = SafeCall(IsResting)
        if not IsSecret(r) and r then isResting = true end
    end

    local restedPct = 0
    if exh and exh > 0 and xpMax and xpMax > 0 then
        restedPct = math.floor((exh / xpMax) * 100 + 0.5)
        if restedPct > 150 then restedPct = 150 end
    end

    local wellFed = false
    local sleepingBag = false
    local sleepingBagStacks = 0
    local sayge = false
    local ribbonDance = false

    if C_UnitAuras and type(C_UnitAuras.GetBuffDataByIndex) == "function" then
        for i = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetBuffDataByIndex, "player", i)
            if not ok or type(aura) ~= "table" then break end
            local name = PlainStr(aura.name)
            if name and name ~= "" then
                local low = name:lower()
                if low:find("well fed", 1, true) then
                    wellFed = true
                elseif low:find("cozy sleeping bag", 1, true) or low:find("sleeping bag", 1, true) then
                    sleepingBag = true
                    local apps = PlainNum(aura.applications) or 0
                    sleepingBagStacks = (apps > 0) and apps or 1
                elseif low:find("sayge's dark fortune", 1, true) then
                    sayge = true
                elseif low:find("ribbon dance", 1, true) then
                    ribbonDance = true
                end
            end
        end
    end

    local hasWellRestedPerk = false
    if TA.Legacy and type(TA.Legacy.HasPerk) == "function" then
        local okP, has = pcall(TA.Legacy.HasPerk, TA.Legacy, "Well Rested")
        if okP and not IsSecret(has) and has then
            hasWellRestedPerk = true
        end
    end

    local active = {}
    if wellFed then active[#active + 1] = "Well-Fed" end
    if sleepingBag then
        active[#active + 1] = (sleepingBagStacks > 1)
            and string.format("Sleeping Bag x%d", sleepingBagStacks)
            or "Sleeping Bag"
    end
    if sayge then active[#active + 1] = "Sayge Fortune" end
    if ribbonDance then active[#active + 1] = "Ribbon Dance" end
    if hasWellRestedPerk then active[#active + 1] = "Well Rested Perk" end

    local missing = {}
    if not wellFed then
        missing[#missing + 1] = "Well-Fed (+5% kill XP)"
    end
    if not sleepingBag then
        missing[#missing + 1] = "Cozy Sleeping Bag (+3% XP)"
    end
    if restedPct == 0 and not isResting then
        missing[#missing + 1] = "Rested XP (inn or bag)"
    end

    local compactTags = table.concat(active, " · ")

    local summaryBits = {}
    if restedPct > 0 then
        summaryBits[#summaryBits + 1] = string.format("Rested %d%%%s", restedPct, isResting and " (resting)" or "")
    elseif isResting then
        summaryBits[#summaryBits + 1] = "Resting now"
    else
        summaryBits[#summaryBits + 1] = "No rested XP"
    end
    if #active > 0 then
        summaryBits[#summaryBits + 1] = "Active: " .. table.concat(active, ", ")
    end
    if #missing > 0 then
        summaryBits[#summaryBits + 1] = "Missing: " .. table.concat(missing, ", ")
    end

    return {
        level             = lvl,
        xpCurrent         = xpCur,
        xpMax             = xpMax,
        restedXP          = exh or 0,
        restedPct         = restedPct,
        isResting         = isResting,
        wellFed           = wellFed,
        sleepingBag       = sleepingBag,
        sleepingBagStacks = sleepingBagStacks,
        sayge             = sayge,
        ribbonDance       = ribbonDance,
        hasWellRestedPerk = hasWellRestedPerk,
        active            = active,
        missing           = missing,
        missingCount      = #missing,
        compactTags       = compactTags,
        summaryLine       = table.concat(summaryBits, " · "),
    }
end

--- Build a plain-text 1-60 route report suitable for ToonAgeCopyWindow.
function M:BuildRouteReport(level, raceDisplay, raceToken, faction)
    local data = GetRoutesData()
    local route = self:GetRouteForPlayer(level, raceDisplay, raceToken, faction)
    local lines = {}

    if not data then
        lines[#lines + 1] = "ToonAge Forever 1-60 Leveling Route"
        lines[#lines + 1] = "Route data (Data/Forever/LevelingRoutes.lua) is not loaded."
        return table.concat(lines, "\n")
    end

    lines[#lines + 1] = "ToonAge Forever 1-60 Leveling Route (Advisory)"
    lines[#lines + 1] = "----------------------------------------------"

    if route then
        lines[#lines + 1] = string.format("Race:   %s (%s)", tostring(route.raceLabel), tostring(route.faction))
        lines[#lines + 1] = string.format("Level:  %d", route.level)
        lines[#lines + 1] = string.format("Region: %s", tostring(route.region))
        if route.fallback then
            lines[#lines + 1] = "Note:   Unknown race token; showing faction fallback route."
        end
        if route.unverifiedToken then
            lines[#lines + 1] = "Note:   Skyborne race token is UNVERIFIED until harvested in-game."
        end
        if route.raceNote then
            lines[#lines + 1] = "Note:   " .. route.raceNote
        end
        lines[#lines + 1] = "Caveat: " .. tostring(route.caveat or "")
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Leveling Brackets:"
        for _, b in ipairs(route.brackets or {}) do
            local isCur = (route.current == b)
            local marker = isCur and ">> " or "   "
            local line = string.format("%s%2d-%-2d  %s", marker, b.min or 0, b.max or 0, tostring(b.zone or ""))
            if b.alt then
                line = line .. " (alt: " .. b.alt .. ")"
            end
            if b.note then
                line = line .. " -- " .. b.note
            end
            lines[#lines + 1] = line
        end
    else
        lines[#lines + 1] = "Character is level 60+ (or level unavailable). Showing general Forever reference."
        lines[#lines + 1] = "Caveat: " .. tostring(data.caveat or "")
    end

    if type(data.foreverExclusiveZones) == "table" and #data.foreverExclusiveZones > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Forever-Exclusive Zones (Overlay Reference):"
        for _, z in ipairs(data.foreverExclusiveZones) do
            lines[#lines + 1] = string.format("  - %s (%s): %s",
                tostring(z.name or ""), tostring(z.bracket or "TBD"), tostring(z.note or ""))
        end
    end

    if type(data.tips) == "table" and #data.tips > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Efficiency & Dungeon Tips:"
        for _, tip in ipairs(data.tips) do
            lines[#lines + 1] = "  - " .. tostring(tip)
        end
    end

    if type(data.sources) == "table" and #data.sources > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Sources:"
        for _, url in ipairs(data.sources) do
            lines[#lines + 1] = "  " .. tostring(url)
        end
    end

    return table.concat(lines, "\n")
end

--- Open the full 1-60 route report in the shared copy window.
function M:ShowRoute()
    local text = self:BuildRouteReport()
    if TA and type(TA.ShowCopyWindow) == "function" then
        TA:ShowCopyWindow("Forever 1-60 Leveling Route", text)
    elseif TA and type(TA.Raw) == "function" then
        TA:Raw(TA.LOG and TA.LOG.INFO or 1, text)
    end
end

M.SlashCommands = {
    route = function(self)
        self:ShowRoute()
    end,
}

return M
