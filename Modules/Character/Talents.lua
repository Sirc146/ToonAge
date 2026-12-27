-- ToonAge/Modules/Character/Talents.lua
-- Modern Azeroth Talents tab for Retail:
--   * Builds & Loadouts: live Blizzard Saved Loadouts (1-click switch out of
--     combat), clean content-type reference/saved build cards (zero raw base64
--     clutter), leveling milestone card (hidden at max level), and Gear-to-Spec
--     fit card.
--   * Sandbox Planner: non-destructive interactive grid read live from C_Traits
--     (Class / Spec / Hero tabs), click to test future/alternate points, diff
--     against active loadout, save named plans locally. Never auto-spends.
--   * PvP: delegates cleanly to TalentsPvP and hides it on exit.
--   * 100% pooled via TA.Layout (0 frame/region leaks on redraw).

local TA = ToonAge
local U  = TA.Utils
local T  = TA.Data.Talents
local TAPI = TA.TalentsAPI

local Talents = {}
TA:RegisterModule("Talents", Talents)

Talents.frames         = {}
Talents.sideFrames     = {}
Talents.selectedSpecID = nil
Talents.viewBuildType  = nil
Talents.viewMode       = "builds"  -- "builds" | "sandbox" | "pvp"
Talents.sandboxTree    = "spec"    -- "class" | "spec" | "hero"
Talents._sandbox       = nil
Talents._treeCache     = nil
Talents._pendingPlan   = nil

-- ── Theme Tokens ─────────────────────────────────────────────────────────────

local function Theme()
    local a = TA.Theme and TA.Theme.active
    local s = a and a.surface
    local g = a and a.glass
    local ac = a and a.accent
    return {
        font      = (a and a.font) or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
        card      = (s and s.card) or { 0.071, 0.090, 0.122, 0.96 },
        well      = (s and s.content) or { 0.043, 0.055, 0.071, 0.96 },
        border    = (s and s.well_border) or { 0.290, 0.322, 0.361, 0.45 },
        divider   = (s and s.divider) or { 0.137, 0.157, 0.173, 1.00 },
        sheet     = (g and g.sheet_fill) or { 0.055, 0.082, 0.110, 0.95 },
        rim       = (g and g.rim) or { 0.722, 0.776, 0.820, 0.50 },
        accent    = (ac and ac.primary) or { 0.788, 0.643, 0.424, 1.00 },
        ctaBg     = (ac and ac.cta_bg) or { 0.12, 0.10, 0.06, 0.96 },
        ctaBorder = (ac and ac.cta_border) or { 0.788, 0.643, 0.424, 1.00 },
        text      = (a and a.text_primary) or { 0.961, 0.969, 0.980, 1.00 },
        sub       = (a and a.text_secondary) or { 0.788, 0.804, 0.824, 1.00 },
        dim       = (a and a.text_dim) or { 0.549, 0.576, 0.604, 1.00 },
        gold      = (a and a.gold_heading) or { 0.788, 0.643, 0.424, 1.00 },
        ok        = (a and a.text_success) or { 0.275, 0.784, 0.416, 1.00 },
        warn      = (a and a.text_warning) or { 0.949, 0.765, 0.298, 1.00 },
        danger    = (a and a.text_danger) or { 0.839, 0.353, 0.290, 1.00 },
        plan      = { 0.310, 0.680, 1.000, 1.00 },
    }
end

local function SetBD(f, bg, edge, edgeSize)
    if not f or not f.SetBackdrop then return end
    f:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = edgeSize or 1,
    })
    if bg then f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1) end
    if edge then f:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4] or 1) end
end

local function SetTC(fs, c, a)
    if fs and fs.SetTextColor and c then
        fs:SetTextColor(c[1], c[2], c[3], a or c[4] or 1)
    end
end

local function SetCT(tx, c, a)
    if tx and tx.SetColorTexture and c then
        tx:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
    end
end

local function PillMod()
    return TA.TalentLoadoutPill or (TA.GetModule and TA:GetModule("TalentLoadoutPill"))
end

-- ── Refresh & Debounce ───────────────────────────────────────────────────────

local function RefreshTalentsTab()
    if TA.UI and TA.UI.activeTab ~= "talents" then return end
    if TA.QueueUIRefresh then
        TA:QueueUIRefresh("TALENTS_REFRESH")
    elseif TA.UI and TA.UI.Refresh then
        TA.UI:Refresh()
    elseif TA.UI and TA.UI.contentChild then
        if TA.Layout and TA.Layout.ReleasePane then
            TA.Layout:ReleasePane(TA.UI.contentChild)
            TA.Layout:ReleasePane(TA.UI.sideChild)
        end
        Talents:Render(TA.UI.contentChild, TA.UI.sideChild)
    end
end

local refreshTimer = nil
local function ScheduleRefresh()
    if refreshTimer then return end
    refreshTimer = C_Timer.After(0.25, function()
        refreshTimer = nil
        RefreshTalentsTab()
    end)
end

function Talents:OnEvent(event)
    if event == "PLAYER_SPECIALIZATION_CHANGED" then
        self.selectedSpecID = nil
        self.viewBuildType  = nil
        self._treeCache     = nil
        self._sandbox       = nil
    end
    if event == "PLAYER_TALENT_UPDATE" or event == "TRAIT_CONFIG_UPDATED" then
        self._treeCache = nil
    end
    if event == "PLAYER_SPECIALIZATION_CHANGED"
    or event == "PLAYER_TALENT_UPDATE"
    or event == "ACTIVE_TALENT_GROUP_CHANGED"
    or event == "GROUP_ROSTER_UPDATE"
    or event == "TRAIT_CONFIG_UPDATED" then
        ScheduleRefresh()
    end
end

-- ── Helpers ──────────────────────────────────────────────────────────────────

local function GetGroupMode()
    if IsInRaid()  then return "raid"  end
    if IsInGroup() then return "mplus" end
    return "solo"
end

local RoleDisplay = {
    TANK_melee     = { label = "Tank",       r = 0.29, g = 0.65, b = 1.00 },
    TANK_ranged    = { label = "Tank",       r = 0.29, g = 0.65, b = 1.00 },
    HEALER_melee   = { label = "Healer",     r = 0.29, g = 1.00, b = 0.48 },
    HEALER_ranged  = { label = "Healer",     r = 0.29, g = 1.00, b = 0.48 },
    DAMAGER_melee  = { label = "Melee DPS",  r = 1.00, g = 0.42, b = 0.29 },
    DAMAGER_ranged = { label = "Ranged DPS", r = 1.00, g = 0.72, b = 0.29 },
}

local function RoleOf(specID)
    local info = TAPI.GetSpecInfo(specID)
    return RoleDisplay[info.role .. "_" .. info.style] or RoleDisplay["DAMAGER_melee"]
end

local function GetSpecMeta(specID)
    if GetSpecializationInfoByID then
        local _, name, _, icon = GetSpecializationInfoByID(specID)
        if name then return name, icon end
    end
    local n = (GetNumSpecializations and GetNumSpecializations()) or 4
    for i = 1, n do
        local id, name, _, icon = GetSpecializationInfo(i)
        if id == specID then return name, icon end
    end
    return "Spec " .. tostring(specID), "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function GetSpecNameByID(specID)
    local name = GetSpecMeta(specID)
    return name
end

local function HideAllTalentPanels(frames, sideFrames)
    for _, f in ipairs(frames) do
        if f and not f._laKind and not f._laRegion then
            if f.Hide then f:Hide() end
            if f.SetParent then f:SetParent(nil) end
        end
    end
    for _, f in ipairs(sideFrames) do
        if f and not f._laKind and not f._laRegion then
            if f.Hide then f:Hide() end
            if f.SetParent then f:SetParent(nil) end
        end
    end
end

local function HidePvPAdvisor()
    local PvPAdvisor = TA:GetModule("TalentsPvP")
    if PvPAdvisor and PvPAdvisor.Hide then
        PvPAdvisor:Hide()
    end
end

