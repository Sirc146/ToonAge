-- ToonAge/Modules/Vanilla/Character.lua  (Classic Era / Hardcore / SoD — 11509)
--
-- Anniversary-style Character readout for Classic Era, Classic Hardcore, and
-- Season of Discovery: cap priority headline, primary attributes, offense,
-- defense/avoidance, resistances, and 51-point talent tree split.

local TA = ToonAge
local U  = TA.Utils

local M = {}
TA:RegisterModule("Character", M)

local STAT_LIST = {
    { idx = 1, name = "Strength" },
    { idx = 2, name = "Agility" },
    { idx = 3, name = "Stamina" },
    { idx = 4, name = "Intellect" },
    { idx = 5, name = "Spirit" },
}

local SCHOOLS = {
    { idx = 2, name = "Fire" },
    { idx = 3, name = "Nature" },
    { idx = 4, name = "Frost" },
    { idx = 5, name = "Shadow" },
    { idx = 6, name = "Arcane" },
}

local function Try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local res = { pcall(fn, ...) }
    if not res[1] then return nil end
    return select(2, unpack(res))
end

local function FmtNum(v, suffix)
    if type(v) ~= "number" or v ~= v then return "n/a" end
    if suffix == "%" then return string.format("%.2f%%", v) end
    return tostring(math.floor(v + 0.5)) .. (suffix or "")
end

