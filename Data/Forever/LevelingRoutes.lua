-- ToonAge/Data/Forever/LevelingRoutes.lua  (FOREVER ONLY)
--
-- Sourced advisory 1-60 low-travel leveling routes for WoW Forever (1.60.1).
-- These are recommended zone transition ranges for fixed-level zones to cut
-- down walking, boat rides, and continent switching -- NOT timed XP/hr records.
--
-- Public sources:
--   https://foreverdb.net/guide/leveling
--   https://metabot.gg/en/wow-forever/guides/leveling-route-1-60
--   https://theforeverguides.com/leveling/starting-zones/
--   https://theforeverguides.com/leveling/alliance/
--   https://theforeverguides.com/leveling/
--
-- Pure data table: no client API calls, no quest IDs, no invented XP metrics.

local TA = ToonAge
TA.Data = TA.Data or {}

TA.Data.ForeverLevelingRoutes = {
    schema   = "forever-leveling-routes-v1",
    advisory = true,
    sources  = {
        "https://foreverdb.net/guide/leveling",
        "https://metabot.gg/en/wow-forever/guides/leveling-route-1-60",
        "https://theforeverguides.com/leveling/starting-zones/",
        "https://theforeverguides.com/leveling/alliance/",
        "https://theforeverguides.com/leveling/",
    },
    caveat = "Travel-minimizing recommended transitions for fixed-level zones, not timed XP/hr records. Move zones when questing slows.",

    -- Forever-exclusive zone overlays documented by Forever guides.
    -- Exact client subzone/quest brackets remain advisory until harvested.
    foreverExclusiveZones = {
        { name = "Zephras Isle", bracket = "1-12",  mapID = 2521, note = "Skyborne starting zone (High Order / Windshaper)" },
        { name = "Riverglades",  bracket = "TBD",   note = "Forever-exclusive zone overlay" },
        { name = "Shen'dralas",  bracket = "TBD",   note = "Forever-exclusive zone overlay" },
        { name = "Hyjal",        bracket = "TBD",   note = "Forever-exclusive zone overlay" },
        { name = "Dalaran",      bracket = "TBD",   note = "Forever-exclusive zone overlay" },
    },

    tips = {
        "Stay on your starting continent whenever practical to avoid long boat/zeppelin runs.",
        "Complete nearby quest groups together before returning to a hub.",
        "Grab all instance quests before entering a dungeon (lower dungeon kill XP, 5 entries/hr, no XP if a party member is 12+ levels above mobs).",
        "Keep your Hearthstone bound near your current level bracket to cut return trips.",
        "Unlock flight paths along your route as you pass each hub.",
        "Stack Cozy Sleeping Bag (+3% XP), Well-Fed (+5% kill XP), and rested XP whenever leveling.",
    },

    -- Regional 30-60 spines shared after race opening routes (1-30).
    routes = {
        alliance_ek = {
            { min = 30, max = 35, zone = "Stranglethorn Vale" },
            { min = 35, max = 40, zone = "Stranglethorn Vale", note = "Continue northern and central quests" },
            { min = 40, max = 45, zone = "Stranglethorn Vale", note = "Finish suitable southern and Booty Bay quests" },
            { min = 45, max = 50, zone = "Tanaris" },
            { min = 50, max = 55, zone = "Un'Goro Crater" },
            { min = 55, max = 60, zone = "Silithus" },
        },
        kalimdor_alliance = {
            { min = 30, max = 35, zone = "Desolace" },
            { min = 35, max = 40, zone = "Desolace / Feralas", note = "Stay in Kalimdor; avoid Eastern Kingdoms crossing" },
            { min = 40, max = 45, zone = "Feralas" },
            { min = 45, max = 50, zone = "Tanaris" },
            { min = 50, max = 55, zone = "Un'Goro Crater" },
            { min = 55, max = 60, zone = "Silithus" },
        },
        kalimdor_horde = {
            { min = 30, max = 35, zone = "Thousand Needles" },
            { min = 35, max = 40, zone = "Dustwallow Marsh" },
            { min = 40, max = 45, zone = "Stranglethorn Vale", alt = "Dustwallow Marsh", note = "Or finish suitable remaining Dustwallow quests" },
            { min = 45, max = 50, zone = "Tanaris" },
            { min = 50, max = 55, zone = "Un'Goro Crater" },
            { min = 55, max = 60, zone = "Eastern Plaguelands", alt = "Silithus", note = "Eastern Plaguelands for quest density, or Silithus to stay in Kalimdor" },
        },
        horde_ek = {
            { min = 30, max = 35, zone = "Arathi Highlands" },
            { min = 35, max = 40, zone = "Stranglethorn Vale" },
            { min = 40, max = 45, zone = "Stranglethorn Vale", note = "Continue suitable quests" },
            { min = 45, max = 50, zone = "The Hinterlands" },
            { min = 50, max = 55, zone = "Western Plaguelands" },
            { min = 55, max = 60, zone = "Eastern Plaguelands" },
        },
    },

    -- 10 playable race openers (1-30) mapped onto regional 30-60 spines.
    races = {
        HUMAN = {
            label   = "Human",
            faction = "Alliance",
            region  = "Alliance Eastern Kingdoms",
            spine   = "alliance_ek",
            opener  = {
                { min = 1,  max = 12, zone = "Elwynn Forest" },
                { min = 12, max = 18, zone = "Westfall" },
                { min = 18, max = 23, zone = "Redridge Mountains" },
                { min = 23, max = 30, zone = "Duskwood" },
            },
        },
        DWARF = {
            label   = "Dwarf",
            faction = "Alliance",
            region  = "Alliance Eastern Kingdoms",
            spine   = "alliance_ek",
            opener  = {
                { min = 1,  max = 12, zone = "Dun Morogh" },
                { min = 12, max = 20, zone = "Loch Modan" },
                { min = 20, max = 25, zone = "Wetlands" },
                { min = 25, max = 30, zone = "Duskwood" },
            },
        },
        GNOME = {
            label   = "Gnome",
            faction = "Alliance",
            region  = "Alliance Eastern Kingdoms",
            spine   = "alliance_ek",
            opener  = {
                { min = 1,  max = 12, zone = "Dun Morogh" },
                { min = 12, max = 20, zone = "Loch Modan" },
                { min = 20, max = 25, zone = "Wetlands" },
                { min = 25, max = 30, zone = "Duskwood" },
            },
        },
        NIGHTELF = {
            label   = "Night Elf",
            faction = "Alliance",
            region  = "Kalimdor (Alliance)",
            spine   = "kalimdor_alliance",
            opener  = {
                { min = 1,  max = 12, zone = "Teldrassil" },
                { min = 12, max = 20, zone = "Darkshore" },
                { min = 20, max = 26, zone = "Ashenvale" },
                { min = 26, max = 30, zone = "Stonetalon Mountains" },
            },
        },
        HIGHORDER = {
            label           = "High Order Skyborne",
            faction         = "Alliance",
            region          = "Alliance Eastern Kingdoms",
            spine           = "alliance_ek",
            unverifiedToken = true,
            note            = "Suggested Alliance continuation after Zephras Isle (not yet timed).",
            opener          = {
                { min = 1,  max = 12, zone = "Zephras Isle" },
                { min = 12, max = 18, zone = "Westfall" },
                { min = 18, max = 23, zone = "Redridge Mountains" },
                { min = 23, max = 30, zone = "Duskwood" },
            },
        },
        ORC = {
            label   = "Orc",
            faction = "Horde",
            region  = "Kalimdor (Horde)",
            spine   = "kalimdor_horde",
            opener  = {
                { min = 1,  max = 12, zone = "Durotar" },
                { min = 12, max = 25, zone = "The Barrens" },
                { min = 25, max = 30, zone = "Thousand Needles" },
            },
        },
        TROLL = {
            label   = "Troll",
            faction = "Horde",
            region  = "Kalimdor (Horde)",
            spine   = "kalimdor_horde",
            opener  = {
                { min = 1,  max = 12, zone = "Durotar" },
                { min = 12, max = 25, zone = "The Barrens" },
                { min = 25, max = 30, zone = "Thousand Needles" },
            },
        },
        TAUREN = {
            label   = "Tauren",
            faction = "Horde",
            region  = "Kalimdor (Horde)",
            spine   = "kalimdor_horde",
            opener  = {
                { min = 1,  max = 12, zone = "Mulgore" },
                { min = 12, max = 25, zone = "The Barrens" },
                { min = 25, max = 30, zone = "Thousand Needles" },
            },
        },
        SCOURGE = {
            label   = "Undead",
            faction = "Horde",
            region  = "Horde Eastern Kingdoms",
            spine   = "horde_ek",
            opener  = {
                { min = 1,  max = 12, zone = "Tirisfal Glades" },
                { min = 12, max = 20, zone = "Silverpine Forest" },
                { min = 20, max = 30, zone = "Hillsbrad Foothills" },
            },
        },
        WINDSHAPER = {
            label           = "Windshaper Skyborne",
            faction         = "Horde",
            region          = "Kalimdor (Horde)",
            spine           = "kalimdor_horde",
            unverifiedToken = true,
            note            = "Suggested low-travel Horde continuation after Zephras Isle (not yet timed).",
            opener          = {
                { min = 1,  max = 12, zone = "Zephras Isle" },
                { min = 12, max = 25, zone = "The Barrens" },
                { min = 25, max = 30, zone = "Thousand Needles" },
            },
        },
    },
}
