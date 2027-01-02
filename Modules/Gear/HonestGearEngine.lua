-- ToonAge/Modules/Gear/HonestGearEngine.lua
-- Phase 1 Honest Gear Evaluation Engine (Forever-first, 7-version architecture)
--
-- Design contract (Docs/MASTER_README.md):
--   * Zero baked-in BiS claims or hidden stat weights. Scores exist ONLY from
--     user-supplied Pawn:v1: strings with { source, date, bracket, build } meta.
--   * Coexist and suppress duplicate tooltip % lines via AddonBridge:HasGearScorer().
--     Stat deltas, cap warnings, set-bonus warnings, Unique-Equipped conflicts,
--     and unscoreable Use/Proc flags always remain visible.
--   * Pair-slot math: 2H vs MH+OH combined; 1H vs worn 2H pairs with best usable
--     bag OH ("with [Bag OH]") or warns "needs off-hand"; Rings/Trinkets show BOTH
--     slots and check Unique-Equipped conflicts.
--   * Staleness: flag [Stale] after 30 days OR client build change, whichever first.
--   * Live cap checks (Forever caps explicitly marked UNVERIFIED until harvested)
--     and live tooltip set-bonus parsing (zero static set DB).
--   * Unbound alt BoE scanning (ilvl-only fallback labeled honestly when alt has
--     no weights) + Legacy gear/repair perk prep (never fabricates ranks).
--   * Zero OnUpdate polling, lazy evaluation, debounced events, combat-safe,
--     secret-value safe, zero obfuscation, zero external calls.

local TA = ToonAge or {}
ToonAge = TA

local M = {}
TA.HonestGear = M
if type(TA.RegisterModule) == "function" then
    TA:RegisterModule("HonestGearEngine", M)
end

M.SCHEMA_VERSION = 1
M.STALE_DAYS     = 30
M.STALE_SECONDS  = M.STALE_DAYS * 86400

local GREEN = { 0.30, 0.92, 0.40 }
local GREY  = { 0.68, 0.70, 0.74 }
local RED   = { 1.00, 0.35, 0.30 }
local AMBER = { 0.96, 0.74, 0.24 }
local CYAN  = { 0.38, 0.86, 0.96 }

-- ── Slot & Usability Tables ──────────────────────────────────────────────────

local EQUIP_SLOTS = {
    INVTYPE_HEAD           = { 1 },
    INVTYPE_NECK           = { 2 },
    INVTYPE_SHOULDER       = { 3 },
    INVTYPE_CHEST          = { 5 },
    INVTYPE_ROBE           = { 5 },
    INVTYPE_WAIST          = { 6 },
    INVTYPE_LEGS           = { 7 },
    INVTYPE_FEET           = { 8 },
    INVTYPE_WRIST          = { 9 },
    INVTYPE_HAND           = { 10 },
    INVTYPE_FINGER         = { 11, 12 },
    INVTYPE_TRINKET        = { 13, 14 },
    INVTYPE_CLOAK          = { 15 },
    INVTYPE_WEAPON         = { 16, 17 },
    INVTYPE_2HWEAPON       = { 16 },
    INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_WEAPONOFFHAND  = { 17 },
    INVTYPE_SHIELD         = { 17 },
    INVTYPE_HOLDABLE       = { 17 },
    INVTYPE_RANGED         = { 18 },
    INVTYPE_RANGEDRIGHT    = { 18 },
    INVTYPE_THROWN         = { 18 },
    INVTYPE_RELIC          = { 18 },
}

local SLOT_NAMES = {
    [1]  = "Head",      [2]  = "Neck",     [3]  = "Shoulder",
    [5]  = "Chest",     [6]  = "Waist",    [7]  = "Legs",
    [8]  = "Feet",      [9]  = "Wrist",    [10] = "Hands",
    [11] = "Ring 1",    [12] = "Ring 2",   [13] = "Trinket 1",
    [14] = "Trinket 2", [15] = "Back",     [16] = "Main Hand",
    [17] = "Off Hand",  [18] = "Ranged",
}

local PAIR_PARTNER = {
    [11] = 12, [12] = 11,
    [13] = 14, [14] = 13,
    [16] = 17, [17] = 16,
}

local CLASS_MAX_ARMOR = {
    MAGE = 1, PRIEST = 1, WARLOCK = 1,
    ROGUE = 2, DRUID = 2, MONK = 2, DEMONHUNTER = 2,
    HUNTER = 3, SHAMAN = 3, EVOKER = 3,
    WARRIOR = 4, PALADIN = 4, DEATHKNIGHT = 4,
}
local CLASS_SHIELDS    = { WARRIOR = true, PALADIN = true, SHAMAN = true }
local CLASS_DUAL_WIELD = {
    WARRIOR = true, ROGUE = true, HUNTER = true, SHAMAN = true,
    DEATHKNIGHT = true, MONK = true, DEMONHUNTER = true,
}
local CLASS_WEAPONS = {
    WARRIOR = { [0]=true, [1]=true, [2]=true, [3]=true, [4]=true, [5]=true, [6]=true, [7]=true, [8]=true, [10]=true, [13]=true, [15]=true, [16]=true, [18]=true },
    PALADIN = { [0]=true, [1]=true, [4]=true, [5]=true, [6]=true, [7]=true, [8]=true },
    HUNTER  = { [0]=true, [1]=true, [2]=true, [3]=true, [6]=true, [7]=true, [8]=true, [10]=true, [13]=true, [15]=true, [18]=true },
    ROGUE   = { [2]=true, [3]=true, [4]=true, [7]=true, [13]=true, [15]=true, [16]=true, [18]=true },
    PRIEST  = { [4]=true, [10]=true, [15]=true, [19]=true },
    SHAMAN  = { [0]=true, [1]=true, [4]=true, [5]=true, [10]=true, [13]=true, [15]=true },
    MAGE    = { [7]=true, [10]=true, [15]=true, [19]=true },
    WARLOCK = { [7]=true, [10]=true, [15]=true, [19]=true },
    DRUID   = { [4]=true, [5]=true, [10]=true, [13]=true, [15]=true },
}

-- ── Pawn:v1: Key Mapping ─────────────────────────────────────────────────────

local PAWN_IGNORED_KEYS = {
    color = true, role = true, unenchanted = true,
    donotshow1hupgrades = true, donotshow2hupgrades = true,
    provider = true, percharacteroptions = true, isbuiltin = true,
    class = true, spec = true, normalized = true, version = true,
}

local PAWN_KEY_MAP = {
    Strength          = "ITEM_MOD_STRENGTH_SHORT",
    Agility           = "ITEM_MOD_AGILITY_SHORT",
    Stamina           = "ITEM_MOD_STAMINA_SHORT",
    Intellect         = "ITEM_MOD_INTELLECT_SHORT",
    Spirit            = "ITEM_MOD_SPIRIT_SHORT",
    Armor             = "RESISTANCE0_NAME",
    AttackPower       = "ITEM_MOD_ATTACK_POWER_SHORT",
    FeralAttackPower  = "ITEM_MOD_FERAL_ATTACK_POWER_SHORT",
    RangedAttackPower = "ITEM_MOD_RANGED_ATTACK_POWER_SHORT",
    SpellPower        = "ITEM_MOD_SPELL_POWER_SHORT",
    SpellDamage       = "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT",
    Healing           = "ITEM_MOD_SPELL_HEALING_DONE_SHORT",
    FireSpellDamage   = "ITEM_MOD_FIRE_DAMAGE_DONE_SHORT",
    FrostSpellDamage  = "ITEM_MOD_FROST_DAMAGE_DONE_SHORT",
    ShadowSpellDamage = "ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT",
    ArcaneSpellDamage = "ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT",
    NatureSpellDamage = "ITEM_MOD_NATURE_DAMAGE_DONE_SHORT",
    HolySpellDamage   = "ITEM_MOD_HOLY_DAMAGE_DONE_SHORT",
    CritRating        = "ITEM_MOD_CRIT_RATING_SHORT",
    HitRating         = "ITEM_MOD_HIT_RATING_SHORT",
    HasteRating       = "ITEM_MOD_HASTE_RATING_SHORT",
    ExpertiseRating   = "ITEM_MOD_EXPERTISE_RATING_SHORT",
    DefenseRating     = "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT",
    DodgeRating       = "ITEM_MOD_DODGE_RATING_SHORT",
    ParryRating       = "ITEM_MOD_PARRY_RATING_SHORT",
    BlockRating       = "ITEM_MOD_BLOCK_RATING_SHORT",
    BlockValue        = "ITEM_MOD_BLOCK_VALUE_SHORT",
    ResilienceRating  = "ITEM_MOD_RESILIENCE_RATING_SHORT",
    Mp5               = "ITEM_MOD_POWER_REGEN0_SHORT",
    ManaRegen         = "ITEM_MOD_MANA_REGENERATION_SHORT",
    Dps               = "ITEM_MOD_DAMAGE_PER_SECOND_SHORT",
    MeleeDps          = "ITEM_MOD_DAMAGE_PER_SECOND_SHORT",
    WeaponDps         = "ITEM_MOD_DAMAGE_PER_SECOND_SHORT",
    RangedDps         = "ITEM_MOD_DAMAGE_PER_SECOND_SHORT",
    ArmorPenetration  = "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT",
    SpellPenetration  = "ITEM_MOD_SPELL_PENETRATION_SHORT",
    MasteryRating     = "ITEM_MOD_MASTERY_RATING_SHORT",
    Versatility       = "ITEM_MOD_VERSATILITY",
    Health            = "ITEM_MOD_HEALTH_SHORT",
    Mana              = "ITEM_MOD_MANA_SHORT",
}

