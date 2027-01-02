-- ToonAge/Modules/Vanilla/RaceAdvisor.lua  (Classic Era / Hardcore / SoD — 11509)
--
-- Classic Era racial breakdown across the 8 Vanilla races (zero TBC Blood Elf
-- or Draenei entries), with PvE, PvP, and Hardcore survivability context.

local TA = ToonAge

local M = {}
TA:RegisterModule("RaceAdvisor", M)

local function PlayerRaceFile()
    if type(UnitRace) ~= "function" then return nil, nil end
    local ok, localized, file = pcall(UnitRace, "player")
    if not ok then return nil, nil end
    return localized, file
end

function M:Render(content, side)
    local L = TA.Layout
    if not L then return end
    if L.CharacterSidebar then L:CharacterSidebar(side) end

    local locRace, fileRace = PlayerRaceFile()
    local D = TA.Data and TA.Data.VanillaStats
    local races = D and D.races
    local mine = (type(races) == "table" and fileRace) and races[fileRace] or nil

    local y = -8
    y = L:SectionHeader(content, y, "Racials", locRace or "Classic Era")

    if mine then
        y = L:Paragraph(content, y, mine.headline, { color = L.C_PRIMARY })
        y = L:Spacer(y, 4)
        for _, tr in ipairs(mine.traits or {}) do
            y = L:DataRow(content, y, {
                label = tr.name,
                value = tr.role or "",
                note  = tr.note,
            })
        end
    else
        y = L:Paragraph(content, y, "Could not match your character's race in Classic Era racial data.", { color = L.C_DIM })
    end

    L:Finish(content, y)
end

return M
