-- ToonAge/Modules/Combat/CombatState.lua
-- Lightweight combat state snapshot for smart rotation priority highlighting.
--
-- Architecture (inspired by WeakAuras trigger system):
--   • Event-driven primary updates (UNIT_POWER, UNIT_AURA, SPELL_COOLDOWN_CHANGED)
--   • Throttled secondary polling (0.1s) for periodic re-evaluation
--   • Exposes a simple state table that Rotation.lua queries for highlighting
--   • NO state prediction, NO ability handlers (that's Hekili's job)
--   • Goal: "which row should glow" based on what's currently true
--
-- ═══════════════════════════════════════════════════════════════════════════════

local TA = ToonAge
local U = TA.Utils

local CS = {}
TA:RegisterModule("CombatState", CS)

CS.GCD_SPELL_ID = 61304   -- hidden "Global Cooldown" spell; checked by /ta spellaudit

-- ── State table ───────────────────────────────────────────────────────────────
-- Readable by Rotation.lua and any module that needs combat context.

CS.state = {
    inCombat = false,
    restricted = false,
    health = 100,
    healthMax = 100,
    healthPct = 100,
    -- *Known flags (G11, 2026-10-03): false when the client returned a secret
    -- value on the last read. The previous number is kept, but it is stale,
    -- and consumers can see that -- same convention as group.known below.
    healthKnown = true,
    powerKnown = true,
    targetKnown = true,
    power = 0, -- primary resource (mana, rage, energy, etc.)
    powerMax = 100,
    powerPct = 0,
    powerType = 0, -- Enum.PowerType
    comboPoints = 0, -- for rogues/druids/etc.
    targetExists = false,
    targetHealth = 100,
    targetPct = 100,
    targetTTD = 999, -- Time-To-Die estimate (seconds); 999 = unknown/long-lived
    buffs = {}, -- [spellID] = { stacks=N, expires=T }
    debuffs = {}, -- [spellID] = { stacks=N, expires=T } (on target)
    -- Same records, keyed by lowercased aura name, for the cast-id-is-not-
    -- aura-id case. See the note in UpdateBuffs.
    buffNames = {},   -- ["shield block"] = { stacks=N, expires=T }
    debuffNames = {}, -- ["moonfire"]     = { stacks=N, expires=T } (on target)
    cooldowns = {}, -- [spellID] = { start=T, duration=D, charges=N }
    gcd = 0, -- remaining GCD in seconds
    aoeCount = 1, -- estimated enemies nearby (from nameplates)
    -- Group health for healer conditions. `known` is false when the client
    -- would not give readable health (restricted contexts), in which case heal
    -- conditions stay permissive instead of hiding heals.
    group = { known = false, members = 1, lowestPct = 100, hurt90 = 0, hurt75 = 0, hurt50 = 0, triage = nil,
        -- dispel: a group member carries a debuff THIS character can remove.
        -- Scanned inside UpdateGroup. known=false when a member's debuffs read
        -- secret/unreadable; the predicate (C.AllyNeedsDispel) then degrades
        -- PERMISSIVE (true), like the heal predicates -- a missed dispel prompt
        -- is the safe failure for a support action.
        dispel = { known = false, present = false } },
    -- Target has a stealable/purgeable (Magic) buff, for C.TargetHasStealable.
    -- Pure fact only; whether YOU can purge composes via C.Usable() on the
    -- entry. known=false (secret/absent) -> predicate false (offense-adjacent,
    -- conservative, same as the interrupt predicate).
    targetSteal = { known = false, present = false },
    -- Incoming damage rate on the player, for C.IncomingDamage -- a defensive
    -- trigger beyond raw HP%. Sampled from health deltas (see UpdateIncomingDamage).
    -- On modern clients player health reads secret in combat, so known is often
    -- false exactly when it matters; the predicate degrades to false then
    -- (never a false "pop a defensive" that wastes a cooldown).
    incomingDps = { known = false, perSec = 0 },
    -- Target's current cast, for C.TargetCastingInterruptible. `known` is false
    -- when the client won't give readable cast data (secret in combat, or the
    -- UnitCastingInfo API absent) -- same convention as group.known. The
    -- predicate degrades to FALSE on known=false: a wrong "interrupt now" burns
    -- the kick and trains the user to ignore the engine, so it is the
    -- conservative direction (opposite of the heal predicates). `interruptible`
    -- is the client's own notInterruptible flag inverted -- never a hardcoded
    -- spell list. See Docs/INTERRUPT_PREDICATE.md.
    targetCast = { known = false, casting = false, interruptible = false, name = nil, endTime = nil },
}

-- ── Internal throttle ─────────────────────────────────────────────────────────
local POLL_INTERVAL = 0.1
local pollTicker = nil
local dirty = true -- set true on any event, cleared after snapshot

-- ── Snapshot functions ────────────────────────────────────────────────────────

--- A readable number, or nil. Secret values are asked about first (U.IsSecret,
--- the same test U.SafeNum uses) instead of relying on tonumber(tostring(x))
--- happening to return nil for them (G11). nil -- not 0 -- so a hidden value
--- is never mistaken for "health 0" or "no rage".
local function Num(v)
    if v == nil or U.IsSecret(v) then return nil end
    return tonumber(v)
end

local function Read(fn, ...)
    local ok, v = pcall(fn, ...)
    if not ok then return nil end
    return Num(v)
end

local function UpdateHealth()
    local s = CS.state
    local h, hm = Read(UnitHealth, "player"), Read(UnitHealthMax, "player")
    if not (h and hm) then
        s.healthKnown = false          -- keep the last numbers; flag them stale
        return
    end
    s.healthKnown = true
    s.health = h
    s.healthMax = (hm > 0) and hm or 1
    s.healthPct = s.health / s.healthMax * 100
end

local function UpdatePower()
    local s = CS.state
    local pt = Read(UnitPowerType, "player") or s.powerType or 0
    local p, pm = Read(UnitPower, "player"), Read(UnitPowerMax, "player")
    s.powerType = pt
    if not (p and pm) then
        s.powerKnown = false
    else
        s.powerKnown = true
        s.power = p
        s.powerMax = (pm > 0) and pm or 1
        s.powerPct = s.power / s.powerMax * 100
    end
    local cpEnum = Enum and Enum.PowerType and Enum.PowerType.ComboPoints
    if cpEnum then
        local cpMax = Read(UnitPowerMax, "player", cpEnum) or 0
        if pt == cpEnum or cpMax > 0 then
            local cp = Read(UnitPower, "player", cpEnum)
            if cp then s.comboPoints = cp end
        else
            s.comboPoints = 0
        end
    end