local STAT_LABELS = {
    ITEM_MOD_STRENGTH_SHORT               = "Str",
    ITEM_MOD_AGILITY_SHORT                = "Agi",
    ITEM_MOD_STAMINA_SHORT                = "Stam",
    ITEM_MOD_INTELLECT_SHORT              = "Int",
    ITEM_MOD_SPIRIT_SHORT                 = "Spirit",
    RESISTANCE0_NAME                      = "Armor",
    ITEM_MOD_ATTACK_POWER_SHORT           = "AP",
    ITEM_MOD_FERAL_ATTACK_POWER_SHORT     = "Feral AP",
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT    = "RAP",
    ITEM_MOD_SPELL_POWER_SHORT            = "Spell Power",
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT      = "Spell Dmg",
    ITEM_MOD_SPELL_HEALING_DONE_SHORT     = "Healing",
    ITEM_MOD_FIRE_DAMAGE_DONE_SHORT       = "Fire Dmg",
    ITEM_MOD_FROST_DAMAGE_DONE_SHORT      = "Frost Dmg",
    ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT     = "Shadow Dmg",
    ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT     = "Arcane Dmg",
    ITEM_MOD_NATURE_DAMAGE_DONE_SHORT     = "Nature Dmg",
    ITEM_MOD_HOLY_DAMAGE_DONE_SHORT       = "Holy Dmg",
    ITEM_MOD_CRIT_RATING_SHORT            = "Crit",
    ITEM_MOD_HIT_RATING_SHORT             = "Hit",
    ITEM_MOD_HASTE_RATING_SHORT           = "Haste",
    ITEM_MOD_EXPERTISE_RATING_SHORT       = "Expertise",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT   = "Defense",
    ITEM_MOD_DODGE_RATING_SHORT           = "Dodge",
    ITEM_MOD_PARRY_RATING_SHORT           = "Parry",
    ITEM_MOD_BLOCK_RATING_SHORT           = "Block",
    ITEM_MOD_BLOCK_VALUE_SHORT            = "Block Val",
    ITEM_MOD_RESILIENCE_RATING_SHORT      = "Resil",
    ITEM_MOD_POWER_REGEN0_SHORT           = "MP5",
    ITEM_MOD_MANA_REGENERATION_SHORT      = "MP5",
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT      = "DPS",
    ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = "ArP",
    ITEM_MOD_SPELL_PENETRATION_SHORT      = "Spell Pen",
    ITEM_MOD_MASTERY_RATING_SHORT         = "Mastery",
    ITEM_MOD_VERSATILITY                  = "Vers",
    ITEM_MOD_HEALTH_SHORT                 = "HP",
    ITEM_MOD_MANA_SHORT                   = "Mana",
}

-- Per-flavor cap references. Any cap not harvested in the running client stays
-- explicitly marked verified = false and renders "(UNVERIFIED)".
local FLAVOR_CAPS = {
    forever = {
        { id = "spell_hit", label = "Spell Hit", statKey = "ITEM_MOD_HIT_RATING_SHORT", target = 17, verified = false, api = "GetSpellHitModifier" },
        { id = "melee_hit", label = "Melee Hit", statKey = "ITEM_MOD_HIT_RATING_SHORT", target = 9,  verified = false, api = "GetHitModifier" },
    },
    vanilla = {
        { id = "spell_hit", label = "Spell Hit", statKey = "ITEM_MOD_HIT_RATING_SHORT", target = 16, verified = true, api = "GetSpellHitModifier" },
        { id = "melee_hit", label = "Melee Hit", statKey = "ITEM_MOD_HIT_RATING_SHORT", target = 9,  verified = true, api = "GetHitModifier" },
    },
    tbc = {
        { id = "spell_hit", label = "Spell Hit", statKey = "ITEM_MOD_HIT_RATING_SHORT",       target = 16,  verified = true, api = "GetSpellHitModifier" },
        { id = "melee_hit", label = "Melee Hit", statKey = "ITEM_MOD_HIT_RATING_SHORT",       target = 9,   verified = true, api = "GetHitModifier" },
        { id = "expertise", label = "Expertise", statKey = "ITEM_MOD_EXPERTISE_RATING_SHORT", target = 6.5, verified = true, api = "GetExpertise" },
    },
}

-- ── Safe helpers ─────────────────────────────────────────────────────────────

local function Try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local res = { pcall(fn, ...) }
    if not res[1] then return nil end
    return select(2, unpack(res))
end

local function Secret(v)
    if v == nil then return false end
    if TA.Utils and type(TA.Utils.IsSecret) == "function" then
        local ok, s = pcall(TA.Utils.IsSecret, v)
        if ok and s == true then return true end
    end
    if type(issecretvalue) == "function" then
        local ok, s = pcall(issecretvalue, v)
        if ok and s == true then return true end
    end
    return false
end

local function PlainNum(v)
    if v == nil or Secret(v) then return nil end
    return tonumber(tostring(v))
end

local function PlainStr(v)
    if v == nil or Secret(v) or type(v) ~= "string" then return nil end
    return v
end

local function InCombat()
    if type(InCombatLockdown) ~= "function" then return false end
    local ok, locked = pcall(InCombatLockdown)
    return ok and locked == true or false
end

local function ItemIDFromLink(link)
    local s = PlainStr(link)
    if not s then return nil end
    return tonumber(s:match("item:(%d+)"))
end

local function ParseDateToEpoch(str)
    if type(str) ~= "string" then return nil end
    local y, m, d = str:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not (y and m and d and type(time) == "function") then return nil end
    local ok, ts = pcall(time, {
        year = tonumber(y), month = tonumber(m), day = tonumber(d),
        hour = 12, min = 0, sec = 0,
    })
    return (ok and type(ts) == "number") and ts or nil
end

local function TodayStr()
    if type(date) == "function" then
        local ok, s = pcall(date, "%Y-%m-%d")
        if ok and type(s) == "string" then return s end
    end
    return "unknown"
end

local function NowEpoch()
    if type(time) == "function" then
        local ok, t = pcall(time)
        if ok and type(t) == "number" then return t end
    end
    return 0
end

local function Trim(s)
    if type(s) ~= "string" then return "" end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function RoundPct(itemScore, baseScore)
    if baseScore > 0 then
        return math.floor(((itemScore - baseScore) / baseScore * 100) + 0.5)
    elseif itemScore > 0 then
        return 100
    end
    return 0
end

local function FormatPct(pct)
    if pct > 0 then return string.format("+%d%%", pct) end
    if pct < 0 then return string.format("%d%%", pct) end
    return "0%"
end

-- ── Identity & Schema-Versioned Account Store ────────────────────────────────

function M:CurrentFlavor()
    return (type(TA.flavor) == "string" and TA.flavor ~= "") and TA.flavor or "unknown"
end

function M:CurrentBuild()
    if type(GetBuildInfo) ~= "function" then return nil end
    local ok, _ver, build = pcall(GetBuildInfo)
    if ok and not Secret(build) and build ~= nil then
        local s = tostring(build)
        if s ~= "" then return s end
    end
    return nil
end

