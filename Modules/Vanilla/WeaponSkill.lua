-- ToonAge/Modules/Vanilla/WeaponSkill.lua  (Classic Era / Hardcore / SoD — 11509)
--
-- Classic Era weapon skill breakdown via Core/SkillScan.lua, highlighting the
-- Level 60 305 (6% hit cap + major glancing reduction) and 308 breakpoints.

local TA = ToonAge

local M = {}
TA:RegisterModule("WeaponSkill", M)

local function Try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local res = { pcall(fn, ...) }
    if not res[1] then return nil end
    return select(2, unpack(res))
end

function M:Render(content, side)
    local L = TA.Layout
    if not L then return end
    if L.CharacterSidebar then L:CharacterSidebar(side) end

    local lv = tonumber(Try(UnitLevel, "player")) or 1
    local cap = lv * 5
    local y = -8
    y = L:SectionHeader(content, y, "Weapon Skills", string.format("Level %d base cap: %d", lv, cap))

    local scan = TA.SkillScan
    local scanned = (scan and type(scan.Scan) == "function") and scan:Scan() or nil
    local skills = (scanned and type(scanned.weapons) == "table") and scanned.weapons or {}
    if #skills == 0 then
        y = L:Paragraph(content, y,
            "No weapon skills read from the Skills panel yet. Open your Skills window (K) or swing a weapon to refresh.",
            { color = L.C_DIM })
    else
        table.sort(skills, function(a, b)
            local ar = (tonumber(a.rank) or 0) + (tonumber(a.modifier) or 0)
            local br = (tonumber(b.rank) or 0) + (tonumber(b.modifier) or 0)
            if ar ~= br then return ar > br end
            return tostring(a.name or "") < tostring(b.name or "")
        end)
        for _, sk in ipairs(skills) do
            local rank = tonumber(sk.rank) or 0
            local mod  = tonumber(sk.modifier) or 0
            local total = rank + mod
            local maxR = tonumber(sk.maxRank) or cap
            local badge = (total >= 308) and "308+"
                or ((total >= 305) and "305+"
                or ((maxR > 0 and total >= maxR) and "Capped" or "Training"))
            local col = (total >= 305 or (maxR > 0 and total >= maxR))
                and { 0.27, 0.78, 0.42 }
                or ((maxR - total <= 5) and { 0.90, 0.72, 0.24 } or { 0.85, 0.36, 0.30 })
            local disp = (mod > 0)
                and string.format("%d (+%d) / %d", rank, mod, maxR)
                or string.format("%d / %d", total, maxR)
            y = L:StatBar(content, y, {
                label = sk.name or "Weapon",
                value = math.min(total, math.max(maxR, 1)),
                scale = math.max(maxR, 1),
                barHeight = 16,
                rowGap = 4,
                color = col,
                badge = badge,
                displayText = disp,
                valueWidth = 96,
            })
        end
    end

    y = L:Divider(content, y)
    y = L:Paragraph(content, y,
        "Classic Era glancing blows: at 300 skill vs a Lv 63 boss, glancing blows lose ~35% damage and require 9% hit. "
        .. "Reaching 305 weapon skill (Human Sword/Mace, Orc Axe, Edgemaster's, etc.) drops hit cap to 6% and cuts glancing loss to ~15% (and ~5% at 308).",
        { size = 9, color = L.C_DIM })

    L:Finish(content, y)
end

return M
