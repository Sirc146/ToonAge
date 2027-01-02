-- ToonAge/Modules/Vanilla/StatCaps.lua  (Classic Era / Hardcore / SoD — 11509)
--
-- Level 60 Classic Era hard-cap tracker:
--   * Melee / Ranged Hit (9% at 300 weapon skill, 6% at 305+ weapon skill)
--   * Spell Hit (16% vs Lv 63 raid boss)
--   * Defense (440 = uncrittable vs Lv 63 raid boss)
--   * Weapon Skill (305 glancing sweet spot / 308 near-cap)
-- Zero TBC Expertise or Resilience claims.

local TA = ToonAge
local U  = TA.Utils

local M = {}
TA:RegisterModule("StatCaps", M)

local function Try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v1, v2 = pcall(fn, ...)
    if not ok then return nil end
    return v1, v2
end

local function MainHandSkill()
    local base, mod = Try(UnitAttackBothHands, "player")
    if type(base) == "number" then
        return math.floor(base + (tonumber(mod) or 0))
    end
    return nil
end

local function DefenseTotal()
    local base, mod = Try(UnitDefense, "player")
    if type(base) == "number" then
        return math.floor(base + (tonumber(mod) or 0))
    end
    return nil
end

local function MeleeHitPct()
    local raw = Try(GetHitModifier)
    return type(raw) == "number" and raw or 0
end

local function SpellHitPct()
    local raw = Try(GetSpellHitModifier)
    return type(raw) == "number" and raw or 0
end

--- Collect Classic Era Lv 60 cap status for the player's current role.
function M.Collect()
    local D = TA.Data and TA.Data.VanillaStats
    local C = (D and D.caps) or {
        meleeHitAt300 = 9, meleeHitAt305 = 6,
        rangedHitAt300 = 9, rangedHitAt305 = 6,
        spellHitBoss = 16, defenseCap = 440,
        weaponSkillSweet = 305, weaponSkillNear = 308,
    }
    local role = (U and U.InferRole) and U.InferRole() or "MELEE"
    local lv = (type(UnitLevel) == "function" and tonumber(Try(UnitLevel, "player"))) or 1
    local isEndgame = (lv >= 60)
    local levelSkillCap = lv * 5
    local mhSkill = MainHandSkill() or levelSkillCap
    local has305 = isEndgame and (mhSkill >= C.weaponSkillSweet)
    local def = DefenseTotal() or levelSkillCap
    local meleeHit = MeleeHitPct()
    local spellHit = SpellHitPct()
    local targetLabel = isEndgame and "Lv 63 raid boss" or string.format("Level %d leveling", lv)

    if role == "HEALER" then
        return {
            role = role,
            level = lv,
            isEndgame = isEndgame,
            targetName = targetLabel,
            noCaps = true,
            caps = {},
            weaponSkill = mhSkill,
        }
    end

    local caps = {}
    if role == "MELEE" or role == "TANK" then
        local target = isEndgame and (has305 and C.meleeHitAt305 or C.meleeHitAt300) or 5
        local need = math.max(0, target - meleeHit)
        caps.meleeHit = {
            label = "Melee Hit",
            current = meleeHit,
            target = target,
            needed = need,
            capped = need <= 0.01,
            unit = "pct",
            note = not isEndgame
                and string.format("Level %d vs same-level mobs: 5%% hit cap (Lv 60 raid bosses need 9%%, or 6%% at 305 skill).", lv)
                or (has305
                    and string.format("Weapon skill %d >= 305: yellow hit cap drops to 6%%.", mhSkill)
                    or string.format("Weapon skill %d < 305: 9%% hit cap (reaches 6%% at 305 skill).", mhSkill)),
        }
        local wsTarget = isEndgame and C.weaponSkillSweet or levelSkillCap
        local wsNeed = math.max(0, wsTarget - mhSkill)
        caps.weaponSkill = {
            label = "Weapon Skill",
            current = mhSkill,
            target = wsTarget,
            needed = wsNeed,
            capped = mhSkill >= wsTarget,
            unit = "points",
            note = not isEndgame
                and string.format("Keep weapon skill near %d (5 x your level) to avoid extra misses while leveling.", levelSkillCap)
                or (mhSkill >= C.weaponSkillNear
                    and "308+ skill: glancing blow penalty reduced to ~5%."
                    or (has305
                        and "305+ sweet spot reached (6% hit cap, glancing penalty cut to ~15%)."
                        or "305 skill cuts glancing penalty (~35% -> ~15%) and saves 3% hit.")),
        }
    end

    if role == "RANGED" then
        local rBase, rMod = Try(UnitRangedAttack, "player")
        local rangedSkill = (tonumber(rBase) or 0) + (tonumber(rMod) or 0)
        local rangedHas305 = isEndgame and (rangedSkill >= C.weaponSkillSweet)
        local target = isEndgame and (rangedHas305 and C.rangedHitAt305 or C.rangedHitAt300) or 5
        local need = math.max(0, target - meleeHit)
        caps.meleeHit = {
            label = "Ranged Hit",
            current = meleeHit,
            target = target,
            needed = need,
            capped = need <= 0.01,
            unit = "pct",
            note = not isEndgame
                and string.format("Level %d vs same-level mobs: 5%% hit cap (Lv 60 raid bosses need 9%%, or 6%% with +5 Bow/Gun).", lv)
                or (rangedHas305
                    and "305+ ranged weapon skill (Troll Bow / Dwarf Gun): 6% hit cap vs Lv 63 boss."
                    or "Base 300 ranged skill: 9% hit cap vs Lv 63 raid boss."),
        }
    end

    if role == "CASTER" then
        local target = isEndgame and C.spellHitBoss or 3
        local need = math.max(0, target - spellHit)
        caps.spellHit = {
            label = "Spell Hit",
            current = spellHit,
            target = target,
            needed = need,
            capped = need <= 0.01,
            unit = "pct",
            note = not isEndgame
                and string.format("Level %d vs same-level mobs: 3%% spell hit cap (Lv 60 raid bosses require 16%%).", lv)
                or "16% spell hit caps Lv 63 raid bosses (1% always resists in Classic Era; talents like Elemental Precision count toward this).",
        }
    end

    if role == "TANK" then
        local target = isEndgame and C.defenseCap or levelSkillCap
        local need = math.max(0, target - def)
        caps.defense = {
            label = "Defense",
            current = def,
            target = target,
            needed = need,
            capped = need <= 0,
            unit = "points",
            note = not isEndgame
                and string.format("Keep Defense trained near %d (5 x your level). Crit immunity (440) applies at Lv 60 raids.", levelSkillCap)
                or "440 Defense (300 base + 140) grants crit immunity against Lv 63 raid bosses.",
        }
    end

    return {
        role = role,
        level = lv,
        isEndgame = isEndgame,
        targetName = targetLabel,
        noCaps = false,
        caps = caps,
        weaponSkill = mhSkill,
    }