function M:Render(content, side)
    local L = TA.Layout
    if not L then return end
    if L.CharacterSidebar then L:CharacterSidebar(side) end

    local y = -8
    local modeLabel = (TA.ClassicModeLabel and TA.ClassicModeLabel()) or "Classic Era"
    local role = (U and U.InferRole) and U.InferRole() or "MELEE"
    y = L:SectionHeader(content, y, "Your Toon Right Now", modeLabel .. " · " .. role)

    -- Cap priority headline
    local capsMod = TA:GetModule("StatCaps")
    local headline, status = "All tracked Lv 60 caps met — gear for throughput.", "good"
    if capsMod and capsMod.Collect then
        local ok, data = pcall(capsMod.Collect)
        if ok and type(data) == "table" then
            if data.noCaps then
                headline = "Healer role: no hit or defense caps apply — stack Healing Power, Mp5, Spirit, and Intellect."
                status = "neutral"
            else
                for _, key in ipairs({ "meleeHit", "spellHit", "defense", "weaponSkill" }) do
                    local c = data.caps[key]
                    if c and not c.capped and c.needed > 0 then
                        local delta = (c.unit == "pct")
                            and string.format("%.1f%%", c.needed)
                            or string.format("%d", math.ceil(c.needed))
                        headline = string.format("Priority: +%s %s to cap against %s.", delta, c.label, data.targetName)
                        status = "warn"
                        break
                    end
                end
            end
        end
    end
    y = L:DataRow(content, y, {
        label = "Top priority",
        value = modeLabel,
        note = headline,
        status = status,
    })

    if TA.IsHardcore then
        y = L:Paragraph(content, y,
            "Hardcore realm active: prioritize Stamina, Defense, and escape/dispel tools alongside DPS stats.",
            { size = 9, color = L.C_WARNING })
    elseif TA.IsSoD then
        y = L:Paragraph(content, y,
            "Season of Discovery realm active: engraved runes expand base class toolkits beyond standard Classic Era.",
            { size = 9, color = L.C_ACCENT })
    end

    -- Primary attributes
    y = L:Divider(content, y)
    y = L:SectionHeader(content, y, "Primary Attributes")
    local maxStat = 1
    local stats = {}
    for _, s in ipairs(STAT_LIST) do
        local base, eff = Try(UnitStat, "player", s.idx)
        local eNum = tonumber(eff) or 0
        local bNum = tonumber(base) or eNum
        if eNum > maxStat then maxStat = eNum end
        stats[#stats + 1] = { name = s.name, eff = eNum, base = bNum }
    end
    for _, s in ipairs(stats) do
        y = L:StatBar(content, y, {
            label = s.name,
            value = s.eff,
            base = math.min(s.base, s.eff),
            scale = maxStat,
            displayText = tostring(math.floor(s.eff)),
        })
    end

    -- Offense & Defense summary
    y = L:Divider(content, y)
    y = L:SectionHeader(content, y, "Combat & Avoidance")
    local apBase, apPos, apNeg = Try(UnitAttackPower, "player")
    local apTotal = (tonumber(apBase) or 0) + (tonumber(apPos) or 0) + (tonumber(apNeg) or 0)
    local crit = Try(GetCritChance)
    local hit = Try(GetHitModifier)
    local spHeal = Try(GetSpellBonusHealing)
    local bestSp = 0
    if type(GetSpellBonusDamage) == "function" then
        for i = 2, 7 do
            local v = tonumber(Try(GetSpellBonusDamage, i)) or 0
            if v > bestSp then bestSp = v end
        end
    end
    local _, effArmor = Try(UnitArmor, "player")
    local defBase, defMod = Try(UnitDefense, "player")
    local defTotal = (tonumber(defBase) or 0) + (tonumber(defMod) or 0)
    local dodge = Try(GetDodgeChance)
    local parry = Try(GetParryChance)
    local block = Try(GetBlockChance)

    y = L:DataRow(content, y, { label = "Melee Attack Power", value = FmtNum(apTotal) })
    y = L:DataRow(content, y, { label = "Melee Crit / Hit", value = FmtNum(crit, "%") .. "  ·  " .. FmtNum(hit, "%") })
    y = L:DataRow(content, y, { label = "Spell Power / Healing", value = FmtNum(bestSp) .. "  ·  " .. FmtNum(spHeal) })
    y = L:DataRow(content, y, { label = "Armor / Defense", value = FmtNum(tonumber(effArmor)) .. "  ·  " .. FmtNum(defTotal) })
    y = L:DataRow(content, y, {
        label = "Dodge / Parry / Block",
        value = FmtNum(dodge, "%") .. " · " .. FmtNum(parry, "%") .. " · " .. FmtNum(block, "%"),
    })

    -- Talent tree split (51-point Classic trees)
    if type(GetNumTalentTabs) == "function" and type(GetTalentTabInfo) == "function" then
        local nTabs = tonumber(Try(GetNumTalentTabs)) or 0
        if nTabs > 0 then
            local parts = {}
            for i = 1, nTabs do
                -- Classic 1.15.x returns (id, name, desc, icon, pointsSpent, ...);
                -- older 3-return shape returns (name, icon, pointsSpent).
                local a, b, c, _, e = Try(GetTalentTabInfo, i)
                local tName, pts
                if type(a) == "number" and type(b) == "string" then
                    tName, pts = b, tonumber(e) or 0
                elseif type(a) == "string" then
                    tName, pts = a, tonumber(c) or 0
                end
                if type(tName) == "string" then
                    parts[#parts + 1] = string.format("%s %d", tName, pts)
                end
            end
            if #parts > 0 then
                y = L:Divider(content, y)
                y = L:SectionHeader(content, y, "Talents")
                y = L:DataRow(content, y, { label = "Tree split", value = table.concat(parts, " / ") })
            end
        end
    end

    -- Resistances
    if type(UnitResistance) == "function" then
        local resParts = {}
        for _, sc in ipairs(SCHOOLS) do
            local _, total = Try(UnitResistance, "player", sc.idx)
            local n = tonumber(total) or 0
            if n > 0 then
                resParts[#resParts + 1] = sc.name .. " " .. tostring(n)
            end
        end
        if #resParts > 0 then
            y = L:Divider(content, y)
            y = L:SectionHeader(content, y, "Resistances")
            y = L:DataRow(content, y, { label = "Active", value = table.concat(resParts, " · ") })
        end
    end

    L:Finish(content, y)
end

return M
