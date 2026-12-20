-- ToonAge/Data/Vanilla/VanillaStats.lua  (Classic Era / Hardcore / Season of Discovery — 11509)
--
-- Pure Level 60 Classic Era game-rule reference data: hard caps against
-- level 63 raid bosses, weapon-skill glancing breakpoints, role stat
-- priorities, and the 8 Classic Era races. Zero TBC (Lv 70 / Expertise /
-- Resilience) or Retail (Mastery / Versatility / DR) rules.

local TA = ToonAge
TA.Data = TA.Data or {}

TA.Data.VanillaStats = {
    meta = {
        version = "1.15.9",
        schema  = "vanilla-stats-v1",
        maxLevel = 60,
    },

    -- Level 60 raid-boss (Lv 63, defense 315) hard caps.
    -- Classic Era uses direct percentage hit (not rating) and 300 base weapon skill.
    caps = {
        meleeHitAt300  = 9,     -- 8% base + 1% suppressed miss penalty at 15 skill diff
        meleeHitAt305  = 6,     -- 305+ weapon skill drops yellow hit cap from 9% to 6%
        rangedHitAt300 = 9,
        rangedHitAt305 = 6,
        spellHitBoss   = 16,    -- 17% boss resist minus 1% unavoidable floor = 16% cap
        defenseCap     = 440,   -- 300 base + 140 extra Defense for raid-boss crit immunity (5.6%)
        weaponSkillSweet = 305, -- Major glancing-blow penalty drop (~35% -> ~15%) + 3% hit saved
        weaponSkillNear  = 308, -- Near-cap glancing reduction (~5% penalty)
    },

    -- Role stat summaries & priority weights for Gear readout (pure Vanilla stats).
    roles = {
        MELEE = {
            label = "Melee DPS",
            summary = "Weapon Skill (305) > Hit to cap (6%/9%) > Crit > Attack Power / Strength / Agility",
            weights = {
                ITEM_MOD_HIT_RATING_SHORT = 16,
                ITEM_MOD_HIT_MELEE_RATING_SHORT = 16,
                ITEM_MOD_CRIT_RATING_SHORT = 12,
                ITEM_MOD_CRIT_MELEE_RATING_SHORT = 12,
                ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 4.0,
                ITEM_MOD_ATTACK_POWER_SHORT = 1.0,
                ITEM_MOD_FERAL_ATTACK_POWER_SHORT = 1.0,
                ITEM_MOD_STRENGTH_SHORT = 2.0,
                ITEM_MOD_AGILITY_SHORT = 1.6,
                ITEM_MOD_STAMINA_SHORT = 0.6,
            },
        },
        RANGED = {
            label = "Ranged DPS (Hunter)",
            summary = "Hit to cap (9%, or 6% with +5 Bow/Gun) > Agility > Crit > Ranged Attack Power > Intellect",
            weights = {
                ITEM_MOD_HIT_RATING_SHORT = 16,
                ITEM_MOD_HIT_RANGED_RATING_SHORT = 16,
                ITEM_MOD_AGILITY_SHORT = 2.4,
                ITEM_MOD_CRIT_RATING_SHORT = 12,
                ITEM_MOD_CRIT_RANGED_RATING_SHORT = 12,
                ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 3.5,
                ITEM_MOD_ATTACK_POWER_SHORT = 1.0,
                ITEM_MOD_RANGED_ATTACK_POWER_SHORT = 1.0,
                ITEM_MOD_INTELLECT_SHORT = 0.7,
                ITEM_MOD_STAMINA_SHORT = 0.5,
            },
        },
        CASTER = {
            label = "Spell DPS",
            summary = "Spell Hit (to 16% raid / 6% solo) > Spell Power > Spell Crit > Intellect > Stamina / Spirit",
            weights = {
                ITEM_MOD_HIT_SPELL_RATING_SHORT = 14,
                ITEM_MOD_HIT_RATING_SHORT = 14,
                ITEM_MOD_SPELL_POWER_SHORT = 1.4,
                ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 1.4,
                ITEM_MOD_CRIT_SPELL_RATING_SHORT = 10,
                ITEM_MOD_CRIT_RATING_SHORT = 10,
                ITEM_MOD_POWER_REGEN0_SHORT = 1.0,
                ITEM_MOD_MANA_REGENERATION_SHORT = 1.0,
                ITEM_MOD_INTELLECT_SHORT = 0.8,
                ITEM_MOD_SPIRIT_SHORT = 0.3,
                ITEM_MOD_STAMINA_SHORT = 0.5,
            },
        },
        HEALER = {
            label = "Healer",
            summary = "Healing Power > Mp5 / Spirit > Intellect > Spell Crit > Stamina (no hit or defense cap)",
            weights = {
                ITEM_MOD_SPELL_HEALING_DONE_SHORT = 1.5,
                ITEM_MOD_SPELL_POWER_SHORT = 1.3,
                ITEM_MOD_POWER_REGEN0_SHORT = 3.0,
                ITEM_MOD_MANA_REGENERATION_SHORT = 3.0,
                ITEM_MOD_INTELLECT_SHORT = 1.1,
                ITEM_MOD_SPIRIT_SHORT = 1.0,
                ITEM_MOD_CRIT_SPELL_RATING_SHORT = 6,
                ITEM_MOD_STAMINA_SHORT = 0.5,
            },
        },
        TANK = {
            label = "Tank",
            summary = "Weapon Skill (305) > Hit (6%/9%) > Stamina / Armor > Defense (to 440 uncrittable) > Agility / Strength",
            weights = {
                ITEM_MOD_HIT_RATING_SHORT = 14,
                ITEM_MOD_HIT_MELEE_RATING_SHORT = 14,
                ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 2.2,
                ITEM_MOD_STAMINA_SHORT = 2.0,
                ITEM_MOD_AGILITY_SHORT = 1.4,
                ITEM_MOD_STRENGTH_SHORT = 1.3,
                ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 1.5,
                ITEM_MOD_FERAL_ATTACK_POWER_SHORT = 0.5,
                ITEM_MOD_DODGE_RATING_SHORT = 8,
                ITEM_MOD_PARRY_RATING_SHORT = 8,
                ITEM_MOD_BLOCK_RATING_SHORT = 5,
                ITEM_MOD_BLOCK_VALUE_SHORT = 0.5,
                RESISTANCE0_NAME = 0.15,
            },
        },
    },

    -- All 8 Classic Era races (zero TBC Blood Elf / Draenei).
    races = {
        Human = {
            name = "Human", faction = "Alliance",
            headline = "+5 Sword & Mace skill (drops Lv 60 melee hit cap from 9% to 6% and cuts glancing penalty).",
            traits = {
                { name = "Sword & Mace Specialization", role = "PvE Melee / Tank", note = "+5 weapon skill saves 3% hit and cuts raid boss glancing damage loss from ~35% to ~15%." },
                { name = "Diplomacy", role = "Reputation", note = "+10% reputation gains across every Classic faction." },
                { name = "The Human Spirit", role = "Healer / Caster", note = "+5% Spirit boosts out-of-combat regen and Priest/Druid Meditation." },
                { name = "Perception", role = "PvP", note = "Active stealth detection burst (3 min CD)." },
            },
        },
        Dwarf = {
            name = "Dwarf", faction = "Alliance",
            headline = "Stoneform clears Bleed, Poison, and Disease + 10% Armor (top-tier for Hardcore & PvP); +5 Gun skill.",
            traits = {
                { name = "Stoneform", role = "Hardcore / Tank / PvP", note = "Clears bleeds, poisons, and diseases with +10% armor for 8 sec (3 min CD). Life-saver on Hardcore." },
                { name = "Gun Specialization", role = "Hunter", note = "+5 Gun skill drops ranged boss hit cap to 6% with guns." },
                { name = "Frost Resistance", role = "Defensive", note = "+10 passive Frost Resistance (handy in Naxxramas / Sapphiron)." },
                { name = "Find Treasure", role = "World", note = "Tracks nearby chests on the minimap while leveling." },
            },
        },
        NightElf = {
            name = "Night Elf", faction = "Alliance",
            headline = "Quickness (+1% Dodge) for tanks, Shadowmeld for safe out-of-combat drops & PvP drinking.",
            traits = {
                { name = "Quickness", role = "Tank / Solo", note = "+1% passive Dodge." },
                { name = "Shadowmeld", role = "Solo / PvP", note = "Out-of-combat stealth; lets Hunters/Priests/Druids drink safely or wait out patrols." },
                { name = "Nature Resistance", role = "Defensive", note = "+10 passive Nature Resistance (AQ40 / Maraudon)." },
                { name = "Wisp Spirit", role = "Utility", note = "+50% movement speed while dead (Standard Era / SoD)." },
            },
        },
        Gnome = {
            name = "Gnome", faction = "Alliance",
            headline = "+5% Intellect (top Alliance caster/healer racial) and Escape Artist root/snare break.",
            traits = {
                { name = "Expansive Mind", role = "Caster / Healer", note = "+5% total Intellect — scales with raid gear for bigger mana pools and spell crit." },
                { name = "Escape Artist", role = "Hardcore / PvP", note = "Breaks roots and snares on a 1 min CD — huge survival tool on Hardcore." },
                { name = "Engineering Specialization", role = "Profession", note = "+15 Engineering skill cap (315)." },
                { name = "Arcane Resistance", role = "Defensive", note = "+10 passive Arcane Resistance." },
            },
        },
        Orc = {
            name = "Orc", faction = "Horde",
            headline = "+5 Axe skill (best Horde melee/tank racial), 25% stun resist (Hardiness), and Blood Fury burst.",
            traits = {
                { name = "Axe Specialization", role = "PvE Melee / Tank", note = "+5 Axe skill drops raid hit cap from 9% to 6% and cuts glancing damage loss." },
                { name = "Hardiness", role = "PvP / Hardcore", note = "+25% chance to resist Stun effects." },
                { name = "Blood Fury", role = "Melee DPS", note = "+25% base melee attack power for 15 sec (reduces healing taken by 50% for 25 sec — watch in Hardcore!)." },
                { name = "Command", role = "Hunter / Warlock", note = "+5% pet melee damage." },
            },
        },
        Scourge = {
            name = "Undead", faction = "Horde",
            headline = "Will of the Forsaken breaks Fear, Charm, and Sleep; Cannibalize saves downtime while leveling.",
            traits = {
                { name = "Will of the Forsaken", role = "Raid / PvP / Hardcore", note = "Removes and grants 5 sec immunity to Fear, Charm, and Sleep (2 min CD)." },
                { name = "Cannibalize", role = "Leveling", note = "Restores 35% health over 10 sec from Humanoid/Undead corpses (2 min CD)." },
                { name = "Shadow Resistance", role = "Defensive", note = "+10 passive Shadow Resistance." },
                { name = "Underwater Breathing", role = "Hardcore / World", note = "+300% underwater breath duration." },
            },
        },
        Tauren = {
            name = "Tauren", faction = "Horde",
            headline = "+5% total Health (Endurance) and AoE stun (War Stomp) — premier tank & Hardcore safety kit.",
            traits = {
                { name = "Endurance", role = "Tank / Hardcore", note = "+5% total Health — strong survivability boost across leveling and raids." },
                { name = "War Stomp", role = "Hardcore / Tank / PvP", note = "Stuns up to 5 nearby enemies for 2 sec (2 min CD) — clutch interrupt or escape." },
                { name = "Cultivation", role = "Profession", note = "+15 Herbalism skill." },
                { name = "Nature Resistance", role = "Defensive", note = "+10 passive Nature Resistance (AQ40)." },
            },
        },
        Troll = {
            name = "Troll", faction = "Horde",
            headline = "Berserking (10-30% haste burst — #1 PvE caster/healer/hunter CD) + 5% Beast Slaying & +5 Bow skill.",
            traits = {
                { name = "Berserking", role = "PvE DPS / Healer", note = "10% to 30% attack and casting speed burst for 10 sec (3 min CD), scaling with missing health." },
                { name = "Bow Specialization", role = "Hunter", note = "+5 Bow skill drops ranged boss hit cap to 6% with bows." },
                { name = "Beast Slaying", role = "Leveling / Raids", note = "+5% damage dealt to Beasts." },
                { name = "Regeneration", role = "Leveling", note = "+10% health regen; 10% continues during combat." },
            },
        },
    },
}