end

function M:Render(content, side)
    local L = TA.Layout
    if not L then return end
    if L.CharacterSidebar then L:CharacterSidebar(side) end

    local data = M.Collect()
    local y = -8
    local modeLabel = (TA.ClassicModeLabel and TA.ClassicModeLabel()) or "Classic Era"
    local sub = data.isEndgame
        and (modeLabel .. " · Lv 60 / Lv 63 raid boss")
        or (modeLabel .. " · Level " .. tostring(data.level or 1) .. " (scales to raid caps at Lv 60)")
    y = L:SectionHeader(content, y, "Stat Caps", sub)
    if L.RoleButtons then
        y = L:RoleButtons(content, y)
    end

    if data.noCaps then
        y = L:Paragraph(content, y,
            "Healer role: no hit or defense caps apply. Focus on Healing Power, Mp5, Spirit, and Intellect.",
            { color = L.C_PRIMARY })
        L:Finish(content, y)
        return
    end

    local order = { "meleeHit", "spellHit", "defense", "weaponSkill" }
    for _, key in ipairs(order) do
        local c = data.caps[key]
        if c then
            local valTxt = (c.unit == "pct")
                and string.format("%.1f%% / %.0f%%", c.current, c.target)
                or string.format("%d / %d", c.current, c.target)
            y = L:CapBar(content, y, {
                label   = c.label,
                current = c.current,
                cap     = c.target,
                value   = valTxt,
                capped  = c.capped,
                urgent  = not c.capped,
                note    = c.note,
            })
        end
    end

    y = L:Divider(content, y)
    y = L:Paragraph(content, y,
        "Classic Era uses percentage hit and flat Defense / Weapon Skill (no Expertise, Resilience, or rating conversion).",
        { size = 9, color = L.C_DIM })

    L:Finish(content, y)
end

M.SlashCommands = {
    role = function(_, arg)
        local VALID = { auto = "auto", melee = "MELEE", ranged = "RANGED", caster = "CASTER", healer = "HEALER", tank = "TANK" }
        local pick = VALID[(arg or ""):lower():match("^%s*(%S*)") or ""]
        if not pick then
            TA:Print(TA.LOG.OUTPUT, nil, "Usage: /ta role auto|melee|ranged|caster|healer|tank")
            return
        end
        if TA.charDB then TA.charDB.roleOverride = pick end
        TA:Print(TA.LOG.OUTPUT, nil, "Role override set to: " .. pick)
        if TA.Layout and TA.Layout.RefreshUI then TA.Layout:RefreshUI() end
    end,
}

return M
