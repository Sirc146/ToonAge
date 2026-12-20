-- ToonAge/Data/Forever/LibraryBooks.lua
--
-- Sourced WoW Forever (1.60.1) collectible Library Books / World Treasures.
-- All classes can collect and turn these in to their faction librarian
-- (Owen Thadd in Undercity / Garion Wendell in Stormwind City) for XP,
-- silver, and milestone gear rewards (10/20/25 books). Mages also unlock
-- the Study spell after turning in their first book.
--
-- Pure data: zero executable logic, zero client API calls.
--
-- Notes:
--   * Keep every book in your bags until turn-in (deleted books cannot be
--     re-looted). You can carry several and turn them all in on one visit.
--   * Only 25 books are needed for all milestone rewards (37 accessible per
--     faction out of 39 live world books; "The Liminal and the Arcane" in
--     Feralas is not in the game yet and is omitted).
--
-- Sources (verified 2026-11-27):
--   * Method WoW Forever Library Books guide
--   * ConquestCapped / Overgear / Space4Games / LFCarry WoW Forever guides
--   * Live Forever 1.60.1 confirmation (Mural of Ta'zo, Orgrimmar 38.7, 78.4)

local TA = ToonAge
TA.Data = TA.Data or {}

local SRC_METHOD = "https://www.method.gg/guides/wow-forever-library-books"
local SRC_S4G    = "https://space4games.com/en/games-en/wow-forever-library-books/"
local SRC_OG     = "https://overgear.com/guides/wow-forever/library-books/"
local SRC_CC     = "https://conquestcapped.com/guides/wow-forever-library-books/"

local function B(key, title, zone, x, y, cont, faction, level, spot, source)
    return {
        key       = key,
        title     = title,
        name      = title,
        zone      = zone,
        x         = x,
        y         = y,
        continent = cont,      -- "KAL" or "EK"
        faction   = faction,   -- "Both", "Horde", or "Alliance"
        level     = level,     -- approximate zone level
        spot      = spot,
        source    = source or SRC_METHOD,
    }
end

TA.Data.ForeverLibraryBooks = {
    meta = {
        version = "1.60.1",
        schema  = "forever-library-books-v1",
        rewardCap = 25,
        sources = { SRC_METHOD, SRC_S4G, SRC_OG, SRC_CC },
    },

    milestones = {
        { count = 1,  title = "Study spell (Mages)",          reward = "Unlocks Mage Study quest at your faction librarian" },
        { count = 10, title = "Friend of the Library",        reward = "Necklace (Scholarly Pendant or Erudite's Amulet)" },
        { count = 20, title = "Greater Friend (Lv 20+)",      reward = "Ring (Field Researcher's Loop or Philanthropist's Ring)" },
        { count = 25, title = "Greater Friend (Lv 35+)",      reward = "Ranged / Shield / Off-hand (Truthseeker's Bow, Crest of Elucidation, or Researcher's Night Light)" },
    },

    books = {
        -- ── Kalimdor (Low -> High) ───────────────────────────────────────
        B("tazo", "The Lessons of Ta'zo",
            "Orgrimmar", 38.7, 78.4, "KAL", "Horde", 1,
            "Valley of Spirits — Mural of Ta'zo stone tablet near Darkbriar Lodge", SRC_METHOD),
        B("narthalas", "Nar'thalas Almanac, Vol. 74",
            "Darkshore", 59.6, 22.2, "KAL", "Both", 14,
            "Ruins of Mathystra (primary Darkshore ruins spawn)", SRC_METHOD),
        B("arcanic_systems", "Arcanic Systems Manual",
            "The Barrens", 56.3, 8.8, "KAL", "Both", 15,
            "The Sludge Fen — oil rig control room", SRC_OG),
        B("baxtan", "Baxtan: On Destructive Magics",
            "The Barrens", 62.7, 36.3, "KAL", "Both", 15,
            "Ratchet — building near Gazlowe / Flight Master", SRC_OG),
        B("dreamers", "Secrets of the Dreamers",
            "The Barrens", 46.0, 36.5, "KAL", "Both", 18,
            "Cave entrance near Lushwater Oasis / Wailing Caverns (interior 52.8, 54.7)", SRC_OG),
        B("fury_of_land", "Fury of the Land",
            "Stonetalon Mountains", 74.4, 85.7, "KAL", "Both", 22,
            "Grimtotem Post — barrel inside a tent", SRC_S4G),
        B("geomancy", "Geomancy: The Stone-Cold Truth",
            "Thousand Needles", 34.0, 40.0, "KAL", "Both", 30,
            "Darkcloud Pinnacle — inside the large hut (rope bridge at 31.9, 38.5)", SRC_METHOD),
        B("demons_and_you", "Demons and You",
            "Desolace", 55.1, 26.2, "KAL", "Both", 34,
            "Thunder Axe Fortress — inner ring building", SRC_S4G),
        B("rwlrwl", "RwlRwlRwlRwl!",
            "Dustwallow Marsh", 57.0, 21.0, "KAL", "Both", 36,
            "Murloc camp furnace area", SRC_S4G),
        B("tidesages", "Legends of the Tidesages",
            "Tanaris", 72.6, 47.8, "KAL", "Both", 45,
            "Lost Rigger Cove — pirate building bookshelf", SRC_S4G),
        B("etiquette", "Everyday Etiquette",
            "Azshara", 20.8, 62.0, "KAL", "Both", 48,
            "Haldarr Encampment — satyr ruins", SRC_S4G),
        B("north_kalimdor", "Northern Kalimdor - A Comprehensive Guide",
            "Felwood", 65.2, 3.2, "KAL", "Both", 52,
            "Timbermaw Hold — tunnel bridge", SRC_S4G),
        B("kaboom", "Ka-Boom!",
            "Winterspring", 60.7, 37.7, "KAL", "Both", 55,
            "Everlook — alchemy shop shelf", SRC_S4G),

        -- ── Eastern Kingdoms (Low -> High) ───────────────────────────────
        B("antonidas", "Archmage Antonidas: The Unabridged Autobiography",
            "Ironforge", 77.8, 11.4, "EK", "Alliance", 1,
            "Hall of Explorers — central library table (Alliance only)", SRC_OG),
        B("apothecary_primer", "The Apothecary's Metaphysical Primer",
            "Tirisfal Glades", 59.5, 52.3, "EK", "Both", 6,
            "Brill — alchemy shop shelf next to Apothecary Johaan", SRC_METHOD),
        B("theocritus", "Archmage Theocritus' Research Journal",
            "Elwynn Forest", 65.4, 70.1, "EK", "Alliance", 10,
            "Tower of Azora — third-floor table (Alliance only)", SRC_METHOD),
        B("ataeric", "Ataeric: On Arcane Curiosities",
            "Silverpine Forest", 43.4, 41.2, "EK", "Horde", 12,
            "The Sepulcher — crypt interior (Horde only)", SRC_METHOD),
        B("dalaran_digest", "The Dalaran Digest, Vol. 23",
            "Silverpine Forest", 63.5, 63.1, "EK", "Both", 15,
            "Ambermill — bookshelf inside the town hall", SRC_METHOD),
        B("rumi", "Rumi of Gnomeregan: The Collected Works",
            "Westfall", 52.7, 53.8, "EK", "Both", 14,
            "Sentinel Hill Inn behind innkeeper (also spawns Loch Modan 35.6, 48.9; counts once)", SRC_METHOD),
        B("bewitchments", "Bewitchments and Glamours",
            "Westfall", 45.4, 70.5, "EK", "Both", 14,
            "Moonbrook — first house on the east side", SRC_METHOD),
        B("runes_sorcerer", "Runes of the Sorcerer-Kings",
            "Loch Modan", 77.5, 14.1, "EK", "Both", 16,
            "Mo'grosh Stronghold — inside the ogre cave (left path)", SRC_METHOD),
        B("crimes_anatomy", "Crimes Against Anatomy",
            "Duskwood", 16.7, 28.5, "EK", "Both", 22,
            "Raven Hill Cemetery — underground western crypt, bottom bench", SRC_METHOD),
        B("goaz_scrolls", "Goaz Scrolls",
            "Wetlands", 33.6, 47.9, "EK", "Both", 24,
            "Whelgar's Excavation Site — lower excavation pit", SRC_METHOD),
        B("defensive_magics", "Defensive Magics 101",
            "Alterac Mountains", 48.5, 57.6, "EK", "Both", 32,
            "Ogre ruins tower", SRC_S4G),
        B("web_of_lies", "A Web of Lies",
            "Arathi Highlands", 73.0, 65.0, "EK", "Both", 34,
            "Witherbark Village — eastern hut", SRC_S4G),
        B("mummies", "Mummies: A Guide to the Unsavory Undead",
            "Badlands", 57.0, 39.0, "EK", "Both", 38,
            "Crypt next to two bodies", SRC_S4G),
        B("basilisks", "Basilisks: Should Petrification be Feared?",
            "Stranglethorn Vale", 41.5, 50.8, "EK", "Both", 38,
            "Crystalvein Mine — wooden platform outside cave (path 37.1, 48.8)", SRC_METHOD),
        B("luddite_pet", "A Luddite's Guide to Caring for Your Demonic Pet",
            "Swamp of Sorrows", 61.0, 22.0, "EK", "Both", 38,
            "Fallow Sanctuary — inside cage (loot through bars or Rusted Cage Key)", SRC_CC),
        B("sanguine_sorcery", "Sanguine Sorcery",
            "Swamp of Sorrows", 70.1, 51.8, "EK", "Both", 42,
            "Top level outside the Temple of Atal'Hakkar", SRC_S4G),
        B("venomous_journeys", "Venomous Journeys",
            "The Hinterlands", 36.0, 72.8, "EK", "Both", 46,
            "Shadra'Alor — ruined pyramid structure", SRC_S4G),
        B("mind_of_metal", "A Mind of Metal",
            "Searing Gorge", 37.8, 49.6, "EK", "Both", 48,
            "Dwarf camp — tent table", SRC_S4G),
        B("conjurers_codex", "Conjurer's Codex",
            "Blasted Lands", 55.4, 32.2, "EK", "Both", 50,
            "Rubble along the road between Dreadmaul Hold and Nethergarde Keep", SRC_CC),
        B("stonewrought_design", "Stonewrought Design",
            "Burning Steppes", 29.1, 28.9, "EK", "Both", 52,
            "Blackrock Mountain — central vault next to Franclorn Forgewright's tomb (BRM 48.6, 64.2)", SRC_CC),
        B("magma_or_lava", "Magma or Lava?",
            "Blackrock Mountain", 48.4, 63.6, "EK", "Both", 52,
            "Blackrock Mountain — platform outside Blackrock Depths past Lothos Riftwaker", SRC_METHOD),
        B("undead_potatoes", "Undead Potatoes",
            "Western Plaguelands", 38.3, 54.6, "EK", "Both", 52,
            "Felstone Field — farmhouse 2nd floor", SRC_S4G),
        B("necromancy_101", "Necromancy 101",
            "Western Plaguelands", 69.4, 72.8, "EK", "Both", 54,
            "Caer Darrow — upstairs near Scholomance", SRC_S4G),
        B("scourge_menace", "Scourge: Undead Menace or Misunderstood?",
            "Eastern Plaguelands", 26.5, 15.0, "EK", "Both", 56,
            "Stratholme bridge approach", SRC_S4G),
        B("knight_and_lady", "The Knight and the Lady",
            "Eastern Plaguelands", 47.3, 42.3, "EK", "Both", 56,
            "Burned-down house by the lake", SRC_S4G),
        B("study_of_light", "A Study of the Light",
            "Eastern Plaguelands", 71.8, 48.2, "EK", "Both", 56,
            "Light's Hope Chapel — rear interior", SRC_S4G),
    },
}