end

local function UpdateTarget()
    local s = CS.state
    s.targetExists = UnitExists("target") and not UnitIsDead("target") and UnitCanAttack("player", "target")
    if s.targetExists then
        local h, hm = Read(UnitHealth, "target"), Read(UnitHealthMax, "target")
        if h and hm then
            s.targetKnown = true
            s.targetHealth = h
            s.targetPct = (hm > 0) and (h / hm * 100) or 100
        else
            s.targetKnown = false
        end
    else
        s.targetKnown = true
        s.targetHealth = 0
        s.targetPct = 100
    end
end

-- ── Target cast tracking ──────────────────────────────────────────────────────
-- Event-driven only (UNIT_SPELLCAST_* on the target); no polling. Reads the
-- client's own cast info and its notInterruptible flag -- never a hardcoded
-- spell list, which would be per-spec theorycraft that goes stale.
--
-- Capability: UnitCastingInfo is read through TA.Caps when that layer is present
-- (it ships on the Forever/TBC TOCs), else a guarded direct call. Same
-- Caps-if-present/fallback shape as C.PlayerMoving. When G3 wires Caps on every
-- client this collapses to one Caps path. If the API does not resolve, the cast
-- events are never registered (see CS:Init) and known stays false forever.

--- Resolve a bare-global function through Caps if present, else directly.
--- Returns the callable or nil. Never throws.
local function CastFn(name)
    local Caps = TA and TA.Caps
    if Caps and Caps.Fn then
        return Caps.Fn(name)
    end
    local fn = _G and _G[name]
    return (type(fn) == "function") and fn or nil
end

--- True if the client exposes the cast API at all (gates event registration).
local function TargetCastReadable()
    return CastFn("UnitCastingInfo") ~= nil or CastFn("UnitChannelInfo") ~= nil
end

--- Populate state.targetCast from UnitCastingInfo/UnitChannelInfo("target").
--- Degrades to known=false (never a throw, never a false "casting") when the
--- data is secret or the API is absent.
local function UpdateTargetCast()
    local s = CS.state
    local tc = s.targetCast

    -- No target, or target not attackable: nothing to interrupt.
    if not s.targetExists then
        tc.known = true          -- we DO know: there is no cast
        tc.casting = false
        tc.interruptible = false
        tc.name = nil
        tc.endTime = nil
        return
    end

    local casting = CastFn("UnitCastingInfo")
    local channel = CastFn("UnitChannelInfo")
    if not (casting or channel) then
        tc.known = false         -- API absent -- unreadable, not "no cast"
        return
    end

    -- Try a hard cast first, then a channel.
    -- UnitCastingInfo: (name, text, tex, startMS, endMS, isTrade, castID, notInterruptible, spellID)
    -- UnitChannelInfo: (name, text, tex, startMS, endMS, isTrade, notInterruptible, spellID)
    local function readOne(fn, isChannel)
        if not fn then return nil end
        local ok, name, _, _, _, endMS, _, r7, r8 = pcall(fn, "target")
        if not ok then return false end
        if name == nil then return nil end
        local notInterruptible = isChannel and r7 or r8
        if U.IsSecret(name) or U.IsSecret(notInterruptible) or U.IsSecret(endMS) then return false end
        return { name = tostring(name), endMS = U.SafeNum(endMS), notInterruptible = notInterruptible }
    end

    local info = readOne(casting, false)
    if info == nil then info = readOne(channel, true) end

    if info == false then
        tc.known = false         -- secret or errored -> keep last values stale
        return
    end
    if info == nil then
        tc.known = true          -- readable, and nothing is being cast
        tc.casting = false
        tc.interruptible = false
        tc.name = nil
        tc.endTime = nil
        return
    end

    tc.known = true
    tc.casting = true
    tc.interruptible = (info.notInterruptible == false)
    tc.name = info.name
    tc.endTime = info.endMS
end

-- ── Dispel / purge capability ──────────────────────────────────────────────────
-- "What debuff types can THIS character remove?" There is no single API that
-- answers it, so it is derived from the character's known dispel spell(s). The
-- map is MECHANICAL FACT, not tuning (Cleanse clears Magic/Disease; that does
-- not drift with balance patches the way stat weights do), and it is
-- version-stamped per the doctrine. Keyed by class; value lists the dispel
-- types the class's PvE dispel toolkit can clear when the relevant spell is
-- known. Talent-gated dispels are intentionally conservative here -- a missed
-- dispel prompt degrades permissive anyway (C.AllyNeedsDispel).
--
-- SOURCE: Blizzard dispel mechanics, retail 11.x/12.x; confirmed per class.
-- Classic-era dispel sets differ and are handled when the predicate is ported
-- (cross-version rule) -- this map is the retail set, where the predicate file
-- currently ships.
local DISPEL_BY_CLASS = {
    PRIEST  = { Magic = true, Disease = true },
    PALADIN = { Magic = true, Poison = true, Disease = true },
    SHAMAN  = { Magic = true, Curse = true },
    DRUID   = { Magic = true, Curse = true, Poison = true },
    MONK    = { Magic = true, Poison = true, Disease = true },
    MAGE    = { Curse = true },
    EVOKER  = { Magic = true, Poison = true, Disease = true, Curse = true },
    WARLOCK = { Magic = true },   -- via pet (Fel/Observer); Magic on the player
    HUNTER  = { },                -- no standard ally debuff dispel
    -- Consume Magic is an OFFENSIVE purge (strips buffs from enemies), not a
    -- friendly dispel -- confirmed warcraft.wiki.gg Magic dispel-type page
    -- ("only buffs from enemy targets"). DH has no ally debuff dispel, so this
    -- is empty for AllyNeedsDispel's purposes. (Its purge is still relevant to
    -- C.TargetHasStealable, which does not consult this map.)
    DEMONHUNTER = { },
    DEATHKNIGHT = { },
    ROGUE   = { },
    WARRIOR = { },
}

--- The dispel-type set this character can clear, or nil if none / unknown class.
--- Read from the player's class; the actual spell-known refinement is left to
--- the conservative-permissive degrade, so a class with the toolkit but the
--- spell untalented still prompts (safe direction) rather than silently never.
local function PlayerDispelTypes()
    -- UnitClass returns (localizedName, ENGLISH_UPPER_TOKEN); pcall prepends ok.
    local ok, _, token = pcall(UnitClass, "player")
    if not ok or type(token) ~= "string" then return nil end
    return DISPEL_BY_CLASS[token]
