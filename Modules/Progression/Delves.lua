-- ToonAge/Modules/Delves.lua
-- Valeera companion advisor + Delve tier progression tracker

local TA = ToonAge
local U  = TA.Utils
local Z  = TA.Data.Zones

local Delves = {}
TA:RegisterModule("Delves", Delves)

Delves.frames     = {}
Delves.sideFrames = {}  -- persistent sidebar frames cleaned up by UI.lua on tab switch

-- ── Delve tier table ──────────────────────────────────────────────────
-- A GEAR guideline, not an access gate: tiers above the base ones unlock via the
-- account-wide Delves endgame achievement, not item level, so the estimate says
-- "what you're geared for", not what the game has unlocked.
-- To update each season: replace recIlvl/lootIlvl/bountyIlvl/vaultIlvl from the
-- Icy Veins (or Wowhead) delve tier table, the crest track per tier, and keep
-- Z.TRACKS in Data/ItemLevels.lua in sync (the progress bar reads it).
-- Corrected 2026-09-16 against Icy Veins' Delves guide (updated 2026-08-03) and its
-- "Five Mistcrests" article (2026-08-11). The table has TWO different ilvl columns and
-- the previous version used the wrong one for the estimate: it compared the player's
-- EQUIPPED ilvl against each tier's END-OF-RUN LOOT ilvl (266-295), so anyone at 295+
-- was labelled "Tier 11". The estimate now uses the RECOMMENDED ilvl column; loot,
-- Delver's Bounty and Great Vault ilvls are kept for display. `track` is the Mistcrest
-- the tier awards (T1-4 Adventurer, T5-6 Veteran, T7-10 Champion, T11 Hero). Bountiful
-- loot (Delver's Bounty) starts at Tier 4. Loot stops improving after Tier 8.
local TIERS = {
    { tier=1,  label="Tier 1",            recIlvl=170, lootIlvl=266, bountyIlvl=nil, vaultIlvl=279, track="Adventurer", bountiful=false },
    { tier=2,  label="Tier 2",            recIlvl=187, lootIlvl=269, bountyIlvl=nil, vaultIlvl=282, track="Adventurer", bountiful=false },
    { tier=3,  label="Tier 3",            recIlvl=200, lootIlvl=272, bountyIlvl=nil, vaultIlvl=285, track="Adventurer", bountiful=false },
    { tier=4,  label="Tier 4",            recIlvl=259, lootIlvl=276, bountyIlvl=282, vaultIlvl=285, track="Adventurer", bountiful=true  },
    { tier=5,  label="Tier 5",            recIlvl=268, lootIlvl=279, bountyIlvl=289, vaultIlvl=292, track="Veteran",    bountiful=true  },
    { tier=6,  label="Tier 6",            recIlvl=275, lootIlvl=282, bountyIlvl=295, vaultIlvl=298, track="Veteran",    bountiful=true  },
    { tier=7,  label="Tier 7",            recIlvl=281, lootIlvl=292, bountyIlvl=302, vaultIlvl=302, track="Champion",   bountiful=true  },
    { tier=8,  label="Tier 8 (loot cap)", recIlvl=290, lootIlvl=295, bountyIlvl=305, vaultIlvl=305, track="Champion",   bountiful=true  },
    { tier=9,  label="Tier 9",            recIlvl=296, lootIlvl=295, bountyIlvl=305, vaultIlvl=305, track="Champion",   bountiful=true  },
    { tier=10, label="Tier 10",           recIlvl=303, lootIlvl=295, bountyIlvl=305, vaultIlvl=305, track="Champion",   bountiful=true  },
    { tier=11, label="Tier 11 (Max)",     recIlvl=309, lootIlvl=295, bountyIlvl=305, vaultIlvl=305, track="Hero",       bountiful=true  },
}
-- Back-compat alias for any caller that still reads iLvlMin.
for _, t in ipairs(TIERS) do t.iLvlMin = t.recIlvl end

local function EstimateTier(iLvl)
    for i = #TIERS, 1, -1 do
        if iLvl >= TIERS[i].recIlvl then return TIERS[i] end
    end
    return TIERS[1]
end

-- ── Group role scan ────────────────────────────────────────────────────
local function ScanGroupRoles()
    local hasHealer, hasTank = false, false
    if IsInGroup() then
        local n = GetNumGroupMembers()
        for i = 1, n do
            local unit = IsInRaid() and ("raid" .. i) or ("party" .. i)
            if UnitExists(unit) then
                local r = UnitGroupRolesAssigned(unit)
                if r == "HEALER" then hasHealer = true end
                if r == "TANK"   then hasTank   = true end
            end
        end
        local pr = UnitGroupRolesAssigned("player")
        if pr == "HEALER" then hasHealer = true end
        if pr == "TANK"   then hasTank   = true end
    end
    return hasHealer, hasTank
end

-- ── Companion (Valeera Sanguinar) suggestion engine ────────────────────────────────────────────
-- Returns: mode ("HEALER"|"DPS"|"TANK"), reason, switchTip
local function SuggestCompanion(role, iLvl, tier, groupSize)
    local hasGroupHealer, hasGroupTank = ScanGroupRoles()

    -- Group logic: if party already has a healer, free Valeera for DPS
    if groupSize > 1 then
        if hasGroupHealer then
            return "DPS",
                "Your party has a healer — set Valeera to DPS.",
                "Switch to HEALER if your healer struggles on a difficult boss."
        elseif hasGroupTank then
            return "HEALER",
                "No dedicated healer in group — set Valeera to Healer.",
                "Switch to DPS if all members are heavily over-geared."
        else
            return "HEALER",
                "No healer or tank assigned — Valeera on Healer stabilizes the group.",
                "Once you out-gear the tier, switch Valeera to DPS."
        end
    end

    -- Solo logic
    if role == "TANK" then
        return "DPS",
            "Tanks are nearly self-sufficient — Valeera on DPS speeds clears.",
            "Only switch to HEALER if a boss is consistently killing you."
    elseif role == "HEALER" then
        return "DPS",
            "Healers self-sustain — Valeera on DPS speeds clears.",
            "Switch to HEALER if you run Mana-intensive builds in deep tiers."
    end

    -- Solo DPS: scale recommendation by tier difficulty
    if tier.tier <= 4 then
        return "HEALER",
            "Low tiers punish undergeared DPS — Valeera on Healer prevents wipes.",
            "Switch her to DPS once your iLvl is well above the tier's recommended " .. tier.recIlvl .. "."
    elseif tier.tier <= 8 then
        return "HEALER",
            "Tier " .. tier.tier .. ": Valeera on Healer keeps longer fights comfortable.",
            "Switch to DPS when this tier feels trivial (recommended " .. tier.recIlvl .. " iLvl)."
    elseif tier.tier <= 10 then
        return "DPS",
            "Tier " .. tier.tier .. ": your iLvl meets the tier — Valeera on DPS maximizes speed.",
            "Switch back to HEALER if attempting the tier for the first time."
    else
        return "DPS",
            "Tier 11 (max): Valeera on DPS for the fastest Hero Mistcrest runs.",
            "Only revert to HEALER if attempting Tier 11 severely undergeared."
    end
end

-- ── Color helpers ─────────────────────────────────────────────────────
local MODE_COLORS = {
    HEALER = { r=0.29, g=1.00, b=0.48, label="HEALER",  spec="Healer role"  },
    DPS    = { r=1.00, g=0.70, b=0.20, label="DPS",     spec="Damage role"  },
    TANK   = { r=0.29, g=0.65, b=1.00, label="TANK",    spec="Tank role"    },
}
local TRACK_COLORS = {
    Adventurer = { 0.70, 0.70, 0.70 },
    Veteran    = { 0.29, 0.82, 1.00 },
    Champion   = { 0.29, 1.00, 0.48 },
    Hero       = { 0.80, 0.45, 1.00 },
    Myth       = { 1.00, 0.55, 0.00 },
}

local BD = {
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
}

-- ── Events ────────────────────────────────────────────────────────────
function Delves:OnEvent(event, ...)
    -- Fix (2026-09-13): this panel's whole point is tracking gear progress
    -- against Delve tiers (U.GetAverageIlvl() drives the tier estimate and
    -- the progress bar), but neither event that actually changes equipped
    -- iLvl was in this list -- so looting and equipping upgrades from a
    -- delve run never refreshed the display. Matches the events Gear.lua/
    -- Character.lua already react to for the same reason. (Core/UI.lua's
    -- TAB_EVENTS.delves needed the same two events added for the coalesced
    -- tab-rebuild path -- fixed alongside this.)
    -- 2026-09-17: redrawing is left to Core/UI.lua's coalesced tab refresh
    -- (TAB_EVENTS.delves, which now includes spec and talent events). Rendering
    -- here as well drew into the content frame the refresh was about to throw
    -- away, and on PLAYER_SPECIALIZATION_CHANGED it could read the old spec.
end

-- ── Main render ───────────────────────────────────────────────────────
function Delves:Render(content, sidebar)
    for _, f in ipairs(self.frames) do if not f._laKind then f:Hide(); f:SetParent(nil) end end
    self.frames = {}

    local L         = TA.Layout
    local role      = U.GetPlayerRole()
    local iLvl      = U.GetAverageIlvl()
    local groupSize = U.GetGroupSize()
    local tier      = EstimateTier(iLvl)
    local mode, reason, switchTip = SuggestCompanion(role, iLvl, tier, groupSize)
    local mc        = MODE_COLORS[mode] or MODE_COLORS.HEALER
    local tc        = TRACK_COLORS[tier.track] or { 0.60, 0.60, 0.60 }

    local y    = -10
    local padL = 10
    local w    = content:GetWidth() - 20

    local function FS(layer)
        return (L and L.AcquireFontString)
            and L:AcquireFontString(content, layer or "OVERLAY")
            or content:CreateFontString(nil, layer or "OVERLAY", "GameFontNormal")
    end
    local function Tex(layer)
        return (L and L.AcquireTexture)
            and L:AcquireTexture(content, layer or "ARTWORK")
            or content:CreateTexture(nil, layer or "ARTWORK")
    end
    local function AcquireCard(kind, build, h, br, bg, bb, er, eg, eb)
        local f = (L and L.Acquire) and L:Acquire(kind, content, build) or build()
        if not f._laKind then table.insert(self.frames, f) end
        f:SetSize(w, h)
        f:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        f:SetBackdrop(BD)
        f:SetBackdropColor(br or 0.04, bg or 0.04, bb or 0.04, 1)
        f:SetBackdropBorderColor(er or 0.20, eg or 0.20, eb or 0.20, 0.6)
        return f
    end

    -- ── Header ────────────────────────────────────────────────────────
    local hdr = FS("OVERLAY")
    hdr:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
    hdr:SetText("DELVE ADVISOR")
    hdr:SetTextColor(1.00, 0.82, 0.00, 1)
    hdr:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)

    local tierBadge = FS("OVERLAY")
    tierBadge:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    tierBadge:SetText(tier.label .. "  ·  " .. tier.track)
    tierBadge:SetTextColor(tc[1], tc[2], tc[3], 1)
    tierBadge:SetPoint("TOPRIGHT", content, "TOPRIGHT", -padL, y)

    y = y - 22

    local sep = Tex("ARTWORK")
    sep:SetHeight(1)
    sep:SetPoint("TOPLEFT",  content, "TOPLEFT",  padL, y)
    sep:SetPoint("TOPRIGHT", content, "TOPRIGHT", -padL, y)
    sep:SetColorTexture(0.55, 0.40, 0.08, 0.25)
    y = y - 10

    -- ── Companion recommendation card ─────────────────────────────────────
    local bCard = AcquireCard("delves_companion_card", function()
        local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
        f._modeLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._modeLbl:SetFont(STANDARD_TEXT_FONT, 18, "OUTLINE")
        f._modeLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)

        f._specLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._specLbl:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
        f._specLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -32)

        f._grpLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._grpLbl:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
        f._grpLbl:SetTextColor(0.55, 0.55, 0.55, 1)
        f._grpLbl:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -10)

        f._cdiv = f:CreateTexture(nil, "ARTWORK")
        f._cdiv:SetHeight(1)
        f._cdiv:SetPoint("TOPLEFT",  f, "TOPLEFT",  12, -44)
        f._cdiv:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -44)

        f._reasonLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._reasonLbl:SetFont(STANDARD_TEXT_FONT, 10)
        f._reasonLbl:SetTextColor(0.82, 0.78, 0.62, 1)
        f._reasonLbl:SetJustifyH("LEFT")
        f._reasonLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -52)

        f._tipLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._tipLbl:SetFont(STANDARD_TEXT_FONT, 9)
        f._tipLbl:SetJustifyH("LEFT")
        f._tipLbl:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 8)
        return f
    end, 96, mc.r * 0.06, mc.g * 0.06, mc.b * 0.06, mc.r * 0.50, mc.g * 0.50, mc.b * 0.50)

    bCard._modeLbl:SetText(mc.label)
    bCard._modeLbl:SetTextColor(mc.r, mc.g, mc.b, 1)
    bCard._specLbl:SetText("VALEERA  ·  " .. mc.spec)
    bCard._specLbl:SetTextColor(mc.r * 0.70, mc.g * 0.70, mc.b * 0.70, 1)
    bCard._grpLbl:SetText(groupSize > 1 and ("GROUP  (" .. groupSize .. ")") or "SOLO")
    bCard._cdiv:SetColorTexture(mc.r, mc.g, mc.b, 0.12)
    bCard._reasonLbl:SetText(reason)
    bCard._reasonLbl:SetWidth(w - 24)
    bCard._tipLbl:SetText("|cFF666666Switch tip: " .. (switchTip or "") .. "|r")
    bCard._tipLbl:SetWidth(w - 24)

    y = y - 104

    -- ── Progression card ──────────────────────────────────────────────
    local trackInfo = Z.TRACKS[tier.track:lower()]
    local pCard = AcquireCard("delves_progression_card", function()
        local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
        f._pHdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._pHdr:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
        f._pHdr:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -8)

        f._curLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._curLbl:SetFont(STANDARD_TEXT_FONT, 10)
        f._curLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -23)

        f._barBG = f:CreateTexture(nil, "ARTWORK")
        f._barBG:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -41)
        f._barBG:SetColorTexture(0.12, 0.12, 0.12, 1)

        f._barFG = f:CreateTexture(nil, "ARTWORK")
        f._barFG:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -41)

        f._pctLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._pctLbl:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")

        f._nextLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._nextLbl:SetFont(STANDARD_TEXT_FONT, 9)
        f._nextLbl:SetTextColor(0.55, 0.55, 0.55, 1)
        f._nextLbl:SetJustifyH("LEFT")
        f._nextLbl:SetWordWrap(true)
        f._nextLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -55)

        f._srcLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._srcLbl:SetFont(STANDARD_TEXT_FONT, 9)
        f._srcLbl:SetTextColor(0.44, 0.44, 0.44, 1)
        f._srcLbl:SetJustifyH("LEFT")
        f._srcLbl:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 8)
        return f
    end, 96, 0.04, 0.04, 0.04, tc[1] * 0.40, tc[2] * 0.40, tc[3] * 0.40)

    pCard._pHdr:SetText("PROGRESSION  ·  " .. iLvl .. " iLvl equipped")
    pCard._pHdr:SetTextColor(tc[1], tc[2], tc[3], 0.85)
    pCard._curLbl:SetText("Current:  " .. tier.label .. (tier.bountiful and ("  " .. ToonAge.Utils.Glyph("star") .. " Bountiful") or ""))
    pCard._curLbl:SetTextColor(tc[1], tc[2], tc[3], 1)

    if trackInfo then
        local trackRange = trackInfo.ilvlMax - trackInfo.ilvlMin
        local progress   = math.min(1, math.max(0, (iLvl - trackInfo.ilvlMin) / trackRange))
        local barW       = w - 110
        local filledW    = math.max(2, math.floor(barW * progress))
        pCard._barBG:SetSize(barW, 6)
        pCard._barBG:Show()
        pCard._barFG:SetSize(filledW, 6)
        pCard._barFG:SetColorTexture(tc[1], tc[2], tc[3], 1)
        pCard._barFG:Show()
        pCard._pctLbl:SetText(math.floor(progress * 100) .. "%  " .. tier.track)
        pCard._pctLbl:SetTextColor(tc[1], tc[2], tc[3], 1)
        pCard._pctLbl:ClearAllPoints()
        pCard._pctLbl:SetPoint("TOPLEFT", pCard, "TOPLEFT", 12 + barW + 8, -39)
        pCard._pctLbl:Show()
        pCard._srcLbl:SetText("Gear from:  " .. (trackInfo.source or ""))
        pCard._srcLbl:SetWidth(w - 24)
        pCard._srcLbl:Show()
    else
        pCard._barBG:Hide()
        pCard._barFG:Hide()
        pCard._pctLbl:Hide()
        pCard._srcLbl:Hide()
    end

    local nextTier = tier.tier < #TIERS and TIERS[tier.tier + 1] or nil
    if nextTier then
        pCard._nextLbl:SetText("Next:  " .. nextTier.label .. " — recommended " .. nextTier.recIlvl
            .. " iLvl  ·  loot " .. nextTier.lootIlvl .. "  ·  vault " .. nextTier.vaultIlvl
            .. "  |cFF888780(unlock the tier in-game first)|r")
    else
        pCard._nextLbl:SetText("|cFF4AFF7AMax tier reached!|r  Tier 11 awards Hero Mistcrests; loot stops improving after Tier 8.")
    end
    pCard._nextLbl:SetWidth(w - 24)

    y = y - 104

    -- ── Bountiful Delve reminder (Tier 4+) ───────────────────────────
    if tier.bountiful then
        local bount = AcquireCard("delves_bountiful_card", function()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f._bHdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._bHdr:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
            f._bHdr:SetTextColor(0.29, 1.00, 0.38, 1)
            f._bHdr:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -8)

            f._bTip = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._bTip:SetFont(STANDARD_TEXT_FONT, 9)
            f._bTip:SetTextColor(0.60, 0.80, 0.44, 1)
            f._bTip:SetJustifyH("LEFT")
            f._bTip:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -22)
            return f
        end, 46, 0.04, 0.05, 0.02, 0.29, 0.70, 0.20)
        bount._bHdr:SetText((ToonAge.Utils.Glyph("star") .. "  BOUNTIFUL DELVES ACTIVE"))
        bount._bTip:SetText("Bountiful Delves drop Delver's Bounty loot from Tier 4 up (" .. (tier.bountyIlvl or "—") .. " iLvl at your tier). Delves also fill the Great Vault World row.")
        bount._bTip:SetWidth(w - 24)

        y = y - 54
    end

    -- ── Companion role quick-switch tips ──────────────────────────────────
    local tCard = AcquireCard("delves_role_ref_card", function()
        local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
        f._tHdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._tHdr:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
        f._tHdr:SetText("VALEERA ROLE REFERENCE")
        f._tHdr:SetTextColor(0.70, 0.60, 0.30, 1)
        f._tHdr:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -8)
        f._rows = {}
        for i = 1, 3 do
            local cy = -20 - (i - 1) * 20
            local mLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            mLabel:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
            mLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 12, cy)
            local mTip = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            mTip:SetFont(STANDARD_TEXT_FONT, 9)
            mTip:SetTextColor(0.50, 0.50, 0.50, 1)
            mTip:SetJustifyH("LEFT")
            mTip:SetPoint("TOPLEFT", f, "TOPLEFT", 80, cy)
            f._rows[i] = { label = mLabel, tip = mTip }
        end
        return f
    end, 84, 0.04, 0.04, 0.04, 0.24, 0.20, 0.06)

    local tips = {
        { mode="HEALER", color={0.29,1.00,0.48}, tip="Heals you. Best for a tier you haven't cleared yet, and for solo DPS." },
        { mode="DPS",    color={1.00,0.70,0.20}, tip="Adds damage. Best when the tier is comfortable or your group has a healer." },
        { mode="TANK",   color={0.29,0.65,1.00}, tip="Holds enemies. Useful for healers or ranged specs that want mobs off them." },
    }
    for i, tip in ipairs(tips) do
        local row = tCard._rows[i]
        row.label:SetText(tip.mode .. (tip.mode == mode and (" " .. ToonAge.Utils.Glyph("arrowLeft")) or ""))
        row.label:SetTextColor(tip.color[1], tip.color[2], tip.color[3], tip.mode == mode and 1 or 0.50)
        row.tip:SetText(tip.tip)
        row.tip:SetWidth(w - 90)
    end

    y = y - 92

    content:SetHeight(math.abs(y) + 20)

    -- ── Sidebar ───────────────────────────────────────────────────────
    self:RenderSidebar(sidebar, mode, mc, tier, tc, iLvl)
