-- ToonAge/Data/Forever/ProfessionPins.lua
--
-- Sourced WoW Classic / Forever (1.60.1) per-profession trainer, Expert
-- skill-book vendor, and Artisan questgiver coordinates for 1-click pinning
-- from the Professions tab.
--
-- Pure data: zero executable logic, zero client API calls.
--
-- Tier buckets match ProfessionBoard.TrainerReminder caps:
--   * cap 75  -> "journeyman" (next cap 150)
--   * cap 150 -> "expert"     (next cap 225: Expert trainer or Secondary book vendor)
--   * cap 225 -> "artisan"    (next cap 300: Artisan trainer or Secondary questgiver)
--   * cap 300 -> "trainer"    (nearest capital / Artisan trainer for recipes)
--
-- Sources (verified 2026-11-27):
--   * Wowhead Classic / WoW-Professions / Warcraft Tavern trainer & book guides
--   * Icy Veins WoW Forever librarian pages (Owen Thadd 211022, Garion Wendell 211033)

local TA = ToonAge
TA.Data = TA.Data or {}

local SRC_WP = "https://www.wow-professions.com/classic/"
local SRC_WT = "https://www.warcrafttavern.com/wow-classic/guides/"
local SRC_IV = "https://db.icy-veins.com/wow-forever/"

local function P(npc, zone, x, y, cont, detail, source)
    return {
        npc       = npc,
        name      = npc .. " (" .. zone .. ")",
        zone      = zone,
        x         = x,
        y         = y,
        continent = cont,
        detail    = detail,
        source    = source or SRC_WP,
    }
end