function M:CurrentPlayerIdentity()
    local classToken, specKey, level, faction, realm, name
    local C = TA.Compat
    if C and type(C.UnitClass) == "function" then
        local ok, _loc, tok = pcall(C.UnitClass, "player")
        if ok then classToken = PlainStr(tok) end
    end
    if not classToken and type(UnitClass) == "function" then
        local ok, _loc, tok = pcall(UnitClass, "player")
        if ok then classToken = PlainStr(tok) end
    end
    if TA.Utils and type(TA.Utils.GetPlayerSpec) == "function" then
        local ok, _idx, sName = pcall(TA.Utils.GetPlayerSpec)
        if ok then specKey = PlainStr(sName) end
    end
    level = PlainNum(Try(UnitLevel, "player"))
    if C and type(C.PlayerFaction) == "function" then
        faction = PlainStr(Try(C.PlayerFaction))
    end
    if not faction and type(UnitFactionGroup) == "function" then
        faction = PlainStr(Try(UnitFactionGroup, "player"))
    end
    realm = PlainStr(Try(GetRealmName)) or ""
    name = PlainStr(Try(UnitName, "player")) or "Unknown"
    local charKey = name .. "-" .. realm
    return {
        classToken = classToken,
        specKey    = (specKey and specKey ~= "") and specKey or "DEFAULT",
        level      = level,
        faction    = faction,
        realm      = realm,
        name       = name,
        charKey    = charKey,
    }
end

function M:EnsureStore()
    TA.db = TA.db or {}
    local store = TA.db.honestGearWeights
    if type(store) ~= "table" then
        store = {
            schemaVersion = M.SCHEMA_VERSION,
            profiles      = {},
            altRoster     = {},
        }
        TA.db.honestGearWeights = store
    else
        -- Additive migration: never drop unknown keys so downgrades stay intact.
        if type(store.schemaVersion) ~= "number" then
            store.schemaVersion = M.SCHEMA_VERSION
        end
        if type(store.profiles) ~= "table" then store.profiles = {} end
        if type(store.altRoster) ~= "table" then store.altRoster = {} end
    end
    return store
end

local function NormalizeSpecKey(specKey)
    local s = Trim(tostring(specKey or "DEFAULT"))
    if s == "" then return "DEFAULT" end
    return s:upper()
end

function M:GetProfile(flavor, classToken, specKey)
    if not (flavor and classToken) then return nil end
    local store = self:EnsureStore()
    local byFlavor = store.profiles[flavor]
    if type(byFlavor) ~= "table" then return nil end
    local byClass = byFlavor[classToken:upper()]
    if type(byClass) ~= "table" then return nil end
    local key = NormalizeSpecKey(specKey)
    return byClass[key] or byClass.DEFAULT
end

function M:GetActiveProfile(opts)
    if opts and opts.profile then return opts.profile end
    local id = self:CurrentPlayerIdentity()
    if not (id.classToken) then return nil end
    return self:GetProfile(self:CurrentFlavor(), id.classToken, id.specKey)
end

M._nowDirty = true
M._nowCache = nil
M._altBoeCache = nil

function M:InvalidateCache(reason)
    self._nowDirty = true
    self._nowCache = nil
    self._bagCache = nil
    self._altBoeCache = nil
    local nowMod = TA.GetModule and TA:GetModule("ForeverNow")
    if nowMod and nowMod ~= self and type(nowMod.InvalidateCache) == "function" then
        nowMod:InvalidateCache(reason)
    end
end

function M:SaveProfile(profile, flavor, classToken, specKey)
    if type(profile) ~= "table" then return false, "Invalid profile" end
    local id = self:CurrentPlayerIdentity()
    flavor = flavor or self:CurrentFlavor()
    classToken = (classToken or profile.classHint or id.classToken or ""):upper()
    if classToken == "" then return false, "Missing class token" end
    local key = NormalizeSpecKey(specKey or profile.specHint or id.specKey)
    local store = self:EnsureStore()
    store.profiles[flavor] = store.profiles[flavor] or {}
    store.profiles[flavor][classToken] = store.profiles[flavor][classToken] or {}
    store.profiles[flavor][classToken][key] = profile
    self:InvalidateCache("WEIGHTS_CHANGED")
    return true, flavor .. ":" .. classToken .. ":" .. key
end

function M:ClearProfile(flavor, classToken, specKey)
    local id = self:CurrentPlayerIdentity()
    flavor = flavor or self:CurrentFlavor()
    classToken = (classToken or id.classToken or ""):upper()
    local key = NormalizeSpecKey(specKey or id.specKey)
    local store = self:EnsureStore()
    local byFlavor = store.profiles[flavor]
    if type(byFlavor) ~= "table" then return false end
    local byClass = byFlavor[classToken]
    if type(byClass) ~= "table" then return false end
    local existed = byClass[key] ~= nil
    byClass[key] = nil
    self:InvalidateCache("WEIGHTS_CHANGED")
    return existed
end

-- ── Pawn:v1: Parser ──────────────────────────────────────────────────────────

