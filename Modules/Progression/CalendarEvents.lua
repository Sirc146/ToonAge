-- ToonAge/Modules/Progression/CalendarEvents.lua  (ALL 5 FLAVORS)
--
-- Upcoming world events, bonus-XP windows, and actionable reward focus.
-- Reads the live client calendar via C_Calendar + C_DateAndTime when exposed
-- and pairs detected events with flavor-specific reward/buff guidance.
-- Never invents dates or leaks Retail currencies into Classic/Forever.

local TA = ToonAge
local U = TA and TA.Utils

local M = {}
TA.CalendarEvents = M
TA:RegisterModule("CalendarEvents", M)

local CACHE_TTL = 15

local function IsSecret(v)
    if v == nil then return false end
    if U and U.IsSecret and U.IsSecret(v) then return true end
    if issecretvalue and issecretvalue(v) then return true end
    return false
end

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local res = { pcall(fn, ...) }
    if not res[1] then return nil end
    return select(2, unpack(res))
end

local function PlainStr(v)
    if v == nil or IsSecret(v) or type(v) ~= "string" then return nil end
    return v
end

local function PlainNum(v)
    if v == nil or IsSecret(v) then return nil end
    local n = tonumber(v)
    if type(n) == "number" and not IsSecret(n) then return n end
    return nil
end

local function CurrentFlavor()
    if TA.IsForever then return "forever" end
    if TA.IsTBC then return "tbc" end
    if TA.IsMists then return "mists" end
    if TA.IsVanilla then return "vanilla" end
    if TA.IsRetail then return "retail" end
    if type(TA.flavor) == "string" and TA.flavor ~= "" then
        return TA.flavor:lower()
    end
    return "retail"
end