local function AcquireStyledButton(L, kind, parent, t)
    local function Build()
        local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
        b._accent = b:CreateTexture(nil, "OVERLAY")
        b._accent:SetWidth(2)
        b._accent:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -3)
        b._accent:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 1, 3)
        b._accent:Hide()
        b._lbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        b._lbl:SetFont(t.font, 10, "OUTLINE")
        b._lbl:SetAllPoints(b)
        b._lbl:SetJustifyH("CENTER")
        b._lbl:SetWordWrap(false)
        return b
    end
    local btn = (L and L.Acquire) and L:Acquire(kind, parent, Build) or Build()
    btn._accent:Hide()
    btn._lbl:SetFont(t.font, 10, "OUTLINE")
    return btn
end

-- ── Main Render Entry ────────────────────────────────────────────────────────

function Talents:Render(content, sidebar)
    HideAllTalentPanels(self.frames, self.sideFrames)
    self.frames     = {}
    self.sideFrames = {}

    local activeSpecID = U.GetPlayerSpec()
    if not activeSpecID then return end

    if not self.selectedSpecID then self.selectedSpecID = activeSpecID end
    if not self.viewBuildType  then self.viewBuildType  = GetGroupMode() end
    if self.viewBuildType == "pvp" and self.viewMode ~= "pvp" then
        self.viewMode = "pvp"
    elseif not self.viewMode then
        self.viewMode = "builds"
    end

    -- Apply a pending sandbox plan queued from the HUD Loadout Pill
    if self._pendingPlan then
        local plan = self._pendingPlan
        self._pendingPlan = nil
        local PM = PillMod()
        if PM and PM.ReadLiveTrees then
            self._treeCache = PM.ReadLiveTrees()
            local rCopy, cCopy = {}, {}
            for k, v in pairs(plan.ranks or {}) do rCopy[k] = v end
            for k, v in pairs(plan.choices or {}) do cCopy[k] = v end
            self._sandbox = {
                name    = plan.name or "Saved Plan",
                ranks   = rCopy,
                choices = cCopy,
            }
        end
    end

    self:RenderSidebar(sidebar, activeSpecID)
    local ok, err = pcall(self.RenderContent, self, content, activeSpecID, sidebar)
    if not ok then
        HideAllTalentPanels(self.frames, self.sideFrames)
        local L = TA.Layout
        local errF = (L and L.AcquireFontString)
            and L:AcquireFontString(content, "OVERLAY")
            or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        errF:SetFont(Theme().font, 11, "OUTLINE")
        errF:SetText("|cFFFF4444Talent render error:|r\n" .. tostring(err))
        errF:SetPoint("TOPLEFT", content, "TOPLEFT", 14, -14)
        errF:SetWidth(math.max((content:GetWidth() or 500) - 28, 200))
        errF:SetWordWrap(true)
        if not errF._laRegion then table.insert(self.frames, errF) end
    end
end

-- ── Content Router ───────────────────────────────────────────────────────────