end

-- ── Sidebar ───────────────────────────────────────────────────────────
function Delves:RenderSidebar(sidebar, mode, mc, tier, tc, iLvl)
    for _, f in ipairs(self.sideFrames) do f:Hide(); f:SetParent(nil) end
    self.sideFrames = {}

    if not sidebar then return end
    local sW = sidebar:GetWidth()

    local function TrackSide(f) table.insert(self.sideFrames, f); return f end

    -- Companion role badge (pooled via TA.Layout:Acquire)
    local L = TA.Layout
    local badge = (L and L.Acquire)
        and L:Acquire("delves_side_badge", sidebar, function()
            local f = CreateFrame("Frame", nil, sidebar, "BackdropTemplate")
            f:SetBackdrop(BD)
            local modeLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            modeLabel:SetFont(STANDARD_TEXT_FONT, 16, "OUTLINE")
            modeLabel:SetText("Valeera")
            modeLabel:SetTextColor(0.70, 0.65, 0.50, 1)
            modeLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -8)
            f._modeLabel = modeLabel

            local modeValue = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            modeValue:SetFont(STANDARD_TEXT_FONT, 20, "OUTLINE")
            modeValue:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -28)
            f._modeValue = modeValue

            local specLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            specLabel:SetFont(STANDARD_TEXT_FONT, 8)
            specLabel:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 7)
            f._specLabel = specLabel
            return f
        end)
        or TrackSide(CreateFrame("Frame", nil, sidebar, "BackdropTemplate"))
    badge:SetSize(sW - 12, 70)
    badge:SetPoint("TOP", sidebar, "TOP", 0, -8)
    badge:SetBackdrop(BD)
    badge:SetBackdropColor(mc.r * 0.10, mc.g * 0.10, mc.b * 0.10, 1)
    badge:SetBackdropBorderColor(mc.r, mc.g, mc.b, 0.80)
    if badge._modeValue then
        badge._modeValue:SetText(mc.label)
        badge._modeValue:SetTextColor(mc.r, mc.g, mc.b, 1)
        badge._specLabel:SetText(mc.spec)
        badge._specLabel:SetTextColor(mc.r * 0.65, mc.g * 0.65, mc.b * 0.65, 1)
    end

    -- iLvl + current tier strip (pooled via TA.Layout:Acquire)
    local tierStrip = (L and L.Acquire)
        and L:Acquire("delves_tier_strip", sidebar, function()
            local f = CreateFrame("Frame", nil, sidebar, "BackdropTemplate")
            f:SetBackdrop(BD)
            local tierName = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            tierName:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
            tierName:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -6)
            f._tierName = tierName

            local ilvlLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            ilvlLabel:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
            ilvlLabel:SetTextColor(0.65, 0.62, 0.46, 1)
            ilvlLabel:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -6)
            f._ilvlLabel = ilvlLabel

            local bountifulLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            bountifulLbl:SetFont(STANDARD_TEXT_FONT, 8)
            bountifulLbl:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 8, 6)
            f._bountifulLbl = bountifulLbl
            return f
        end)
        or TrackSide(CreateFrame("Frame", nil, sidebar, "BackdropTemplate"))
    tierStrip:SetSize(sW - 12, 34)
    tierStrip:SetPoint("TOP", badge, "BOTTOM", 0, -4)
    tierStrip:SetBackdrop(BD)
    tierStrip:SetBackdropColor(tc[1] * 0.08, tc[2] * 0.08, tc[3] * 0.08, 1)
    tierStrip:SetBackdropBorderColor(tc[1] * 0.40, tc[2] * 0.40, tc[3] * 0.40, 0.8)
    if tierStrip._tierName then
        tierStrip._tierName:SetText(tier.label)
        tierStrip._tierName:SetTextColor(tc[1], tc[2], tc[3], 1)
        tierStrip._ilvlLabel:SetText(iLvl .. " iLvl")
        tierStrip._bountifulLbl:SetText(tier.bountiful and (ToonAge.Utils.Glyph("star") .. " Bountiful unlocked") or "Bountiful: Tier 4+")
        tierStrip._bountifulLbl:SetTextColor(tier.bountiful and 0.29 or 0.40, tier.bountiful and 1.00 or 0.40, tier.bountiful and 0.38 or 0.40, 1)
    end

    -- Compact tier ladder (pooled regions on sidebar)
    local anchor = tierStrip
    local hdr = (L and L.AcquireFontString)
        and L:AcquireFontString(sidebar, "OVERLAY")
        or TrackSide(sidebar:CreateFontString(nil, "OVERLAY", "GameFontNormal"))
    hdr:SetFont(STANDARD_TEXT_FONT, 8, "OUTLINE")
    hdr:SetText("TIER PROGRESS")
    hdr:SetTextColor(0.44, 0.38, 0.14, 1)
    hdr:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 2, -8)
    anchor = hdr

    for _, t in ipairs(TIERS) do
        local done    = (iLvl >= t.recIlvl)
        local current = (t.tier == tier.tier)
        local tcc     = TRACK_COLORS[t.track] or {0.50, 0.50, 0.50}

        local row = (L and L.AcquireFontString)
            and L:AcquireFontString(sidebar, "OVERLAY")
            or TrackSide(sidebar:CreateFontString(nil, "OVERLAY", "GameFontNormal"))
        row:SetFont(STANDARD_TEXT_FONT, 9, current and "OUTLINE" or "")
        local prefix = current and (ToonAge.Utils.Glyph("arrow") .. " ") or (done and (ToonAge.Utils.Glyph("check") .. " ") or (ToonAge.Utils.Glyph("pipRing") .. " "))
        row:SetText(prefix .. t.label .. (t.bountiful and ("  " .. ToonAge.Utils.Glyph("star")) or ""))
        row:SetTextColor(
            current and 1 or (done and tcc[1] or 0.30),
            current and 1 or (done and tcc[2] or 0.30),
            current and 1 or (done and tcc[3] or 0.30), 1)
        row:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, current and -4 or -2)
        anchor = row
    end

    -- Ensure the sidebar scroll child height covers the full tier ladder.
    local sideH = 8 + 70 + 4 + 34 + 8 + 14 + (#TIERS * 15) + 20
    if sidebar.SetHeight then sidebar:SetHeight(sideH) end
end
