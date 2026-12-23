-- ToonAge/Modules/Mists/PetCare.lua (Mists of Pandaria Classic)
--
-- A Pet Care tab was originally built here as a Feed-O-Matic-style feeding
-- tab, then pulled 2026-08-22: pet happiness and Feed Pet were removed in
-- patch 4.0.1 and don't exist on this client.
--
-- What remains is a Tame Beast sanity check for hunters.
--   The "Taming the Beast" quest chain was removed in patch 4.0.1 (Tame Beast
--   became a level-10 trainer spell), and patch 5.0.4 made all class spells
--   learned automatically on level-up (Warcraft Wiki: Tame Beast, Class
--   trainer). So a level-10+ hunter without spell 1515 is an anomaly (e.g.
--   the spellbook hasn't refreshed), not an unfinished quest.
--   Warlock pet quests were likewise removed in 4.0.3a and are not tracked.

local TA = ToonAge
local U = TA.Utils

local PetCare = {}
TA:RegisterModule("PetCare", PetCare)

PetCare.frames = {}

local TAME_BEAST_SPELL_ID = 1515
local TAME_BEAST_MIN_LEVEL = 10

-- ─── Init & Events ──────────────────────────────────────────────────────

function PetCare:Init() end

function PetCare:OnEvent(event, ...)
    -- Re-render on a relevant event is driven by Core/UI.lua's
    -- TAB_EVENTS-gated Refresh(); nothing to do here beyond the module
    -- contract's expectation that OnEvent exists.
end

-- ─── Render ─────────────────────────────────────────────────────────────

local BD = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
}

local function Card(parent, w, h, frames)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetSize(w, h)
    f:SetBackdrop(BD)
    f:SetBackdropColor(0.05, 0.05, 0.05, 1)
    f:SetBackdropBorderColor(0.20, 0.20, 0.20, 1)
    table.insert(frames, f)
    return f
end

function PetCare:Render(content, sidebar)
    for _, f in ipairs(self.frames) do
        f:Hide()
        f:SetParent(nil)
    end
    self.frames = {}

    local L = TA.Layout
    if sidebar and L and L.CharacterSidebar then
        L:CharacterSidebar(sidebar)
    end
    if not L then
        content:SetHeight(80)
        return
    end

    local y = -8
    local class = U.GetPlayerClass and U.GetPlayerClass()
    local level = (UnitLevel and UnitLevel("player")) or 0
    y = L:SectionHeader(content, y, "Pet Care", "Mists of Pandaria Classic")

    if UnitExists and UnitExists("pet") then
        local petName = (UnitName and UnitName("pet")) or "Active Pet"
        local family  = (UnitCreatureFamily and UnitCreatureFamily("pet")) or "Companion"
        local pLevel  = (UnitLevel and UnitLevel("pet")) or level
        y = L:DataRow(content, y, {
            label = petName,
            value = string.format("Level %d %s", tonumber(pLevel) or 0, tostring(family)),
            bold = true,
            status = "good",
        })
    end

    local missingTame = false
    if class == "HUNTER" and level >= TAME_BEAST_MIN_LEVEL then
        local okKnown, known = pcall(IsSpellKnown, TAME_BEAST_SPELL_ID)
        if okKnown and not known then
            missingTame = true
            y = L:DataRow(content, y, {
                label = "Tame Beast",
                value = "Missing",
                status = "warn",
                bold = true,
                note = "Tame Beast is learned automatically at level 10 — try /reload; if still missing, visit a Hunter trainer.",
            })
        end
    end

    if not missingTame then
        if class == "HUNTER" then
            y = L:Paragraph(content, y,
                "Tame Beast is known — nothing outstanding. Pets need no feeding on this client.",
                { color = L.C_DIM })
        else
            y = L:Paragraph(content, y,
                "No class pet setup needed for " .. tostring(class or "this class")
                .. ". Pet feeding and happiness were removed in patch 4.0.1.",
                { color = L.C_DIM })
        end
    end
    L:Finish(content, y)
end