function Talents:RenderContent(content, activeSpecID, sidebar)
    local L    = TA.Layout
    local t    = Theme()
    local PM   = PillMod()
    local padL = 12
    local y    = -10
    local w    = math.max((content:GetWidth() or 640) - 24, 300)
    local specID = self.selectedSpecID

    local function Track(f)
        if f and not f._laKind and not f._laRegion then table.insert(self.frames, f) end
        return f
    end

    local function AddText(text, size, c, extraPad)
        local f = (L and L.AcquireFontString)
            and L:AcquireFontString(content, "OVERLAY")
            or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f:SetFont(t.font, size or 10, "")
        f:SetText(text or "")
        SetTC(f, c or t.sub)
        f:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        f:SetWidth(w)
        f:SetJustifyH("LEFT")
        f:SetWordWrap(true)
        y = y - (f:GetStringHeight() or 14) - (extraPad or 4)
        Track(f)
        return f
    end

    local function AddLine()
        local ln = (L and L.AcquireTexture)
            and L:AcquireTexture(content, "ARTWORK")
            or content:CreateTexture(nil, "ARTWORK")
        ln:SetHeight(1)
        ln:SetPoint("TOPLEFT",  content, "TOPLEFT",  padL,  y)
        ln:SetPoint("TOPRIGHT", content, "TOPRIGHT", -padL, y)
        SetCT(ln, t.divider)
        y = y - 8
        Track(ln)
    end

    -- ── Hero Header Card ─────────────────────────────────────────────────
    local specName, specIcon = GetSpecMeta(specID)
    local rdsp = RoleOf(specID)
    local loadouts = (PM and PM.GetSavedLoadouts) and PM.GetSavedLoadouts(activeSpecID) or {}
    local activeLoadoutName = nil
    for _, lo in ipairs(loadouts) do
        if lo.isActive then activeLoadoutName = lo.name; break end
    end

    local function BuildHero()
        local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
        f._bar = f:CreateTexture(nil, "OVERLAY")
        f._bar:SetWidth(3)
        f._bar:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
        f._bar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
        f._icoFrame = f:CreateTexture(nil, "BORDER")
        f._icoFrame:SetSize(34, 34)
        f._icoFrame:SetPoint("LEFT", f, "LEFT", 10, 0)
        f._ico = f:CreateTexture(nil, "ARTWORK")
        f._ico:SetSize(32, 32)
        f._ico:SetPoint("CENTER", f._icoFrame, "CENTER", 0, 0)
        f._ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        f._title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._title:SetFont(t.font, 14, "OUTLINE")
        f._title:SetPoint("TOPLEFT", f._icoFrame, "TOPRIGHT", 10, -1)
        f._sub = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._sub:SetFont(t.font, 9, "")
        f._sub:SetPoint("TOPLEFT", f._title, "BOTTOMLEFT", 0, -2)
        f._pillBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
        f._pillBtn:SetSize(112, 24)
        f._pillBtn:SetPoint("RIGHT", f, "RIGHT", -10, 0)
        f._pillLbl = f._pillBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._pillLbl:SetFont(t.font, 9, "OUTLINE")
        f._pillLbl:SetAllPoints(f._pillBtn)
        f._pillLbl:SetJustifyH("CENTER")
        return f
    end
    local hero = (L and L.Acquire) and L:Acquire("retail_talents_hero_card", content, BuildHero) or BuildHero()
    hero:SetSize(w, 50)
    hero:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    SetBD(hero, t.card, t.border)
    SetCT(hero._bar, t.accent)
    SetCT(hero._icoFrame, t.accent, 0.65)
    hero._ico:SetTexture(specIcon or "Interface\\Icons\\INV_Misc_QuestionMark")

    local roleHex = string.format("%02x%02x%02x",
        math.floor(rdsp.r * 255), math.floor(rdsp.g * 255), math.floor(rdsp.b * 255))
    hero._title:SetText(specName:upper() .. "  |cFF" .. roleHex .. rdsp.label .. "|r")
    SetTC(hero._title, t.text)

    local subParts = {}
    if activeLoadoutName then
        subParts[#subParts + 1] = "Active: " .. activeLoadoutName
    end
    if specID ~= activeSpecID then
        subParts[#subParts + 1] = "Previewing (active spec: " .. GetSpecNameByID(activeSpecID) .. ")"
    else
        subParts[#subParts + 1] = "Mode: " .. GetGroupMode():upper()
    end
    hero._sub:SetText(table.concat(subParts, "  ·  "))
    SetTC(hero._sub, t.sub)

    local pillOn = PM and PM.ShouldShowPill and PM.ShouldShowPill() or false
    SetBD(hero._pillBtn, pillOn and t.ctaBg or t.well, pillOn and t.ctaBorder or t.border)
    hero._pillLbl:SetText(pillOn and "HUD Pill: ON" or "HUD Pill: OFF")
    SetTC(hero._pillLbl, pillOn and t.ok or t.sub)
    hero._pillBtn:SetScript("OnClick", function()
        if PM and PM.TogglePill then PM:TogglePill() end
        RefreshTalentsTab()
    end)
    Track(hero)
    y = y - 58

    -- ── Primary Mode Tabs: Builds & Loadouts | Sandbox Planner | PvP ─────
    local modes = {
        { key = "builds",  label = "Builds & Loadouts" },
        { key = "sandbox", label = "Sandbox Planner"   },
        { key = "pvp",     label = "PvP"               },
    }
    local modeW = math.floor((w - 8) / #modes)
    local mx = padL
    for _, md in ipairs(modes) do
        local isAct = (self.viewMode == md.key)
        local btn = AcquireStyledButton(L, "retail_talents_mode_btn", content, t)
        btn:SetSize(modeW, 28)
        btn:SetPoint("TOPLEFT", content, "TOPLEFT", mx, y)
        SetBD(btn, isAct and t.ctaBg or t.card, isAct and t.ctaBorder or t.border)
        if isAct then
            SetCT(btn._accent, t.accent)
            btn._accent:Show()
            SetTC(btn._lbl, t.text)
        else
            SetTC(btn._lbl, t.sub)
        end
        btn._lbl:SetText(md.label)
        local capKey = md.key
        btn:SetScript("OnClick", function()
            self.viewMode = capKey
            if capKey == "pvp" then
                self.viewBuildType = "pvp"
            elseif self.viewBuildType == "pvp" then
                self.viewBuildType = GetGroupMode()
            end
            RefreshTalentsTab()
        end)
        Track(btn)
        mx = mx + modeW + 4
    end
    y = y - 36

    -- ── Route by mode ────────────────────────────────────────────────────
    if self.viewMode == "pvp" then
        local PvPAdvisor = TA:GetModule("TalentsPvP")
        if PvPAdvisor and PvPAdvisor.Render then
            PvPAdvisor:Render(content, sidebar, y)
            return
        end
    else
        HidePvPAdvisor()
    end

    if self.viewMode == "sandbox" then
        self:RenderSandboxView(content, activeSpecID, padL, w, y, t, Track, AddText, AddLine)
        return
    end

    -- ── Builds & Loadouts View ───────────────────────────────────────────
    y = self:RenderSavedLoadoutsStrip(content, activeSpecID, loadouts, padL, w, y, t, Track)

    -- Content-type filter strip (PvP lives in its own top-level tab above)
    local rawTypes = T.BuildTypes or {
        { key = "mplus", label = "Mythic+" }, { key = "raid", label = "Raid" },
        { key = "delves", label = "Delves" }, { key = "pvp", label = "PvP" },
        { key = "solo", label = "Leveling" },
    }
    local types = {}
    for _, bt in ipairs(rawTypes) do
        if bt.key ~= "pvp" then types[#types + 1] = bt end
    end
    if #types == 0 then types = rawTypes end
    local btnW = math.floor((w - (#types - 1) * 4) / #types)
    local bx = padL
    for _, bt in ipairs(types) do
        local active = (self.viewBuildType == bt.key)
        local btn = AcquireStyledButton(L, "retail_talents_type_btn", content, t)
        btn:SetSize(btnW, 24)
        btn:SetPoint("TOPLEFT", content, "TOPLEFT", bx, y)
        SetBD(btn, active and t.ctaBg or t.well, active and t.accent or t.border)
        btn._lbl:SetFont(t.font, 9, active and "OUTLINE" or "")
        btn._lbl:SetText(bt.label)
        SetTC(btn._lbl, active and t.gold or t.sub)
        local capKey = bt.key
        btn:SetScript("OnClick", function()
            self.viewBuildType = capKey
            RefreshTalentsTab()
        end)
        Track(btn)
        bx = bx + btnW + 4
    end
    y = y - 32

    local dbSpec = T:GetBySpecID(specID)
    if not dbSpec then
        AddText("No build data available for this specialization yet.", 10, t.dim)
        content:SetHeight(math.abs(y) + 20)
        return
    end

    local build = dbSpec.builds[self.viewBuildType] or dbSpec.builds.solo
    if not build then
        AddText("No build for this content type.", 10, t.dim)
        content:SetHeight(math.abs(y) + 20)
        return
    end

    local customStr = TA.charDB and TA.charDB.customBuilds
        and TA.charDB.customBuilds[specID]
        and TA.charDB.customBuilds[specID][self.viewBuildType]
    local isCustom = (customStr and customStr ~= "") and true or false
    if isCustom then
        build = {
            name      = build.name,
            desc      = build.desc,
            string    = customStr,
            nodes     = build.nodes,
            levelPath = build.levelPath,
        }
    end

    -- ── Match Score Card (when node list exists) ─────────────────────────
    if build.nodes and #build.nodes > 0 then
        local activeIDs = TAPI.GetActiveTalentIDs()
        local activeSet, hitCount, totalNodes = {}, 0, #build.nodes
        for _, id in ipairs(activeIDs) do activeSet[id] = true end
        for _, id in ipairs(build.nodes) do
            if activeSet[id] then hitCount = hitCount + 1 end
        end
        local pct = math.floor((hitCount / totalNodes) * 100)
        local col = (pct >= 80) and t.ok or ((pct >= 50) and t.warn or t.danger)

        local function BuildMatchCard()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f._hdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._hdr:SetFont(t.font, 8, "OUTLINE")
            f._hdr:SetText("BUILD MATCH")
            f._hdr:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -7)
            f._pct = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._pct:SetFont(t.font, 19, "OUTLINE")
            f._pct:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -16)
            f._barBG = f:CreateTexture(nil, "ARTWORK")
            f._barBG:SetPoint("LEFT", f, "LEFT", 82, 5)
            f._barFG = f:CreateTexture(nil, "ARTWORK")
            f._barFG:SetPoint("LEFT", f, "LEFT", 82, 5)
            f._nodes = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._nodes:SetFont(t.font, 9, "")
            f._nodes:SetPoint("LEFT", f, "LEFT", 82, -7)
            return f
        end
        local mcard = (L and L.Acquire)
            and L:Acquire("retail_talents_match_card", content, BuildMatchCard)
            or BuildMatchCard()
        mcard:SetSize(w, 46)
        mcard:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        SetBD(mcard, t.card, t.border)
        SetTC(mcard._hdr, t.dim)
        SetTC(mcard._pct, col)
        mcard._pct:SetText(pct .. "%")
        local barW = math.max(w - 94, 40)
        mcard._barBG:SetSize(barW, 6)
        SetCT(mcard._barBG, t.well)
        mcard._barFG:SetSize(math.max(2, math.floor(barW * pct / 100)), 6)
        SetCT(mcard._barFG, col)
        mcard._nodes:SetText(hitCount .. " of " .. totalNodes .. " key talents active")
        SetTC(mcard._nodes, t.sub)
        Track(mcard)
        y = y - 54
    end

    -- ── Rebranded Build Card (ZERO raw base64 string clutter) ────────────
    local hasString = (build.string and build.string ~= "") and true or false
    local cardH = 92
    local function BuildRecCard()
        local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
        f._stripe = f:CreateTexture(nil, "OVERLAY")
        f._stripe:SetWidth(3)
        f._stripe:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
        f._stripe:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)

        f._cName = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._cName:SetFont(t.font, 12, "OUTLINE")
        f._cName:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)

        f._badge = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._badge:SetFont(t.font, 8, "OUTLINE")
        f._badge:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -12)

        f._cDesc = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._cDesc:SetFont(t.font, 10, "")
        f._cDesc:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -29)
        f._cDesc:SetJustifyH("LEFT")
        f._cDesc:SetWordWrap(true)

        local function MkBtn(bw)
            local b = CreateFrame("Button", nil, f, "BackdropTemplate")
            b:SetSize(bw, 24)
            local lbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            lbl:SetFont(t.font, 9, "OUTLINE")
            lbl:SetAllPoints(b)
            lbl:SetJustifyH("CENTER")
            b._lbl = lbl
            return b
        end
        f._applyBtn = MkBtn(102)
        f._cpBtn    = MkBtn(90)
        f._impBtn   = MkBtn(108)
        f._saveBtn  = MkBtn(100)
        return f
    end
    local card = (L and L.Acquire)
        and L:Acquire("retail_talents_build_card", content, BuildRecCard)
        or BuildRecCard()
    card:SetSize(w, cardH)
    card:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    SetBD(card, t.card, isCustom and t.ok or t.border)
    SetCT(card._stripe, isCustom and t.ok or t.accent)

    card._cName:SetText(build.name or "Recommended Build")
    SetTC(card._cName, t.text)
    card._badge:SetText(isCustom and "YOUR SAVED" or (hasString and "REFERENCE" or "NO STRING"))
    SetTC(card._badge, isCustom and t.ok or (hasString and t.gold or t.dim))
    card._cDesc:SetText((build.desc and build.desc ~= "") and build.desc or "Save your current loadout or import a build string to switch with one click.")
    card._cDesc:SetWidth(w - 24)
    SetTC(card._cDesc, t.sub)

    local applyBtn, cpBtn, impBtn, saveBtn = card._applyBtn, card._cpBtn, card._impBtn, card._saveBtn
    applyBtn:ClearAllPoints()
    cpBtn:ClearAllPoints()
    impBtn:ClearAllPoints()
    saveBtn:ClearAllPoints()

    if hasString then
        applyBtn:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 12, 9)
        SetBD(applyBtn, t.ctaBg, t.ctaBorder)
        applyBtn._lbl:SetText("Apply Loadout")
        SetTC(applyBtn._lbl, t.text)
        applyBtn:SetScript("OnClick", function()
            if PM and PM.ApplyImportString then
                local ok, err = PM.ApplyImportString(build.string, "ToonAge " .. (self.viewBuildType or "Build"))
                TA:Raw(TA.LOG.OUTPUT, ok
                    and ("|cFFFFD100[ToonAge]|r Applied talent build: " .. (build.name or "Build"))
                    or  ("|cFFFFD100[ToonAge]|r " .. tostring(err)))
                if ok then RefreshTalentsTab() end
            end
        end)
        applyBtn:Show()

        cpBtn:SetPoint("LEFT", applyBtn, "RIGHT", 6, 0)
        SetBD(cpBtn, t.well, t.border)
        cpBtn._lbl:SetText("Copy String")
        SetTC(cpBtn._lbl, t.sub)
        cpBtn:SetScript("OnClick", function()
            if InCombatLockdown() then
                TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r Cannot copy talent string during combat.")
                return
            end
            self:OpenSafeCopyFrame(build.name, build.string)
        end)
        cpBtn:Show()

        impBtn:SetPoint("LEFT", cpBtn, "RIGHT", 6, 0)
        SetBD(impBtn, t.well, t.border)
        impBtn._lbl:SetText("Import / Replace")
        SetTC(impBtn._lbl, t.plan)
        impBtn:SetScript("OnClick", function() self:OpenImportFrame() end)
        impBtn:Show()
    else
        applyBtn:Hide()
        cpBtn:Hide()
        impBtn:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 12, 9)
        SetBD(impBtn, t.ctaBg, t.plan)
        impBtn._lbl:SetText("Import Build")
        SetTC(impBtn._lbl, t.text)
        impBtn:SetScript("OnClick", function() self:OpenImportFrame() end)
        impBtn:Show()
    end

    -- Save Current as this content build (active spec only)
    if specID == activeSpecID and C_ClassTalents and C_ClassTalents.GetActiveConfigID
        and C_Traits and C_Traits.GenerateImportString then
        local exportStr = C_Traits.GenerateImportString(C_ClassTalents.GetActiveConfigID() or 0)
        if exportStr and exportStr ~= "" then
            saveBtn:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -12, 9)
            SetBD(saveBtn, t.well, t.ok)
            saveBtn._lbl:SetText("Save Current")
            SetTC(saveBtn._lbl, t.ok)
            local capExport, capView, capSpec = exportStr, self.viewBuildType or "solo", specID
            saveBtn:SetScript("OnClick", function()
                TA.charDB.customBuilds = TA.charDB.customBuilds or {}
                TA.charDB.customBuilds[capSpec] = TA.charDB.customBuilds[capSpec] or {}
                TA.charDB.customBuilds[capSpec][capView] = capExport
                TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r Saved current loadout as " .. capView:upper() .. " build.")
                RefreshTalentsTab()
            end)
            saveBtn:Show()
        else
            saveBtn:Hide()
        end
    else
        saveBtn:Hide()
    end

    Track(card)
    y = y - cardH - 10

    -- ── Leveling Milestone Card (ONLY when below max level — no ENDGAME iLvl box) ─
    local playerLevel = UnitLevel("player") or 1
    local maxLevel = (GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion())
        or (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 90
    if playerLevel < maxLevel then
        local hasLevelPath = build.levelPath and next(build.levelPath)
        local mh = hasLevelPath and 108 or 72
        local function BuildMilestoneCard()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f._hdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._hdr:SetFont(t.font, 10, "OUTLINE")
            f._hdr:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -9)
            f._body = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._body:SetFont(t.font, 9, "")
            f._body:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -26)
            f._body:SetJustifyH("LEFT")
            f._body:SetWordWrap(true)
            f._mile = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._mile:SetFont(t.font, 8, "OUTLINE")
            f._mile:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 8)
            return f
        end
        local lcard = (L and L.Acquire)
            and L:Acquire("retail_talents_readiness_card", content, BuildMilestoneCard)
            or BuildMilestoneCard()
        lcard:SetSize(w, mh)
        lcard:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        SetBD(lcard, t.card, t.border)
        lcard._hdr:SetText("LEVELING PATH  ·  Level " .. playerLevel .. " / " .. maxLevel)
        SetTC(lcard._hdr, t.plan)
        lcard._body:SetWidth(w - 24)
        if playerLevel < 10 then
            lcard._body:SetText("Reach level 10 to unlock your first talent point.")
        elseif hasLevelPath then
            local pathLines, found = {}, 0
            for lvl = playerLevel, playerLevel + 20 do
                local tp = build.levelPath[lvl]
                if tp then
                    found = found + 1
                    local pfx = (lvl == playerLevel) and "|cFF46C86A> " or "  "
                    pathLines[#pathLines + 1] = pfx .. "Lvl " .. lvl .. ": " .. tp .. ((lvl == playerLevel) and "|r" or "")
                    if found >= 4 then break end
                end
            end
            lcard._body:SetText(#pathLines > 0 and table.concat(pathLines, "\n") or "Follow your chosen build above.")
        else
            lcard._body:SetText((maxLevel - playerLevel) .. " levels to max. Open Sandbox Planner to draft future points.")
        end
        SetTC(lcard._body, t.sub)
        local mileTxt
        if     playerLevel < 10 then mileTxt = "Next: Level 10 unlocks talent tree"
        elseif playerLevel < 71 then mileTxt = "Next: Level 71 unlocks Hero talents"
        elseif playerLevel < 80 then mileTxt = "Next: Level 80 Midnight leveling zones"
        else                         mileTxt = "Next: Level 90 max level" end
        lcard._mile:SetText(mileTxt)
        SetTC(lcard._mile, t.gold)
        Track(lcard)
        y = y - mh - 10
    end

    -- ── Gear-to-Spec Fit Card (if another spec scores >= 5% higher) ──────
    if specID == activeSpecID then
        y = self:RenderGearFitCard(content, activeSpecID, padL, w, y, t, Track)
    end

    content:SetHeight(math.max(math.abs(y) + 20, 200))
end

-- ── Saved Loadouts Strip ─────────────────────────────────────────────────────

function Talents:RenderSavedLoadoutsStrip(content, activeSpecID, loadouts, padL, w, y, t, Track)
    local L = TA.Layout
    local PM = PillMod()
    if self.selectedSpecID ~= activeSpecID or #loadouts == 0 then return y end

    local hdr = (L and L.AcquireFontString)
        and L:AcquireFontString(content, "OVERLAY")
        or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hdr:SetFont(t.font, 8, "OUTLINE")
    hdr:SetText("SAVED LOADOUTS  (click to switch out of combat)")
    SetTC(hdr, t.gold)
    hdr:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    Track(hdr)
    y = y - 14

    local maxPerRow = math.min(#loadouts, 4)
    local chipW = math.floor((w - (maxPerRow - 1) * 4) / maxPerRow)
    local cx, col = padL, 0
    for _, lo in ipairs(loadouts) do
        if col >= maxPerRow then
            cx = padL
            col = 0
            y = y - 28
        end
        local btn = AcquireStyledButton(L, "retail_talents_loadout_chip", content, t)
        btn:SetSize(chipW, 24)
        btn:SetPoint("TOPLEFT", content, "TOPLEFT", cx, y)
        SetBD(btn, lo.isActive and t.ctaBg or t.card, lo.isActive and t.ok or t.border)
        if lo.isActive then
            SetCT(btn._accent, t.ok)
            btn._accent:Show()
            btn._lbl:SetText(U.Truncate(lo.name, 16) .. " *")
            SetTC(btn._lbl, t.ok)
        else
            btn._lbl:SetText(U.Truncate(lo.name, 18))
            SetTC(btn._lbl, t.text)
        end
        btn._lbl:SetFont(t.font, 9, lo.isActive and "OUTLINE" or "")
        local capID, capName = lo.configID, lo.name
        btn:SetScript("OnClick", function()
            if lo.isActive then return end
            if PM and PM.SwitchSavedLoadout then
                local ok, err = PM.SwitchSavedLoadout(capID)
                if not ok and err then
                    TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r " .. err)
                else
                    TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r Switched loadout: " .. capName)
                    if PM.UpdatePill then PM:UpdatePill() end
                    RefreshTalentsTab()
                end
            end
        end)
        Track(btn)
        cx = cx + chipW + 4
        col = col + 1
    end
    return y - 34
end

-- ── Sandbox Planner View (Live C_Traits Grid) ────────────────────────────────

function Talents:RenderSandboxView(content, activeSpecID, padL, w, y, t, Track, AddText, AddLine)
    local L = TA.Layout
    local PM = PillMod()
    local specID = self.selectedSpecID or activeSpecID

    if not PM or not PM.ReadLiveTrees then
        AddText("Sandbox planner is unavailable on this client.", 10, t.dim)
        content:SetHeight(math.abs(y) + 20)
        return
    end

    if not self._treeCache then
        self._treeCache = PM.ReadLiveTrees()
    end
    local treeData = self._treeCache
    if not treeData or not treeData.available then
        AddText("Live talent tree data is unavailable right now. Open your Talent window once or try after loading in.", 10, t.sub)
        content:SetHeight(math.abs(y) + 20)
        return
    end
    if not self._sandbox then
        self._sandbox = PM.NewSandbox(treeData, "current")
    end

    local spent = PM.SandboxSpent(self._sandbox, treeData)
    local diff = PM.SandboxDiff(self._sandbox, treeData)

    -- ── Tree tabs: Class | Spec | Hero ───────────────────────────────────
    local treeDefs = {
        { key = "class", label = "Class",                 s = spent.class, l = treeData.activeSpent.class },
        { key = "spec",  label = GetSpecNameByID(specID), s = spent.spec,  l = treeData.activeSpent.spec  },
        { key = "hero",  label = treeData.heroName or "Hero", s = spent.hero, l = treeData.activeSpent.hero },
    }
    local tw = math.floor((w - 8) / #treeDefs)
    local tx = padL
    for _, td in ipairs(treeDefs) do
        local act = (self.sandboxTree == td.key)
        local b = AcquireStyledButton(L, "retail_talents_tree_btn", content, t)
        b:SetSize(tw, 24)
        b:SetPoint("TOPLEFT", content, "TOPLEFT", tx, y)
        SetBD(b, act and t.ctaBg or t.card, act and t.plan or t.border)
        local countTxt = (td.s == td.l) and tostring(td.s) or (td.l .. "->" .. td.s)
        b._lbl:SetText(td.label .. "  (" .. countTxt .. ")")
        b._lbl:SetFont(t.font, 9, act and "OUTLINE" or "")
        SetTC(b._lbl, act and t.text or t.sub)
        local capKey = td.key
        b:SetScript("OnClick", function()
            self.sandboxTree = capKey
            RefreshTalentsTab()
        end)
        Track(b)
        tx = tx + tw + 4
    end
    y = y - 30

    -- ── Toolbar: Clone Active | Reset Empty | Save Plan ──────────────────
    local actions = {
        { label = "Clone Active", bw = 94, col = t.sub, fn = function()
            self._sandbox = PM.NewSandbox(treeData, "current")
            RefreshTalentsTab()
        end },
        { label = "Reset Empty", bw = 88, col = t.warn, fn = function()
            self._sandbox = PM.NewSandbox(treeData, "empty")
            RefreshTalentsTab()
        end },
        { label = "Save Plan", bw = 82, col = t.ok, fn = function()
            local existing = PM.ListSandboxPlans(specID)
            local name = "Draft " .. tostring(#existing + 1)
            local ok, err = PM.SaveSandboxPlan(specID, name, self._sandbox)
            TA:Raw(TA.LOG.OUTPUT, ok
                and ("|cFFFFD100[ToonAge]|r Saved sandbox plan '" .. name .. "'.")
                or  ("|cFFFFD100[ToonAge]|r " .. tostring(err)))
            RefreshTalentsTab()
        end },
    }
    local ax = padL
    for _, act in ipairs(actions) do
        local b = AcquireStyledButton(L, "retail_talents_sb_btn", content, t)
        b:SetSize(act.bw, 22)
        b:SetPoint("TOPLEFT", content, "TOPLEFT", ax, y)
        SetBD(b, t.well, act.col)
        b._lbl:SetText(act.label)
        b._lbl:SetFont(t.font, 9, "OUTLINE")
        SetTC(b._lbl, act.col)
        b:SetScript("OnClick", act.fn)
        Track(b)
        ax = ax + act.bw + 5
    end

    local diffTxt = string.format("Draft: %s  ·  +%d / -%d vs active  (left +1 · right -1)",
        self._sandbox.name or "Draft", diff.totalAdded, diff.totalRemoved)
    local df = (L and L.AcquireFontString)
        and L:AcquireFontString(content, "OVERLAY")
        or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    df:SetFont(t.font, 8, "")
    df:SetText(diffTxt)
    SetTC(df, (diff.totalAdded > 0 or diff.totalRemoved > 0) and t.plan or t.dim)
    df:SetPoint("LEFT", content, "TOPLEFT", ax + 6, y - 11)
    Track(df)
    y = y - 30

    -- ── Interactive Node Grid Well ───────────────────────────────────────
    local grid = treeData.trees[self.sandboxTree] or treeData.trees.spec
    local cols = math.max(grid.cols or 1, 1)
    local rows = math.max(grid.rows or 1, 1)
    local padGrid = 12
    local cellW = math.min(46, math.max(30, math.floor((w - padGrid * 2) / cols)))
    local cellH = 38
    local nodeSz = math.min(28, cellW - 6)
    local wellH = rows * cellH + padGrid * 2
    if #grid.nodes == 0 then
        wellH = 60
    end

    local function BuildWell()
        return CreateFrame("Frame", nil, content, "BackdropTemplate")
    end
    local well = (L and L.Acquire) and L:Acquire("retail_talents_sb_well", content, BuildWell) or BuildWell()
    well:SetSize(w, wellH)
    well:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    SetBD(well, t.well, t.border)
    Track(well)

    if #grid.nodes == 0 then
        AddText("No nodes found in this tree yet.", 9, t.dim)
    else
        local usedW = cols * cellW
        local offX = math.max(padGrid, math.floor((w - usedW) * 0.5))
        for _, node in ipairs(grid.nodes) do
            local function BuildNodeBtn()
                local b = CreateFrame("Button", nil, well, "BackdropTemplate")
                b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                b._ico = b:CreateTexture(nil, "ARTWORK")
                b._ico:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
                b._ico:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
                b._ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                b._rank = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                b._rank:SetFont(t.font, 8, "OUTLINE")
                b._rank:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
                return b
            end
            local nb = (L and L.Acquire)
                and L:Acquire("retail_talents_node_btn", well, BuildNodeBtn)
                or BuildNodeBtn()
            nb:SetSize(nodeSz, nodeSz)
            local gx = offX + (node.col - 1) * cellW + math.floor((cellW - nodeSz) * 0.5)
            local gy = -(padGrid + (node.row - 1) * cellH + math.floor((cellH - nodeSz) * 0.5))
            nb:ClearAllPoints()
            nb:SetPoint("TOPLEFT", well, "TOPLEFT", gx, gy)

            local liveR = node.activeRank or 0
            local planR = (self._sandbox.ranks and self._sandbox.ranks[node.nodeID]) or 0
            local cIdx = (self._sandbox.choices and self._sandbox.choices[node.nodeID]) or node.activeChoiceIdx or 1
            local entry = (node.entries and node.entries[cIdx]) or node

            nb._ico:SetTexture(entry.icon or node.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            local borderCol = t.border
            local rankCol = t.dim
            if planR > liveR then
                borderCol = t.plan
                rankCol = t.plan
                nb._ico:SetVertexColor(1, 1, 1, 1)
            elseif planR < liveR then
                borderCol = t.danger
                rankCol = t.danger
                nb._ico:SetVertexColor(0.85, 0.45, 0.45, 0.75)
            elseif planR > 0 then
                borderCol = t.ok
                rankCol = t.ok
                nb._ico:SetVertexColor(1, 1, 1, 1)
            else
                nb._ico:SetVertexColor(0.45, 0.45, 0.48, 0.65)
            end
            SetBD(nb, t.card, borderCol, 1)
            nb._rank:SetText(planR .. "/" .. (node.maxRanks or 1))
            SetTC(nb._rank, rankCol)

            local capNode = node
            local capEntry = entry
            nb:SetScript("OnClick", function(_, button)
                if IsShiftKeyDown and IsShiftKeyDown() and capNode.isChoice then
                    PM.SandboxCycleChoice(self._sandbox, treeData, capNode.nodeID)
                elseif button == "RightButton" then
                    PM.SandboxStepNode(self._sandbox, treeData, capNode.nodeID, -1)
                else
                    PM.SandboxStepNode(self._sandbox, treeData, capNode.nodeID, 1)
                end
                RefreshTalentsTab()
            end)
            nb:SetScript("OnEnter", function(selfBtn)
                if not GameTooltip then return end
                GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
                if capEntry.spellID and GameTooltip.SetSpellByID then
                    GameTooltip:SetSpellByID(capEntry.spellID)
                else
                    GameTooltip:AddLine(capEntry.name or capNode.name, 1, 0.82, 0)
                end
                GameTooltip:AddLine(string.format("Sandbox: %d/%d  (Live: %d/%d)",
                    planR, capNode.maxRanks or 1, liveR, capNode.maxRanks or 1), 0.31, 0.68, 1.0)
                local hint = capNode.isChoice
                    and "Left +1 · Right -1 · Shift: switch choice"
                    or  "Left-click: +1 · Right-click: -1"
                GameTooltip:AddLine(hint, 0.65, 0.65, 0.65)
                GameTooltip:Show()
            end)
            nb:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)
            Track(nb)
        end
    end
    y = y - wellH - 10

    -- ── Saved Sandbox Plans Strip ────────────────────────────────────────
    local plans = PM.ListSandboxPlans(specID)
    if #plans > 0 then
        AddLine()
        AddText("SAVED SANDBOX PLANS  (non-destructive · click to load)", 8, t.gold, 2)
        local px = padL
        for i = 1, math.min(#plans, 4) do
            local p = plans[i]
            local pw = 120
            local pb = AcquireStyledButton(L, "retail_talents_plan_chip", content, t)
            pb:SetSize(pw, 22)
            pb:SetPoint("TOPLEFT", content, "TOPLEFT", px, y)
            SetBD(pb, t.card, t.border)
            pb._lbl:SetText(U.Truncate(p.name, 16))
            pb._lbl:SetFont(t.font, 9, "")
            SetTC(pb._lbl, t.text)
            local capP = p
            pb:SetScript("OnClick", function()
                local rc, cc = {}, {}
                for k, v in pairs(capP.ranks or {}) do rc[k] = v end
                for k, v in pairs(capP.choices or {}) do cc[k] = v end
                self._sandbox = { name = capP.name, ranks = rc, choices = cc }
                RefreshTalentsTab()
            end)
            Track(pb)
            px = px + pw + 5
        end
        y = y - 28
    end

    content:SetHeight(math.max(math.abs(y) + 20, 260))
end

-- ── Gear-to-Spec Fit Card (preserved weapon compatibility logic) ─────────────

function Talents:RenderGearFitCard(content, activeSpecID, padL, w, y, t, Track)
    local L = TA.Layout
    local readInfo = TA.Compat and TA.Compat.GetItemInfo
    local readStats = TA.Compat and TA.Compat.GetItemStats
    if type(readInfo) ~= "function" or type(readStats) ~= "function" then
        return y
    end

    local numSpecs = (GetNumSpecializations and GetNumSpecializations()) or 0
    local pvxMode = (self.viewBuildType == "pvp") and "pvp" or "pve"
    local scores, bestSpec, bestScore, weaponNotes = {}, nil, 0, {}

    local mhLink = GetInventoryItemLink and GetInventoryItemLink("player", 16)
    local ohLink = GetInventoryItemLink and GetInventoryItemLink("player", 17)
    local mhEquipLoc, ohEquipLoc
    if mhLink then local _, _, _, _, _, _, _, _, loc = readInfo(mhLink); mhEquipLoc = loc end
    if ohLink then local _, _, _, _, _, _, _, _, loc = readInfo(ohLink); ohEquipLoc = loc end

    local RANGED_LOCS   = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true }
    local MELEE_2H_LOCS = { INVTYPE_2HWEAPON = true }
    local MELEE_1H_LOCS = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true }
    local SHIELD_LOCS   = { INVTYPE_SHIELD = true }
    local SPEC_WEAPON_NEEDS = {
        [253] = "ranged", [254] = "ranged", [255] = "melee_2h",
        [71] = "melee_2h", [72] = "dual_wield", [73] = "melee_1h_shield",
        [66] = "melee_1h_shield", [70] = "melee_2h",
        [250] = "melee_2h", [251] = "dual_wield", [252] = "melee_2h",
        [263] = "dual_wield", [259] = "dual_wield", [260] = "dual_wield", [261] = "dual_wield",
        [577] = "dual_wield", [581] = "dual_wield",
    }

    local function WeaponCompatible(candidateSpecID)
        local need = SPEC_WEAPON_NEEDS[candidateSpecID]
        if not need then return true end
        if need == "ranged" then return mhEquipLoc and RANGED_LOCS[mhEquipLoc] or false end
        if need == "melee_2h" then return mhEquipLoc and MELEE_2H_LOCS[mhEquipLoc] or false end
        if need == "melee_1h_shield" then
            return (mhEquipLoc and MELEE_1H_LOCS[mhEquipLoc]) and (ohEquipLoc and SHIELD_LOCS[ohEquipLoc]) or false
        end
        if need == "dual_wield" then
            return (mhEquipLoc and MELEE_1H_LOCS[mhEquipLoc])
                and (ohEquipLoc and (MELEE_1H_LOCS[ohEquipLoc] or ohEquipLoc == "INVTYPE_WEAPONOFFHAND")) or false
        end
        return true
    end

    for i = 1, numSpecs do
        local sID = GetSpecializationInfo(i)
        if sID then
            local sw = TA.Data.StatWeights and TA.Data.StatWeights[sID]
            if sw then
                local total = 0
                local weaponsOK = WeaponCompatible(sID)
                for slotID = 1, 17 do
                    if slotID ~= 4 and not ((slotID == 16 or slotID == 17) and not weaponsOK) then
                        local link = GetInventoryItemLink("player", slotID)
                        if link and readStats(link) then
                            local stats = U.ReadItemStats(link)
                            local weights = sw[pvxMode] or sw.pve
                            if weights and stats then
                                for stat, value in pairs(stats) do
                                    total = total + (weights[stat] or 0.2) * value
                                end
                            end
                        end
                    end
                end
                if not weaponsOK then weaponNotes[sID] = true end
                scores[sID] = math.floor(total)
                if total > bestScore then bestScore = total; bestSpec = sID end
            end
        end
    end

    local activeScore = scores[activeSpecID] or 0
    if bestSpec and bestSpec ~= activeSpecID and activeScore > 0 then
        local pctDiff = math.floor(((bestScore - activeScore) / activeScore) * 100)
        if pctDiff >= 5 then
            local function BuildFitCard()
                local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
                f._hdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f._hdr:SetFont(t.font, 9, "OUTLINE")
                f._hdr:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -8)
                f._body = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f._body:SetFont(t.font, 9, "")
                f._body:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -24)
                f._body:SetJustifyH("LEFT")
                f._body:SetWordWrap(true)
                return f
            end
            local fcard = (L and L.Acquire) and L:Acquire("retail_talents_fit_card", content, BuildFitCard) or BuildFitCard()
            fcard:SetSize(w, 64)
            fcard:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
            SetBD(fcard, t.card, t.warn)
            fcard._hdr:SetText("GEAR-TO-SPEC FIT  ·  +" .. pctDiff .. "% for " .. GetSpecNameByID(bestSpec))
            SetTC(fcard._hdr, t.warn)
            local note = weaponNotes[bestSpec] and " (armor + accessories only; weapon type differs)" or ""
            fcard._body:SetText("Equipped stats lean toward " .. GetSpecNameByID(bestSpec) .. " (" .. pvxMode:upper() .. ")" .. note .. ".")
            fcard._body:SetWidth(w - 24)
            SetTC(fcard._body, t.sub)
            Track(fcard)
            y = y - 72
        end
    end
    return y
end

-- ── Sidebar (Modern Azeroth Spec Cards + Loadout Status) ─────────────────────

function Talents:RenderSidebar(parent, activeSpecID)
    local L = TA.Layout
    local t = Theme()
    local PM = PillMod()
    local y = -8
    local w = math.max((parent:GetWidth() or 200) - 12, 120)

    local function Track(f)
        if f and not f._laKind and not f._laRegion then table.insert(self.sideFrames, f) end
        return f
    end
    local function SideFS(layer)
        local f = (L and L.AcquireFontString)
            and L:AcquireFontString(parent, layer or "OVERLAY")
            or parent:CreateFontString(nil, layer or "OVERLAY", "GameFontNormal")
        Track(f)
        return f
    end

    local hdr = SideFS("OVERLAY")
    hdr:SetFont(t.font, 8, "OUTLINE")
    hdr:SetText("SPECIALIZATIONS")
    SetTC(hdr, t.gold)
    hdr:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, y)
    y = y - 16

    local numSpecs = (GetNumSpecializations and GetNumSpecializations()) or 3
    for i = 1, numSpecs do
        local id, name, _, icon = GetSpecializationInfo(i)
        if id then
            local isSelected = (id == self.selectedSpecID)
            local isActive   = (id == activeSpecID)
            local rdsp       = RoleOf(id)

            local function BuildSpecBtn()
                local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
                b._bar = b:CreateTexture(nil, "OVERLAY")
                b._bar:SetWidth(3)
                b._bar:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
                b._bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 1, 1)
                b._ico = b:CreateTexture(nil, "ARTWORK")
                b._ico:SetSize(24, 24)
                b._ico:SetPoint("LEFT", b, "LEFT", 8, 0)
                b._ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                b._lbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                b._lbl:SetFont(t.font, 10, "OUTLINE")
                b._lbl:SetPoint("TOPLEFT", b, "TOPLEFT", 38, -8)
                b._roleLbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                b._roleLbl:SetFont(t.font, 8, "")
                b._roleLbl:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 38, 8)
                return b
            end
            local btn = (L and L.Acquire)
                and L:Acquire("retail_talents_spec_btn", parent, BuildSpecBtn)
                or BuildSpecBtn()
            btn:SetSize(w, 46)
            btn:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, y)
            if isSelected then
                SetBD(btn, t.ctaBg, t.ctaBorder)
                SetCT(btn._bar, t.accent)
                btn._bar:Show()
                SetTC(btn._lbl, t.text)
            else
                SetBD(btn, t.card, t.border)
                btn._bar:Hide()
                SetTC(btn._lbl, t.sub)
            end
            btn._ico:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            btn._lbl:SetText(name .. (isActive and (" " .. U.Glyph("pip", "46C86A")) or ""))
            btn._roleLbl:SetText(rdsp.label)
            btn._roleLbl:SetTextColor(rdsp.r, rdsp.g, rdsp.b, 0.85)
            local capID = id
            btn:SetScript("OnClick", function()
                self.selectedSpecID = capID
                self.viewBuildType  = GetGroupMode()
                self._treeCache     = nil
                self._sandbox       = nil
                RefreshTalentsTab()
            end)
            y = y - 50
            Track(btn)
        end
    end

    -- ── Loadout & Sandbox Status Card ────────────────────────────────────
    y = y - 6
    local function BuildRoleBox()
        local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        f._hdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._hdr:SetFont(t.font, 8, "OUTLINE")
        f._hdr:SetPoint("TOPLEFT", f, "TOPLEFT", 9, -8)
        f._body = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._body:SetFont(t.font, 9, "")
        f._body:SetPoint("TOPLEFT", f, "TOPLEFT", 9, -22)
        f._body:SetJustifyH("LEFT")
        f._body:SetWordWrap(true)
        return f
    end
    local rbox = (L and L.Acquire)
        and L:Acquire("retail_talents_role_box", parent, BuildRoleBox)
        or BuildRoleBox()
    rbox:SetSize(w, 60)
    rbox:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, y)
    SetBD(rbox, t.card, t.border)
    rbox._hdr:SetText("LOADOUT STATUS")
    SetTC(rbox._hdr, t.gold)
    local rinfo = TAPI.GetSpecInfo(self.selectedSpecID)
    local roleTxt = (rinfo.role == "TANK" and "Tank")
        or (rinfo.role == "HEALER" and "Healer")
        or (rinfo.style == "ranged" and "Ranged DPS" or "Melee DPS")
    local pillTxt = (PM and PM.ShouldShowPill and PM.ShouldShowPill()) and "ON" or "OFF"
    rbox._body:SetText("Role: " .. roleTxt .. "\nMode: " .. GetGroupMode():upper() .. "  ·  Pill: " .. pillTxt)
    rbox._body:SetWidth(w - 18)
    SetTC(rbox._body, t.sub)
    Track(rbox)
    y = y - 66

    if parent.SetHeight then parent:SetHeight(math.max(math.abs(y) + 12, 120)) end