TA.Data.ForeverProfessionPins = {
    meta = {
        version = "1.60.1",
        schema  = "forever-profession-pins-v1",
        sources = { SRC_WP, SRC_WT, SRC_IV },
    },

    -- Indexed by profession name -> tier ("journeyman" | "expert" | "artisan" | "trainer")
    -- -> faction ("Horde" | "Alliance") -> list of candidate stops.
    -- Gathering trainers in capitals train all tiers up to Artisan (300), so
    -- they use the shared "all" bucket.
    professions = {
        -- ── Primary Gathering (capital trainers cover Apprentice -> Artisan 300) ──
        Skinning = {
            all = {
                Horde = {
                    P("Thuwd", "Orgrimmar", 63.2, 45.2, "KAL", "Skinning Trainer (1-300) — The Drag", SRC_WT),
                },
                Alliance = {
                    P("Balthus Stoneflayer", "Ironforge", 40.2, 32.0, "EK", "Skinning Trainer (1-300) — The Great Forge", SRC_WT),
                },
            },
        },
        Mining = {
            all = {
                Horde = {
                    P("Makaru", "Orgrimmar", 73.0, 26.4, "KAL", "Mining Trainer (1-300) — Valley of Honor", SRC_WT),
                },
                Alliance = {
                    P("Geofram Bouldertoe", "Ironforge", 50.1, 26.2, "EK", "Mining Trainer (1-300) — The Great Forge", SRC_WT),
                },
            },
        },
        Herbalism = {
            all = {
                Horde = {
                    P("Jandi", "Orgrimmar", 55.4, 39.4, "KAL", "Herbalism Trainer (1-300) — The Drag", SRC_WT),
                },
                Alliance = {
                    P("Reyna Stonebranch", "Ironforge", 56.1, 59.6, "EK", "Herbalism Trainer (1-300) — The Great Forge", SRC_WT),
                },
            },
        },

        -- ── Primary Crafting (Expert 225 & Artisan 300 trainers) ──────────────
        Tailoring = {
            journeyman = {
                Horde = {
                    P("Magar", "Orgrimmar", 63.6, 49.9, "KAL", "Tailoring Trainer (up to 225) — The Drag", SRC_WP),
                    P("Josef Gregorian", "Undercity", 70.6, 30.4, "EK", "Expert Tailoring Trainer — Magic Quarter", SRC_WP),
                },
                Alliance = {
                    P("Georgio Bolero", "Stormwind City", 43.2, 73.6, "EK", "Expert Tailoring Trainer — Mage Quarter", SRC_WP),
                },
            },
            expert = {
                Horde = {
                    P("Magar", "Orgrimmar", 63.6, 49.9, "KAL", "Expert Tailoring Trainer (225) — The Drag", SRC_WP),
                    P("Josef Gregorian", "Undercity", 70.6, 30.4, "EK", "Expert Tailoring Trainer (225) — Magic Quarter", SRC_WP),
                },
                Alliance = {
                    P("Georgio Bolero", "Stormwind City", 43.2, 73.6, "EK", "Expert Tailoring Trainer (225) — Mage Quarter", SRC_WP),
                },
            },
            artisan = {
                Horde = {
                    P("Daryl Stack", "Hillsbrad Foothills", 63.6, 20.8, "EK", "Artisan Tailoring Trainer (300) — Tarren Mill", SRC_WP),
                },
                Alliance = {
                    P("Timothy Worthington", "Dustwallow Marsh", 66.2, 51.6, "KAL", "Artisan Tailoring Trainer (300) — Theramore Isle", SRC_WP),
                },
            },
        },
        Alchemy = {
            expert = {
                Horde = {
                    P("Doctor Herbert Halsey", "Undercity", 47.6, 73.0, "EK", "Expert Alchemy Trainer (225) — Apothecarium", SRC_WP),
                },
                Alliance = {
                    P("Ainethil", "Darnassus", 55.0, 23.4, "KAL", "Expert Alchemy Trainer (225) — Craftsmen's Terrace", SRC_WP),
                },
            },
            artisan = {
                Horde = {
                    P("Rogvar", "Swamp of Sorrows", 48.4, 55.5, "EK", "Artisan Alchemy Trainer (300) — Stonard", SRC_WP),
                },
                Alliance = {
                    P("Kylanna Windwhisper", "Feralas", 32.6, 43.8, "KAL", "Artisan Alchemy Trainer (300) — Feathermoon Stronghold", SRC_WP),
                },
            },
        },
        Blacksmithing = {
            expert = {
                Horde = {
                    P("Saru Steelfury", "Orgrimmar", 82.4, 23.5, "KAL", "Expert Blacksmithing Trainer (225) — Valley of Honor", SRC_WP),
                },
                Alliance = {
                    P("Bengus Deepforge", "Ironforge", 52.6, 40.8, "EK", "Expert Blacksmithing Trainer (225) — The Great Forge", SRC_WP),
                },
            },
            artisan = {
                Horde = {
                    P("Brikk Keencraft", "Stranglethorn Vale", 29.0, 75.4, "EK", "Artisan Blacksmithing Trainer (300) — Booty Bay", SRC_WP),
                },
                Alliance = {
                    P("Brikk Keencraft", "Stranglethorn Vale", 29.0, 75.4, "EK", "Artisan Blacksmithing Trainer (300) — Booty Bay", SRC_WP),
                },
            },
        },
        Enchanting = {
            expert = {
                Horde = {
                    P("Hgarth", "Stonetalon Mountains", 49.2, 57.2, "KAL", "Expert Enchanting Trainer (225) — Sun Rock Retreat", SRC_WP),
                },
                Alliance = {
                    P("Kitta Firewind", "Elwynn Forest", 64.9, 70.7, "EK", "Expert Enchanting Trainer (225) — Tower of Azora", SRC_WP),
                },
            },
            artisan = {
                Horde = {
                    P("Annora (Uldaman)", "Badlands", 65.3, 42.6, "EK", "Artisan Enchanting Trainer (300) — inside Uldaman (back entrance)", SRC_WP),
                },
                Alliance = {
                    P("Annora (Uldaman)", "Badlands", 65.3, 42.6, "EK", "Artisan Enchanting Trainer (300) — inside Uldaman (back entrance)", SRC_WP),
                },
            },
        },
        Engineering = {
            expert = {
                Horde = {
                    P("Roxxik", "Orgrimmar", 75.4, 24.8, "KAL", "Expert Engineering Trainer (225) — Valley of Honor", SRC_WP),
                },
                Alliance = {
                    P("Springspindle Fizzlegear", "Ironforge", 68.8, 45.2, "EK", "Expert Engineering Trainer (225) — Tinker Town", SRC_WP),
                },
            },
            artisan = {
                Horde = {
                    P("Buzzek Bracketswing", "Tanaris", 52.2, 27.5, "KAL", "Artisan Engineering Trainer (300) — Gadgetzan", SRC_WP),
                },
                Alliance = {
                    P("Buzzek Bracketswing", "Tanaris", 52.2, 27.5, "KAL", "Artisan Engineering Trainer (300) — Gadgetzan", SRC_WP),
                },
            },
        },
        Leatherworking = {
            expert = {
                Horde = {
                    P("Una", "Thunder Bluff", 45.0, 38.0, "KAL", "Expert Leatherworking Trainer (225) — Middle Rise", SRC_WP),
                },
                Alliance = {
                    P("Telonis", "Darnassus", 63.0, 39.0, "KAL", "Expert Leatherworking Trainer (225) — Craftsmen's Terrace", SRC_WP),
                },
            },
            artisan = {
                Horde = {
                    P("Hahrana Ironhide", "Feralas", 74.4, 43.1, "KAL", "Artisan Leatherworking Trainer (300) — Camp Mojache", SRC_WP),
                },
                Alliance = {
                    P("Drakk Stonehand", "The Hinterlands", 13.4, 43.5, "EK", "Artisan Leatherworking Trainer (300) — Aerie Peak", SRC_WP),
                },
            },
        },

        -- ── Secondary Skills (Trainers + Expert Books + Artisan Quests) ──────
        ["First Aid"] = {
            journeyman = {
                Horde = {
                    P("Arnok", "Orgrimmar", 34.2, 84.6, "KAL", "First Aid Trainer (up to 150) — Valley of Spirits", SRC_WT),
                },
                Alliance = {
                    P("Shaina Fuller", "Stormwind City", 42.8, 26.6, "EK", "First Aid Trainer (up to 150) — Cathedral of Light", SRC_WT),
                },
            },
            expert = {
                Horde = {
                    P("Balai Lok'Wein", "Dustwallow Marsh", 36.5, 30.4, "KAL", "Book: Expert First Aid - Under Wraps (225) — Brackenwall Village", SRC_WP),
                },
                Alliance = {
                    P("Deneb Walker", "Arathi Highlands", 27.0, 58.8, "EK", "Book: Expert First Aid - Under Wraps (225) — Stromgarde Keep", SRC_WP),
                },
            },
            artisan = {
                Horde = {
                    P("Doctor Gregory Victor", "Arathi Highlands", 73.3, 36.8, "EK", "Artisan First Aid Quest (Triage, Lv 35) — Hammerfall", SRC_WP),
                },
                Alliance = {
                    P("Doctor Gustaf VanHowzen", "Dustwallow Marsh", 67.8, 48.9, "KAL", "Artisan First Aid Quest (Triage, Lv 35) — Theramore Isle", SRC_WP),
                },
            },
        },
        Cooking = {
            journeyman = {
                Horde = {
                    P("Zamja", "Orgrimmar", 57.4, 54.0, "KAL", "Cooking Trainer (up to 150) — The Drag", SRC_WT),
                },
                Alliance = {
                    P("Stephen Ryback", "Stormwind City", 75.6, 37.0, "EK", "Cooking Trainer (up to 150) — Pig and Whistle Tavern", SRC_WT),
                },
            },
            expert = {
                Horde = {
                    P("Wulan", "Desolace", 26.2, 69.8, "KAL", "Book: Expert Cookbook (225) — Shadowprey Village", SRC_WP),
                },
                Alliance = {
                    P("Shandrina", "Ashenvale", 50.1, 65.5, "KAL", "Book: Expert Cookbook (225) — Silverwind Refuge / Mystral Lake", SRC_WP),
                },
            },
            artisan = {
                Horde = {
                    P("Dirge Quikcleave", "Tanaris", 52.6, 28.3, "KAL", "Artisan Cooking Quest (Clamlette Surprise, Lv 35) — Gadgetzan", SRC_WP),
                },
                Alliance = {
                    P("Dirge Quikcleave", "Tanaris", 52.6, 28.3, "KAL", "Artisan Cooking Quest (Clamlette Surprise, Lv 35) — Gadgetzan", SRC_WP),
                },
            },
        },
        Fishing = {
            journeyman = {
                Horde = {
                    P("Lumak", "Orgrimmar", 69.8, 29.2, "KAL", "Fishing Trainer (up to 150) — Valley of Honor", SRC_WT),
                },
                Alliance = {
                    P("Arnold Leland", "Stormwind City", 45.8, 58.2, "EK", "Fishing Trainer (up to 150) — The Canals", SRC_WT),
                },
            },
            expert = {
                Horde = {
                    P("Old Man Heming", "Stranglethorn Vale", 27.4, 77.2, "EK", "Book: Expert Fishing - The Bass and You (225) — Booty Bay", SRC_WP),
                },
                Alliance = {
                    P("Old Man Heming", "Stranglethorn Vale", 27.4, 77.2, "EK", "Book: Expert Fishing - The Bass and You (225) — Booty Bay", SRC_WP),
                },
            },
            artisan = {
                Horde = {
                    P("Nat Pagle", "Dustwallow Marsh", 58.5, 50.0, "KAL", "Artisan Fishing Quest (Nat Pagle, Angler Extreme, Lv 35)", SRC_WP),
                },
                Alliance = {
                    P("Nat Pagle", "Dustwallow Marsh", 58.5, 50.0, "KAL", "Artisan Fishing Quest (Nat Pagle, Angler Extreme, Lv 35)", SRC_WP),
                },
            },
        },

        -- ── Forever Mage Secondary: Comprehension -> Faction Library ─────────
        Comprehension = {
            all = {
                Horde = {
                    P("Owen Thadd", "Undercity", 73.7, 33.1, "EK", "Horde Library (Study & Book Turn-ins) — Magic Quarter", SRC_IV .. "npcs/211022"),
                },
                Alliance = {
                    P("Garion Wendell", "Stormwind City", 49.0, 86.5, "EK", "Alliance Library (Study & Book Turn-ins) — Mage Quarter", SRC_IV .. "npcs/211033"),
                },
            },
        },
    },
}