-- Ordered specifically so more-precise titles (e.g. Turbulent Timeways)
-- match before broader patterns (e.g. Timewalking).
M.CATALOG = {
    {
        id = "darkmoon_faire",
        name = "Darkmoon Faire",
        patterns = { "darkmoon faire" },
        tags = { "XP", "Rep", "Professions", "Gear" },
        flavors = {
            retail = {
                xpBonus = 10, repBonus = 10, highlight = true,
                focus = "+10% XP & Rep (Carousel WHEE! / Darkmoon Top Hat) + monthly profession skill quests & Prize Tickets.",
            },
            mists = {
                xpBonus = 10, repBonus = 10, highlight = true,
                focus = "+10% XP & Rep (Carousel WHEE! / Darkmoon Top Hat) + monthly profession skill quests & Prize Tickets.",
            },
            forever = {
                xpBonus = 0, repBonus = 0, highlight = true,
                focus = "Sayge +10% Damage fortune (choices 1, 1 - 2h open-world/dungeon buff) + 50-ticket 14-slot bag & Darkmoon Decks.",
            },
            tbc = {
                xpBonus = 0, repBonus = 0, highlight = true,
                focus = "Sayge +10% Damage fortune (choices 1, 1 - 2h open-world/dungeon buff) + 50-ticket 14-slot bag & Darkmoon Decks.",
            },
            vanilla = {
                xpBonus = 0, repBonus = 0, highlight = true,
                focus = "Sayge +10% Damage fortune (choices 1, 1 - 2h open-world/dungeon buff) + 50-ticket 14-slot bag & Darkmoon Decks.",
            },
        },
    },
    {
        id = "wow_anniversary",
        name = "WoW Anniversary",
        patterns = { "anniversary" },
        tags = { "XP", "Rep", "Tokens", "Gear" },
        flavors = {
            retail = {
                xpBonus = 10, repBonus = 10, highlight = true,
                focus = "+10%-20% XP & Rep celebration buff, daily Celebrate Good Fun!, Celebration Tokens, bosses & catch-up rewards.",
            },
            mists = {
                xpBonus = 10, repBonus = 10, highlight = true,
                focus = "Anniversary celebration XP/Rep buff and seasonal rewards (check in-game mail/vendor).",
            },
            forever = {
                xpBonus = 10, repBonus = 10, highlight = true,
                focus = "Anniversary celebration XP/Rep buff and seasonal rewards (check in-game mail/vendor).",
            },
            tbc = {
                xpBonus = 10, repBonus = 10, highlight = true,
                focus = "Anniversary celebration XP/Rep buff and seasonal rewards (check in-game mail/vendor).",
            },
            vanilla = {
                xpBonus = 10, repBonus = 10, highlight = true,
                focus = "Anniversary celebration XP/Rep buff and seasonal rewards (check in-game mail/vendor).",
            },
        },
    },
    {
        id = "turbulent_timeways",
        name = "Turbulent Timeways",
        patterns = { "turbulent timeways" },
        tags = { "XP", "Timewalking", "Gear" },
        flavors = {
            retail = {
                xpBonus = 30, repBonus = 0, highlight = true,
                focus = "Run 4 Timewalking dungeons for Mastery of the Timeways (+30% XP); stacks with Darkmoon Faire & Warband Mentor.",
            },
        },
    },
    {
        id = "winds_of_fortune",
        name = "Winds of Mysterious Fortune",
        patterns = { "winds of mysterious fortune", "winds of wisdom" },
        tags = { "XP", "Rep", "AltLeveling" },
        flavors = {
            retail = {
                xpBonus = 20, repBonus = 50, highlight = true,
                focus = "+20% XP (+10% more from Mysterious Wisdom potions) & +50% Rep; farm Mysterious Satchels while leveling alts.",
            },
        },
    },
    {
        id = "joyous_journeys",
        name = "Joyous Journeys",
        patterns = { "joyous journeys" },
        tags = { "XP", "AltLeveling" },
        flavors = {
            mists = {
                xpBonus = 50, repBonus = 0, highlight = true,
                focus = "+50% server-wide XP buff active - prime window for alt leveling.",
            },
            tbc = {
                xpBonus = 50, repBonus = 0, highlight = true,
                focus = "+50% server-wide XP buff active - prime window for alt leveling.",
            },
            vanilla = {
                xpBonus = 50, repBonus = 0, highlight = true,
                focus = "+50% server-wide XP buff active - prime window for alt leveling.",
            },
            forever = {
                xpBonus = 50, repBonus = 0, highlight = true,
                focus = "+50% server-wide XP buff active - prime window for alt leveling.",
            },
        },
    },
    {
        id = "midsummer",
        name = "Midsummer Fire Festival",
        patterns = { "midsummer" },
        tags = { "XP", "Boss", "Cosmetic" },
        flavors = {
            retail = {
                xpBonus = 10, repBonus = 0, highlight = true,
                focus = "+10% XP (Ribbon Dance at bonfire Ribbon Pole, up to 60m) + fast bonfire honoring/extinguishing XP & Ahune loot.",
            },
            mists = {
                xpBonus = 10, repBonus = 0, highlight = true,
                focus = "+10% XP (Ribbon Dance at bonfire Ribbon Pole, up to 60m) + fast bonfire honoring/extinguishing XP & Ahune loot.",
            },
            forever = {
                xpBonus = 10, repBonus = 0, highlight = true,
                focus = "+10% XP (Ribbon Dance at bonfire Ribbon Pole, up to 60m) + fast bonfire honoring/extinguishing XP & Ahune loot.",
            },
            tbc = {
                xpBonus = 10, repBonus = 0, highlight = true,
                focus = "+10% XP (Ribbon Dance at bonfire Ribbon Pole, up to 60m) + fast bonfire honoring/extinguishing XP & Ahune loot.",
            },
            vanilla = {
                xpBonus = 10, repBonus = 0, highlight = true,
                focus = "+10% XP (Ribbon Dance at bonfire Ribbon Pole, up to 60m) + fast bonfire honoring/extinguishing XP.",
            },
        },
    },
    {
        id = "hallows_end",
        name = "Hallow's End",
        patterns = { "hallow's end", "hallows end" },
        tags = { "XP", "Rep", "Boss" },
        flavors = {
            retail = {
                xpBonus = 10, repBonus = 10, highlight = true,
                focus = "+10% XP & Rep (Wickerman Grim Visage/Unburdened, 2h) + candy bucket XP & Headless Horseman drops.",
            },
            mists = {
                xpBonus = 10, repBonus = 10, highlight = true,
                focus = "+10% XP & Rep (Wickerman Grim Visage/Unburdened, 2h) + candy bucket XP & Headless Horseman drops.",
            },
            forever = {
                xpBonus = 0, repBonus = 0, highlight = false,
                focus = "Wickerman's Ember (+25% Stamina/Spirit regen, 2h) + seasonal quests, masks & treats.",
            },
            tbc = {
                xpBonus = 0, repBonus = 0, highlight = false,
                focus = "Wickerman's Ember (+25% Stamina/Spirit regen, 2h) + Headless Horseman rings/drops & treats.",
            },
            vanilla = {
                xpBonus = 0, repBonus = 0, highlight = false,
                focus = "Wickerman's Ember (+25% Stamina/Spirit regen, 2h) + seasonal quests, masks & treats.",
            },
        },
    },
    {
        id = "pilgrims_bounty",
        name = "Pilgrim's Bounty",
        patterns = { "pilgrim's bounty", "pilgrims bounty" },
        tags = { "Rep", "Cooking" },
        flavors = {
            retail = {
                xpBonus = 0, repBonus = 10, highlight = true,
                focus = "+10% Reputation (The Spirit of Sharing, 1h) + fast Cooking skillups to 300+.",
            },
            mists = {
                xpBonus = 0, repBonus = 10, highlight = true,
                focus = "+10% Reputation (The Spirit of Sharing, 1h) + fast Cooking skillups.",
            },
        },
    },
    {
        id = "lunar_festival",
        name = "Lunar Festival",
        patterns = { "lunar festival" },
        tags = { "XP", "Exploration", "Cosmetic" },
        flavors = {
            retail = {
                xpBonus = 0, repBonus = 0, highlight = false,
                focus = "Fast zero-combat Elder exploration XP & Coins of Ancestry across Azeroth.",
            },
            mists = {
                xpBonus = 0, repBonus = 0, highlight = false,
                focus = "Fast zero-combat Elder exploration XP & Coins of Ancestry across Azeroth.",
            },
            forever = {
                xpBonus = 0, repBonus = 0, highlight = false,
                focus = "Fast zero-combat Elder exploration XP & Coins of Ancestry across Azeroth.",
            },
            tbc = {
                xpBonus = 0, repBonus = 0, highlight = false,
                focus = "Fast zero-combat Elder exploration XP & Coins of Ancestry across Azeroth.",
            },
            vanilla = {
                xpBonus = 0, repBonus = 0, highlight = false,
                focus = "Fast zero-combat Elder exploration XP & Coins of Ancestry across Azeroth.",
            },
        },
    },
    {
        id = "timewalking",
        name = "Timewalking Dungeon Event",
        patterns = { "timewalking" },
        tags = { "XP", "Gear", "Badges" },
        flavors = {
            retail = {
                xpBonus = 0, repBonus = 0, highlight = true,
                focus = "Fast dungeon XP, weekly Timewalking cache quest, Timewarped Badges & heirloom upgrades.",
            },
        },
    },
    {
        id = "pet_battle_bonus",
        name = "Pet Battle Bonus Event",
        patterns = { "pet battle bonus" },
        tags = { "PetXP", "AltLeveling" },
        flavors = {
            retail = {
                xpBonus = 0, repBonus = 0, highlight = false,
                focus = "+50% Battle Pet XP - stack with Safari Hat for rapid pet & alt leveling.",
            },
        },
    },
    {
        id = "weekly_bonus_event",
        name = "Weekly Bonus Event",
        patterns = { "world quest bonus", "battleground bonus", "dungeon event" },
        tags = { "Rep", "Honor", "Loot" },
        flavors = {
            retail = {
                xpBonus = 0, repBonus = 50, highlight = false,
                focus = "Weekly bonus event quest & +50% bonus rep/honor/loot.",
            },
        },
    },
    {
        id = "brewfest",
        name = "Brewfest",
        patterns = { "brewfest" },
        tags = { "Boss", "Mount", "Trinkets" },
        flavors = {
            retail  = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Coren Direbrew daily queue for mounts, heirloom tokens & Brewfest Prize Tokens." },
            mists   = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Coren Direbrew daily queue for trinkets, mounts & Brewfest Prize Tokens." },
            tbc     = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Coren Direbrew trinkets/mounts & daily Brewfest barker quests." },
            forever = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Seasonal Brewfest quests, tokens & novelty rewards." },
            vanilla = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Seasonal Brewfest quests, tokens & novelty rewards." },
        },
    },
    {
        id = "winter_veil",
        name = "Feast of Winter Veil",
        patterns = { "winter veil" },
        tags = { "Cosmetic", "Gifts" },
        flavors = {
            retail  = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Smokywood Pastures gifts, Grumpus daily & Winter Veil quests." },
            mists   = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Smokywood Pastures gifts, Metzen quest & Winter Veil collectibles." },
            tbc     = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Smokywood Pastures gifts, Metzen quest & Winter Veil recipes." },
            forever = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Smokywood Pastures gifts, Metzen quest & Winter Veil recipes." },
            vanilla = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Smokywood Pastures gifts, Metzen quest & Winter Veil recipes." },
        },
    },
    {
        id = "love_in_the_air",
        name = "Love is in the Air",
        patterns = { "love is in the air" },
        tags = { "Boss", "Neck", "Mount" },
        flavors = {
            retail  = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Crown Chemical Co. daily queue for mounts, tokens & catch-up necks." },
            mists   = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Crown Chemical Co. daily queue for necks, mounts & Love Tokens." },
            tbc     = { xpBonus = 0, repBonus = 0, highlight = false, focus = "City guard token turn-ins for stat perfumes, colognes & seasonal rewards." },
            forever = { xpBonus = 0, repBonus = 0, highlight = false, focus = "City guard token turn-ins for +30 stat/spell/attack perfumes/colognes." },
            vanilla = { xpBonus = 0, repBonus = 0, highlight = false, focus = "City guard token turn-ins for seasonal buffs & rewards." },
        },
    },
    {
        id = "noblegarden",
        name = "Noblegarden",
        patterns = { "noblegarden" },
        tags = { "Mount", "Cosmetic" },
        flavors = {
            retail  = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Egg hunt for Noblegarden Chocolates, mounts, pets & cosmetics." },
            mists   = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Egg hunt for Noblegarden Chocolates, Swift Springstrider & cosmetics." },
            tbc     = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Starter-town egg hunt for seasonal items & cosmetics." },
            forever = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Starter-town egg hunt for seasonal items & cosmetics." },
            vanilla = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Starter-town egg hunt for seasonal items & cosmetics." },
        },
    },
    {
        id = "childrens_week",
        name = "Children's Week",
        patterns = { "children's week", "childrens week" },
        tags = { "Pets", "Quests" },
        flavors = {
            retail  = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Quick orphanage tour quests for companion pets & achievements." },
            mists   = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Quick orphanage tour quests for companion pets & achievements." },
            tbc     = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Shattrath & Azeroth orphanage quests for companion pets." },
            forever = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Stormwind/Orgrimmar orphanage quest chain for a companion pet." },
            vanilla = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Stormwind/Orgrimmar orphanage quest chain for a companion pet." },
        },
    },
    {
        id = "stv_fishing",
        name = "Stranglethorn Fishing Extravaganza",
        patterns = { "fishing extravaganza" },
        tags = { "Fishing", "Gear" },
        flavors = {
            retail  = { xpBonus = 0, repBonus = 0, highlight = false, focus = "Sunday Booty Bay contest for Dread Pirate Ring heirloom (+5% XP no longer; Heirloom ring)." },
            forever = { xpBonus = 0, repBonus = 0, highlight = true, focus = "Sunday Booty Bay contest for Arcanite Fishing Pole (+35 Fishing) or Hook of the Master Angler." },
            tbc     = { xpBonus = 0, repBonus = 0, highlight = true, focus = "Sunday Booty Bay contest for Arcanite Fishing Pole (+35 Fishing) or Hook of the Master Angler." },
            vanilla = { xpBonus = 0, repBonus = 0, highlight = true, focus = "Sunday Booty Bay contest for Arcanite Fishing Pole (+35 Fishing) or Hook of the Master Angler." },
        },
    },
}