end

-- ── Modern Azeroth Copy & Import Modals ──────────────────────────────────────

function Talents:OpenSafeCopyFrame(buildName, importString)
    local t = Theme()
    if self.copyFrame then
        self.copyFrame.label:SetText("Ctrl+C to copy:  " .. (buildName or "Talent String"))
        self.copyFrame.editbox:SetText(importString or "")
        self.copyFrame.editbox:HighlightText()
        self.copyFrame.editbox:SetFocus()
        self.copyFrame:Show()
        return
    end

    local cf = CreateFrame("Frame", "ToonAgeCopyFrame", UIParent, "BackdropTemplate")
    cf:SetSize(460, 114)
    cf:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    SetBD(cf, t.sheet, t.rim, 1)
    cf:SetFrameStrata("DIALOG")
    cf:SetMovable(true)
    cf:EnableMouse(true)
    cf:RegisterForDrag("LeftButton")
    cf:SetScript("OnDragStart", cf.StartMoving)
    cf:SetScript("OnDragStop", cf.StopMovingOrSizing)

    local lbl = cf:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lbl:SetFont(t.font, 10, "OUTLINE")
    SetTC(lbl, t.gold)
    lbl:SetText("Ctrl+C to copy:  " .. (buildName or "Talent String"))
    lbl:SetPoint("TOPLEFT", cf, "TOPLEFT", 14, -12)
    cf.label = lbl

    local eb = CreateFrame("EditBox", nil, cf, "InputBoxTemplate")
    eb:SetSize(432, 24)
    eb:SetPoint("TOPLEFT", cf, "TOPLEFT", 14, -34)
    eb:SetMultiLine(false)
    eb:SetAutoFocus(true)
    eb:SetText(importString or "")
    eb:HighlightText()
    eb:SetScript("OnEscapePressed", function() cf:Hide() end)
    cf.editbox = eb

    local closeBtn = CreateFrame("Button", nil, cf, "BackdropTemplate")
    closeBtn:SetSize(80, 24)
    closeBtn:SetPoint("BOTTOMRIGHT", cf, "BOTTOMRIGHT", -14, 12)
    SetBD(closeBtn, t.card, t.border)
    local cLbl = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    cLbl:SetFont(t.font, 9, "OUTLINE")
    cLbl:SetText("Close")
    SetTC(cLbl, t.text)
    cLbl:SetAllPoints(closeBtn)
    cLbl:SetJustifyH("CENTER")
    closeBtn:SetScript("OnClick", function() cf:Hide() end)

    self.copyFrame = cf
    cf:Show()
