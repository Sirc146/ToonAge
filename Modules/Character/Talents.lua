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

-- ── Per-Character Hot-Swappable Build Tile Helpers ───────────────────────────

local ALL_SLOT_KEYS = { "mplus", "raid", "delves", "pvp", "solo" }
local VALID_SLOT_KEY = { mplus = true, raid = true, delves = true, pvp = true, solo = true }
local SLOT_LABELS = {
    mplus  = "Mythic+",
    raid   = "Raid",
    delves = "Delves",
    pvp    = "PvP",
    solo   = "Leveling",
}
local SLOT_FALLBACKS = {
    mplus  = { name = "Mythic+",  desc = "Dungeon cleave and utility for Mythic+ keys." },
    raid   = { name = "Raid",     desc = "Boss-focused throughput for raid encounters." },
    delves = { name = "Delves",   desc = "Self-sustain and control for solo or group Delves." },
    pvp    = { name = "PvP",      desc = "Arena, Solo Shuffle, Battlegrounds, and War Mode." },
    solo   = { name = "Leveling", desc = "Open-world questing and low-downtime pulling." },
}

function Talents.DefaultBuildSlots(playerLevel, maxLevel)
    local lvl = tonumber(playerLevel) or 1
    local mx  = tonumber(maxLevel) or 90
    if lvl >= mx then
        return { "mplus", "raid", "delves", "pvp" }
    end
    return { "solo", "delves", "mplus", "raid" }
end

