-- ToonAge/Data/Forever/ProfessionSkills.lua
--
-- UNVERIFIED. Forever's profession caps and skill line ids have not been
-- confirmed by an in-game probe, apart from Comprehension (skill line 3012),
-- which the 2026-09-27 probe found outside GetProfessions(). The classic ids
-- below are the published vanilla skill lines, listed so a matching id can
-- be recognised. They are not a claim that Forever uses them. The tab says
-- so until a probe confirms the list.
--
-- Forever 1.60.1 confirmed one hunter skill by name: Gardening, spell 1278062.
-- That number is the spell, not a measured skill-line id, so the row matches
-- by name and stays class-gated. The file flag stays unverified.
--
-- prefer is skillinfo: C_SkillInfo.GetNumSkillLines / GetSkillLineInfo, which
-- that probe did confirm. The reader still checks that those calls exist
-- before using them.

local TA = ToonAge
TA.Data = TA.Data or {}

local function Line(id, name, secondary, gate)
    local row = { id = id, name = name, secondary = secondary and true or false }
    if type(gate) == "table" then
        row.class = gate.class
        row.minLevel = gate.minLevel
        if gate.spell ~= nil then row.spell = gate.spell end
        if gate.verified then row.verified = true end
    end
    return row
end

TA.Data.ProfessionSkills = {
    unverified = true,
    prefer     = { "skillinfo" },
    cap        = 300,
    headers    = { "Professions", "Secondary Skills" },
    -- Not on this client. The reader hides a reported line whose name is here.
    absent = { "Jewelcrafting", "Inscription", "Archaeology" },
    lines = {
        Line(171, "Alchemy"),
        -- Confirmed on Forever 1.60.1 (build 71139) via C_SkillInfo (plus Forever alias 2938).
        Line(164, "Blacksmithing", false, { verified = true }),
        Line(333, "Enchanting"),
        Line(202, "Engineering"),
        Line(182, "Herbalism"),
        Line(165, "Leatherworking"),
        -- Confirmed on Forever 1.60.1 (build 71139) via C_SkillInfo (plus Forever aliases 2946/2947/2948).
        Line(186, "Mining",        false, { verified = true }),
        Line(393, "Skinning",      false, { verified = true }),
        Line(197, "Tailoring",     false, { verified = true }),
        -- Confirmed on Forever 1.60.1 (build 71139) via C_SkillInfo (plus Forever aliases 2939/2942/2943).
        Line(185, "Cooking",       true,  { verified = true }),
        Line(129, "First Aid",     true,  { verified = true }),
        Line(356, "Fishing",       true,  { verified = true }),
        -- Measured: not returned by GetProfessions(); confirmed on Forever 1.60.1 (build 71139).
        -- Mage only, and only from level 6. Other classes do not see the row.
        Line(3012, "Comprehension", true, { class = "MAGE", minLevel = 6, verified = true }),
        -- A rogue skill, matched by the name the client reports. No skill
        -- line id has been measured, so this row does not invent one.
        Line(nil, "Poisons", false, { class = "ROGUE" }),
        -- Hunter skill confirmed on Forever 1.60.1. 1278062 is the spell,
        -- not a skill-line id, so this row does not store one.
        Line(nil, "Gardening", false, { class = "HUNTER", spell = 1278062, verified = true }),
    },
}