-- Classic Era weapon skill whitelist (used by Core/SkillScan.lua so Languages,
-- Riding, and Professions are never reported as weapon skills).
TA.Data.WeaponSkills = {
    "Axes", "Two-Handed Axes",
    "Swords", "Two-Handed Swords",
    "Maces", "Two-Handed Maces",
    "Daggers", "Fist Weapons", "Unarmed",
    "Polearms", "Staves",
    "Bows", "Crossbows", "Guns", "Thrown", "Wands",
}

TA.Data.SubTypeToSkill = {
    ["One-Handed Axes"]   = "Axes",
    ["Two-Handed Axes"]   = "Two-Handed Axes",
    ["One-Handed Swords"] = "Swords",
    ["Two-Handed Swords"] = "Two-Handed Swords",
    ["One-Handed Maces"]  = "Maces",
    ["Two-Handed Maces"]  = "Two-Handed Maces",
    ["Daggers"]           = "Daggers",
    ["Fist Weapons"]      = "Fist Weapons",
    ["Polearms"]          = "Polearms",
    ["Staves"]            = "Staves",
    ["Bows"]              = "Bows",
    ["Crossbows"]         = "Crossbows",
    ["Guns"]              = "Guns",
    ["Thrown"]            = "Thrown",
    ["Wands"]             = "Wands",
}

-- Classic Era professions whitelist (9 primary + 3 secondary, cap 300).
TA.Data.Professions = {
    ["Alchemy"]        = { tier = "primary",   cap = 300 },
    ["Blacksmithing"]  = { tier = "primary",   cap = 300 },
    ["Enchanting"]     = { tier = "primary",   cap = 300 },
    ["Engineering"]    = { tier = "primary",   cap = 300 },
    ["Herbalism"]      = { tier = "primary",   cap = 300 },
    ["Leatherworking"] = { tier = "primary",   cap = 300 },
    ["Mining"]         = { tier = "primary",   cap = 300 },
    ["Skinning"]       = { tier = "primary",   cap = 300 },
    ["Tailoring"]      = { tier = "primary",   cap = 300 },
    ["Cooking"]        = { tier = "secondary", cap = 300 },
    ["First Aid"]      = { tier = "secondary", cap = 300 },
    ["Fishing"]        = { tier = "secondary", cap = 300 },
}