--- Match a calendar event title to this flavor's reward focus metadata.
--- @param title string
--- @param flavor string|nil
--- @return table|nil
function M:GetCatalogMatch(title, flavor)
    if type(title) ~= "string" or IsSecret(title) or title == "" then return nil end
    local low = title:lower()
    local fl = (type(flavor) == "string" and flavor ~= "") and flavor:lower() or CurrentFlavor()

    for _, entry in ipairs(M.CATALOG) do
        local matched = false
        for _, pat in ipairs(entry.patterns or {}) do
            if low:find(pat, 1, true) then
                matched = true
                break
            end
        end
        if matched then
            local spec = entry.flavors and entry.flavors[fl]
            if spec then
                return {
                    id        = entry.id,
                    name      = entry.name,
                    tags      = entry.tags,
                    xpBonus   = spec.xpBonus or 0,
                    repBonus  = spec.repBonus or 0,
                    focus     = spec.focus,
                    highlight = (spec.highlight == true),
                }
            end
            return nil
        end
    end
    return nil
end

function M:FormatBadges(rec)
    local out = {}
    if (rec.xpBonus or 0) > 0 then
        out[#out + 1] = string.format("[+%d%% XP]", rec.xpBonus)
    end
    if (rec.repBonus or 0) > 0 then
        out[#out + 1] = string.format("[+%d%% Rep]", rec.repBonus)
    end
    if #out == 0 and rec.highlight then
        out[#out + 1] = "[Focus]"
    end
    return table.concat(out, " ")
end

local function DetectOverlaps(events, lookaheadDays)
    local bonusEvents = {}
    for _, ev in ipairs(events) do
        if (ev.xpBonus or 0) > 0 or (ev.repBonus or 0) > 0 then
            bonusEvents[#bonusEvents + 1] = ev
        end
    end
    if #bonusEvents < 2 then return {} end

    local overlaps = {}
    local cur = nil
    for day = 0, lookaheadDays do
        local present = {}
        local keyParts = {}
        local totalXP, totalRep = 0, 0
        for _, ev in ipairs(bonusEvents) do
            if ev.startDayOffset <= day and day <= ev.endDayOffset then
                present[#present + 1] = ev
                keyParts[#keyParts + 1] = ev.id or ev.title
                totalXP = totalXP + (ev.xpBonus or 0)
                totalRep = totalRep + (ev.repBonus or 0)
            end
        end
        if #present >= 2 then
            table.sort(keyParts)
            local sig = table.concat(keyParts, "|")
            if cur and cur._sig == sig and cur.endDayOffset == day - 1 then
                cur.endDayOffset = day
            else
                if cur then overlaps[#overlaps + 1] = cur end
                local names = {}
                for _, ev in ipairs(present) do
                    local pct = {}
                    if (ev.xpBonus or 0) > 0 then pct[#pct + 1] = string.format("+%d%% XP", ev.xpBonus) end
                    if (ev.repBonus or 0) > 0 then pct[#pct + 1] = string.format("+%d%% Rep", ev.repBonus) end
                    names[#names + 1] = string.format("%s (%s)", ev.title, table.concat(pct, ", "))
                end
                local totals = {}
                if totalXP > 0 then totals[#totals + 1] = string.format("+%d%% event XP", totalXP) end
                if totalRep > 0 then totals[#totals + 1] = string.format("+%d%% event Rep", totalRep) end
                local prefix = (day == 0)
                    and "Bonus stack active"
                    or string.format("Upcoming stack in %dd", day)
                cur = {
                    _sig           = sig,
                    isActive       = (day == 0),
                    startDayOffset = day,
                    endDayOffset   = day,
                    daysUntil      = day,
                    totalXP        = totalXP,
                    totalRep       = totalRep,
                    summary        = string.format("%s: %s = %s",
                        prefix, table.concat(names, " + "), table.concat(totals, ", ")),
                }
            end
        elseif cur then
            overlaps[#overlaps + 1] = cur
            cur = nil
        end
    end
    if cur then overlaps[#overlaps + 1] = cur end
    return overlaps
end

--- Scan live C_Calendar events for active and upcoming windows.
--- Returns { available, flavor, active = {}, upcoming = {}, overlaps = {} }.
function M:ScanEvents(lookaheadDays, forceRefresh)
    lookaheadDays = tonumber(lookaheadDays) or 30
    if lookaheadDays < 1 then lookaheadDays = 1 end
    local fl = CurrentFlavor()
    local now = (type(GetTime) == "function" and SafeCall(GetTime)) or 0

    if not forceRefresh and self._cache
       and self._cache.flavor == fl
       and self._cache.lookahead == lookaheadDays
       and type(now) == "number"
       and (now - (self._cache.time or 0)) < CACHE_TTL then
        return self._cache.data
    end

    if not (C_Calendar
            and type(C_Calendar.GetMonthInfo) == "function"
            and type(C_Calendar.GetNumDayEvents) == "function"
            and type(C_Calendar.GetDayEvent) == "function"
            and C_DateAndTime
            and type(C_DateAndTime.GetCurrentCalendarTime) == "function") then
        local out = {
            available = false,
            flavor    = fl,
            reason    = "Calendar API unavailable on this client.",
            active    = {},
            upcoming  = {},
            overlaps  = {},
        }
        return out
    end

    local nowCal = SafeCall(C_DateAndTime.GetCurrentCalendarTime)
    local todayDay = type(nowCal) == "table" and PlainNum(nowCal.monthDay) or nil
    if not todayDay or todayDay < 1 then
        return {
            available = false,
            flavor    = fl,
            reason    = "Current calendar date unavailable.",
            active    = {},
            upcoming  = {},
            overlaps  = {},
        }
    end

    local mi0 = SafeCall(C_Calendar.GetMonthInfo, 0)
    local numDays0 = (type(mi0) == "table" and PlainNum(mi0.numDays)) or 31
    if numDays0 < todayDay then numDays0 = todayDay end

    local seen = {}
    local ordered = {}

    local function ScanDay(monthOffset, day, dayOffset)
        local n = PlainNum(SafeCall(C_Calendar.GetNumDayEvents, monthOffset, day)) or 0
        for i = 1, n do
            local ev = SafeCall(C_Calendar.GetDayEvent, monthOffset, day, i)
            if type(ev) == "table" then
                local title = PlainStr(ev.title)
                local calType = PlainStr(ev.calendarType)
                local eventID = PlainNum(ev.eventID)
                if title and title ~= "" then
                    local match = self:GetCatalogMatch(title, fl)
                    if calType == "HOLIDAY" or calType == "SYSTEM" or match ~= nil then
                        local key = eventID and (tostring(eventID) .. ":" .. title:lower()) or ("t:" .. title:lower())
                        local rec = seen[key]
                        if not rec then
                            rec = {
                                key            = key,
                                id             = match and match.id or nil,
                                eventID        = eventID,
                                title          = title,
                                calendarType   = calType or "HOLIDAY",
                                startDayOffset = dayOffset,
                                endDayOffset   = dayOffset,
                                xpBonus        = match and match.xpBonus or 0,
                                repBonus       = match and match.repBonus or 0,
                                focus          = match and match.focus or nil,
                                highlight      = match and match.highlight or false,
                            }
                            rec.badges = self:FormatBadges(rec)
                            seen[key] = rec
                            ordered[#ordered + 1] = rec
                        else
                            if dayOffset < rec.startDayOffset then rec.startDayOffset = dayOffset end
                            if dayOffset > rec.endDayOffset   then rec.endDayOffset   = dayOffset end
                        end
                    end
                end
            end
        end
    end

    local maxDay0 = math.min(numDays0, todayDay + lookaheadDays)
    for d = todayDay, maxDay0 do
        ScanDay(0, d, d - todayDay)
    end

    local rem = lookaheadDays - (numDays0 - todayDay)
    if rem > 0 then
        local mi1 = SafeCall(C_Calendar.GetMonthInfo, 1)
        local numDays1 = (type(mi1) == "table" and PlainNum(mi1.numDays)) or 31
        local maxDay1 = math.min(numDays1, rem)
        for d = 1, maxDay1 do
            ScanDay(1, d, (numDays0 - todayDay) + d)
        end
    end

    local active, upcoming = {}, {}
    for _, rec in ipairs(ordered) do
        if rec.startDayOffset == 0 then
            rec.isActive = true
            rec.daysUntil = 0
            rec.daysLeft = rec.endDayOffset
            active[#active + 1] = rec
        else
            rec.isActive = false
            rec.daysUntil = rec.startDayOffset
            rec.durationDays = rec.endDayOffset - rec.startDayOffset + 1
            upcoming[#upcoming + 1] = rec
        end
    end

    table.sort(active, function(a, b)
        if (a.highlight and 1 or 0) ~= (b.highlight and 1 or 0) then
            return a.highlight
        end
        local ba, bb = (a.xpBonus + a.repBonus), (b.xpBonus + b.repBonus)
        if ba ~= bb then return ba > bb end
        if a.daysLeft ~= b.daysLeft then return a.daysLeft < b.daysLeft end
        return a.title < b.title
    end)

    table.sort(upcoming, function(a, b)
        if a.daysUntil ~= b.daysUntil then return a.daysUntil < b.daysUntil end
        if (a.highlight and 1 or 0) ~= (b.highlight and 1 or 0) then
            return a.highlight
        end
        local ba, bb = (a.xpBonus + a.repBonus), (b.xpBonus + b.repBonus)
        if ba ~= bb then return ba > bb end
        return a.title < b.title
    end)

    local overlaps = DetectOverlaps(ordered, lookaheadDays)
    local out = {
        available = true,
        flavor    = fl,
        active    = active,
        upcoming  = upcoming,
        overlaps  = overlaps,
    }
    self._cache = {
        flavor    = fl,
        lookahead = lookaheadDays,
        time      = type(now) == "number" and now or 0,
        data      = out,
    }
    return out
end

function M:BuildReport(lookaheadDays)
    lookaheadDays = tonumber(lookaheadDays) or 30
    local res = self:ScanEvents(lookaheadDays)
    local lines = {}
    lines[#lines + 1] = string.format("-- ToonAge Upcoming Events & Bonus XP (%s, next %dd) --",
        tostring(res.flavor or CurrentFlavor()), lookaheadDays)

    if not res.available then
        lines[#lines + 1] = tostring(res.reason or "Calendar API unavailable on this client.")
        return table.concat(lines, "\n")
    end

    if #res.overlaps > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "== Bonus Stack Windows =="
        for _, ov in ipairs(res.overlaps) do
            lines[#lines + 1] = "  * " .. ov.summary
        end
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "== Active Now =="
    if #res.active == 0 then
        lines[#lines + 1] = "  (none reported on the client calendar today)"
    else
        for _, ev in ipairs(res.active) do
            local badge = (ev.badges and ev.badges ~= "") and (ev.badges .. " ") or ""
            local left = (ev.daysLeft == 0) and "ends today" or string.format("%dd left", ev.daysLeft)
            lines[#lines + 1] = string.format("  * %s%s (%s)", badge, ev.title, left)
            if ev.focus then
                lines[#lines + 1] = "      Focus: " .. ev.focus
            end
        end
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = string.format("== Upcoming (Next %d Days) ==", lookaheadDays)
    if #res.upcoming == 0 then
        lines[#lines + 1] = "  (none in the next " .. tostring(lookaheadDays) .. " days)"
    else
        for _, ev in ipairs(res.upcoming) do
            local badge = (ev.badges and ev.badges ~= "") and (ev.badges .. " ") or ""
            lines[#lines + 1] = string.format("  * %s%s — in %dd (%dd span)",
                badge, ev.title, ev.daysUntil, ev.durationDays or 1)
            if ev.focus then
                lines[#lines + 1] = "      Focus: " .. ev.focus
            end
        end
    end

    return table.concat(lines, "\n")
end

function M:ShowReport(lookaheadDays)
    local report = self:BuildReport(lookaheadDays)
    if TA and TA.ShowCopyWindow then
        TA:ShowCopyWindow("Upcoming Events & Bonus XP", report)
        return
    end
    for line in report:gmatch("[^\r\n]+") do
        TA:Raw(TA.LOG.OUTPUT, line)
    end
end

function M:OnEvent(event)
    if event == "CALENDAR_UPDATE_EVENT_LIST" or event == "PLAYER_ENTERING_WORLD" then
        self._cache = nil
        if TA.UI and (TA.UI.activeTab == "now" or TA.UI.activeTab == "weekly") and TA.QueueUIRefresh then
            TA:QueueUIRefresh(event)
        end
    end
end

function M:Init()
    if C_Calendar and type(C_Calendar.OpenCalendar) == "function" then
        pcall(C_Calendar.OpenCalendar)
    end
    if TA.RegisterEvent then
        TA:RegisterEvent("CALENDAR_UPDATE_EVENT_LIST")
    end
end

M.Events = {
    "CALENDAR_UPDATE_EVENT_LIST",
}

M.SlashCommands = {
    events = function(self, args)
        local days = tonumber(args)
        self:ShowReport(days)
    end,
    calendar = function(self, args)
        local days = tonumber(args)
        self:ShowReport(days)
    end,
}

return M