function Talents.ActiveBuildSlots(charDB, playerLevel, maxLevel)
    local saved = type(charDB) == "table" and charDB.talentBuildSlots
    if type(saved) == "table" and #saved > 0 then
        local out, seen = {}, {}
        for _, k in ipairs(saved) do
            if VALID_SLOT_KEY[k] and not seen[k] then
                seen[k] = true
                out[#out + 1] = k
            end
        end
        if #out > 0 then return out end
    end
    return Talents.DefaultBuildSlots(playerLevel, maxLevel)
end

local function EnsureMutableSlots(charDB, playerLevel, maxLevel)
    local cur = Talents.ActiveBuildSlots(charDB, playerLevel, maxLevel)
    if type(charDB) == "table" then
        charDB.talentBuildSlots = cur
    end
    return cur
end

function Talents.ToggleBuildSlot(charDB, key, playerLevel, maxLevel)
    if not VALID_SLOT_KEY[key] then
        return Talents.ActiveBuildSlots(charDB, playerLevel, maxLevel)
    end
    local cur = EnsureMutableSlots(charDB, playerLevel, maxLevel)
    local foundIdx = nil
    for i, k in ipairs(cur) do
        if k == key then foundIdx = i; break end
    end
    if foundIdx then
        if #cur > 1 then
            table.remove(cur, foundIdx)
        end
    else
        cur[#cur + 1] = key
    end
    return cur
end

function Talents.SwapBuildSlotOrder(charDB, idxA, idxB, playerLevel, maxLevel)
    local cur = EnsureMutableSlots(charDB, playerLevel, maxLevel)
    if cur[idxA] and cur[idxB] and idxA ~= idxB then
        cur[idxA], cur[idxB] = cur[idxB], cur[idxA]
    end
    return cur
end

function Talents.CycleBuildSlotAt(charDB, idx, playerLevel, maxLevel)
    local cur = EnsureMutableSlots(charDB, playerLevel, maxLevel)
    local oldKey = cur[idx]
    if not oldKey then return cur end

    local shown = {}
    for _, k in ipairs(cur) do shown[k] = true end

    local startPos = 1
    for i, k in ipairs(ALL_SLOT_KEYS) do
        if k == oldKey then startPos = i; break end
    end
    for offset = 1, #ALL_SLOT_KEYS - 1 do
        local cand = ALL_SLOT_KEYS[((startPos - 1 + offset) % #ALL_SLOT_KEYS) + 1]
        if not shown[cand] then
            cur[idx] = cand
            return cur
        end
    end
    -- All 5 tiles are already visible; swap with next neighbor instead.
    local nxt = (idx % #cur) + 1
    cur[idx], cur[nxt] = cur[nxt], cur[idx]
    return cur
end

function Talents.CleanHeroBadge(buildName, contentLabel)
    if type(buildName) ~= "string" then return nil end
    local s = buildName:gsub("%s*%b()%s*$", ""):match("^%s*(.-)%s*$")
    if not s or s == "" then return nil end
    if type(contentLabel) == "string" and s:lower() == contentLabel:lower() then
        return nil
    end
    return s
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
    if not self.viewMode then self.viewMode = "builds" end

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

    -- ── Builds & Loadouts View (Option A — Customizable Hot-Swappable Grid) ─
    y = self:RenderSavedLoadoutsStrip(content, activeSpecID, loadouts, padL, w, y, t, Track)

    local dbSpec = T:GetBySpecID(specID)
    if not dbSpec then
        AddText("No build data available for this specialization yet.", 10, t.dim)
        content:SetHeight(math.abs(y) + 20)
        return
    end

    local playerLevel = UnitLevel("player") or 1
    local maxLevel = (GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion())
        or (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 90
    local activeSlots = Talents.ActiveBuildSlots(TA.charDB, playerLevel, maxLevel)

    local labelByKey = {}
    for _, bt in ipairs(T.BuildTypes or {}) do
        labelByKey[bt.key] = bt.label
    end

    local entries = {}
    local activeBuildForLeveling = nil
    for _, key in ipairs(activeSlots) do
        local label = labelByKey[key] or SLOT_LABELS[key] or key
        local baseBuild = dbSpec.builds and dbSpec.builds[key]
        local customStr = TA.charDB and TA.charDB.customBuilds
            and TA.charDB.customBuilds[specID]
            and TA.charDB.customBuilds[specID][key]
        local isCustom = (customStr and customStr ~= "") and true or false
        local fb = SLOT_FALLBACKS[key] or { name = label, desc = "" }
        local merged = {
            name      = (baseBuild and baseBuild.name) or fb.name,
            desc      = (baseBuild and baseBuild.desc) or fb.desc,
            string    = isCustom and customStr or (baseBuild and baseBuild.string) or "",
            nodes     = baseBuild and baseBuild.nodes or nil,
            levelPath = baseBuild and baseBuild.levelPath or nil,
        }
        entries[#entries + 1] = { key = key, label = label, build = merged, isCustom = isCustom }
        if key == "solo" then
            activeBuildForLeveling = merged
        elseif not activeBuildForLeveling then
            activeBuildForLeveling = merged
        end
    end

    -- Grid header + Customize Tiles toggle
    local gHdr = (L and L.AcquireFontString)
        and L:AcquireFontString(content, "OVERLAY")
        or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    gHdr:SetFont(t.font, 8, "OUTLINE")
    gHdr:SetText(self._editingSlots and "CONTENT BUILDS  (use < > to reorder, Swap to change tile)" or "CONTENT BUILDS")
    SetTC(gHdr, t.gold)
    gHdr:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y - 3)
    Track(gHdr)

    local slotToggle = AcquireStyledButton(L, "retail_talents_slots_toggle_btn", content, t)
    slotToggle:SetSize(self._editingSlots and 58 or 98, 20)
    slotToggle:SetPoint("TOPRIGHT", content, "TOPRIGHT", -padL, y)
    SetBD(slotToggle, self._editingSlots and t.ctaBg or t.well, self._editingSlots and t.ok or t.border)
    slotToggle._lbl:SetFont(t.font, 8, "OUTLINE")
    slotToggle._lbl:SetText(self._editingSlots and "Done" or "Customize Tiles")
    SetTC(slotToggle._lbl, self._editingSlots and t.ok or t.sub)
    slotToggle:SetScript("OnClick", function()
        self._editingSlots = not self._editingSlots
        RefreshTalentsTab()
    end)
    Track(slotToggle)
    y = y - 24

    -- Inline tile toggle bar when customizing
    if self._editingSlots then
        local activeSetSlots = {}
        for _, k in ipairs(activeSlots) do activeSetSlots[k] = true end
        local optGap = 4
        local resetW = 54
        local optW = math.floor((w - resetW - #ALL_SLOT_KEYS * optGap) / #ALL_SLOT_KEYS)
        local ox = padL
        for _, key in ipairs(ALL_SLOT_KEYS) do
            local on = activeSetSlots[key] == true
            local btn = AcquireStyledButton(L, "retail_talents_slot_opt_btn", content, t)
            btn:SetSize(optW, 22)
            btn:SetPoint("TOPLEFT", content, "TOPLEFT", ox, y)
            SetBD(btn, on and t.ctaBg or t.card, on and t.ok or t.border)
            btn._lbl:SetFont(t.font, 8, on and "OUTLINE" or "")
            local nm = labelByKey[key] or SLOT_LABELS[key] or key
            btn._lbl:SetText(nm .. (on and " *" or ""))
            SetTC(btn._lbl, on and t.ok or t.sub)
            local capKey = key
            btn:SetScript("OnClick", function()
                Talents.ToggleBuildSlot(TA.charDB, capKey, playerLevel, maxLevel)
                RefreshTalentsTab()
            end)
            Track(btn)
            ox = ox + optW + optGap
        end
        local rstBtn = AcquireStyledButton(L, "retail_talents_slot_opt_btn", content, t)
        rstBtn:SetSize(resetW, 22)
        rstBtn:SetPoint("TOPLEFT", content, "TOPLEFT", ox, y)
        SetBD(rstBtn, t.well, t.warn)
        rstBtn._lbl:SetFont(t.font, 8, "OUTLINE")
        rstBtn._lbl:SetText("Reset")
        SetTC(rstBtn._lbl, t.warn)
        rstBtn:SetScript("OnClick", function()
            if type(TA.charDB) == "table" then TA.charDB.talentBuildSlots = nil end
            RefreshTalentsTab()
        end)
        Track(rstBtn)
        y = y - 28
    end

    local activeIDs = TAPI.GetActiveTalentIDs() or {}
    local activeSet = {}
    for _, id in ipairs(activeIDs) do activeSet[id] = true end

    local cols = (#entries == 1) and 1 or 2
    local gap = 8
    local cardW = math.floor((w - (cols - 1) * gap) / cols)
    local canSave = (specID == activeSpecID and C_ClassTalents and C_ClassTalents.GetActiveConfigID
        and C_Traits and C_Traits.GenerateImportString) and true or false
    local exportStr = canSave and C_Traits.GenerateImportString(C_ClassTalents.GetActiveConfigID() or 0) or nil
    if exportStr == "" then exportStr = nil end

    local activeHeroName = nil
    if specID == activeSpecID and PM and PM.ReadLiveTrees then
        if not self._treeCache then
            self._treeCache = PM.ReadLiveTrees()
        end
        local td = self._treeCache
        if td and td.available then
            if type(td.heroSubTrees) == "table" then
                for _, sub in ipairs(td.heroSubTrees) do
                    if (sub.activeSpent or 0) > 0 and sub.name and sub.name ~= "" then
                        activeHeroName = sub.name
                        break
                    end
                end
            end
            if not activeHeroName and td.heroName and td.heroName ~= "" then
                activeHeroName = td.heroName
            end
        end
    end

    local function BuildGridCard()
        local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
        f._stripe = f:CreateTexture(nil, "OVERLAY")
        f._stripe:SetWidth(3)
        f._stripe:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
        f._stripe:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)

        f._cLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._cLabel:SetFont(t.font, 11, "OUTLINE")
        f._cLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 11, -9)

        f._heroPill = CreateFrame("Frame", nil, f, "BackdropTemplate")
        f._heroPill:SetHeight(16)
        f._heroLbl = f._heroPill:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._heroLbl:SetFont(t.font, 8, "OUTLINE")
        f._heroLbl:SetAllPoints(f._heroPill)
        f._heroLbl:SetJustifyH("CENTER")

        f._badge = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._badge:SetFont(t.font, 8, "OUTLINE")
        f._badge:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -11)

        -- Hot-swap header controls (shown only when self._editingSlots is true)
        local function MkMini(bw, txt)
            local b = CreateFrame("Button", nil, f, "BackdropTemplate")
            b:SetSize(bw, 17)
            local lbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            lbl:SetFont(t.font, 8, "OUTLINE")
            lbl:SetText(txt)
            lbl:SetAllPoints(b)
            lbl:SetJustifyH("CENTER")
            b._lbl = lbl
            b:Hide()
            return b
        end
        f._swapBtn = MkMini(40, "Swap")
        f._moveR   = MkMini(18, ">")
        f._moveL   = MkMini(18, "<")

        f._cDesc = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._cDesc:SetFont(t.font, 9, "")
        f._cDesc:SetPoint("TOPLEFT", f, "TOPLEFT", 11, -28)
        f._cDesc:SetJustifyH("LEFT")
        f._cDesc:SetWordWrap(true)

        -- Inline match bar (shown when build.nodes is populated)
        f._mWell = CreateFrame("Frame", nil, f, "BackdropTemplate")
        f._mWell:SetHeight(24)
        f._mPct = f._mWell:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._mPct:SetFont(t.font, 11, "OUTLINE")
        f._mPct:SetPoint("LEFT", f._mWell, "LEFT", 7, 0)
        f._mBarBG = f._mWell:CreateTexture(nil, "ARTWORK")
        f._mBarBG:SetPoint("LEFT", f._mWell, "LEFT", 42, 4)
        f._mBarBG:SetHeight(5)
        f._mBarFG = f._mWell:CreateTexture(nil, "ARTWORK")
        f._mBarFG:SetPoint("LEFT", f._mWell, "LEFT", 42, 4)
        f._mBarFG:SetHeight(5)
        f._mNodes = f._mWell:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._mNodes:SetFont(t.font, 8, "")
        f._mNodes:SetPoint("LEFT", f._mWell, "LEFT", 42, -5)

        local function MkBtn(bw)
            local b = CreateFrame("Button", nil, f, "BackdropTemplate")
            b:SetSize(bw, 22)
            local lbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            lbl:SetFont(t.font, 8, "OUTLINE")
            lbl:SetAllPoints(b)
            lbl:SetJustifyH("CENTER")
            b._lbl = lbl
            return b
        end
        f._applyBtn  = MkBtn(54)
        f._sbBtn     = MkBtn(60)
        f._cpBtn     = MkBtn(46)
        f._impBtn    = MkBtn(54)
        f._saveBtn   = MkBtn(46)
        return f
    end

    for idx = 1, #entries, cols do
        local rowHasMatch = false
        for c = 0, cols - 1 do
            local e = entries[idx + c]
            if e then
                local hasNodes = (e.build.nodes and #e.build.nodes > 0)
                local hasLiveCmp = (specID == activeSpecID and e.build.string and e.build.string ~= "" and exportStr)
                if hasNodes or hasLiveCmp then
                    rowHasMatch = true
                end
            end
        end
        local rowH = rowHasMatch and 126 or 98

        for c = 0, cols - 1 do
            local posIdx = idx + c
            local e = entries[posIdx]
            if e then
                local b = e.build
                local hasString = (b.string and b.string ~= "") and true or false
                local card = (L and L.Acquire)
                    and L:Acquire("retail_talents_grid_card", content, BuildGridCard)
                    or BuildGridCard()
                card:SetSize(cardW, rowH)
                card:SetPoint("TOPLEFT", content, "TOPLEFT", padL + c * (cardW + gap), y)
                SetBD(card, t.card, self._editingSlots and t.plan or (e.isCustom and t.ok or t.border))
                SetCT(card._stripe, e.isCustom and t.ok or (hasString and t.accent or t.dim))

                card._cLabel:SetText(e.label)
                SetTC(card._cLabel, t.text)

                -- Clean Hero pill badge (strips trailing parentheticals like "(Delves)")
                local cleanHero = Talents.CleanHeroBadge(b.name, e.label)
                if cleanHero then
                    local short = U.Truncate(cleanHero, 14)
                    local pw = math.max(54, math.min(92, (#short * 6) + 12))
                    card._heroPill:ClearAllPoints()
                    card._heroPill:SetSize(pw, 16)
                    card._heroPill:SetPoint("LEFT", card._cLabel, "RIGHT", 6, 0)
                    SetBD(card._heroPill, t.well, t.plan, 1)
                    card._heroLbl:SetText(short)
                    SetTC(card._heroLbl, t.plan)
                    card._heroPill:Show()
                else
                    card._heroPill:Hide()
                end

                if self._editingSlots then
                    card._badge:Hide()
                    card._swapBtn:ClearAllPoints()
                    card._swapBtn:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -8)
                    SetBD(card._swapBtn, t.well, t.plan)
                    SetTC(card._swapBtn._lbl, t.plan)
                    card._swapBtn:SetScript("OnClick", function()
                        Talents.CycleBuildSlotAt(TA.charDB, posIdx, playerLevel, maxLevel)
                        RefreshTalentsTab()
                    end)
                    card._swapBtn:Show()

                    if posIdx < #entries then
                        card._moveR:ClearAllPoints()
                        card._moveR:SetPoint("RIGHT", card._swapBtn, "LEFT", -3, 0)
                        SetBD(card._moveR, t.well, t.border)
                        SetTC(card._moveR._lbl, t.text)
                        card._moveR:SetScript("OnClick", function()
                            Talents.SwapBuildSlotOrder(TA.charDB, posIdx, posIdx + 1, playerLevel, maxLevel)
                            RefreshTalentsTab()
                        end)
                        card._moveR:Show()
                    else
                        card._moveR:Hide()
                    end

                    if posIdx > 1 then
                        card._moveL:ClearAllPoints()
                        card._moveL:SetPoint("RIGHT", (posIdx < #entries) and card._moveR or card._swapBtn, "LEFT", -3, 0)
                        SetBD(card._moveL, t.well, t.border)
                        SetTC(card._moveL._lbl, t.text)
                        card._moveL:SetScript("OnClick", function()
                            Talents.SwapBuildSlotOrder(TA.charDB, posIdx, posIdx - 1, playerLevel, maxLevel)
                            RefreshTalentsTab()
                        end)
                        card._moveL:Show()
                    else
                        card._moveL:Hide()
                    end
                else
                    card._swapBtn:Hide()
                    card._moveR:Hide()
                    card._moveL:Hide()
                    card._badge:SetText(e.isCustom and "YOUR SAVED" or (hasString and "REFERENCE" or "NO STRING"))
                    SetTC(card._badge, e.isCustom and t.ok or (hasString and t.gold or t.dim))
                    card._badge:Show()
                end

                local descTxt = (b.desc and b.desc ~= "") and b.desc
                    or "Save your active loadout or import a build string to switch in one click."
                card._cDesc:SetText(descTxt)
                card._cDesc:SetWidth(cardW - 22)
                SetTC(card._cDesc, t.sub)

                -- Inline build match bar (honest: exact nodes % or exact string / live Hero status)
                local barW = math.max(cardW - 76, 36)
                card._mNodes:ClearAllPoints()
                if b.nodes and #b.nodes > 0 then
                    local hitCount, totalNodes = 0, #b.nodes
                    for _, id in ipairs(b.nodes) do
                        if activeSet[id] then hitCount = hitCount + 1 end
                    end
                    local pct = math.floor((hitCount / totalNodes) * 100)
                    local mc = (pct >= 80) and t.ok or ((pct >= 50) and t.warn or t.danger)
                    card._mWell:ClearAllPoints()
                    card._mWell:SetSize(cardW - 22, 24)
                    card._mWell:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 11, 36)
                    SetBD(card._mWell, t.well, t.border, 1)
                    card._mPct:SetText(pct .. "%")
                    SetTC(card._mPct, mc)
                    card._mBarBG:SetWidth(barW)
                    SetCT(card._mBarBG, t.card)
                    card._mBarBG:Show()
                    card._mBarFG:SetWidth(math.max(2, math.floor(barW * pct / 100)))
                    SetCT(card._mBarFG, mc)
                    card._mBarFG:Show()
                    card._mNodes:SetPoint("LEFT", card._mWell, "LEFT", 42, -5)
                    card._mNodes:SetText(hitCount .. " of " .. totalNodes .. " key talents match")
                    SetTC(card._mNodes, t.dim)
                    card._mWell:Show()
                elseif specID == activeSpecID and hasString and exportStr and b.string == exportStr then
                    card._mWell:ClearAllPoints()
                    card._mWell:SetSize(cardW - 22, 24)
                    card._mWell:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 11, 36)
                    SetBD(card._mWell, t.well, t.border, 1)
                    card._mPct:SetText("100%")
                    SetTC(card._mPct, t.ok)
                    card._mBarBG:SetWidth(barW)
                    SetCT(card._mBarBG, t.card)
                    card._mBarBG:Show()
                    card._mBarFG:SetWidth(barW)
                    SetCT(card._mBarFG, t.ok)
                    card._mBarFG:Show()
                    card._mNodes:SetPoint("LEFT", card._mWell, "LEFT", 42, -5)
                    card._mNodes:SetText("Matches your active loadout")
                    SetTC(card._mNodes, t.ok)
                    card._mWell:Show()
                elseif specID == activeSpecID and hasString and exportStr then
                    card._mWell:ClearAllPoints()
                    card._mWell:SetSize(cardW - 22, 24)
                    card._mWell:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 11, 36)
                    SetBD(card._mWell, t.well, t.border, 1)
                    card._mBarBG:Hide()
                    card._mBarFG:Hide()
                    card._mNodes:SetPoint("LEFT", card._mWell, "LEFT", 48, 0)
                    if cleanHero and activeHeroName and cleanHero:lower() == activeHeroName:lower() then
                        card._mPct:SetText("HERO")
                        SetTC(card._mPct, t.plan)
                        card._mNodes:SetText("Hero: " .. activeHeroName .. " active · different loadout")
                        SetTC(card._mNodes, t.sub)
                    else
                        card._mPct:SetText("DIFF")
                        SetTC(card._mPct, t.dim)
                        card._mNodes:SetText("Different from active loadout · click Apply")
                        SetTC(card._mNodes, t.dim)
                    end
                    card._mWell:Show()
                else
                    card._mWell:Hide()
                end

                -- Action buttons
                local applyBtn, sbBtn, cpBtn, impBtn, saveBtn =
                    card._applyBtn, card._sbBtn, card._cpBtn, card._impBtn, card._saveBtn
                applyBtn:ClearAllPoints(); sbBtn:ClearAllPoints()
                cpBtn:ClearAllPoints(); impBtn:ClearAllPoints(); saveBtn:ClearAllPoints()

                local capKey, capBuild = e.key, b
                if hasString then
                    applyBtn:SetSize(52, 22)
                    applyBtn:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 11, 8)
                    SetBD(applyBtn, t.ctaBg, t.ctaBorder)
                    applyBtn._lbl:SetText("Apply")
                    SetTC(applyBtn._lbl, t.text)
                    applyBtn:SetScript("OnClick", function()
                        if PM and PM.ApplyImportString then
                            local ok, err = PM.ApplyImportString(capBuild.string, "ToonAge " .. capKey)
                            TA:Raw(TA.LOG.OUTPUT, ok
                                and ("|cFFFFD100[ToonAge]|r Applied build: " .. (capBuild.name or capKey))
                                or  ("|cFFFFD100[ToonAge]|r " .. tostring(err)))
                            if ok then RefreshTalentsTab() end
                        end
                    end)
                    applyBtn:Show()

                    sbBtn:SetSize(58, 22)
                    sbBtn:SetPoint("LEFT", applyBtn, "RIGHT", 4, 0)
                    SetBD(sbBtn, t.well, t.plan)
                    sbBtn._lbl:SetText("Sandbox")
                    SetTC(sbBtn._lbl, t.plan)
                    sbBtn:SetScript("OnClick", function()
                        self.viewBuildType = capKey
                        self.viewMode = "sandbox"
                        RefreshTalentsTab()
                    end)
                    sbBtn:Show()

                    cpBtn:SetSize(44, 22)
                    cpBtn:SetPoint("LEFT", sbBtn, "RIGHT", 4, 0)
                    SetBD(cpBtn, t.well, t.border)
                    cpBtn._lbl:SetText("Copy")
                    SetTC(cpBtn._lbl, t.sub)
                    cpBtn:SetScript("OnClick", function()
                        if InCombatLockdown() then
                            TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r Cannot copy talent string during combat.")
                            return
                        end
                        self:OpenSafeCopyFrame(capBuild.name, capBuild.string)
                    end)
                    cpBtn:Show()

                    impBtn:SetSize(50, 22)
                    impBtn:SetPoint("LEFT", cpBtn, "RIGHT", 4, 0)
                    SetBD(impBtn, t.well, t.border)
                    impBtn._lbl:SetText("Import")
                    SetTC(impBtn._lbl, t.sub)
                    impBtn:SetScript("OnClick", function()
                        self.viewBuildType = capKey
                        self:OpenImportFrame()
                    end)
                    impBtn:Show()

                    if exportStr then
                        saveBtn:SetSize(44, 22)
                        saveBtn:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -11, 8)
                        SetBD(saveBtn, t.well, t.ok)
                        saveBtn._lbl:SetText("Save")
                        SetTC(saveBtn._lbl, t.ok)
                        saveBtn:SetScript("OnClick", function()
                            TA.charDB.customBuilds = TA.charDB.customBuilds or {}
                            TA.charDB.customBuilds[specID] = TA.charDB.customBuilds[specID] or {}
                            TA.charDB.customBuilds[specID][capKey] = exportStr
                            TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r Saved current loadout as " .. capKey:upper() .. " build.")
                            RefreshTalentsTab()
                        end)
                        saveBtn:Show()
                    else
                        saveBtn:Hide()
                    end
                else
                    applyBtn:Hide()
                    sbBtn:Hide()
                    cpBtn:Hide()

                    impBtn:SetSize(88, 22)
                    impBtn:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 11, 8)
                    SetBD(impBtn, t.ctaBg, t.plan)
                    impBtn._lbl:SetText("Import Build")
                    SetTC(impBtn._lbl, t.text)
                    impBtn:SetScript("OnClick", function()
                        self.viewBuildType = capKey
                        self:OpenImportFrame()
                    end)
                    impBtn:Show()

                    if exportStr then
                        saveBtn:SetSize(86, 22)
                        saveBtn:SetPoint("LEFT", impBtn, "RIGHT", 6, 0)
                        SetBD(saveBtn, t.well, t.ok)
                        saveBtn._lbl:SetText("Save Current")
                        SetTC(saveBtn._lbl, t.ok)
                        saveBtn:SetScript("OnClick", function()
                            TA.charDB.customBuilds = TA.charDB.customBuilds or {}
                            TA.charDB.customBuilds[specID] = TA.charDB.customBuilds[specID] or {}
                            TA.charDB.customBuilds[specID][capKey] = exportStr
                            TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r Saved current loadout as " .. capKey:upper() .. " build.")
                            RefreshTalentsTab()
                        end)
                        saveBtn:Show()
                    else
                        saveBtn:Hide()
                    end
                end

                Track(card)
            end
        end
        y = y - rowH - gap
    end

    -- ── Leveling Milestone Card (ONLY when below max level — no ENDGAME iLvl box) ─
    local build = activeBuildForLeveling
    if playerLevel < maxLevel and build then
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

    local gap = 6
    local chipW = math.min(150, math.max(96, math.floor((w - 3 * gap) / 4)))
    local cx = padL
    for _, lo in ipairs(loadouts) do
        if cx + chipW > padL + w then
            cx = padL
            y = y - 28
        end
        local btn = AcquireStyledButton(L, "retail_talents_loadout_chip", content, t)
        btn:SetSize(chipW, 24)
        btn:SetPoint("TOPLEFT", content, "TOPLEFT", cx, y)
        SetBD(btn, lo.isActive and t.ctaBg or t.card, lo.isActive and t.ok or t.border)
        if lo.isActive then
            SetCT(btn._accent, t.ok)
            btn._accent:Show()
            btn._lbl:SetText(U.Truncate(lo.name, 15) .. " *")
            SetTC(btn._lbl, t.ok)
        else
            btn._lbl:SetText(U.Truncate(lo.name, 17))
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
        cx = cx + chipW + gap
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

    local heroSubs = treeData.heroSubTrees or {}
    local heroTabLabel = (#heroSubs >= 2) and "Hero Trees" or (treeData.heroName or "Hero")

    -- ── Tree tabs: Class | Spec | Hero ───────────────────────────────────
    local treeDefs = {
        { key = "class", label = "Class",                 s = spent.class, l = treeData.activeSpent.class },
        { key = "spec",  label = GetSpecNameByID(specID), s = spent.spec,  l = treeData.activeSpent.spec  },
        { key = "hero",  label = heroTabLabel,            s = spent.hero,  l = treeData.activeSpent.hero  },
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
    y = y - 28

    -- ── Dedicated Full-Width Diff Status Strip ───────────────────────────
    local function BuildDiffBar()
        local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
        f._left = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._left:SetFont(t.font, 8, "")
        f._left:SetPoint("LEFT", f, "LEFT", 10, 0)
        f._right = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._right:SetFont(t.font, 8, "OUTLINE")
        f._right:SetPoint("RIGHT", f, "RIGHT", -10, 0)
        return f
    end
    local dbar = (L and L.Acquire)
        and L:Acquire("retail_talents_sb_diff_bar", content, BuildDiffBar)
        or BuildDiffBar()
    dbar:SetSize(w, 22)
    dbar:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    SetBD(dbar, t.card, t.border, 1)
    dbar._left:SetText("Draft: " .. (self._sandbox.name or "Draft") .. "  ·  Left-click +1  ·  Right-click -1  ·  Shift-click <> choice")
    SetTC(dbar._left, t.sub)
    dbar._right:SetText(string.format("+%d added  ·  -%d removed vs active", diff.totalAdded, diff.totalRemoved))
    SetTC(dbar._right, (diff.totalAdded > 0 or diff.totalRemoved > 0) and t.plan or t.dim)
    Track(dbar)
    y = y - 28

    -- ── Shared Pooled Grid + Edge Line + <> Choice Badge Drawer ──────────
    local function DrawTreeIntoContainer(container, grid, padGrid, cellW, cellH, nodeSz, offX, yOff)
        local nodes = grid and grid.nodes or {}
        if #nodes == 0 then return end

        local posByID = {}
        for _, node in ipairs(nodes) do
            local gx = offX + (node.col - 1) * cellW + math.floor((cellW - nodeSz) * 0.5)
            local gy = -(padGrid + yOff + (node.row - 1) * cellH + math.floor((cellH - nodeSz) * 0.5))
            posByID[node.nodeID] = {
                node = node,
                gx   = gx,
                gy   = gy,
                cx   = gx + nodeSz * 0.5,
                cy   = gy - nodeSz * 0.5,
            }
        end

        -- 1. Pooled prerequisite connector lines (drawn first, under nodes)
        local drawnEdge = {}
        for _, node in ipairs(nodes) do
            local p1 = posByID[node.nodeID]
            if p1 and type(node.edges) == "table" then
                for _, targetID in ipairs(node.edges) do
                    local p2 = posByID[targetID]
                    if p2 then
                        local eKey = (node.nodeID < targetID)
                            and (tostring(node.nodeID) .. ":" .. tostring(targetID))
                            or  (tostring(targetID) .. ":" .. tostring(node.nodeID))
                        if not drawnEdge[eKey] then
                            drawnEdge[eKey] = true
                            local function BuildEdge()
                                local ef = CreateFrame("Frame", nil, container)
                                if ef.CreateLine then
                                    local ln = ef:CreateLine(nil, "BORDER")
                                    if ln.SetThickness then ln:SetThickness(2) end
                                    ef._line = ln
                                end
                                return ef
                            end
                            local ef = (L and L.Acquire)
                                and L:Acquire("retail_talents_edge_line", container, BuildEdge)
                                or BuildEdge()
                            ef:ClearAllPoints()
                            ef:SetAllPoints(container)
                            if ef.SetFrameLevel and container.GetFrameLevel then
                                ef:SetFrameLevel((container:GetFrameLevel() or 1) + 1)
                            end
                            if ef._line then
                                local r1 = (self._sandbox.ranks and self._sandbox.ranks[node.nodeID]) or 0
                                local r2 = (self._sandbox.ranks and self._sandbox.ranks[targetID]) or 0
                                local l1 = node.activeRank or 0
                                local l2 = p2.node.activeRank or 0
                                local ec = t.border
                                local ea = 0.65
                                if (r1 > l1 or r2 > l2) and r1 > 0 and r2 > 0 then
                                    ec, ea = t.plan, 0.85
                                elseif (r1 < l1 or r2 < l2) then
                                    ec, ea = t.danger, 0.65
                                elseif r1 > 0 and r2 > 0 then
                                    ec, ea = t.ok, 0.72
                                end
                                if ef._line.SetColorTexture then
                                    ef._line:SetColorTexture(ec[1], ec[2], ec[3], ea)
                                end
                                if ef._line.SetStartPoint then
                                    ef._line:SetStartPoint("TOPLEFT", container, p1.cx, p1.cy)
                                end
                                if ef._line.SetEndPoint then
                                    ef._line:SetEndPoint("TOPLEFT", container, p2.cx, p2.cy)
                                end
                                ef._line:Show()
                            end
                            Track(ef)
                        end
                    end
                end
            end
        end

        -- 2. Pooled node buttons on top of edge lines
        for _, node in ipairs(nodes) do
            local p = posByID[node.nodeID]
            local function BuildNodeBtn()
                local b = CreateFrame("Button", nil, container, "BackdropTemplate")
                b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                b._ico = b:CreateTexture(nil, "ARTWORK")
                b._ico:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
                b._ico:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
                b._ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                b._rank = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                b._rank:SetFont(t.font, 8, "OUTLINE")
                b._rank:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
                b._choice = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                b._choice:SetFont(t.font, 7, "OUTLINE")
                b._choice:SetText("<>")
                b._choice:SetPoint("TOPRIGHT", b, "TOPRIGHT", 1, 2)
                return b
            end
            local nb = (L and L.Acquire)
                and L:Acquire("retail_talents_node_btn", container, BuildNodeBtn)
                or BuildNodeBtn()
            nb:SetSize(nodeSz, nodeSz)
            nb:ClearAllPoints()
            nb:SetPoint("TOPLEFT", container, "TOPLEFT", p.gx, p.gy)
            if nb.SetFrameLevel and container.GetFrameLevel then
                nb:SetFrameLevel((container:GetFrameLevel() or 1) + 3)
            end

            local liveR = node.activeRank or 0
            local planR = (self._sandbox.ranks and self._sandbox.ranks[node.nodeID]) or 0
            local cIdx = (self._sandbox.choices and self._sandbox.choices[node.nodeID]) or node.activeChoiceIdx or 1
            local entry = (node.entries and node.entries[cIdx]) or node

            nb._ico:SetTexture(entry.icon or node.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            local borderCol, rankCol = t.border, t.dim
            if planR > liveR then
                borderCol, rankCol = t.plan, t.plan
                nb._ico:SetVertexColor(1, 1, 1, 1)
            elseif planR < liveR then
                borderCol, rankCol = t.danger, t.danger
                nb._ico:SetVertexColor(0.85, 0.45, 0.45, 0.75)
            elseif planR > 0 then
                borderCol, rankCol = t.ok, t.ok
                nb._ico:SetVertexColor(1, 1, 1, 1)
            else
                nb._ico:SetVertexColor(0.45, 0.45, 0.48, 0.65)
            end
            SetBD(nb, t.card, borderCol, 1)
            nb._rank:SetText(planR .. "/" .. (node.maxRanks or 1))
            SetTC(nb._rank, rankCol)
            if node.isChoice then
                SetTC(nb._choice, t.gold)
                nb._choice:Show()
            else
                nb._choice:Hide()
            end

            local capNode, capEntry = node, entry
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
                    and "Left +1 · Right -1 · Shift: switch choice (<>)"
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

    -- ── Side-by-Side Hero Sub-Trees vs Single Well ───────────────────────
    if self.sandboxTree == "hero" and #heroSubs >= 2 then
        local hGap = 8
        local panelW = math.floor((w - hGap) / 2)
        local maxRows = 1
        for i = 1, 2 do
            local r = heroSubs[i].grid and heroSubs[i].grid.rows or 1
            if r > maxRows then maxRows = r end
        end
        local padGrid = 12
        local hdrH = 26
        local cellH = 38
        local panelH = hdrH + maxRows * cellH + padGrid * 2

        for i = 1, 2 do
            local sub = heroSubs[i]
            local subSpent = (PM.SandboxHeroSpent and PM.SandboxHeroSpent(self._sandbox, sub)) or sub.activeSpent or 0
            local subActive = (subSpent > 0)
            local function BuildHeroPanel()
                local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
                f._stripe = f:CreateTexture(nil, "OVERLAY")
                f._stripe:SetWidth(3)
                f._stripe:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
                f._stripe:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
                f._title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f._title:SetFont(t.font, 10, "OUTLINE")
                f._title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
                f._pts = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f._pts:SetFont(t.font, 9, "OUTLINE")
                f._pts:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -10)
                return f
            end
            local panel = (L and L.Acquire)
                and L:Acquire("retail_talents_hero_panel", content, BuildHeroPanel)
                or BuildHeroPanel()
            panel:SetSize(panelW, panelH)
            panel:SetPoint("TOPLEFT", content, "TOPLEFT", padL + (i - 1) * (panelW + hGap), y)
            SetBD(panel, t.card, subActive and t.plan or t.border, 1)
            SetCT(panel._stripe, subActive and t.plan or t.border)
            panel._title:SetText((sub.name or "Hero"):upper())
            SetTC(panel._title, subActive and t.text or t.sub)
            panel._pts:SetText(subActive and ("ACTIVE · " .. subSpent) or (subSpent .. " pts"))
            SetTC(panel._pts, subActive and t.plan or t.dim)
            Track(panel)

            local cols = math.max(sub.grid and sub.grid.cols or 1, 1)
            local cellW = math.min(48, math.max(32, math.floor((panelW - padGrid * 2) / cols)))
            local nodeSz = math.min(30, cellW - 8)
            local offX = math.max(padGrid, math.floor((panelW - cols * cellW) * 0.5))
            DrawTreeIntoContainer(panel, sub.grid, padGrid, cellW, cellH, nodeSz, offX, hdrH)
        end
        y = y - panelH - 10
    else
        local grid = (self.sandboxTree == "hero" and heroSubs[1] and heroSubs[1].grid)
            or treeData.trees[self.sandboxTree] or treeData.trees.spec
        local cols = math.max(grid.cols or 1, 1)
        local rows = math.max(grid.rows or 1, 1)
        local padGrid = 12
        local cellW = math.min(46, math.max(30, math.floor((w - padGrid * 2) / cols)))
        local cellH = 38
        local nodeSz = math.min(28, cellW - 6)
        local wellH = (#grid.nodes == 0) and 60 or (rows * cellH + padGrid * 2)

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
            local offX = math.max(padGrid, math.floor((w - cols * cellW) * 0.5))
            DrawTreeIntoContainer(well, grid, padGrid, cellW, cellH, nodeSz, offX, 0)
        end
        y = y - wellH - 10
    end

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
    local scores, bestSpec, bestScore, secondScore, weaponNotes = {}, nil, 0, 0, {}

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
                            local stats = (U and U.ReadItemStats) and U.ReadItemStats(link) or readStats(link)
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
                if sID ~= activeSpecID and total > secondScore then secondScore = total end
            end
        end
    end

    local activeScore = scores[activeSpecID] or 0
    if activeScore > 0 then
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
            f._badge = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._badge:SetFont(t.font, 9, "OUTLINE")
            f._badge:SetPoint("RIGHT", f, "RIGHT", -12, 0)
            return f
        end

        local pctDiff = (bestSpec and bestSpec ~= activeSpecID)
            and math.floor(((bestScore - activeScore) / activeScore) * 100)
            or 0

        if bestSpec and bestSpec ~= activeSpecID and pctDiff >= 5 then
            local fcard = (L and L.Acquire) and L:Acquire("retail_talents_fit_card", content, BuildFitCard) or BuildFitCard()
            fcard:SetSize(w, 56)
            fcard:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
            SetBD(fcard, t.card, t.warn)
            fcard._hdr:SetText("GEAR-TO-SPEC FIT  ·  +" .. pctDiff .. "% for " .. GetSpecNameByID(bestSpec))
            SetTC(fcard._hdr, t.warn)
            local note = weaponNotes[bestSpec] and " (armor + accessories only; weapon type differs)" or ""
            fcard._body:SetText("Equipped stats lean toward " .. GetSpecNameByID(bestSpec) .. " (" .. pvxMode:upper() .. ")" .. note .. ".")
            fcard._body:SetWidth(math.max(w - 110, 140))
            SetTC(fcard._body, t.sub)
            fcard._badge:SetText("Alt Fit")
            SetTC(fcard._badge, t.warn)
            fcard._badge:Show()
            Track(fcard)
            y = y - 64
        else
            local leadPct = (bestSpec == activeSpecID and secondScore > 0)
                and math.floor(((activeScore - secondScore) / secondScore) * 100)
                or 0
            local fcard = (L and L.Acquire) and L:Acquire("retail_talents_fit_card", content, BuildFitCard) or BuildFitCard()
            fcard:SetSize(w, 48)
            fcard:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
            SetBD(fcard, t.card, t.ctaBorder)
            if leadPct >= 1 then
                fcard._hdr:SetText("GEAR-TO-SPEC FIT  ·  +" .. leadPct .. "% for " .. GetSpecNameByID(activeSpecID))
            else
                fcard._hdr:SetText("GEAR-TO-SPEC FIT  ·  " .. GetSpecNameByID(activeSpecID))
            end
            SetTC(fcard._hdr, t.gold)
            fcard._body:SetText("Equipped stats match your active spec for " .. pvxMode:upper() .. ".")
            fcard._body:SetWidth(math.max(w - 110, 140))
            SetTC(fcard._body, t.sub)
            fcard._badge:SetText("Good Match")
            SetTC(fcard._badge, t.ok)
            fcard._badge:Show()
            Track(fcard)
            y = y - 56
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