end

function Talents:OpenImportFrame()
    local t = Theme()
    if self.importFrame then
        self.importFrame.editbox:SetText("")
        self.importFrame.statusF:SetText("Target: " .. (self.viewBuildType or "solo"):upper()
            .. " · " .. GetSpecNameByID(self.selectedSpecID or U.GetPlayerSpec() or 0))
        self.importFrame:Show()
        self.importFrame.editbox:SetFocus()
        return
    end

    local cf = CreateFrame("Frame", "ToonAgeImportFrame", UIParent, "BackdropTemplate")
    cf:SetSize(490, 176)
    cf:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    SetBD(cf, t.sheet, t.rim, 1)
    cf:SetFrameStrata("DIALOG")
    cf:SetMovable(true)
    cf:EnableMouse(true)
    cf:RegisterForDrag("LeftButton")
    cf:SetScript("OnDragStart", cf.StartMoving)
    cf:SetScript("OnDragStop", cf.StopMovingOrSizing)

    local lbl = cf:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lbl:SetFont(t.font, 11, "OUTLINE")
    lbl:SetText("Import Talent Build")
    SetTC(lbl, t.gold)
    lbl:SetPoint("TOPLEFT", cf, "TOPLEFT", 14, -12)

    local inst = cf:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    inst:SetFont(t.font, 9, "")
    inst:SetText("Paste any valid talent import string below, or capture your active loadout.")
    SetTC(inst, t.sub)
    inst:SetPoint("TOPLEFT", cf, "TOPLEFT", 14, -30)
    inst:SetWidth(462)

    local eb = CreateFrame("EditBox", nil, cf, "InputBoxTemplate")
    eb:SetSize(462, 24)
    eb:SetPoint("TOPLEFT", cf, "TOPLEFT", 14, -56)
    eb:SetMultiLine(false)
    eb:SetAutoFocus(true)
    eb:SetScript("OnEscapePressed", function() cf:Hide() end)
    cf.editbox = eb

    local importBtn = CreateFrame("Button", nil, cf, "BackdropTemplate")
    importBtn:SetSize(136, 26)
    importBtn:SetPoint("TOPLEFT", cf, "TOPLEFT", 14, -92)
    SetBD(importBtn, t.ctaBg, t.ok)
    local impLbl = importBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    impLbl:SetFont(t.font, 10, "OUTLINE")
    impLbl:SetText("Import & Save")
    SetTC(impLbl, t.ok)
    impLbl:SetAllPoints(importBtn)
    impLbl:SetJustifyH("CENTER")
    importBtn:SetScript("OnClick", function()
        local str = eb:GetText():match("^%s*(.-)%s*$")
        if not str or #str < 20 then
            TA:Raw(TA.LOG.OUTPUT, "|cFFFF4444[ToonAge]|r String too short -- paste a valid talent import string.")
            return
        end
        local specID = self.selectedSpecID or U.GetPlayerSpec()
        local viewType = self.viewBuildType or "solo"
        TA.charDB.customBuilds = TA.charDB.customBuilds or {}
        TA.charDB.customBuilds[specID] = TA.charDB.customBuilds[specID] or {}
        TA.charDB.customBuilds[specID][viewType] = str
        TA:Raw(TA.LOG.OUTPUT, string.format("|cFFFFD100[ToonAge]|r Saved %s build for %s.", viewType:upper(), GetSpecNameByID(specID)))
        cf:Hide()
        RefreshTalentsTab()
    end)

    local activeBtn = CreateFrame("Button", nil, cf, "BackdropTemplate")
    activeBtn:SetSize(172, 26)
    activeBtn:SetPoint("LEFT", importBtn, "RIGHT", 8, 0)
    SetBD(activeBtn, t.well, t.ctaBorder)
    local actLbl = activeBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    actLbl:SetFont(t.font, 10, "OUTLINE")
    actLbl:SetText("Use Active Loadout")
    SetTC(actLbl, t.gold)
    actLbl:SetAllPoints(activeBtn)
    actLbl:SetJustifyH("CENTER")
    activeBtn:SetScript("OnClick", function()
        if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GenerateImportString) then
            TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r Talent export API unavailable.")
            return
        end
        local cfgID = C_ClassTalents.GetActiveConfigID()
        local str = cfgID and C_Traits.GenerateImportString(cfgID)
        if not str or str == "" then
            TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r Could not export active loadout.")
            return
        end
        local specID = self.selectedSpecID or U.GetPlayerSpec()
        local viewType = self.viewBuildType or "solo"
        TA.charDB.customBuilds = TA.charDB.customBuilds or {}
        TA.charDB.customBuilds[specID] = TA.charDB.customBuilds[specID] or {}
        TA.charDB.customBuilds[specID][viewType] = str
        TA:Raw(TA.LOG.OUTPUT, string.format("|cFFFFD100[ToonAge]|r Captured active loadout as %s build.", viewType:upper()))
        cf:Hide()
        RefreshTalentsTab()
    end)

    local statusF = cf:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    statusF:SetFont(t.font, 9, "")
    statusF:SetText("Target: " .. (self.viewBuildType or "solo"):upper()
        .. " · " .. GetSpecNameByID(self.selectedSpecID or U.GetPlayerSpec() or 0))
    SetTC(statusF, t.dim)
    statusF:SetPoint("TOPLEFT", cf, "TOPLEFT", 14, -128)
    statusF:SetWidth(462)
    cf.statusF = statusF

    local closeBtn = CreateFrame("Button", nil, cf, "BackdropTemplate")
    closeBtn:SetSize(80, 24)
    closeBtn:SetPoint("BOTTOMRIGHT", cf, "BOTTOMRIGHT", -14, 12)
    SetBD(closeBtn, t.card, t.border)
    local cLbl = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    cLbl:SetFont(t.font, 9, "OUTLINE")
    cLbl:SetText("Cancel")
    SetTC(cLbl, t.sub)
    cLbl:SetAllPoints(closeBtn)
    cLbl:SetJustifyH("CENTER")
    closeBtn:SetScript("OnClick", function() cf:Hide() end)

    self.importFrame = cf
    cf:Show()
end

-- /ta talentsync. Data/Retail/Talents.lua owns the import; preserved intact.
Talents.SlashCommands = {
    talentsync = function()
        if not T or type(T.SyncFromBetterTalents) ~= "function" then
            TA:Print(TA.LOG.OUTPUT, nil, "Talent sync is not available on this client.")
            return
        end
        local BT = _G["BetterTalents"]
        if not BT or not BT.BuildData then
            TA:Print(TA.LOG.OUTPUT, nil, "BetterTalents is not loaded, so there is nothing to sync.")
            return
        end
        local n = T:SyncFromBetterTalents() or 0
        if n == 0 then
            TA:Print(TA.LOG.OUTPUT, nil, "Talent sync finished. No empty build slots were filled.")
        end
    end,
}