--- Parse a standard Pawn:v1: string into a ToonAge weight profile.
--- Accepts optional metadata { source, date, savedAt, build, bracket }.
--- Returns (profile, nil) on success or (nil, errMsg) on failure.
function M.ParsePawnString(raw, meta)
    if type(raw) ~= "string" then
        return nil, "Pawn string is empty"
    end
    local text = Trim(raw)
    if text == "" then
        return nil, "Pawn string is empty"
    end
    -- Strip surrounding parentheses if pasted as "( Pawn: v1: ... )"
    text = text:gsub("^%(%s*", ""):gsub("%s*%)$", "")
    local header, body = text:match("^[Pp][Aa][Ww][Nn]%s*:%s*[Vv]1%s*:%s*(.*)$")
    if not header then
        return nil, "Expected a Pawn:v1: string"
    end

    local name = header:match('"([^"]+)"')
    local afterName = header
    if name then
        afterName = header:gsub('^%s*"[^"]+"%s*:?%s*', "", 1)
    else
        afterName = header:gsub("^%s*:%s*", "", 1)
    end
    -- Trim trailing whitespace / parens
    afterName = Trim(afterName)

    local weights = {}
    local unknownKeys = {}
    local classHint, specHint
    local recognizedCount = 0

    for entry in afterName:gmatch("[^,]+") do
        local k, v = entry:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
        if k and v then
            local kl = k:lower()
            if kl == "class" then
                classHint = v:gsub('"', ""):upper()
            elseif kl == "spec" then
                specHint = v:gsub('"', "")
            elseif not PAWN_IGNORED_KEYS[kl] then
                local num = tonumber(v)
                if num ~= nil then
                    local canon = PAWN_KEY_MAP[k]
                    if not canon then
                        -- Case-insensitive fallback match
                        for pk, mapped in pairs(PAWN_KEY_MAP) do
                            if pk:lower() == kl then
                                canon = mapped
                                break
                            end
                        end
                    end
                    if canon then
                        weights[canon] = num
                        recognizedCount = recognizedCount + 1
                    else
                        unknownKeys[#unknownKeys + 1] = k
                    end
                end
            end
        end
    end

    if recognizedCount == 0 then
        return nil, "No recognized stat weights found in Pawn string"
    end

    meta = type(meta) == "table" and meta or {}
    local bracket = (type(meta.bracket) == "string" and meta.bracket:lower() == "endgame")
        and "endgame" or "leveling"
    local dateStr = (type(meta.date) == "string" and meta.date ~= "") and meta.date or TodayStr()
    local savedAt = tonumber(meta.savedAt) or ParseDateToEpoch(dateStr) or NowEpoch()
    local build = (meta.build ~= nil and tostring(meta.build) ~= "") and tostring(meta.build) or M:CurrentBuild()
    local source = (type(meta.source) == "string" and Trim(meta.source) ~= "")
        and Trim(meta.source) or "User Pawn import"

    return {
        schemaVersion = M.SCHEMA_VERSION,
        name          = name or "Custom Weights",
        weights       = weights,
        unknownKeys   = (#unknownKeys > 0) and unknownKeys or nil,
        classHint     = classHint,
        specHint      = specHint,
        source        = source,
        date          = dateStr,
        savedAt       = savedAt,
        build         = build,
        bracket       = bracket,
        rawString     = text,
    }, nil
end

-- ── Staleness Check ──────────────────────────────────────────────────────────

--- True when weights are older than STALE_DAYS (30) OR saved on a different build.
function M.IsProfileStale(profile, nowTime, currentBuild)
    if type(profile) ~= "table" then return false, nil end
    local reasons = {}
    local bNow = currentBuild
    if bNow == nil then bNow = M:CurrentBuild() end
    if type(profile.build) == "string" and profile.build ~= ""
        and type(bNow) == "string" and bNow ~= ""
        and profile.build ~= bNow then
        reasons[#reasons + 1] = "build changed (" .. profile.build .. " -> " .. bNow .. ")"
    end
    local tsNow = tonumber(nowTime) or NowEpoch()
    local tsSaved = tonumber(profile.savedAt) or ParseDateToEpoch(profile.date)
    if tsNow > 0 and tsSaved and tsSaved > 0 and (tsNow - tsSaved) > M.STALE_SECONDS then
        local days = math.floor((tsNow - tsSaved) / 86400)
        reasons[#reasons + 1] = tostring(days) .. "d old"
    end
    if #reasons == 0 then return false, nil end
    return true, table.concat(reasons, ", ")
end

-- ── AddonBridge Coexistence ──────────────────────────────────────────────────

--- Suppress ToonAge's tooltip % line when an external gear-scoring addon is loaded.
function M:ShouldSuppressTooltipPercent()
    if TA.db and TA.db.honestGearForceTooltipPct == true then
        return false, nil, nil
    end
    local AB = TA.AddonBridge
    if AB and type(AB.HasGearScorer) == "function" then
        local ok, has, label, id = pcall(AB.HasGearScorer, AB)
        if ok and has then
            return true, label, id
        end
    end
    return false, nil, nil
end

-- ── Scoring & Harvest-Verbatim Stat Deltas ───────────────────────────────────

function M.ScoreStats(stats, weights)
    if type(stats) ~= "table" or type(weights) ~= "table" then return 0 end
    local total = 0
    for key, w in pairs(weights) do
        local val = PlainNum(stats[key])
        if val and type(w) == "number" then
            total = total + (val * w)
        end
    end
    return total
end

function M.StatDelta(itemStats, baseStats, weights)
    local allKeys = {}
    if type(itemStats) == "table" then
        for k in pairs(itemStats) do allKeys[k] = true end
    end
    if type(baseStats) == "table" then
        for k in pairs(baseStats) do allKeys[k] = true end
    end
    local entries = {}
    for k in pairs(allKeys) do
        local a = (type(itemStats) == "table" and PlainNum(itemStats[k])) or 0
        local b = (type(baseStats) == "table" and PlainNum(baseStats[k])) or 0
        local diff = a - b
        if math.abs(diff) >= 0.05 then
            local w = (type(weights) == "table" and tonumber(weights[k])) or 0
            entries[#entries + 1] = {
                key    = k,
                label  = STAT_LABELS[k] or k,
                diff   = diff,
                impact = math.abs(diff * (w ~= 0 and w or 0.01)),
            }
        end
    end
    table.sort(entries, function(x, y)
        if x.impact ~= y.impact then return x.impact > y.impact end
        return tostring(x.label) < tostring(y.label)
    end)
    return entries
end

local function FormatDeltaSummary(entries, maxItems)
    if type(entries) ~= "table" or #entries == 0 then return nil end
    local parts = {}
    local cap = math.min(#entries, maxItems or 4)
    for i = 1, cap do
        local e = entries[i]
        local d = e.diff
        if math.abs(d - math.floor(d + 0.5)) < 0.05 then
            d = math.floor(d + 0.5)
            parts[#parts + 1] = string.format("%s%d %s", d > 0 and "+" or "", d, e.label)
        else
            parts[#parts + 1] = string.format("%s%.1f %s", d > 0 and "+" or "", d, e.label)
        end
    end
    return table.concat(parts, ", ")
end

local function MergeStats(a, b)
    local out = {}
    if type(a) == "table" then
        for k, v in pairs(a) do
            local n = PlainNum(v)
            if n then out[k] = (out[k] or 0) + n end
        end
    end
    if type(b) == "table" then
        for k, v in pairs(b) do
            local n = PlainNum(v)
            if n then out[k] = (out[k] or 0) + n end
        end
    end
    return out
end

-- ── Client Read Helpers (all guarded, test-injectable via opts) ──────────────

local function ReadItemMeta(link, opts)
    if opts and opts.itemMeta and opts.itemMeta[link] then
        return opts.itemMeta[link]
    end
    local C = TA.Compat
    if not (C and type(C.GetItemInfo) == "function") then return nil end
    local ok, name, _l, quality, ilvl, reqLevel, _type, _sub, _stack, equipLoc, _icon, _sell, classID, subClassID =
        pcall(C.GetItemInfo, link)
    if not ok or Secret(name) then return nil end
    return {
        name       = PlainStr(name),
        quality    = PlainNum(quality),
        ilvl       = PlainNum(ilvl) or 0,
        reqLevel   = PlainNum(reqLevel) or 0,
        equipLoc   = PlainStr(equipLoc),
        classID    = PlainNum(classID),
        subClassID = PlainNum(subClassID),
    }
end

local function ReadItemStats(link, opts)
    if opts and opts.itemStats and opts.itemStats[link] then
        return opts.itemStats[link]
    end
    if opts and opts.equippedStats and opts.equippedStats[link] then
        return opts.equippedStats[link]
    end
    local C = TA.Compat
    if C and type(C.GetItemStats) == "function" then
        local ok, stats = pcall(C.GetItemStats, link)
        if ok and type(stats) == "table" then return stats end
    end
    if type(C_Item) == "table" and type(C_Item.GetItemStats) == "function" then
        local ok, stats = pcall(C_Item.GetItemStats, link)
        if ok and type(stats) == "table" then return stats end
    end
    return nil
end

local function ReadItemFlags(link, opts)
    if opts and opts.itemFlags and opts.itemFlags[link] then
        return opts.itemFlags[link]
    end
    if opts and opts.equippedFlags and opts.equippedFlags[link] then
        return opts.equippedFlags[link]
    end
    local TS = TA.TooltipScan
    if TS and type(TS.GetItemFlags) == "function" then
        local ok, flags = pcall(TS.GetItemFlags, TS, link)
        if ok and type(flags) == "table" then return flags end
    end
    return {
        hasUse = false, hasProc = false, hasEquip = false,
        unique = false, uniqueEquipped = false,
        isBoE = false, isSoulbound = false,
        setName = nil, setEquipped = nil, setMax = nil, setBonuses = {},
        cached = true, effectLines = {},
    }
end

local function ReadEquippedLink(slot, opts)
    if opts and opts.equippedLinks then
        return opts.equippedLinks[slot]
    end
    local C = TA.Compat
    if C and type(C.GetInventoryItemLink) == "function" then
        local ok, link = pcall(C.GetInventoryItemLink, "player", slot)
        if ok then return PlainStr(link) end
    end
    if type(GetInventoryItemLink) == "function" then
        local ok, link = pcall(GetInventoryItemLink, "player", slot)
        if ok then return PlainStr(link) end
    end
    return nil
end

local function ClassCanUseItem(meta, classToken, level, flavor)
    if type(meta) ~= "table" or not classToken then return false end
    local cls = classToken:upper()
    if (meta.reqLevel or 0) > 0 and level and level > 0 and meta.reqLevel > level then
        return false
    end
    if meta.classID == 4 and meta.subClassID then
        if meta.subClassID == 6 and not CLASS_SHIELDS[cls] then return false end
        if meta.subClassID >= 1 and meta.subClassID <= 4 then
            local maxArmor = CLASS_MAX_ARMOR[cls]
            if maxArmor and meta.subClassID > maxArmor then return false end
            if (flavor == "forever" or flavor == "vanilla") and level and level > 0 and level < 40 then
                if (cls == "HUNTER" or cls == "SHAMAN") and meta.subClassID >= 3 then return false end
                if (cls == "WARRIOR" or cls == "PALADIN") and meta.subClassID >= 4 then return false end
            end
        end
    elseif meta.classID == 2 and meta.subClassID then
        local allowed = CLASS_WEAPONS[cls]
        if allowed and not allowed[meta.subClassID] then return false end
        if meta.equipLoc == "INVTYPE_WEAPONOFFHAND" and not CLASS_DUAL_WIELD[cls] then return false end
    end
    return true
end

-- ── Best Bag Off-Hand (for 1H vs worn 2H) ────────────────────────────────────

local function IsUsableOffHandLoc(equipLoc, classToken)
    if equipLoc == "INVTYPE_HOLDABLE" then return true end
    if equipLoc == "INVTYPE_SHIELD" then return CLASS_SHIELDS[(classToken or ""):upper()] == true end
    if equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONOFFHAND" then
        return CLASS_DUAL_WIELD[(classToken or ""):upper()] == true
    end
    return false
end

function M:FindBestBagOffHand(weights, excludeLink, opts)
    local id = (opts and opts.playerIdentity) or self:CurrentPlayerIdentity()
    local flavor = (opts and opts.flavor) or self:CurrentFlavor()
    local candidates = {}

    if opts and type(opts.bagOffHands) == "table" then
        candidates = opts.bagOffHands
    elseif not InCombat() then
        local C = TA.Compat
        if C and type(C.GetContainerNumSlots) == "function" and type(C.GetContainerItemLink) == "function" then
            for bag = 0, 4 do
                local n = PlainNum(Try(C.GetContainerNumSlots, bag)) or 0
                for slot = 1, n do
                    local link = PlainStr(Try(C.GetContainerItemLink, bag, slot))
                    if link and link ~= excludeLink then
                        local meta = ReadItemMeta(link, opts)
                        if meta and IsUsableOffHandLoc(meta.equipLoc, id.classToken)
                            and ClassCanUseItem(meta, id.classToken, id.level, flavor) then
                            local stats = ReadItemStats(link, opts)
                            if stats then
                                candidates[#candidates + 1] = {
                                    link  = link,
                                    name  = meta.name or "Off-Hand",
                                    stats = stats,
                                }
                            end
                        end
                    end
                end
            end
        end
    end

    local best
    for _, c in ipairs(candidates) do
        if c.link ~= excludeLink and type(c.stats) == "table" then
            local sc = M.ScoreStats(c.stats, weights)
            if not best or sc > best.score then
                best = {
                    link  = c.link,
                    name  = c.name or "Off-Hand",
                    stats = c.stats,
                    score = sc,
                }
            end
        end
    end
    return best
end

-- ── Live Cap-Crossing Warnings ───────────────────────────────────────────────

function M:CheckCaps(itemStats, comparedStats, opts)
    local warnings = {}
    local flavor = (opts and opts.flavor) or self:CurrentFlavor()
    local caps = (opts and opts.caps) or FLAVOR_CAPS[flavor]
    if type(caps) ~= "table" then return warnings end

    for _, cap in ipairs(caps) do
        local iVal = (type(itemStats) == "table" and PlainNum(itemStats[cap.statKey])) or 0
        local bVal = (type(comparedStats) == "table" and PlainNum(comparedStats[cap.statKey])) or 0
        local delta = iVal - bVal
        if math.abs(delta) >= 0.05 then
            local curVal
            if opts and type(opts.liveCaps) == "table" and opts.liveCaps[cap.id] ~= nil then
                curVal = PlainNum(opts.liveCaps[cap.id])
            elseif cap.api and type(_G[cap.api]) == "function" then
                curVal = PlainNum(Try(_G[cap.api]))
            end
            if curVal then
                local tag = cap.verified and "" or " (UNVERIFIED)"
                local projected = curVal + delta
                if curVal >= cap.target and projected < cap.target then
                    warnings[#warnings + 1] = string.format(
                        "Drops %s below %.1f%% cap (%.1f%% -> %.1f%%)%s",
                        cap.label, cap.target, curVal, projected, tag)
                elseif delta > 0 and projected > cap.target then
                    warnings[#warnings + 1] = string.format(
                        "Over %s %.1f%% cap (%.1f%% -> %.1f%%)%s",
                        cap.label, cap.target, curVal, projected, tag)
                end
            end
        end
    end
    return warnings
end

-- ── Live Set-Bonus Impact (Zero Static Set DB) ───────────────────────────────

function M:CheckSetImpact(itemFlags, targetSlots, opts)
    local warnings = {}
    itemFlags = type(itemFlags) == "table" and itemFlags or {}
    local candSet = itemFlags.setName
    local replacingSameSet = false

    for _, slot in ipairs(targetSlots or {}) do
        local eqLink = ReadEquippedLink(slot, opts)
        if eqLink then
            local eqFlags = ReadItemFlags(eqLink, opts)
            if eqFlags and eqFlags.setName then
                if candSet and eqFlags.setName == candSet then
                    replacingSameSet = true
                elseif type(eqFlags.setBonuses) == "table" and eqFlags.setEquipped then
                    for _, sb in ipairs(eqFlags.setBonuses) do
                        if sb.count == eqFlags.setEquipped then
                            warnings[#warnings + 1] = string.format(
                                "Breaks %s (%d) set bonus",
                                eqFlags.setName, sb.count)
                        end
                    end
                end
            end
        end
    end

    if candSet and not replacingSameSet and type(itemFlags.setBonuses) == "table" then
        local nextCount = (itemFlags.setEquipped or 0) + 1
        for _, sb in ipairs(itemFlags.setBonuses) do
            if sb.count == nextCount then
                warnings[#warnings + 1] = string.format(
                    "Completes %s (%d) set bonus",
                    candSet, sb.count)
            end
        end
    end

    return warnings
end

-- ── Core Evaluation ──────────────────────────────────────────────────────────

function M:EvaluateItem(link, opts)
    if Secret(link) or type(link) ~= "string" or link == "" then return nil end
    local profile = self:GetActiveProfile(opts)
    local meta = ReadItemMeta(link, opts)
    if not meta or not meta.equipLoc then return nil end
    local slots = EQUIP_SLOTS[meta.equipLoc]
    if not slots then return nil end

    local itemStats = ReadItemStats(link, opts)
    local itemFlags = ReadItemFlags(link, opts)
    local candID = ItemIDFromLink(link)

    local unscoreable = false
    local unscoreableReason
    if itemFlags.hasUse then
        unscoreable = true
        unscoreableReason = "Unscoreable effect (Use) -- compare manually"
    elseif itemFlags.hasProc then
        unscoreable = true
        unscoreableReason = "Unscoreable effect (Proc) -- compare manually"
    elseif meta.equipLoc == "INVTYPE_TRINKET" and profile and M.ScoreStats(itemStats, profile.weights) <= 0 then
        unscoreable = true
        unscoreableReason = "Unscoreable trinket (no static stats) -- compare manually"
    end

    local isStale, staleReason = false, nil
    if profile then
        isStale, staleReason = M.IsProfileStale(profile, opts and opts.nowTime, opts and opts.currentBuild)
    end

    local warnings = {}
    local uniqueConflict = false
    local comparisons = {}
    local pairedBagOH
    local needsOffHand = false

    local mhLink = ReadEquippedLink(16, opts)
    local mhMeta = mhLink and ReadItemMeta(mhLink, opts) or nil
    local wearing2H = mhMeta and mhMeta.equipLoc == "INVTYPE_2HWEAPON" or false

    local weights = profile and profile.weights or {}

    local function EvalSlot(slot)
        local eqLink = ReadEquippedLink(slot, opts)
        local eqID = eqLink and ItemIDFromLink(eqLink) or nil
        local partner = PAIR_PARTNER[slot]
        local slotBlocked = false
        if (itemFlags.uniqueEquipped or itemFlags.unique) and partner and candID then
            local pLink = ReadEquippedLink(partner, opts)
            local pID = pLink and ItemIDFromLink(pLink) or nil
            if pID and pID == candID and eqID ~= candID then
                slotBlocked = true
                uniqueConflict = true
                warnings[#warnings + 1] = "Unique-Equipped: already worn in " .. (SLOT_NAMES[partner] or "other slot")
            end
        end

        local baseStats = (eqLink and ReadItemStats(eqLink, opts)) or {}
        local evalStats = itemStats or {}
        local labelExtra = ""

        if meta.equipLoc == "INVTYPE_2HWEAPON" and slot == 16 then
            local ohLink = ReadEquippedLink(17, opts)
            if ohLink then
                baseStats = MergeStats(baseStats, ReadItemStats(ohLink, opts))
                labelExtra = " (vs MH+OH)"
            end
        elseif wearing2H and slot == 16
            and (meta.equipLoc == "INVTYPE_WEAPON" or meta.equipLoc == "INVTYPE_WEAPONMAINHAND") then
            local oh = self:FindBestBagOffHand(weights, link, opts)
            if oh then
                pairedBagOH = oh
                evalStats = MergeStats(evalStats, oh.stats)
                labelExtra = " with [" .. oh.name .. "]"
            else
                needsOffHand = true
                warnings[#warnings + 1] = "needs off-hand"
            end
        end

        local itemScore = M.ScoreStats(evalStats, weights)
        local baseScore = M.ScoreStats(baseStats, weights)
        local pct = RoundPct(itemScore, baseScore)
        comparisons[#comparisons + 1] = {
            slot       = slot,
            slotName   = SLOT_NAMES[slot] or ("Slot " .. tostring(slot)),
            empty      = (eqLink == nil),
            blocked    = slotBlocked,
            itemScore  = itemScore,
            baseScore  = baseScore,
            pct        = pct,
            delta      = M.StatDelta(evalStats, baseStats, weights),
            baseStats  = baseStats,
            evalStats  = evalStats,
            labelExtra = labelExtra,
        }
    end

    if (meta.equipLoc == "INVTYPE_WEAPON" or meta.equipLoc == "INVTYPE_WEAPONMAINHAND") and wearing2H then
        EvalSlot(16)
    else
        for _, slot in ipairs(slots) do
            EvalSlot(slot)
        end
    end

    local best = comparisons[1]
    for i = 2, #comparisons do
        if comparisons[i].blocked then
            -- Skip blocked slot when choosing best
        elseif not best or best.blocked or comparisons[i].pct > best.pct then
            best = comparisons[i]
        end
    end

    if best then
        local capWarnings = self:CheckCaps(best.evalStats, best.baseStats, opts)
        for _, w in ipairs(capWarnings) do warnings[#warnings + 1] = w end
    end
    local setWarnings = self:CheckSetImpact(itemFlags, slots, opts)
    for _, w in ipairs(setWarnings) do warnings[#warnings + 1] = w end

    local summaryParts = {}
    for _, c in ipairs(comparisons) do
        local slotLbl = c.empty and (c.slotName .. " (empty)") or c.slotName
        if c.blocked then
            summaryParts[#summaryParts + 1] = string.format("vs %s: blocked (Unique)", slotLbl)
        else
            summaryParts[#summaryParts + 1] = string.format("vs %s%s: %s",
                slotLbl, c.labelExtra, FormatPct(c.pct))
        end
    end

    return {
        link              = link,
        meta              = meta,
        profile           = profile,
        isStale           = isStale,
        staleReason       = staleReason,
        unscoreable       = unscoreable,
        unscoreableReason = unscoreableReason,
        uniqueConflict    = uniqueConflict,
        needsOffHand      = needsOffHand,
        pairedBagOH       = pairedBagOH,
        comparisons       = comparisons,
        best              = best,
        pairSummary       = table.concat(summaryParts, " · "),
        deltaSummary      = best and FormatDeltaSummary(best.delta, 4) or nil,
        warnings          = warnings,
    }
end

-- ── Tooltip Line Builders ────────────────────────────────────────────────────

--- Guardrail-only lines (cap, set-bonus, Unique-Equipped, needs off-hand, unscoreable).
--- Safe to emit alongside any external scorer with zero duplicate %.
function M:BuildGuardrailLines(link, opts)
    local out = {}
    local ev = self:EvaluateItem(link, opts)
    if not ev then return out end
    if ev.unscoreable and ev.unscoreableReason then
        out[#out + 1] = { text = "ToonAge: " .. ev.unscoreableReason, r = AMBER[1], g = AMBER[2], b = AMBER[3] }
    end
    local seen = {}
    for _, w in ipairs(ev.warnings or {}) do
        if not seen[w] then
            seen[w] = true
            local c = (w:find("Breaks", 1, true) or w:find("Drops", 1, true) or w:find("Unique", 1, true))
                and RED or AMBER
            out[#out + 1] = { text = "ToonAge: " .. w, r = c[1], g = c[2], b = c[3] }
        end
    end
    return out
end

--- Full tooltip line set for user-supplied weights.
--- Automatically suppresses ToonAge % when AddonBridge:HasGearScorer() is true.
function M:BuildTooltipLines(link, opts)
    local out = {}
    local ev = self:EvaluateItem(link, opts)
    if not ev then return out end

    local suppressed = false
    if opts and opts.suppressed ~= nil then
        suppressed = opts.suppressed == true
    else
        suppressed = self:ShouldSuppressTooltipPercent()
    end

    if ev.profile and not suppressed then
        local bracketLbl = (ev.profile.bracket == "endgame") and "Endgame" or "Leveling"
        local staleTag = ev.isStale and " [Stale]" or ""
        if ev.unscoreable then
            out[#out + 1] = {
                text = "ToonAge (estimate): Unscoreable effect -- compare manually",
                r = AMBER[1], g = AMBER[2], b = AMBER[3],
            }
        else
            local c = GREY
            if ev.best and not ev.best.blocked then
                if ev.best.pct > 0 then c = GREEN
                elseif ev.best.pct < 0 then c = RED end
            elseif ev.uniqueConflict then
                c = RED
            end
            out[#out + 1] = {
                text = string.format("ToonAge (estimate · %s%s): %s", bracketLbl, staleTag, ev.pairSummary),
                r = c[1], g = c[2], b = c[3],
            }
        end
    end

    if ev.profile and ev.deltaSummary and ev.deltaSummary ~= "" then
        out[#out + 1] = {
            text = "ToonAge stats: " .. ev.deltaSummary,
            r = GREY[1], g = GREY[2], b = GREY[3],
        }
    end

    if suppressed and ev.unscoreable and ev.unscoreableReason then
        out[#out + 1] = {
            text = "ToonAge: " .. ev.unscoreableReason,
            r = AMBER[1], g = AMBER[2], b = AMBER[3],
        }
    end

    local seen = {}
    for _, w in ipairs(ev.warnings or {}) do
        if not seen[w] then
            seen[w] = true
            local c = (w:find("Breaks", 1, true) or w:find("Drops", 1, true) or w:find("Unique", 1, true))
                and RED or AMBER
            out[#out + 1] = { text = "ToonAge: " .. w, r = c[1], g = c[2], b = c[3] }
        end
    end

    return out
end

-- ── Account-Wide Alt Roster & Unbound BoE Matching ───────────────────────────

function M:SaveAltSnapshot()
    local id = self:CurrentPlayerIdentity()
    if not (id.classToken and id.charKey) then return nil end
    local store = self:EnsureStore()
    local slotIlvls = {}
    local sum, count = 0, 0
    for slot in pairs(SLOT_NAMES) do
        local link = ReadEquippedLink(slot)
        if link then
            local meta = ReadItemMeta(link)
            local ilvl = meta and meta.ilvl or 0
            slotIlvls[slot] = ilvl
            sum = sum + ilvl
            count = count + 1
        end
    end
    local snap = {
        name       = id.name,
        realm      = id.realm,
        faction    = id.faction,
        flavor     = self:CurrentFlavor(),
        classToken = id.classToken,
        specKey    = id.specKey,
        level      = id.level or 1,
        avgIlvl    = (count > 0) and math.floor(sum / count + 0.5) or 0,
        slotIlvls  = slotIlvls,
        updatedAt  = NowEpoch(),
    }
    store.altRoster[id.charKey] = snap
    return snap
end

function M:ScanBagAltBoEs(opts)
    local useCache = (opts == nil) and not InCombat()
    local id = (opts and opts.playerIdentity) or self:CurrentPlayerIdentity()
    local flavor = (opts and opts.flavor) or self:CurrentFlavor()
    if useCache and not self._nowDirty and self._altBoeCache
        and self._altBoeCache.level == id.level
        and self._altBoeCache.specKey == id.specKey
        and self._altBoeCache.flavor == flavor then
        return self._altBoeCache.matches
    end

    local matches = {}
    local store = self:EnsureStore()
    local roster = (opts and opts.altRoster) or store.altRoster or {}

    local bagItems = {}
    if opts and type(opts.bagItems) == "table" then
        bagItems = opts.bagItems
    elseif not InCombat() then
        local C = TA.Compat
        if C and type(C.GetContainerNumSlots) == "function" and type(C.GetContainerItemLink) == "function" then
            for bag = 0, 4 do
                local n = PlainNum(Try(C.GetContainerNumSlots, bag)) or 0
                for slot = 1, n do
                    local link = PlainStr(Try(C.GetContainerItemLink, bag, slot))
                    if link then bagItems[#bagItems + 1] = link end
                end
            end
        end
    end

    for _, link in ipairs(bagItems) do
        -- Check equip location BEFORE scanning tooltip flags so non-equippable
        -- food/cloth/reagents never trigger C_TooltipInfo.GetHyperlink.
        local meta = ReadItemMeta(link, opts)
        if meta and meta.equipLoc and EQUIP_SLOTS[meta.equipLoc] then
            local flags = ReadItemFlags(link, opts)
            if flags.isBoE and not flags.isSoulbound then
                local stats = ReadItemStats(link, opts)
                local slots = EQUIP_SLOTS[meta.equipLoc]
                for charKey, alt in pairs(roster) do
                    if type(alt) == "table"
                        and charKey ~= id.charKey
                        and alt.flavor == flavor
                        and (flavor == "retail" or (alt.realm == id.realm and alt.faction == id.faction and alt.faction ~= nil))
                        and (meta.reqLevel or 0) <= ((alt.level or 1) + 5)
                        and ClassCanUseItem(meta, alt.classToken, math.max(alt.level or 1, meta.reqLevel or 1), flavor) then
                        local altProfile = self:GetProfile(flavor, alt.classToken, alt.specKey)
                        if altProfile and stats then
                            local stale = M.IsProfileStale(altProfile, opts and opts.nowTime, opts and opts.currentBuild)
                            local score = M.ScoreStats(stats, altProfile.weights)
                            if score > 0 then
                                matches[#matches + 1] = {
                                    link       = link,
                                    itemName   = meta.name or "BoE Item",
                                    altName    = alt.name or charKey,
                                    altClass   = alt.classToken,
                                    ilvlOnly   = false,
                                    stale      = stale,
                                    label      = string.format("%s (%s)%s", alt.name or charKey, alt.classToken, stale and " [Stale]" or ""),
                                }
                            end
                        else
                            local bestAltIlvl
                            for _, s in ipairs(slots) do
                                local il = (type(alt.slotIlvls) == "table" and tonumber(alt.slotIlvls[s])) or 0
                                if not bestAltIlvl or il < bestAltIlvl then bestAltIlvl = il end
                            end
                            if (meta.ilvl or 0) > (bestAltIlvl or 0) then
                                matches[#matches + 1] = {
                                    link     = link,
                                    itemName = meta.name or "BoE Item",
                                    altName  = alt.name or charKey,
                                    altClass = alt.classToken,
                                    ilvlOnly = true,
                                    label    = string.format("%s (%s): ilvl only -- no alt weights", alt.name or charKey, alt.classToken),
                                }
                            end
                        end
                    end
                end
            end
        end
    end
    if useCache then
        self._altBoeCache = {
            level   = id.level,
            specKey = id.specKey,
            flavor  = flavor,
            matches = matches,
        }
    end
    return matches
end

-- ── Legacy Perks Prep (Harvest-Verbatim Only) ────────────────────────────────

function M:GetLegacyGearPerks(opts)
    local lowestPct
    if opts and opts.lowestDurabilityPct ~= nil then
        lowestPct = PlainNum(opts.lowestDurabilityPct)
    elseif type(GetInventoryItemDurability) == "function" then
        for slot in pairs(SLOT_NAMES) do
            local ok, cur, maxD = pcall(GetInventoryItemDurability, slot)
            cur, maxD = PlainNum(cur), PlainNum(maxD)
            if ok and cur and maxD and maxD > 0 then
                local pct = math.floor(cur / maxD * 100 + 0.5)
                if not lowestPct or pct < lowestPct then lowestPct = pct end
            end
        end
    end

    local livePerks = {}
    local verified = false
    local Leg = TA.Legacy
    if opts and type(opts.legacyLive) == "table" then
        livePerks = opts.legacyLive
        verified = true
    elseif Leg and type(Leg.DiscoverLive) == "function" then
        local ok, live = pcall(Leg.DiscoverLive)
        if ok and type(live) == "table" and type(live.trees) == "table" then
            verified = true
            local wanted = { reinforce = true, bartering = true, thrifty = true }
            for _, tree in ipairs(live.trees) do
                for _, node in ipairs(tree.nodes or {}) do
                    local nLower = type(node.name) == "string" and node.name:lower() or ""
                    if wanted[nLower] and (tonumber(node.rank) or 0) > 0 then
                        livePerks[#livePerks + 1] = {
                            name = node.name,
                            rank = tonumber(node.rank) or 0,
                            max  = tonumber(node.max) or 0,
                        }
                    end
                end
            end
        end
    end

    return {
        lowestDurabilityPct = lowestPct,
        verified            = verified,
        perks               = livePerks,
    }
end

-- ── Now Tab Cards ────────────────────────────────────────────────────────────

function M:BuildNowItems(opts)
    local useCache = (opts == nil) and not InCombat()
    local profile = self:GetActiveProfile(opts)
    local curId = useCache and self:CurrentPlayerIdentity() or nil
    if useCache and not self._nowDirty and self._nowCache
        and self._nowCache.level == curId.level
        and self._nowCache.profile == profile then
        return self._nowCache.items
    end

    local items = {}

    if profile then
        local stale, reason = M.IsProfileStale(profile, opts and opts.nowTime, opts and opts.currentBuild)
        if stale then
            items[#items + 1] = {
                priority    = 2,
                category    = "Gear",
                status      = "warning",
                title       = "Gear weights marked [Stale]",
                value       = "[Stale]",
                detail      = string.format("%s (%s) -- %s. Re-import updated weights in Gear.",
                    profile.name or "Custom", profile.source or "user import", reason or "outdated"),
                actionLabel = "Open Gear",
                actionTab   = "gear",
            }
        end

        -- Scan bags for upgrades (skip in combat)
        if not InCombat() and not (opts and opts.skipBagScan) then
            local C = TA.Compat
            local bagLinks = (opts and opts.bagItems) or nil
            if not bagLinks and C and type(C.GetContainerNumSlots) == "function" and type(C.GetContainerItemLink) == "function" then
                bagLinks = {}
                for bag = 0, 4 do
                    local n = PlainNum(Try(C.GetContainerNumSlots, bag)) or 0
                    for slot = 1, n do
                        local link = PlainStr(Try(C.GetContainerItemLink, bag, slot))
                        if link then bagLinks[#bagLinks + 1] = link end
                    end
                end
            end
            local bestUp
            for _, link in ipairs(bagLinks or {}) do
                local ev = self:EvaluateItem(link, opts)
                if ev and ev.best and not ev.best.blocked and not ev.unscoreable and ev.best.pct > 0 then
                    if not bestUp or ev.best.pct > bestUp.best.pct then
                        bestUp = ev
                    end
                end
            end
            if bestUp then
                items[#items + 1] = {
                    priority    = 2,
                    category    = "Gear",
                    status      = "ok",
                    title       = "Bag upgrade: " .. tostring(bestUp.meta.name or "Item"),
                    value       = FormatPct(bestUp.best.pct),
                    detail      = bestUp.pairSummary .. (bestUp.deltaSummary and (" · " .. bestUp.deltaSummary) or "") .. " (estimate).",
                    actionLabel = "Open Gear",
                    actionTab   = "gear",
                }
            end
        end
    end

    local altBoEs = self:ScanBagAltBoEs(opts)
    if #altBoEs > 0 then
        local first = altBoEs[1]
        items[#items + 1] = {
            priority    = 3,
            category    = "Gear",
            status      = "info",
            title       = string.format("%d unbound BoE %s for alts", #altBoEs, #altBoEs == 1 and "item" or "items"),
            value       = first.ilvlOnly and "ilvl only" or "Alt upgrade",
            detail      = first.itemName .. " -> " .. first.label .. ".",
            actionLabel = "Open Gear",
            actionTab   = "gear",
        }
    end

    local leg = self:GetLegacyGearPerks(opts)
    if leg.lowestDurabilityPct and leg.lowestDurabilityPct < 60 then
        local note = leg.verified
            and ((#leg.perks > 0) and ("Active Legacy perks: " .. leg.perks[1].name .. " " .. leg.perks[1].rank .. "/" .. leg.perks[1].max .. ".") or "No repair-saving Legacy perks active.")
            or "Legacy perks unverified in client."
        items[#items + 1] = {
            priority    = (leg.lowestDurabilityPct < 30) and 1 or 2,
            category    = "Gear",
            status      = (leg.lowestDurabilityPct < 30) and "alert" or "warning",
            title       = "Gear durability low",
            value       = tostring(leg.lowestDurabilityPct) .. "%",
            detail      = "Repair before next pull or dungeon. " .. note,
            actionLabel = "Open Gear",
            actionTab   = "gear",
        }
    end

    if useCache then
        self._nowCache = {
            level   = curId.level,
            profile = profile,
            items   = items,
        }
        self._nowDirty = false
    end
    return items
end

-- ── Singleton Pawn Import Dialog (Zero Frame Churn) ──────────────────────────

local function ApplyImportTheme(f)
    if not (f and f.SetBackdropColor and f.SetBackdropBorderColor) then return end
    local skin = (TA.db and TA.db.themeSkin)
        or (TA.Theme and TA.Theme.active and TA.Theme.active.name)
        or "modern_azeroth"
    if skin == "classic" then
        f:SetBackdropColor(0.05, 0.05, 0.06, 0.96)
        f:SetBackdropBorderColor(0.85, 0.65, 0.13, 0.85)
    else
        local t = TA.Theme and TA.Theme.active
        local fill = (t and t.glass and t.glass.sheet_fill) or { 0.063, 0.094, 0.133, 0.94 }
        local rim  = (t and t.glass and (t.glass.sheet_rim or t.glass.rim)) or { 1, 1, 1, 0.18 }
        f:SetBackdropColor(fill[1], fill[2], fill[3], math.max(fill[4] or 0.94, 0.94))
        f:SetBackdropBorderColor(rim[1], rim[2], rim[3], rim[4])
    end
end

function M:OpenImportDialog()
    if InCombat() then
        if type(TA.Raw) == "function" and TA.LOG then
            TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r Cannot open weight import during combat.")
        end
        return nil
    end
    if self._importFrame then
        ApplyImportTheme(self._importFrame)
        self._importFrame:Show()
        return self._importFrame
    end
    if type(CreateFrame) ~= "function" then return nil end

    local f = CreateFrame("Frame", "ToonAgePawnImportFrame", UIParent, "BackdropTemplate")
    f:SetSize(480, 310)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
        })
        ApplyImportTheme(f)
    end
    if type(UISpecialFrames) == "table" then
        UISpecialFrames[#UISpecialFrames + 1] = "ToonAgePawnImportFrame"
    end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText("Import Custom Stat Weights")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -6, -6)

    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", 16, -38)
    sub:SetText("Stored account-wide per flavor -> class -> spec. Flagged [Stale] after 30d or build change.")

    local srcLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    srcLbl:SetPoint("TOPLEFT", 16, -60)
    srcLbl:SetText("Source label:")

    local srcBox = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    srcBox:SetSize(220, 22)
    srcBox:SetPoint("LEFT", srcLbl, "RIGHT", 8, 0)
    srcBox:SetAutoFocus(false)
    srcBox:SetText("User Pawn import")

    local bracket = "leveling"
    local brBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    brBtn:SetSize(110, 22)
    brBtn:SetPoint("LEFT", srcBox, "RIGHT", 10, 0)
    brBtn:SetText("Leveling")
    brBtn:SetScript("OnClick", function(selfBtn)
        bracket = (bracket == "leveling") and "endgame" or "leveling"
        selfBtn:SetText((bracket == "leveling") and "Leveling" or "Endgame")
    end)

    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -90)
    scroll:SetPoint("BOTTOMRIGHT", -34, 72)

    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetWidth(420)
    edit:SetFontObject("ChatFontNormal")
    edit:SetAutoFocus(true)
    edit:SetScript("OnEscapePressed", function() f:Hide() end)
    scroll:SetScrollChild(edit)

    local status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("BOTTOMLEFT", 16, 46)
    status:SetPoint("BOTTOMRIGHT", -16, 46)
    status:SetJustifyH("LEFT")
    status:SetText("Paste a standard Pawn:v1: weight string below and click Import.")

    local importBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    importBtn:SetSize(120, 24)
    importBtn:SetPoint("BOTTOMLEFT", 16, 14)
    importBtn:SetText("Import Weights")
    importBtn:SetScript("OnClick", function()
        local parsed, err = M.ParsePawnString(edit:GetText(), {
            source  = srcBox:GetText(),
            bracket = bracket,
        })
        if not parsed then
            status:SetText("|cFFFF5555" .. tostring(err) .. "|r")
            return
        end
        local okSave, keyOrErr = M:SaveProfile(parsed)
        if not okSave then
            status:SetText("|cFFFF5555" .. tostring(keyOrErr) .. "|r")
            return
        end
        status:SetText("|cFF4AFF7ASaved " .. tostring(parsed.name) .. " -> " .. tostring(keyOrErr) .. "|r")
        if TA.QueueUIRefresh then TA:QueueUIRefresh("HONEST_GEAR_WEIGHTS") end
        if TA.GearAdvice and TA.GearAdvice.RefreshArrows then
            pcall(TA.GearAdvice.RefreshArrows, TA.GearAdvice)
        end
    end)

    local clearBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    clearBtn:SetSize(100, 24)
    clearBtn:SetPoint("LEFT", importBtn, "RIGHT", 8, 0)
    clearBtn:SetText("Clear Spec")
    clearBtn:SetScript("OnClick", function()
        local cleared = M:ClearProfile()
        status:SetText(cleared and "Cleared active spec weights." or "No weights saved for active spec.")
        if TA.QueueUIRefresh then TA:QueueUIRefresh("HONEST_GEAR_WEIGHTS") end
    end)

    self._importFrame = f
    return f
end

-- ── Debounced Events & Slash Command ─────────────────────────────────────────

local function ScheduleRefresh(event)
    if M._refreshPending then return end
    M._refreshPending = true
    local function Run()
        M._refreshPending = nil
        if event == "PLAYER_LOGIN" or event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYER_LEVEL_UP" then
            pcall(M.SaveAltSnapshot, M)
        end
    end
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.15, Run)
    else
        Run()
    end
end

function M:OnEvent(event)
    -- Synchronously mark dirty so reads never see stale data during debounce.
    self:InvalidateCache(event)
    if event == "PLAYER_REGEN_ENABLED" then
        ScheduleRefresh(event)
        return
    end
    if InCombat() then return end
    if event == "BAG_UPDATE" then return end
    ScheduleRefresh(event)
end

M.Events = {
    "PLAYER_LOGIN",
    "PLAYER_ENTERING_WORLD",
    "PLAYER_EQUIPMENT_CHANGED",
    "UNIT_INVENTORY_CHANGED",
    "BAG_UPDATE_DELAYED",
    "BAG_UPDATE",
    "PLAYER_LEVEL_UP",
    "PLAYER_TALENT_UPDATE",
    "TRAIT_CONFIG_UPDATED",
    "ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_SPECIALIZATION_CHANGED",
    "CHARACTER_POINTS_CHANGED",
    "SOCKET_INFO_UPDATE",
    "UPDATE_INVENTORY_DURABILITY",
    "GET_ITEM_INFO_RECEIVED",
    "ITEM_DATA_LOAD_RESULT",
    "PLAYER_REGEN_ENABLED",
}

M.SlashCommands = {
    weights = function(self, arg)
        local cmd = Trim(tostring(arg or "")):lower()
        if cmd == "import" then
            self:OpenImportDialog()
            return
        elseif cmd == "clear" then
            local ok = self:ClearProfile()
            if type(TA.Raw) == "function" and TA.LOG then
                TA:Raw(TA.LOG.OUTPUT, ok and "[ToonAge] Cleared custom gear weights for active spec."
                    or "[ToonAge] No custom gear weights saved for active spec.")
            end
            return
        end
        local profile = self:GetActiveProfile()
        local sup, scorer = self:ShouldSuppressTooltipPercent()
        local lines = { "-- ToonAge Honest Gear Weights --" }
        if profile then
            local stale, reason = M.IsProfileStale(profile)
            lines[#lines + 1] = string.format("Profile: %s (%s · %s · %s)%s",
                tostring(profile.name), tostring(profile.bracket),
                tostring(profile.date), tostring(profile.source),
                stale and (" [Stale: " .. reason .. "]") or "")
        else
            lines[#lines + 1] = "Profile: none (use /ta weights import to add custom weights)"
        end
        lines[#lines + 1] = sup
            and ("Tooltip %: suppressed (deferring to " .. tostring(scorer) .. ")")
            or "Tooltip %: standalone (labeled estimate)"
        lines[#lines + 1] = "Commands: /ta weights import | /ta weights clear"
        if type(TA.Raw) == "function" and TA.LOG then
            TA:Raw(TA.LOG.OUTPUT, table.concat(lines, "\n"))
        end
    end,
}

return M