end

-- ── Target stealable (purge) tracking ──────────────────────────────────────────
-- Walks the TARGET's BUFFS (we read target debuffs elsewhere, not its buffs) and
-- reports whether any is Magic -- the type purge/Spellsteal operate on. Pure
-- fact; whether the player can purge composes via C.Usable() on the entry.
local function UpdateTargetSteal()
    local s = CS.state
    local ts = s.targetSteal
    if not s.targetExists then
        ts.known = true
        ts.present = false
        return
    end
    if not (C_UnitAuras and C_UnitAuras.GetBuffDataByIndex) then
        ts.known = false
        return
    end
    local present, sawSecret = false, false
    for i = 1, 40 do
        local ok, auraData = pcall(C_UnitAuras.GetBuffDataByIndex, "target", i)
        if not ok or not auraData then break end
        local dt = auraData.dispelName
        if U.IsSecret(dt) then
            sawSecret = true
        elseif dt == "Magic" then
            present = true
            break
        end
    end
    if sawSecret and not present then
        ts.known = false         -- couldn't fully read -> stale, not "none"
        return
    end
    ts.known = true
    ts.present = present
end

-- ── Incoming damage sampling ────────────────────────────────────────────────────
-- Health-delta over a short window: a defensive trigger beyond raw HP%. Reuses
-- the TTD sampler shape. On modern clients player health reads secret in combat,
-- so known is often false exactly when this matters -- that is reported
-- honestly (predicate degrades to false), not papered over.
local INCOMING_WINDOW = 3.0
local incomingSamples = {}   -- { { time, hp }, ... } absolute health, player

local function UpdateIncomingDamage()
    local s = CS.state
    local id = s.incomingDps
    -- Health unreadable (secret/absent): do not sample, flag unknown, keep last.
    if s.healthKnown == false or type(s.health) ~= "number" then
        id.known = false
        wipe(incomingSamples)
        return
    end
    local now = GetTime()
    incomingSamples[#incomingSamples + 1] = { time = now, hp = s.health }
    while #incomingSamples > 0 and (now - incomingSamples[1].time) > INCOMING_WINDOW do
        table.remove(incomingSamples, 1)
    end
    if #incomingSamples < 2 then
        id.known = true
        id.perSec = 0            -- readable, just not enough history yet
        return
    end
    local first, last = incomingSamples[1], incomingSamples[#incomingSamples]
    local dt = last.time - first.time
    local lost = first.hp - last.hp          -- positive = net damage taken
    id.known = true
    id.perSec = (dt > 0 and lost > 0) and (lost / dt) or 0
end

-- ── Time-To-Die (TTD) estimation ──────────────────────────────────────────────
-- Tracks target HP change rate over a 3-second sliding window.
-- If target is losing HP steadily, estimates seconds until death.
local TTD_WINDOW = 3.0 -- seconds of history to consider
local ttdSamples = {} -- { { time, healthPct }, ... }

local function UpdateTTD()
    local s = CS.state
    if not s.targetExists then
        s.targetTTD = 999
        wipe(ttdSamples)
        return
    end
    -- A stale (secret) reading is not a sample: it would look like the target
    -- stopped losing health and push TTD to "long-lived".
    if s.targetKnown == false then
        s.targetTTD = 999
        return
    end

    local now = GetTime()
    table.insert(ttdSamples, { time = now, pct = s.targetPct })

    -- Trim old samples outside the window
    while #ttdSamples > 0 and (now - ttdSamples[1].time) > TTD_WINDOW do
        table.remove(ttdSamples, 1)
    end

    -- Need at least 2 samples to compute rate
    if #ttdSamples < 2 then
        s.targetTTD = 999
        return
    end

    -- Calculate HP loss rate (% per second) using first and last sample
    local oldest = ttdSamples[1]
    local newest = ttdSamples[#ttdSamples]
    local dt = newest.time - oldest.time
    if dt < 0.5 then
        s.targetTTD = 999
        return
    end

    local dpct = oldest.pct - newest.pct -- positive = losing health
    if dpct <= 0 then
        -- Target is healing or stable
        s.targetTTD = 999
        return
    end

    local ratePctPerSec = dpct / dt
    -- Estimate time to reach 0% from current
    s.targetTTD = s.targetPct / ratePctPerSec
end

-- 12.0 (Midnight) returns aura fields as *secret* values. A secret cannot be
-- used as a table key -- `s.buffs[auraData.spellId] = ...` raises "attempted to
-- perform indexed assignment on a table that cannot be indexed with secret
-- keys". The pcall below used to wrap only the API call, so the call succeeded
-- and the assignment on the next line threw outside its protection.
--
-- That failure was silent and expensive: Init.lua's OnEvent pcall caught it, so
-- the addon survived, but wipe() had already run and the loop aborted on the
-- FIRST aura -- leaving s.buffs empty for the whole fight. AlreadyActive() then
-- read nil for every aura and always returned false, so the rotation never knew
-- what was already applied and GetNextN kept returning the same top entries.
-- The "prediction is stuck on the same three abilities" symptom was this bug.
--
-- U.SafeNum (tonumber(tostring(v))) is the project's established coercion for
-- tainted/secret numbers -- see .rules.md. Apply it to every field that is later
-- used as a key or in arithmetic, not just the ID.
local function UpdateBuffs()
    local s = CS.state
    wipe(s.buffs)
    wipe(s.buffNames)
    for i = 1, 40 do
        local ok, auraData = pcall(C_UnitAuras.GetBuffDataByIndex, "player", i)
        -- nil auraData means we ran past the last aura: a real end-of-list.
        if not ok or not auraData then
            break
        end
        local id = U.SafeNum(auraData.spellId)
        if id > 0 then
            local rec = {
                stacks = U.SafeNum(auraData.applications),
                expires = U.SafeNum(auraData.expirationTime),
            }
            s.buffs[id] = rec
            -- Also index by name. A spell's CAST id is routinely not its AURA
            -- id -- Shield Block is cast as 2565 but lands as buff 132404,
            -- Moonfire as 8921 but 164812 -- so an id-only lookup silently
            -- reports "not active" for those and the rotation keeps
            -- recommending something already up. The name is the same on both
            -- sides and is localized by the client, which is why it is read
            -- from the aura rather than compared against English data labels.
            if auraData.name ~= nil and not U.IsSecret(auraData.name) then
                local nm = tostring(auraData.name)
                if nm ~= "" then s.buffNames[nm:lower()] = rec end
            end
        end
    end
end

local function UpdateDebuffsOnTarget()
    local s = CS.state
    wipe(s.debuffs)
    wipe(s.debuffNames)
    if not s.targetExists then
        return
    end
    for i = 1, 40 do
        -- 12.0: GetDebuffDataByIndex can error when tainted, and its returned
        -- fields are secret -- see the note above UpdateBuffs for why the key
        -- must be coerced before it touches the table.
        local ok, auraData = pcall(C_UnitAuras.GetDebuffDataByIndex, "target", i, "PLAYER")
        if not ok or not auraData then
            break
        end
        local id = U.SafeNum(auraData.spellId)
        if id > 0 then
            local rec = {
                stacks = U.SafeNum(auraData.applications),
                expires = U.SafeNum(auraData.expirationTime),
            }
            s.debuffs[id] = rec
            if auraData.name ~= nil and not U.IsSecret(auraData.name) then
                local nm = tostring(auraData.name)
                if nm ~= "" then s.debuffNames[nm:lower()] = rec end
            end
        end
    end
end

local function UpdateCooldowns(spellIDs)
    local s = CS.state
    -- Only update specific spellIDs if provided, otherwise skip (too expensive to scan all)
    if not spellIDs then
        return
    end
    for _, spellID in ipairs(spellIDs) do
        local okCd, cdInfo = pcall(C_Spell.GetSpellCooldown, spellID)
        if okCd and cdInfo then
            -- Coerced on the way in, so every reader gets plain numbers.
            -- IsReady() adds these together; arithmetic on a secret throws.
            s.cooldowns[spellID] = {
                start = U.SafeNum(cdInfo.startTime),
                duration = U.SafeNum(cdInfo.duration),
                charges = 0,
            }
            -- Check charges (guard against secret charge counts on 12.x)
            local chOk, charges = pcall(C_Spell.GetSpellCharges, spellID)
            if chOk and charges then
                s.cooldowns[spellID].charges = U.SafeNum(charges.currentCharges)
            end
        end
    end
end

local function UpdateGCD()
    local s = CS.state
    local start, duration = U.GetSpellCooldown(CS.GCD_SPELL_ID) -- the hidden GCD spell
    start, duration = U.SafeNum(start), U.SafeNum(duration)
    if start > 0 and duration > 0 then
        local remaining = (start + duration) - GetTime()
        s.gcd = remaining > 0 and remaining or 0
    else
        s.gcd = 0
    end
end

local function UpdateAoeCount()
    local s = CS.state
    -- Count hostile nameplates as a proxy for nearby enemies
    local count = 0
    local nameplates = C_NamePlate.GetNumNamePlates and C_NamePlate.GetNumNamePlates() or 0
    -- Iterate nameplates (up to 40)
    -- Only count enemies that are in combat with you or your group. Counting
    -- every hostile nameplate (up to ~40 yards) inflated the count with packs
    -- that weren't pulled, flipping the bar to AoE priorities on a single target.
    for i = 1, 40 do
        local unit = "nameplate" .. i
        if UnitExists(unit) and UnitCanAttack("player", unit) and not UnitIsDead(unit) then
            local engaged = false
            local okT, threat = pcall(UnitThreatSituation, "player", unit)
            if okT and threat ~= nil then engaged = true end
            if not engaged then
                local okC, fighting = pcall(UnitAffectingCombat, unit)
                local okG, inGroup = pcall(function() return IsInGroup() end)
                -- Solo: any hostile in combat near you counts; in a group we
                -- rely on the threat table so another player's pull doesn't.
                if okC and fighting and not (okG and inGroup) then engaged = true end
            end
            if UnitIsUnit and UnitIsUnit(unit, "target") then engaged = true end
            if engaged then count = count + 1 end
        end
    end
    s.aoeCount = math.max(1, count)
end

-- ── Group health (healers) ────────────────────────────────────────────────────
local function ReadHealthPct(unit)
    local ok, pct = pcall(function()
        local h = Read(UnitHealth, unit)
        local m = Read(UnitHealthMax, unit)
        if not h or not m or m <= 0 then return nil end
        return h / m * 100
    end)
    return ok and pct or nil
end

local function UpdateGroup()
    local g = CS.state.group
    local units = { "player" }
    if IsInRaid and IsInRaid() then
        for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do units[#units + 1] = "raid" .. i end
    elseif IsInGroup and IsInGroup() then
        for i = 1, 4 do units[#units + 1] = "party" .. i end
    end

    local seen, known = 0, 0
    local lowest, hurt90, hurt75, hurt50 = 100, 0, 0, 0
    local best, bestUrgency = nil, 0
    -- Dispel scan state: which types we can clear, whether any member carries
    -- one, and whether a debuff read came back secret (so we can flag unknown).
    local dispelTypes = PlayerDispelTypes()
    local canScanDispel = dispelTypes ~= nil
        and C_UnitAuras ~= nil and C_UnitAuras.GetDebuffDataByIndex ~= nil
    local dispelPresent, dispelSawSecret = false, false
    for _, unit in ipairs(units) do
        local exists = UnitExists(unit) and not UnitIsDeadOrGhost(unit)
            and (unit == "player" or UnitIsConnected(unit))
        if exists and not (unit ~= "player" and UnitIsUnit(unit, "player")) then
            seen = seen + 1
            -- Dispel: does this member carry a debuff whose type we can clear?
            if canScanDispel and not dispelPresent then
                for i = 1, 40 do
                    local okA, aura = pcall(C_UnitAuras.GetDebuffDataByIndex, unit, i)
                    if not okA or not aura then break end
                    local dt = aura.dispelName
                    if U.IsSecret(dt) then
                        dispelSawSecret = true
                    elseif dt and dispelTypes[dt] then
                        dispelPresent = true
                        break
                    end
                end
            end
            local pct = ReadHealthPct(unit)
            if pct then
                known = known + 1
                if pct < lowest then lowest = pct end
                if pct < 90 then hurt90 = hurt90 + 1 end
                if pct < 75 then hurt75 = hurt75 + 1 end
                if pct < 50 then hurt50 = hurt50 + 1 end
                -- Triage: missing health, weighted toward tanks and emergencies.
                local urgency = 100 - pct
                local role = UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit)
                if role == "TANK" then urgency = urgency + 20 end
                if pct < 40 then urgency = urgency + 30 end
                if pct < 20 then urgency = urgency + 50 end
                if (100 - pct) > 15 and urgency > bestUrgency then
                    bestUrgency = urgency
                    local rawName = UnitName(unit)
                    local safeName = (rawName and not U.IsSecret(rawName)) and rawName or unit
                    best = { name = safeName, unit = unit, pct = pct, role = role, urgency = urgency }
                end
            end
        end
    end
    g.known = known > 0
    g.members = math.max(1, seen)
    g.lowestPct, g.hurt90, g.hurt75, g.hurt50 = lowest, hurt90, hurt75, hurt50
    g.triage = best
    -- Dispel verdict. known=false when we can't scan (no dispel toolkit / API)
    -- or a read came back secret without a confirmed hit -- C.AllyNeedsDispel
    -- then degrades PERMISSIVE (true), the safe direction for a support action.
    if not canScanDispel then
        g.dispel.known = false
        g.dispel.present = false
    elseif dispelSawSecret and not dispelPresent then
        g.dispel.known = false
    else
        g.dispel.known = true
        g.dispel.present = dispelPresent
    end
end
CS._UpdateGroup = UpdateGroup

-- ── Full snapshot ─────────────────────────────────────────────────────────────

function CS:Snapshot()
    local s = self.state
    s.inCombat = UnitAffectingCombat("player") or false
    pcall(UpdateHealth)
    pcall(UpdatePower)
    pcall(UpdateTarget)
    pcall(UpdateTTD)
    pcall(UpdateBuffs)
    pcall(UpdateDebuffsOnTarget)
    pcall(UpdateGCD)
    pcall(UpdateAoeCount)
    pcall(UpdateGroup)
    pcall(UpdateTargetSteal)
    pcall(UpdateIncomingDamage)
    dirty = false
end

-- ── Polling ticker ────────────────────────────────────────────────────────────

local function OnPoll()
    if not CS.state.inCombat and not dirty then
        return
    end
    CS:Snapshot()
end

-- ── Public API ────────────────────────────────────────────────────────────────

--- Check if a specific buff is active on the player.
--- @param spellID number
--- @return boolean active, number stacks, number remainingSec
function CS:HasBuff(spellID)
    local b = self.state.buffs[spellID]
    if not b then
        return false, 0, 0
    end
    local remaining = b.expires > 0 and (b.expires - GetTime()) or 999
    return remaining > 0, b.stacks, remaining
end

--- Check if a specific debuff is active on the target (cast by player).
--- @param spellID number
--- @return boolean active, number stacks, number remainingSec
function CS:HasDebuff(spellID)
    local d = self.state.debuffs[spellID]
    if not d then
        return false, 0, 0
    end
    local remaining = d.expires > 0 and (d.expires - GetTime()) or 999
    return remaining > 0, d.stacks, remaining
end

--- Check if a spell is off cooldown and usable.
--- @param spellID number
--- @return boolean ready, number remaining
function CS:IsReady(spellID)
    local cd = self.state.cooldowns[spellID]
    if not cd then
        -- Not tracked yet — do a live check
        local cdInfo = C_Spell.GetSpellCooldown(spellID)
        if not cdInfo then
            return true, 0
        end
        -- Live path: these come straight off the API and are secret in 12.0,
        -- so coerce before the arithmetic rather than after.
        local remaining = (U.SafeNum(cdInfo.startTime) + U.SafeNum(cdInfo.duration)) - GetTime()
        return remaining <= 0, math.max(0, remaining)
    end
    local remaining = (cd.start + cd.duration) - GetTime()
    if remaining <= 0 then
        return true, 0
    end
    return false, remaining
end

-- Does this ability need time to pay off (DoT / setup / ramp)? Used to suppress
-- it when the target is about to die.
--
-- This used to be inlined in GetNextN's if/elseif chain, where it had a bug that
-- silently swallowed abilities: entering the branch skipped the entry whether or
-- not it was actually long-ramp, because the computed result was discarded rather
-- than acted on. Since nearly every entry carries `tags`, that meant almost the
-- whole priority list was skipped once targetTTD dropped below 3 — the prediction
-- bar would stall or blank right as a mob was dying.
--
-- There used to be a tag check ahead of the name match, looking for `dot`,
-- `setup` or `ramp`. None of those three strings appears anywhere in Data/ —
-- the data only ever uses core, active, cd, defensive and aoe — so the branch
-- could not fire and the name match below was doing all the work regardless.
-- Removed rather than backfilled: tagging ~640 entries by hand to reproduce
-- what the name match already gets right is not worth it, and a half-tagged
-- data set would make this function's behaviour depend on which entries had
-- been reached. If tags are ever added for another purpose, re-add the check
-- then, against tags that actually exist.
local function IsLongRamp(entry)
    if entry.name then
        local ln = entry.name:lower()
        if
            ln:find("mark")
            or (ln:find("shock") and ln:find("flame"))
            or ln:find("corruption")
            or ln:find("agony")
            or ln:find("moonfire")
            or ln:find("sunfire")
            or ln:find("rake")
            or ln:find("rip")
            or ln:find("rupture")
            or ln:find("garrote")
            or ln:find("pain")
            or ln:find("vampiric")
            or ln:find("immolate")
            or ln:find("unstable")
        then
            return true
        end
    end
    return false
end

--- Evaluate an entry's `when` predicate (see Data/RotationConditions.lua).
--- Absent or erroring predicates are treated as "eligible" — a bad condition
--- must never hide an ability, only fail to promote it.
--- @return boolean eligible
local function PassesWhen(entry, state)
    if not entry.when then
        return true
    end
    -- Predicates receive (state, entry); the entry lets proc-aware conditions
    -- such as C.ExecuteOrProc consult the spellID.
    local ok, want = pcall(entry.when, state, entry)
    if not ok then
        if TA.ErrorLog then
            TA.ErrorLog:Log(
                "Rotation condition",
                string.format("%s (%s): %s", entry.name or "?", tostring(entry.spellID), tostring(want)),
                ""
            )
        end
        return true
    end
    return want ~= false
end

--- Is this ability already active as an aura, with meaningful duration left?
---
--- This is the one dynamic rule that needs no per-spec authoring: recasting a
--- DoT or self-buff that still has most of its duration remaining is wrong for
--- every spec in the game. Most damage-over-time and maintenance-buff spells
--- apply an aura whose spellID matches the cast, so this catches them
--- generically. Abilities that apply no aura simply never match.
---
--- Deliberately *not* applied to `isCd`/`isMajorCd` entries (already excluded
--- from prediction) or to entries with an explicit `when` — an author who wrote
--- a condition has said what they mean, and this should not second-guess it.
local AURA_REFRESH_WINDOW = 4 -- seconds; refresh inside this is fine (pandemic-ish)

-- Lowercased spell name for an id, resolved once per id. Used to match an
-- aura whose id differs from the id that cast it.
local nameCache = {}
local function SpellName(spellID)
    if not spellID then return nil end
    local cached = nameCache[spellID]
    if cached ~= nil then return cached or nil end
    local nm
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and type(info) == "table" and info.name then nm = tostring(info.name) end
    end
    if not nm and _G.GetSpellInfo then
        local ok, n = pcall(_G.GetSpellInfo, spellID)
        if ok and n then nm = tostring(n) end
    end
    nameCache[spellID] = nm and nm:lower() or false
    return nameCache[spellID] or nil
end
CS._SpellName = SpellName

local function AlreadyActive(entry, state)
    if entry.when then
        return false
    end
    local id = entry.spellID
    if not id then
        return false
    end

    local d = state.debuffs and state.debuffs[id]
    if d and d.expires and d.expires > 0 then
        if (d.expires - GetTime()) > AURA_REFRESH_WINDOW then
            return true
        end
    end

    local b = state.buffs and state.buffs[id]
    if b and b.expires and b.expires > 0 then
        if (b.expires - GetTime()) > AURA_REFRESH_WINDOW then
            return true
        end
    end

    -- Nothing matched by id. Try the spell's own name: for every ability whose
    -- aura carries a different id from the cast (Shield Block, Moonfire,
    -- Ignore Pain and friends), this is the check that actually works. The
    -- name comes from the client, so it matches the localized aura name.
    local nm = SpellName(id)
    if nm then
        local rec = (state.debuffNames and state.debuffNames[nm])
                 or (state.buffNames and state.buffNames[nm])
        if rec and rec.expires and rec.expires > 0
           and (rec.expires - GetTime()) > AURA_REFRESH_WINDOW then
            return true
        end
    end

    return false
end

-- ── Spell facts used by the look-ahead ────────────────────────────────────────

--- Base cooldown in seconds (0 for no cooldown). GetSpellCooldown reports 0
--- for a spell that is READY, so it cannot tell a filler from a 90s cooldown
--- that happens to be available; GetSpellBaseCooldown can.
local function BaseCooldown(spellID)
    local cd = 0
    if GetSpellBaseCooldown then
        local ok, ms = pcall(GetSpellBaseCooldown, spellID)
        if ok then cd = (U.SafeNum(ms) or 0) / 1000 end
    end
    if C_Spell and C_Spell.GetSpellCharges then
        local ok, ch = pcall(C_Spell.GetSpellCharges, spellID)
        if ok and ch then
            local d = U.SafeNum(ch.cooldownDuration)
            if d and d > cd then cd = d end
        end
    end
    return cd
end

--- True for spells that spend a non-mana resource (Energy, Rage, Runic Power,
--- Holy Power, combo points...). Those can't be cast back-to-back forever, so
--- the bar won't repeat them in consecutive slots. Mana fillers can repeat.
local function IsSpender(spellID)
    if not (C_Spell and C_Spell.GetSpellPowerCost) then return true end
    local ok, costs = pcall(C_Spell.GetSpellPowerCost, spellID)
    if not ok or type(costs) ~= "table" then return false end
    for _, c in ipairs(costs) do
        local cost = U.SafeNum(c.cost) or 0
        local minCost = U.SafeNum(c.minCost) or 0
        local ptype = U.SafeNum(c.type) or 0
        if (cost > 0 or minCost > 0) and ptype ~= 0 then return true end
    end
    return false
end

--- Spells currently replacing another (Vampiric Strike over Scourge Strike,
--- Void Blast over Smite, Thunder Blast over Thunder Clap...). IsSpellKnown is
--- false for many override IDs, which kept those entries off the bar entirely.
local function ActiveOverrides(priorities)
    local set = {}
    if not (C_Spell and C_Spell.GetOverrideSpell) then return set end
    for _, e in ipairs(priorities) do
        if e.spellID then
            local ok, over = pcall(C_Spell.GetOverrideSpell, e.spellID)
            over = ok and U.SafeNum(over) or 0
            if over > 0 and over ~= e.spellID then set[over] = true end
        end
    end
    return set
end

local function Knows(spellID, overrides)
    return U.IsSpellKnown(spellID) or (overrides and overrides[spellID]) or false
end

CS._BaseCooldown, CS._IsSpender, CS._ActiveOverrides = BaseCooldown, IsSpender, ActiveOverrides

--- Get the recommended "next ability" index from a priority list.
--- Evaluates: spell is known, off cooldown, meets level requirement.
--- Returns the index into the priorities array, or nil.
--- @param priorities table — array of rotation entry tables
--- @param playerLevel number
--- @return number|nil bestIndex, table|nil bestEntry
function CS:GetNextAbility(priorities, playerLevel)
    if not priorities then
        return nil, nil
    end
    local now = GetTime()
    local overrides = ActiveOverrides(priorities)

    for i, entry in ipairs(priorities) do
        local dominated = false
        repeat -- single-pass block for "continue" via break
            -- Skip cooldowns section (those are situational)
            if entry.isCd or entry.isMajorCd then
                dominated = true
                break
            end

            -- Level gate
            if entry.unlockLv and playerLevel < entry.unlockLv then
                dominated = true
                break
            end

            -- Suppress long-ramp abilities on a target that's about to die
            if IsLongRamp(entry) and self.state.targetTTD and self.state.targetTTD < 3 then
                dominated = true
                break
            end

            -- Must be a known spell
            if entry.spellID then
                local isKnown = Knows(entry.spellID, overrides)
                if not isKnown then
                    dominated = true
                    break
                end

                -- Authored condition (Data/RotationConditions.lua)
                if not PassesWhen(entry, self.state) then
                    dominated = true
                    break
                end

                -- Already ticking as a DoT/self-buff — don't suggest a re-cast
                if AlreadyActive(entry, self.state) then
                    dominated = true
                    break
                end

                -- Must be off cooldown (or have charges available)
                -- 12.0 PTR: cdInfo fields can be tainted secret numbers
                local cdOk = pcall(function()
                    local cdInfo = C_Spell.GetSpellCooldown(entry.spellID)
                    if cdInfo then
                        local dur = (Num(cdInfo.duration) or 0)
                        if dur > 1.5 then
                            local st = (Num(cdInfo.startTime) or 0)
                            local remaining = (st + dur) - GetTime()
                            if remaining > 0.1 then
                                local charges = C_Spell.GetSpellCharges(entry.spellID)
                                local curCh = charges and Num(charges.currentCharges)
                                if not charges or (curCh ~= nil and curCh == 0) then
                                    error("blocked")
                                end
                            end
                        end
                    end
                end)
                if not cdOk then
                    dominated = true
                    break
                end

                -- Must be usable (resource, etc.)
                if C_Spell.IsSpellUsable then
                    local usOk, usable = pcall(C_Spell.IsSpellUsable, entry.spellID)
                    if usOk and not U.IsSecret(usable) and usable == false then
                        dominated = true
                        break
                    end
                end
            end

        until true

        -- This ability passes all checks — it's the "next best" action
        if not dominated then
            return i, entry
        end
    end

    return nil, nil
end

--- Get the top N recommended abilities from the priority list with
--- GCD-forward simulation. After each ability is "selected," the engine
--- simulates that GCD has elapsed and that spell is on cooldown, then
--- re-evaluates for the next ability. This produces a true 3-GCD
--- lookahead rather than just "3 things available right now."
--- @param priorities table — array of rotation entry tables
--- @param playerLevel number
--- @param count number — how many abilities to return (default 3)
--- @return table — array of { index=number, entry=table } (up to count entries)
function CS:GetNextN(priorities, playerLevel, count)
    count = count or 3
    local results = {}
    if not priorities then
        return results
    end
    local now = GetTime()

    -- Simulated state: tracks which spellIDs have been "used" and at what
    -- simulated future time they become available again.
    local simUsed = {} -- [spellID] = simulated CD end time
    local simTime = now -- advances by GCD after each selection
    local GCD_LENGTH = 1.5 -- base GCD (haste would reduce, but 1.5 is safe)

    -- Get current haste for more accurate GCD estimate
    -- 12.0 PTR: GetHaste() can return a tainted "secret number"
    local ok, hasteVal = pcall(function()
        return (Num(GetHaste and GetHaste() or 0) or 0)
    end)
    local hastePercent = (ok and hasteVal) or 0
    if hastePercent > 0 then
        GCD_LENGTH = math.max(0.75, 1.5 / (1 + hastePercent / 100))
    end

    local overrides = ActiveOverrides(priorities)

    for pass = 1, count do
        local bestEntry = nil
        local bestIndex = nil

        for i, entry in ipairs(priorities) do
            -- Skip cooldowns section
            if entry.isCd or entry.isMajorCd then
                -- skip
            elseif entry.unlockLv and playerLevel < entry.unlockLv then
                -- skip — level gated
            elseif IsLongRamp(entry) and self.state.targetTTD and self.state.targetTTD < 3 then
                -- TTD filter: suppress long-ramp abilities (DoTs, marks, setup)
                -- when the target will die before they pay off.
            elseif entry.spellID then
                local dominated = false
                repeat
                    local isKnown = Knows(entry.spellID, overrides)
                    if not isKnown then
                        dominated = true
                        break
                    end

                    -- Authored condition (Data/RotationConditions.lua).
                    if not PassesWhen(entry, self.state) then
                        dominated = true
                        break
                    end

                    -- Generic aura rule: don't re-suggest a DoT/self-buff that is
                    -- already ticking. Only applied on the first simulated slot —
                    -- by slots 2 and 3 the aura may legitimately need refreshing,
                    -- and we can't model its decay accurately that far ahead.
                    if pass == 1 and AlreadyActive(entry, self.state) then
                        dominated = true
                        break
                    end

                    -- Check if this spell was already "used" in a prior simulated GCD
                    -- For spells with no CD (fillers): prevent picking same spell
                    -- in consecutive slots (real gameplay alternates)
                    if simUsed[entry.spellID] then
                        if simUsed[entry.spellID] > simTime then
                            -- Still on simulated cooldown
                            local chOk, charges = pcall(C_Spell.GetSpellCharges, entry.spellID)
                            local realCharges = (chOk and charges and Num(charges.currentCharges)) or 0
                            local usedCount = 0
                            for _, r in ipairs(results) do
                                if r.entry.spellID == entry.spellID then
                                    usedCount = usedCount + 1
                                end
                            end
                            if realCharges <= usedCount then
                                dominated = true
                                break
                            end
                        else
                            -- No cooldown left in the sim. Back-to-back repeats
                            -- are real for mana fillers (Frostbolt, Smite) but not
                            -- for resource spenders, which the sim can't refund.
                            local lastPicked = results[#results]
                            if lastPicked and lastPicked.entry.spellID == entry.spellID and IsSpender(entry.spellID) then
                                dominated = true
                                break
                            end
                        end
                    end

                    -- Check real cooldown state adjusted for simulated time offset
                    -- 12.0 PTR: cdInfo fields can be tainted secret numbers
                    local cdBlocked = pcall(function()
                        local cdInfo = C_Spell.GetSpellCooldown(entry.spellID)
                        if cdInfo then
                            local dur = (Num(cdInfo.duration) or 0)
                            if dur > 1.5 then
                                local cdStart = (Num(cdInfo.startTime) or 0)
                                local cdEnd = cdStart + dur
                                if cdEnd > simTime + 0.1 then
                                    local charges = C_Spell.GetSpellCharges(entry.spellID)
                                    local curCh = charges and Num(charges.currentCharges)
                                    if not charges or (curCh ~= nil and curCh == 0) then
                                        error("blocked") -- signal to outer pcall
                                    end
                                end
                            end
                        end
                    end)
                    if not cdBlocked then
                        dominated = true
                        break
                    end

                    -- Resource check (only for first pass — we can't predict regen accurately)
                    if pass == 1 and C_Spell.IsSpellUsable then
                        local usOk, usable = pcall(C_Spell.IsSpellUsable, entry.spellID)
                        if usOk and not U.IsSecret(usable) and usable == false then
                            dominated = true
                            break
                        end
                    end
                until true

                if not dominated and not bestEntry then
                    bestEntry = entry
                    bestIndex = i
                end
            end

            if bestEntry then
                break
            end -- found best for this pass
        end

        if bestEntry then
            table.insert(results, { index = bestIndex, entry = bestEntry })

            -- Simulate: the spell is cast at simTime, so its cooldown starts
            -- there (not at `now`), and it lasts the spell's BASE cooldown. The
            -- old code read the live cooldown, which is 0 for a ready spell, so
            -- a 90-second cooldown could show again two slots later.
            local castAt = simTime
            simTime = simTime + GCD_LENGTH
            if bestEntry.spellID then
                local spellCD = BaseCooldown(bestEntry.spellID)
                if spellCD < GCD_LENGTH then spellCD = GCD_LENGTH end
                simUsed[bestEntry.spellID] = castAt + spellCD
            end
        else
            break -- no more abilities available in simulated future
        end
    end

    return results
end

-- ── Event handling ────────────────────────────────────────────────────────────

function CS:OnEvent(event, ...)
    if event == "PLAYER_REGEN_DISABLED" then
        self.state.inCombat = true
        self.state.restricted = (TA.IsRestrictedContent and TA.IsRestrictedContent()) or false
        dirty = true
    elseif event == "PLAYER_REGEN_ENABLED" then
        self.state.inCombat = false
        self.state.restricted = (TA.IsRestrictedContent and TA.IsRestrictedContent()) or false
    elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
        local _, state = ...
        if type(state) == "number" and state > 0 then
            self.state.restricted = true
        else
            self.state.restricted = (TA.IsRestrictedContent and TA.IsRestrictedContent()) or false
        end
        dirty = true
    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        local unit = ...
        if unit == "player" then
            UpdateHealth()
            -- Health moved: resample the incoming-damage window.
            UpdateIncomingDamage()
            dirty = true
        end
        if unit == "target" then
            UpdateTarget()
        end
    elseif event == "UNIT_POWER_FREQUENT" or event == "UNIT_POWER_UPDATE" then
        local unit = ...
        if unit == "player" then
            UpdatePower()
            dirty = true
        end
    elseif event == "UNIT_AURA" then
        local unit = ...
        if unit == "player" then
            UpdateBuffs()
            dirty = true
        end
        if unit == "target" then
            UpdateDebuffsOnTarget()
            UpdateTargetSteal()
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        UpdateTarget()
        UpdateDebuffsOnTarget()
        -- A new target may already be mid-cast with no START event coming, so
        -- re-read rather than wait for one.
        UpdateTargetCast()
        UpdateTargetSteal()
        dirty = true
    elseif event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
        UpdateAoeCount()
    elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START"
        or event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_CHANNEL_STOP"
        or event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_SUCCEEDED"
        or event == "UNIT_SPELLCAST_DELAYED" then
        -- Registered via RegisterUnitEvent("...","target") where possible, so
        -- the unit arg is "target"; guard anyway in case a client ignores the
        -- unit filter and broadcasts.
        local unit = ...
        if unit == "target" then
            UpdateTargetCast()
            dirty = true
        end
    end
end

-- ── Init ──────────────────────────────────────────────────────────────────────

function CS:Init()
    -- CombatState uses its OWN event frame — NOT TA.eventFrame.
    -- This prevents taint propagation from other modules (MapPins, CoordResolver,
    -- etc.) from contaminating health/power/aura queries with "secret" values.
    -- Taint flows through shared frames; an isolated frame stays clean.
    local csFrame = CreateFrame("Frame", "TACombatStateFrame")
    self._eventFrame = csFrame

    local function regUnit(ev, u1, u2)
        local okUnit = csFrame.RegisterUnitEvent
            and pcall(csFrame.RegisterUnitEvent, csFrame, ev, u1, u2)
        if not okUnit then
            pcall(csFrame.RegisterEvent, csFrame, ev)
        end
    end

    csFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    csFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    -- Midnight/Forever context-scoped restriction transition (encounter, M+, PvP).
    -- Safe pcall: silently ignored on Classic/TBC/Mists clients without this event.
    pcall(csFrame.RegisterEvent, csFrame, "ADDON_RESTRICTION_STATE_CHANGED")
    -- Filter high-frequency unit events at the C++ engine layer so 20-40 player
    -- raid/BG bursts do not wake Lua for party/raid/nameplate units.
    regUnit("UNIT_HEALTH", "player", "target")
    regUnit("UNIT_POWER_FREQUENT", "player")
    regUnit("UNIT_AURA", "player", "target")
    csFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
    csFrame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
    csFrame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")

    -- Target cast tracking: only arm these where the client exposes the cast
    -- API (gates per client without a hardcoded flavor check). Filter to the
    -- target unit via RegisterUnitEvent so only the target's cast events reach
    -- this frame -- no broadcast, no per-frame cost (§9). Falls back to a plain
    -- RegisterEvent (handler re-checks the unit arg) if RegisterUnitEvent is
    -- unavailable.
    if TargetCastReadable() then
        local castEvents = {
            "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP",
            "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
            "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_SUCCEEDED",
            "UNIT_SPELLCAST_DELAYED",
        }
        for _, ev in ipairs(castEvents) do
            local okUnit = csFrame.RegisterUnitEvent
                and pcall(csFrame.RegisterUnitEvent, csFrame, ev, "target")
            if not okUnit then
                pcall(csFrame.RegisterEvent, csFrame, ev)
            end
        end
    end

    csFrame:SetScript("OnEvent", function(_, event, ...)
        if CS.OnEvent then
            local ok, err = pcall(CS.OnEvent, CS, event, ...)
            if not ok and TA.ErrorLog then
                TA.ErrorLog:Log("CombatState OnEvent", tostring(err), "")
            end
        end
    end)

    -- Do NOT snapshot during Init — UnitHealth() may be tainted during addon load.
    -- Defer first snapshot until the player is fully in the world (2s delay)
    C_Timer.After(2, function()
        local ok, err = pcall(CS.Snapshot, CS)
        if not ok and TA.debug then
            TA:Raw(TA.LOG.ERROR, "|cFFFF4444[TA CombatState]|r Deferred snapshot failed: " .. tostring(err))
        end
    end)

    -- Start polling ticker (only does work in combat or when dirty)
    pollTicker = C_Timer.NewTicker(POLL_INTERVAL, OnPoll)
end

-- No slash commands — this is a background service module
CS.SlashCommands = {}
