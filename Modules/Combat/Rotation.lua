-- ToonAge/Modules/Combat/Rotation.lua
-- Rotation tab: spell priority list with real icons, drag-to-bar, auto-updates on talent/level change

local TA = ToonAge
local U = TA.Utils
local R = TA.Data.Rotations
local S = TA.Data.Spells

local Rotation = {}
TA:RegisterModule("Rotation", Rotation)

-- ── State ──────────────────────────────────────────────────────────────
Rotation.currentView = "solo" -- solo | aoe | st
Rotation.currentSpecID = nil
Rotation.currentLevel = nil
Rotation.currentRole = nil
Rotation.frames = {}

-- ── Environment detection ────────────────────────────────────────────────
-- Picks the view (solo/aoe/st) that matches where the player actually is,
-- not just who they're grouped with. GetInstanceInfo()'s instanceType is
-- what makes this more accurate than checking group membership alone: it
-- distinguishes "partied up doing open-world content" (still aoe — you're
-- grouped, treat it as M+-style multi-target healing) from "actually inside
-- a party instance" and, more importantly, catches a raid GROUP standing in
-- open-world content vs a raid INSTANCE. instanceType == "arena"/"pvp" has
-- no dedicated rotation data in Data/Rotations.lua, so it falls through to
-- the same group-based guess as the "none"/"scenario" case below rather than
-- referencing a view that doesn't exist.
-- pcall-guarded: GetInstanceInfo can be momentarily unavailable during a
-- loading screen, and a module erroring out of Init/OnEvent gets disabled
-- after enough repeats (see TA:UpdateModules).
function Rotation:DetectView()
    local ok, _, instanceType = pcall(GetInstanceInfo)
    if ok then
        if instanceType == "party" then
            return "aoe"
        elseif instanceType == "raid" then
            return "st"
        end
        -- "arena", "pvp", "scenario", "none" all fall through to the
        -- group-based guess below.
    end

    local groupType = U.GetGroupType()
    if groupType == "solo" then
        return "solo"
    elseif groupType == "raid" then
        return "st"
    else
        return "aoe"
    end
end

-- ── Init ───────────────────────────────────────────────────────────────
function Rotation:Init()
    local specID = U.GetPlayerSpec()
    self.currentSpecID = specID
    self.currentLevel = U.GetPlayerLevel()
    self.currentRole = UnitGroupRolesAssigned("player") or "DAMAGER"
    self.currentView = self:DetectView()

    -- Initialize the floating prediction bar
    self:InitPredictBar()

    -- Default to visible on first login (key missing = new install)
    TA.charDB.predictBar = TA.charDB.predictBar or { visible = true }
    if TA.charDB.predictBar.visible then
        self.predictBar:Show()
    end
end

-- ── Event handler ──────────────────────────────────────────────────────
function Rotation:OnEvent(event, ...)
    if
        event == "PLAYER_TALENT_UPDATE"
        or event == "ACTIVE_TALENT_GROUP_CHANGED"
        or event == "PLAYER_SPECIALIZATION_CHANGED"
        or event == "PLAYER_LEVEL_UP"
    then
        self.currentSpecID = U.GetPlayerSpec()
        self.currentLevel = U.GetPlayerLevel()
        self.currentRole = UnitGroupRolesAssigned("player") or "DAMAGER"

        if TA.UI and TA.UI.activeTab == "rotation" then
            if TA.QueueUIRefresh then
                TA:QueueUIRefresh()
            else
                if TA.Layout and TA.Layout.ReleasePane then
                    TA.Layout:ReleasePane(TA.UI.contentChild)
                    TA.Layout:ReleasePane(TA.UI.sideChild)
                end
                self:Render(TA.UI.contentChild, TA.UI.sideChild)
            end
        end
        if self.predictBar then self:UpdatePrediction() end
    end

    -- GROUP_ROSTER_UPDATE catches joining/leaving a group; ZONE_CHANGED_NEW_AREA
    -- catches walking into (or out of) an instance while group composition
    -- doesn't change — e.g. entering a dungeon with a party already formed.
    -- Both are already registered in Core/Init.lua's PERSISTENT_EVENTS and
    -- dispatched here via TA:UpdateModules, so nothing else needs wiring.
    if event == "GROUP_ROSTER_UPDATE" or event == "ZONE_CHANGED_NEW_AREA" then
        local newView = self:DetectView()
        if newView ~= self.currentView then
            self.currentView = newView
            -- Re-render immediately if the tab is open, same as the
            -- talent/level branch above — previously this branch updated
            -- currentView but never refreshed the visible tab, so the old
            -- view stayed on screen until something else forced a rebuild.
            if TA.UI and TA.UI.activeTab == "rotation" then
                if TA.QueueUIRefresh then
                    TA:QueueUIRefresh()
                else
                    if TA.Layout and TA.Layout.ReleasePane then
                        TA.Layout:ReleasePane(TA.UI.contentChild)
                        TA.Layout:ReleasePane(TA.UI.sideChild)
                    end
                    self:Render(TA.UI.contentChild, TA.UI.sideChild)
                end
            end
            if self.predictBar then self:UpdatePrediction() end
        end
    end
end

--- The view the next-3 bar should use right now. The content view comes from
--- where you are (dungeon = aoe, raid = st), but a dungeon boss is single
--- target and an open-world pull can be a big pack. In combat, the live enemy
--- count overrides it: 1 engaged enemy uses the single-target list, 3+ use AoE.
function Rotation:LiveView(CS)
    local view = self.currentView
    local s = CS and CS.state
    if not (s and s.inCombat) then return view end
    local n = s.aoeCount or 1
    if n >= 3 and view ~= "aoe" then return "aoe" end
    if n <= 1 and view == "aoe" then return "st" end
    return view
end

--- Get a priority list for prediction, falling back when the active view has none.
--- Three views in Data/Rotations.lua ship a `chain` (a fixed teaching sequence)
--- instead of `priorities`: Preservation Evoker aoe, Augmentation Evoker aoe, and
--- Survival Hunter aoe. GetNextN needs `priorities`, so on those specs the
--- next-3 bar silently went blank — and since `currentView` is set to "aoe" for
--- any 5-man group, that happened every dungeon. Fall back to the spec's solo
--- list so the bar keeps working, rather than showing nothing.
--- @return table|nil priorities, boolean usedFallback
-- Retail Rogue is the verified path (Assassination, Outlaw, Subtlety).
-- Every other spec still has legacy rows in Data/Retail/Rotations.lua; those
-- are not shown. Assisted Combat, when the client has it and the value is
-- not secret, is the source of truth for the next cast on Retail and Forever.
local VERIFIED_SPEC = { [259] = true, [260] = true, [261] = true }
local TRAY_WIDTH = { 88, 144, 200 }

function Rotation:HasVerified(specID)
    return VERIFIED_SPEC[specID] == true
end

function Rotation:AssistedNext()
    if not (TA.IsRetail or TA.IsForever) then return nil end
    local fn = C_AssistedCombat and C_AssistedCombat.GetNextCastSpell
    if type(fn) ~= "function" then return nil end
    local ok, id = pcall(fn)
    if not ok or id == nil then return nil end
    -- Secret before any comparison. A secret id is not a suggestion.
    if U.IsSecret and U.IsSecret(id) then return nil end
    if type(id) ~= "number" or id <= 0 then return nil end
    local name = U.GetSpellName(id)
    if U.IsSecret and U.IsSecret(name) then name = "" end
    return { entry = { spellID = id, name = name or "" } }
end

--- The per-version list for this spec and level. nil when that class is not
--- in the file, so the older priority rows stay. An empty band is the card.
function Rotation:ListedView(mode)
    local RL = TA.RotationLists
    if not RL or type(RL.Resolve) ~= "function" then return nil end
    local _, specName = U.GetPlayerSpec()
    if not mode then
        mode = (self.currentView == "aoe") and "aoe" or "st"
    end
    return RL.Resolve(nil, U.GetPlayerClass(), specName, self.currentLevel or U.GetPlayerLevel(), mode)
end

function Rotation:GetPredictionPriorities(specID, view)
    if not self:HasVerified(specID) then return nil, false end
    local rotData = R:Get(specID, view)
    if rotData and rotData.priorities then
        return rotData.priorities, false
    end

    local soloData = R:Get(specID, "solo")
    if soloData and soloData.priorities then
        return soloData.priorities, true
    end

    return nil, false
end

-- ── Main render ────────────────────────────────────────────────────────
function Rotation:Render(content, sidebar)
    for _, f in ipairs(self.frames) do
        if not f._laKind then
            f:Hide()
            f:SetParent(nil)
        end
    end
    self.frames = {}

    local specID = self.currentSpecID or U.GetPlayerSpec()
    local level = self.currentLevel or U.GetPlayerLevel()
    local rotData = R:Get(specID, self.currentView)
    local groupType = U.GetGroupType()

    self:RenderSidebar(sidebar, specID, level, groupType)
    self:RenderContent(content, rotData or {}, specID, level)
end

-- ── Sidebar ────────────────────────────────────────────────────────────
function Rotation:RenderSidebar(parent, specID, level, groupType)
    local y = -8

    local L = TA.Layout
    local function FS(layer)
        local f = (L and L.AcquireFontString)
            and L:AcquireFontString(parent, layer or "OVERLAY")
            or parent:CreateFontString(nil, layer or "OVERLAY", "GameFontNormal")
        if not f._laRegion then table.insert(self.frames, f) end
        return f
    end
    local function Tex(layer)
        local t = (L and L.AcquireTexture)
            and L:AcquireTexture(parent, layer or "ARTWORK")
            or parent:CreateTexture(nil, layer or "ARTWORK")
        if not t._laRegion then table.insert(self.frames, t) end
        return t
    end

    local function AddLabel(text, r, g, b, size)
        local f = FS("OVERLAY")
        f:SetFont(STANDARD_TEXT_FONT, size or 10, "OUTLINE")
        f:SetText(text)
        f:SetTextColor(r or 1, g or 0.82, b or 0, 1)
        f:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, y)
        f:SetWidth(parent:GetWidth() - 12)
        f:SetJustifyH("LEFT")
        y = y - (f:GetStringHeight() + 4)
        return f
    end

    local function AddDivider()
        local line = Tex("ARTWORK")
        line:SetHeight(1)
        line:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, y)
        line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, y)
        line:SetColorTexture(0.30, 0.30, 0.35, 0.4)
        y = y - 8
    end

    AddLabel("View", 0.62, 0.59, 0.55, 9)
    AddDivider()

    local viewLabels = self:GetViewLabels()
    local views = {
        { id = "solo", label = viewLabels.solo, dot = { 0.33, 0.60, 1.00 } },
        { id = "aoe", label = viewLabels.aoe, dot = { 1.00, 0.60, 0.10 } },
        { id = "st", label = viewLabels.st, dot = { 0.29, 1.00, 0.48 } },
    }
    for _, view in ipairs(views) do
        local btn = (L and L.Acquire)
            and L:Acquire("rot_view_btn", parent, function()
                local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
                b:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8X8",
                    edgeFile = "Interface\\Buttons\\WHITE8X8",
                    edgeSize = 1,
                })
                local dot = b:CreateTexture(nil, "ARTWORK")
                dot:SetSize(8, 8)
                dot:SetPoint("LEFT", b, "LEFT", 8, 0)
                b._dot = dot
                local lbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                lbl:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
                lbl:SetPoint("LEFT", b, "LEFT", 22, 0)
                lbl:SetPoint("RIGHT", b, "RIGHT", -4, 0)
                lbl:SetJustifyH("LEFT")
                b._lbl = lbl
                return b
            end)
            or CreateFrame("Button", nil, parent, "BackdropTemplate")
        btn:SetHeight(24)
        btn:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, y)
        btn:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, y)
        local isActive = (self.currentView == view.id)
        if isActive then
            btn:SetBackdropColor(0.10, 0.08, 0.00, 1)
            btn:SetBackdropBorderColor(1, 0.82, 0, 0.8)
        else
            btn:SetBackdropColor(0.06, 0.06, 0.06, 1)
            btn:SetBackdropBorderColor(0.55, 0.40, 0.08, 0.3)
        end
        if btn._dot then
            btn._dot:SetColorTexture(view.dot[1], view.dot[2], view.dot[3], 1)
            btn._lbl:SetText(view.label)
            btn._lbl:SetTextColor(isActive and 1 or 0.55, isActive and 0.82 or 0.44, isActive and 0 or 0.25, 1)
        end

        btn:SetScript("OnClick", function()
            self.currentView = view.id
            if TA.QueueUIRefresh then TA:QueueUIRefresh("ROT_VIEW")
            elseif TA.UI and TA.UI.SetTab then TA.UI:SetTab("rotation")
            else self:Render(TA.UI.contentChild, TA.UI.sideChild) end
        end)

        y = y - 28
        if not btn._laKind then table.insert(self.frames, btn) end
    end

    AddDivider()
    AddLabel("Character state", 0.62, 0.59, 0.55, 9)

    local _, specName = U.GetPlayerSpec()
    local statRows = {
        { "Level", tostring(level) },
        { "Spec", specName or "Unknown" },
        { "Group", groupType == "solo" and "Solo" or groupType == "party" and "Party" or "Raid" },
    }
    for _, row in ipairs(statRows) do
        local f = FS("OVERLAY")
        f:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
        f:SetText("|cFF8B7040" .. row[1] .. "|r  " .. row[2])
        f:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, y)
        f:SetWidth(parent:GetWidth() - 12)
        y = y - 16
    end

    AddDivider()
    AddLabel("Overlay", 0.62, 0.59, 0.55, 9)

    -- Prediction bar toggle (pooled)
    local predictBtn = (L and L.Acquire)
        and L:Acquire("rot_predict_btn", parent, function()
            local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
            b:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Buttons\\WHITE8X8",
                edgeSize = 1,
            })
            local lbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            lbl:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
            lbl:SetPoint("LEFT", b, "LEFT", 8, 0)
            b._lbl = lbl
            return b
        end)
        or CreateFrame("Button", nil, parent, "BackdropTemplate")
    predictBtn:SetHeight(22)
    predictBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, y)
    predictBtn:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, y)

    local isBarVisible = self.predictBar and self.predictBar:IsVisible()
    predictBtn:SetBackdropColor(
        isBarVisible and 0.08 or 0.04,
        isBarVisible and 0.12 or 0.04,
        isBarVisible and 0.06 or 0.04,
        1
    )
    predictBtn:SetBackdropBorderColor(
        isBarVisible and 0.20 or 0.35,
        isBarVisible and 0.92 or 0.28,
        isBarVisible and 0.40 or 0.06,
        0.8
    )
    if predictBtn._lbl then
        predictBtn._lbl:SetText((isBarVisible and (ToonAge.Utils.Glyph("pip", "4AFF7A") .. " ") or (ToonAge.Utils.Glyph("pip", "666666") .. " ")) .. "Next 3 Bar")
        predictBtn._lbl:SetTextColor(
            isBarVisible and 0.92 or 0.55,
            isBarVisible and 0.90 or 0.44,
            isBarVisible and 0.87 or 0.30,
            1
        )
    end

    predictBtn:SetScript("OnClick", function()
        self:TogglePredictBar()
        if TA.UI and TA.UI.activeTab == "rotation" then
            if TA.QueueUIRefresh then TA:QueueUIRefresh("ROT_PREDICT")
            elseif TA.UI.SetTab then TA.UI:SetTab("rotation")
            else self:Render(TA.UI.contentChild, TA.UI.sideChild) end
        end
    end)
    y = y - 26
    if not predictBtn._laKind then table.insert(self.frames, predictBtn) end

    parent:SetHeight(math.abs(y) + 10)
end

-- ── Spell row renderer ────────────────────────────────────────────────
-- Returns the pixel height consumed (caller advances y by this amount).
function Rotation:RenderSpellRow(parent, y, w, padL, entry, isCD, isNext)
    local h = isCD and 36 or 46
    local L = TA.Layout

    local function BuildRow()
        local r = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        r:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        r._badgeLbl = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        r._badgeLbl:SetPoint("LEFT", r, "LEFT", 6, 0)
        r._badgeLbl:SetWidth(26)
        r._badgeLbl:SetJustifyH("CENTER")

        r._ico = r:CreateTexture(nil, "ARTWORK")
        r._ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)

        r._nameLbl = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        r._nameLbl:SetJustifyH("LEFT")

        r._whyLbl = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        r._whyLbl:SetFont(STANDARD_TEXT_FONT, 9)
        r._whyLbl:SetTextColor(0.52, 0.48, 0.34, 1)
        r._whyLbl:SetJustifyH("LEFT")
        r._whyLbl:SetWordWrap(false)

        r._nextLbl = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        r._nextLbl:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
        r._nextLbl:SetPoint("RIGHT", r, "RIGHT", -8, 0)
        return r
    end

    local row = (L and L.Acquire)
        and L:Acquire("rot_spell_row", parent, BuildRow)
        or BuildRow()
    row:SetSize(w, h)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", padL, y)
    if isNext then
        row:SetBackdropColor(0.04, 0.12, 0.02, 0.98)
        row:SetBackdropBorderColor(0.20, 0.92, 0.40, 0.95)
    elseif entry.isMajorCd then
        row:SetBackdropColor(0.12, 0.06, 0.00, 0.95)
        row:SetBackdropBorderColor(1.00, 0.55, 0.00, 0.65)
    elseif isCD then
        row:SetBackdropColor(0.08, 0.04, 0.00, 0.95)
        row:SetBackdropBorderColor(0.70, 0.50, 0.08, 0.50)
    else
        row:SetBackdropColor(0.03, 0.03, 0.03, 0.95)
        row:SetBackdropBorderColor(0.35, 0.28, 0.06, 0.40)
    end
    if not row._laKind then table.insert(self.frames, row) end

    local badgeW = 26
    local badgeLbl = row._badgeLbl
    badgeLbl:SetFont(STANDARD_TEXT_FONT, entry.priority and 13 or 8, "OUTLINE")
    badgeLbl:SetText(entry.priority and tostring(entry.priority) or (entry.isMajorCd and "MJCD" or "CD"))
    badgeLbl:SetTextColor(1, entry.priority and 0.82 or 0.55, 0, 1)

    local iconSize = h - 10
    local iconLeft = badgeW + 10
    if entry.spellID then
        local tex = U.GetSpellTexture(entry.spellID)
        row._ico:ClearAllPoints()
        row._ico:SetSize(iconSize, iconSize)
        row._ico:SetPoint("LEFT", row, "LEFT", iconLeft, 0)
        row._ico:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
        row._ico:Show()
    else
        row._ico:Hide()
    end
    local textLeft = iconLeft + iconSize + 6

    local nameLbl = row._nameLbl
    nameLbl:SetFont(STANDARD_TEXT_FONT, isCD and 10 or 11, "OUTLINE")
    local shown = entry.name or "Unknown"
    if entry.approximate then shown = shown .. " (approximate)" end
    nameLbl:SetText(shown)
    nameLbl:SetTextColor(isCD and 0.90 or 1, isCD and 0.72 or 0.82, isCD and 0.42 or 0, 1)
    nameLbl:ClearAllPoints()
    nameLbl:SetPoint("TOPLEFT", row, "TOPLEFT", textLeft, -5)
    nameLbl:SetWidth(w - textLeft - 8)

    if entry.why then
        row._whyLbl:SetText(entry.why)
        row._whyLbl:ClearAllPoints()
        row._whyLbl:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", textLeft, 5)
        row._whyLbl:SetWidth(w - textLeft - 8)
        row._whyLbl:Show()
    else
        row._whyLbl:SetText("")
        row._whyLbl:Hide()
    end

    if isNext then
        row._nextLbl:SetText(("|cFF4AFF7ANEXT " .. ToonAge.Utils.Glyph("arrow", "4AFF7A") .. "|r"))
        row._nextLbl:Show()
    else
        row._nextLbl:SetText("")
        row._nextLbl:Hide()
    end

    return h + 4
end

-- ── Content renderer ──────────────────────────────────────────────────
function Rotation:RenderContent(content, rotData, specID, level)
    local y = -10
    local padL = 14
    local w = content:GetWidth() - 28
    local L = TA.Layout

    local function FS(layer)
        local f = (L and L.AcquireFontString)
            and L:AcquireFontString(content, layer or "OVERLAY")
            or content:CreateFontString(nil, layer or "OVERLAY", "GameFontNormal")
        if not f._laRegion then table.insert(self.frames, f) end
        return f
    end
    local function Tex(layer)
        local t = (L and L.AcquireTexture)
            and L:AcquireTexture(content, layer or "ARTWORK")
            or content:CreateTexture(nil, layer or "ARTWORK")
        if not t._laRegion then table.insert(self.frames, t) end
        return t
    end

    local function AddDivider(label)
        if label then
            local f = FS("OVERLAY")
            f:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
            f:SetText(label)
            f:SetTextColor(0.62, 0.59, 0.55, 1)
            f:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
            y = y - 14
        end
        local line = Tex("ARTWORK")
        line:SetHeight(1)
        line:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        line:SetPoint("TOPRIGHT", content, "TOPRIGHT", -padL, y)
        line:SetColorTexture(0.30, 0.30, 0.35, 0.35)
        y = y - 8
    end

    local listed = self:ListedView()
    if listed and (listed.empty or not listed.spells or #listed.spells == 0) then
        local f = FS("OVERLAY")
        f:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
        f:SetText("No suggestions for this spec")
        f:SetTextColor(0.85, 0.86, 0.88, 1)
        f:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        f:SetWidth(w)
        content:SetHeight(80)
        return
    end
    if listed and listed.spells then
        for i, spell in ipairs(listed.spells) do
            y = y - self:RenderSpellRow(content, y, w, padL, {
                name = spell.name,
                spellID = spell.spellID,
                priority = i,
                approximate = spell.approximate,
            }, false, false)
        end
        content:SetHeight(math.abs(y) + 20)
        return
    end

    if specID and not self:HasVerified(specID) then
        if not (rotData and rotData.priorities and #rotData.priorities > 0) then
            local f = FS("OVERLAY")
            f:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
            f:SetText("No suggestions for this spec")
            f:SetTextColor(0.85, 0.86, 0.88, 1)
            f:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
            f:SetWidth(w)
            content:SetHeight(80)
            return
        end
        local function BuildBanner()
            local b = CreateFrame("Frame", nil, content, "BackdropTemplate")
            b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
            b:SetBackdropColor(0.10, 0.08, 0.02, 0.92)
            b:SetBackdropBorderColor(0.85, 0.65, 0.18, 0.55)
            local bTxt = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            bTxt:SetFont(STANDARD_TEXT_FONT, 9, "")
            bTxt:SetText("|cFFFFD100Reference guide (unverified):|r In-combat next-cast uses Blizzard's Assisted Combat. Priority list below is reference data.")
            bTxt:SetTextColor(0.86, 0.84, 0.76, 1)
            bTxt:SetPoint("LEFT", b, "LEFT", 10, 0)
            bTxt:SetPoint("RIGHT", b, "RIGHT", -10, 0)
            bTxt:SetJustifyH("LEFT")
            bTxt:SetWordWrap(true)
            b._txt = bTxt
            return b
        end
        local banner = (L and L.Acquire)
            and L:Acquire("rot_unverified_banner", content, BuildBanner)
            or BuildBanner()
        banner:SetSize(w, 34)
        banner:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        if not banner._laKind then table.insert(self.frames, banner) end
        y = y - 42
    end

    -- Guard: empty data
    if not rotData or not rotData.priorities then
        local f = FS("OVERLAY")
        f:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
        f:SetText("No suggestions for this spec")
        f:SetTextColor(0.55, 0.50, 0.36, 1)
        f:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        f:SetWidth(w)
        f:SetWordWrap(true)
        content:SetHeight(120)
        return
    end

    -- Overview tip
    if rotData.tip and rotData.tip ~= "" then
        AddDivider("OVERVIEW")
        local tipF = FS("OVERLAY")
        tipF:SetFont(STANDARD_TEXT_FONT, 10)
        tipF:SetText(rotData.tip)
        tipF:SetTextColor(0.72, 0.68, 0.52, 1)
        tipF:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        tipF:SetWidth(w)
        tipF:SetJustifyH("LEFT")
        tipF:SetWordWrap(true)
        y = y - tipF:GetStringHeight() - 12
    end

    -- Split priorities into normal vs cooldown vs defensive sections
    local normal, cds, defensives = {}, {}, {}
    for _, entry in ipairs(rotData.priorities) do
        if entry.isCd or entry.isMajorCd or not entry.priority then
            -- Sub-categorize: defensives vs offensive cooldowns
            local isDefensive = false
            if entry.tags then
                for _, tag in ipairs(entry.tags) do
                    if tag == "defensive" or tag == "utility" then
                        isDefensive = true
                        break
                    end
                end
            end
            if isDefensive then
                table.insert(defensives, entry)
            else
                table.insert(cds, entry)
            end
        else
            table.insert(normal, entry)
        end
    end

    if #normal > 0 then
        AddDivider("PRIORITY LIST  (1 = cast first)")

        -- Query CombatState for the "press next" ability highlight
        local CS = TA:GetModule("CombatState")
        local nextIdx, nextEntry = nil, nil
        if CS and CS.GetNextAbility and CS.state.inCombat then
            nextIdx, nextEntry = CS:GetNextAbility(normal, level)
        end

        for idx, entry in ipairs(normal) do
            local isNext = (nextEntry and entry.spellID == nextEntry.spellID)
            y = y - self:RenderSpellRow(content, y, w, padL, entry, false, isNext)
        end
        y = y - 6
    end

    -- ── Cooldowns accordion ───────────────────────────────────────────
    local M = TA.Modern
    if #cds > 0 then
        if M and M.CreateCollapsibleSection then
            local cdSection = M:CreateCollapsibleSection(content, {
                title = "Cooldowns (" .. #cds .. ")",
                width = w,
                startOpen = true,
                contentHeight = (#cds * 40) + 8,
            })
            cdSection.frame:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
            if not cdSection.frame._laKind then table.insert(self.frames, cdSection.frame) end

            local cdY = -4
            for _, entry in ipairs(cds) do
                local h = self:RenderSpellRow(cdSection.content, cdY, w - 4, 2, entry, true)
                cdY = cdY - h
            end
            cdSection:SetContentHeight(math.abs(cdY) + 4)
            y = y - (cdSection.frame:GetHeight() + 8)
        else
            -- Fallback without Modern layer
            AddDivider("COOLDOWNS")
            for _, entry in ipairs(cds) do
                y = y - self:RenderSpellRow(content, y, w, padL, entry, true)
            end
            y = y - 6
        end
    end

    -- ── Utility / Defensives accordion ────────────────────────────────
    if #defensives > 0 then
        if M and M.CreateCollapsibleSection then
            local defSection = M:CreateCollapsibleSection(content, {
                title = "Utility / Defensives (" .. #defensives .. ")",
                width = w,
                startOpen = false, -- collapsed by default to save space
                contentHeight = (#defensives * 40) + 8,
            })
            defSection.frame:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
            if not defSection.frame._laKind then table.insert(self.frames, defSection.frame) end

            local defY = -4
            for _, entry in ipairs(defensives) do
                local h = self:RenderSpellRow(defSection.content, defY, w - 4, 2, entry, true)
                defY = defY - h
            end
            defSection:SetContentHeight(math.abs(defY) + 4)
            y = y - (defSection.frame:GetHeight() + 8)
        else
            AddDivider("UTILITY / DEFENSIVES")
            for _, entry in ipairs(defensives) do
                y = y - self:RenderSpellRow(content, y, w, padL, entry, true)
            end
            y = y - 6
        end
    end

    if #rotData.priorities == 0 then
        local f = FS("OVERLAY")
        f:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
        f:SetText("Rotation priorities for this spec are being filled in.")
        f:SetTextColor(0.55, 0.50, 0.36, 1)
        f:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        f:SetWidth(w)
        y = y - 20
    end

    -- ── Simulated Lookahead (Next 3) ──────────────────────────────────
    -- Rendered below the priority list — shows which 3 abilities would be
    -- pressed next based on current combat state evaluation.
    if rotData and rotData.priorities and #rotData.priorities > 0 then
        y = y - 8
        y = self:RenderPredictionInline(content, y, w, padL, rotData, level)
    end

    content:SetHeight(math.abs(y) + 20)
end

-- ══════════════════════════════════════════════════════════════════════════════
-- ── "Next 3" Prediction Bar ─────────────────────────────────────────────────
-- A horizontal bar showing the predicted next 3 abilities based on current
-- CombatState (resources, cooldowns, buffs). Renders both inline in the tab
-- and as a standalone floating bar during combat.
-- ══════════════════════════════════════════════════════════════════════════════

local PREDICTION_COUNT = 3
local ICON_SIZE = 40
local ICON_GAP = 6
local PREDICT_UPDATE_HZ = 0.15 -- refresh rate for prediction bar (slightly slower than CombatState)
-- gold_accent #E8B35A. Slot borders and filled combo points share it.
local SLOT_GOLD = { 232 / 255, 179 / 255, 90 / 255 }
local BODY_TEXT = { 0.92, 0.90, 0.87 }
-- Names are wider than the icon and centred, so each side can use the gap.
local LABEL_W = 56
local LABEL_H = 20
local NAME_GAP = 1
-- 8 px rings, 3 px apart, 5 px above the bottom edge, 4 px under the names.
local PIP_SIZE = 8
local PIP_GAP = 3
-- Shared by slot 1 and the rings. A 56 px label centred on the 40 px icon
-- then starts at x 2, inside the border.
local RING_X = 10
local RING_Y = 5
local RING_LABEL_GAP = 4
-- The previous bar was ICON_SIZE + 46. The extra 13 px, with the icons
-- lifted 4 px, leaves 4 px under the names, then the rings, then 5 px of
-- border. Width still changes only out of combat.
local BAR_HEIGHT = ICON_SIZE + 46 + 13
local TOP_INSET = BAR_HEIGHT - (RING_Y + PIP_SIZE + RING_LABEL_GAP + LABEL_H + NAME_GAP + ICON_SIZE)

-- ── Role-aware view labels ─────────────────────────────────────────────────────
-- Returns context-appropriate names for the 3 prediction bar views based on
-- the player's current spec role: DPS gets Solo/AoE/ST, Healers get DPS/Heal/AoE Heal,
-- Tanks get DPS/Tank/AoE Tank.

function Rotation:GetViewLabels()
    local SW = TA.Data.StatWeights
    local specID = self.currentSpecID or U.GetPlayerSpec()
    local data = specID and SW and SW[specID]
    local role = data and data.role or "DAMAGER"

    if role == "HEALER" then
        return {
            solo = "DPS",
            aoe = "Heal (M+)",
            st = "Heal (Raid)",
        }
    elseif role == "TANK" then
        return {
            solo = "DPS",
            aoe = "Tank (M+)",
            st = "Tank (Boss)",
        }
    else
        return {
            solo = "Solo",
            aoe = "AoE (M+)",
            st = "ST (Raid)",
        }
    end
end

-- ── Floating Prediction Bar (combat overlay) ──────────────────────────────────

Rotation.predictBar = nil
Rotation.predictIcons = {}
Rotation._predictThrottle = 0

function Rotation:InitPredictBar()
    if self.predictBar then
        return
    end

    local bar = CreateFrame("Button", "TARotationPredictBar", UIParent, "BackdropTemplate")
    -- Three tray widths, padding included: 88, 144, 200. The live bar starts
    -- at the three-spell size and shrinks to the filled slots out of combat.
    bar:SetSize(TRAY_WIDTH[3], BAR_HEIGHT)
    bar:SetFrameStrata("HIGH")
    bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 180)
    bar:SetMovable(true)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetClampedToScreen(true)
    bar:SetScript("OnDragStart", bar.StartMoving)
    bar:SetScript("OnDragStop", function(f)
        f:StopMovingOrSizing()
        if TA.charDB then
            TA.charDB.predictBar = TA.charDB.predictBar or {}
            TA.charDB.predictBar.x = f:GetLeft()
            TA.charDB.predictBar.y = f:GetTop()
        end
    end)

    bar:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    bar:SetBackdropColor(0.02, 0.02, 0.02, 0.85)
    bar:SetBackdropBorderColor(0.55, 0.40, 0.08, 0.70)

    -- Scroll-wheel resize (0.5x – 2.5x)
    bar:EnableMouseWheel(true)
    bar:SetScript("OnMouseWheel", function(f, delta)
        local s = math.max(0.5, math.min(f:GetScale() + delta * 0.1, 2.5))
        f:SetScale(s)
        if TA.charDB then
            TA.charDB.predictBar = TA.charDB.predictBar or {}
            TA.charDB.predictBar.scale = s
        end
    end)

    -- Right-click context: cycle view + lock toggle
    bar:EnableMouse(true)
    bar:RegisterForClicks("RightButtonUp")
    bar:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            -- Cycle view: solo → aoe → st → solo
            if self.currentView == "solo" then
                self.currentView = "aoe"
            elseif self.currentView == "aoe" then
                self.currentView = "st"
            else
                self.currentView = "solo"
            end
            local labels = self:GetViewLabels()
            TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[TA Rotation]|r View: " .. (labels[self.currentView] or self.currentView))
            self:UpdatePrediction()
        end
    end)

    bar:SetScript("OnEnter", function(f)
        GameTooltip:SetOwner(f, "ANCHOR_TOP")
        GameTooltip:SetText("Next 3 Abilities", 1, 0.82, 0)
        local labels = self:GetViewLabels()
        GameTooltip:AddLine("View: " .. (labels[self.currentView] or self.currentView), 1, 1, 1)
        GameTooltip:AddLine(" ", 1, 1, 1)
        local hint = labels.solo .. " / " .. labels.aoe .. " / " .. labels.st
        GameTooltip:AddLine("Right-click: Cycle (" .. hint .. ")", 0.7, 0.7, 0.7)
        GameTooltip:AddLine("Scroll: Resize", 0.7, 0.7, 0.7)
        GameTooltip:AddLine("Drag: Move", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- Restore saved scale
    local savedBar = TA.charDB and TA.charDB.predictBar
    if savedBar and savedBar.scale then
        bar:SetScale(savedBar.scale)
    end

    -- Header label
    local header = bar:CreateFontString(nil, "OVERLAY")
    header:SetFont(STANDARD_TEXT_FONT, 8, "OUTLINE")
    header:SetText("|cFF8B7040NEXT|r")
    header:SetPoint("TOPLEFT", bar, "TOPLEFT", 4, -2)

    -- Create icon frames
    local icons = {}
    for i = 1, PREDICTION_COUNT do
        local frame = CreateFrame("Frame", nil, bar, "BackdropTemplate")
        frame:SetSize(ICON_SIZE, ICON_SIZE)
        frame:SetPoint("TOPLEFT", bar, "TOPLEFT",
            RING_X + (i - 1) * (ICON_SIZE + ICON_GAP), -TOP_INSET)
        frame:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
        })

        local tex = frame:CreateTexture(nil, "ARTWORK")
        tex:SetSize(ICON_SIZE - 4, ICON_SIZE - 4)
        tex:SetPoint("CENTER")
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        frame.icon = tex

        local numLabel = frame:CreateFontString(nil, "OVERLAY")
        numLabel:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
        numLabel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
        numLabel:SetTextColor(1, 0.82, 0, 0.9)
        numLabel:SetText(tostring(i))
        frame.numLabel = numLabel

        local nameLabel = frame:CreateFontString(nil, "OVERLAY")
        nameLabel:SetFont(STANDARD_TEXT_FONT, 8, "OUTLINE")
        nameLabel:SetPoint("TOP", frame, "BOTTOM", 0, -NAME_GAP)
        nameLabel:SetWidth(LABEL_W)
        nameLabel:SetHeight(LABEL_H)
        nameLabel:SetJustifyH("CENTER")
        nameLabel:SetJustifyV("TOP")
        nameLabel:SetWordWrap(true)
        nameLabel:SetTextColor(BODY_TEXT[1], BODY_TEXT[2], BODY_TEXT[3])
        -- Two lines. A word that does not fit stays whole; '...' is only on
        -- the second line, which is the last line SetMaxLines allows.
        if nameLabel.SetMaxLines then nameLabel:SetMaxLines(2) end
        if nameLabel.SetNonSpaceWrap then nameLabel:SetNonSpaceWrap(false) end
        frame.nameLabel = nameLabel

        if i == 1 then
            -- Soft gold glow behind slot 1. UpdatePips shows it only when
            -- combo points are full, so the resting 0.85 border stays plain.
            local glowTex = frame:CreateTexture(nil, "OVERLAY")
            glowTex:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
            glowTex:SetBlendMode("ADD")
            glowTex:SetPoint("CENTER")
            glowTex:SetSize(ICON_SIZE + 18, ICON_SIZE + 18)
            glowTex:SetVertexColor(SLOT_GOLD[1], SLOT_GOLD[2], SLOT_GOLD[3], 0.45)
            glowTex:Hide()
            frame.glow = glowTex
        end

        icons[i] = frame
    end
    self.predictIcons = icons

    -- Combo pips under the next-spell icon. Up to 7 (Deeper Stratagem /
    -- Supercharger). Filled pips stay gold. Charged pips use the charged
    -- texture and do not pulse. A secret power read hides the row.
    local pips = {}
    local pipRow = CreateFrame("Frame", nil, bar)
    pipRow:SetSize(7 * PIP_SIZE + 6 * PIP_GAP, PIP_SIZE)
    -- Same left edge as slot 1, sitting inside the gold border.
    pipRow:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", RING_X, RING_Y)
    for i = 1, 7 do
        local tex = pipRow:CreateTexture(nil, "ARTWORK")
        tex:SetSize(PIP_SIZE, PIP_SIZE)
        tex:SetPoint("BOTTOMLEFT", pipRow, "BOTTOMLEFT", (i - 1) * (PIP_SIZE + PIP_GAP), 0)
        tex:Hide()
        pips[i] = tex
    end
    self.pipRow = pipRow
    self.pips = pips
    pipRow:Hide()

    local function RegUnit(ev)
        if bar.RegisterUnitEvent then pcall(bar.RegisterUnitEvent, bar, ev, "player") end
    end
    RegUnit("UNIT_POWER_FREQUENT")
    RegUnit("UNIT_POWER_POINT_CHARGE")
    -- The bar's OnUpdate does not run while it is hidden, so combat start and
    -- end are events. They still arrive on a hidden frame.
    bar:RegisterEvent("PLAYER_REGEN_DISABLED")
    bar:RegisterEvent("PLAYER_REGEN_ENABLED")
    bar:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
            self:UpdatePrediction()
        else
            self:UpdatePips()
        end
    end)

    -- Healer triage line: who needs healing most, above the icons.
    local triage = bar:CreateFontString(nil, "OVERLAY")
    triage:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    triage:SetPoint("BOTTOM", bar, "TOP", 0, 2)
    triage:Hide()
    self.triageLabel = triage

    -- OnUpdate ticker for live prediction refresh
    bar:SetScript("OnUpdate", function(_, elapsed)
        self._predictThrottle = self._predictThrottle + elapsed
        if self._predictThrottle < PREDICT_UPDATE_HZ then
            return
        end
        self._predictThrottle = 0
        self:UpdatePrediction()
    end)

    -- Restore position
    local saved = TA.charDB and TA.charDB.predictBar
    if saved and saved.x and saved.y then
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", saved.x, saved.y)
    end

    bar:Hide() -- shown when this spec has at least one pick; hidden only when it has none
    self.predictBar = bar
end

--- Slot chrome for one filled icon. Borders stay gold. The name is the
--- body colour and wraps; the string itself is not cut down.
function Rotation:PaintPredictSlot(iconFrame, name, spellID, suggested)
    if not iconFrame then return end
    local tex = spellID and U.GetSpellTexture and U.GetSpellTexture(spellID)
    iconFrame.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
    iconFrame.nameLabel:SetText(name or "")
    iconFrame.nameLabel:SetTextColor(BODY_TEXT[1], BODY_TEXT[2], BODY_TEXT[3])
    iconFrame:SetBackdropColor(0.06, 0.04, 0.00, 0.98)
    local a = suggested and 1 or 0.85
    iconFrame:SetBackdropBorderColor(SLOT_GOLD[1], SLOT_GOLD[2], SLOT_GOLD[3], a)
    iconFrame:Show()
end

--- Width follows the filled slots, and only while the player is out of
--- combat. No picks fade the bar in combat and hide it once combat ends.
function Rotation:FitPredictBar(filled, inCombat)
    local bar = self.predictBar
    if not bar then return end
    filled = tonumber(filled) or 0
    if filled < 1 then
        if inCombat then
            -- Stay shown so the fade can lift when a pick appears. Hide waits
            -- until combat ends; a hidden frame would not see that either.
            local saved = TA.charDB and TA.charDB.predictBar
            if (not saved or saved.visible ~= false) and not bar:IsShown() then
                bar:Show()
            end
            bar:SetAlpha(0)
        else
            bar:SetAlpha(1)
            bar:Hide()
        end
        return
    end
    bar:SetAlpha(1)
    local saved = TA.charDB and TA.charDB.predictBar
    if (not saved or saved.visible ~= false) and not bar:IsShown() then
        bar:Show()
    end
    if inCombat or (InCombatLockdown and InCombatLockdown()) then return end
    local w = TRAY_WIDTH[filled] or TRAY_WIDTH[#TRAY_WIDTH]
    bar:SetSize(w, BAR_HEIGHT)
end

function Rotation:UpdatePrediction()
    local CS = TA:GetModule("CombatState")
    if not CS then
        return
    end

    -- Auto-show the bar when entering combat (if user has it enabled)
    local inCombat = CS.state and CS.state.inCombat
    if inCombat and not self._wasInCombat then
        local saved = TA.charDB and TA.charDB.predictBar
        if saved and saved.visible and self.predictBar and not self.predictBar:IsVisible() then
            self.predictBar:Show()
        end
    end
    self._wasInCombat = inCombat or false

    local specID = self.currentSpecID or U.GetPlayerSpec()
    local level = self.currentLevel or U.GetPlayerLevel()

    -- The version's list sets the bar. In combat the first slot is Assisted
    -- Combat when that value is not secret. Out of combat the list is the
    -- whole bar. No list for this class keeps the older priority rows.
    local listed = self:ListedView(self:LiveView(CS) == "aoe" and "aoe" or "st")
    if listed then
        local assisted
        if inCombat and (TA.IsRetail or TA.IsForever) then
            assisted = self:AssistedNext()
        end
        local plan = TA.RotationLists.BarPlan(listed.spells, assisted and assisted.entry,
            inCombat and (TA.IsRetail or TA.IsForever))
        local filled = 0
        for i = 1, PREDICTION_COUNT do
            local iconFrame = self.predictIcons[i]
            local spell = plan[i]
            if spell then
                filled = filled + 1
                self:PaintPredictSlot(iconFrame, spell.name, spell.spellID, spell.suggested)
            else
                iconFrame:Hide()
            end
        end
        self:FitPredictBar(filled, inCombat)
        self:UpdatePips()
        return
    end

    local priorities = self:GetPredictionPriorities(specID, self:LiveView(CS))

    local assisted = self:AssistedNext()
    if not priorities and not assisted then
        for i = 1, PREDICTION_COUNT do
            self.predictIcons[i]:Hide()
        end
        self:FitPredictBar(0, inCombat)
        self:UpdatePips()
        return
    end

    local next3 = {}
    if priorities then
        next3 = CS:GetNextN(priorities, level, PREDICTION_COUNT) or {}
    end
    if assisted then
        local shifted = { assisted }
        for i = 1, PREDICTION_COUNT - 1 do
            local row = next3[i]
            if row and row.entry and row.entry.spellID ~= assisted.entry.spellID then
                shifted[#shifted + 1] = row
            end
        end
        next3 = shifted
    end

    -- Healer triage target (from CombatState's group snapshot).
    if self.triageLabel then
        local g = CS.state and CS.state.group
        local isHealer = (U.GetPlayerRole and U.GetPlayerRole() == "HEALER")
        local t = isHealer and g and g.triage
        if t and IsInGroup and IsInGroup() then
            local pct = math.floor(t.pct + 0.5)
            local col = (pct < 40 and "|cFFFF4444") or (pct < 70 and "|cFFFF9A1A") or "|cFF4AFF7A"
            local tName = (t.name and not (U.IsSecret and U.IsSecret(t.name))) and tostring(t.name) or (t.unit or "Ally")
            self.triageLabel:SetText(string.format("Heal: %s%s|r %s%d%%|r%s", col, tName, col, pct,
                t.role == "TANK" and " |cFF888780(tank)|r" or ""))
            self.triageLabel:Show()
        else
            self.triageLabel:Hide()
        end
    end

    local filled = 0
    for i = 1, PREDICTION_COUNT do
        local iconFrame = self.predictIcons[i]
        local prediction = next3[i]

        if prediction then
            local entry = prediction.entry
            filled = filled + 1
            self:PaintPredictSlot(iconFrame, entry.name, entry.spellID, i == 1 and assisted)
        else
            iconFrame:Hide()
        end
    end
    self:FitPredictBar(filled, inCombat)
    self:UpdatePips()
end

function Rotation:UpdatePips()
    local row = self.pipRow
    if not row then return end
    local slot = self.predictIcons and self.predictIcons[1]
    local function HideFullCue()
        if slot and slot.glow then slot.glow:Hide() end
    end
    -- Combo-point max comes from the client. A missing enum, a nil read, or a
    -- secret value leaves the slot border alone.
    local comboType = Enum and Enum.PowerType and Enum.PowerType.ComboPoints
    if not comboType or type(UnitPower) ~= "function" or type(UnitPowerMax) ~= "function" then
        row:Hide()
        HideFullCue()
        return
    end
    local cur = UnitPower("player", Enum.PowerType.ComboPoints)
    local max = UnitPowerMax("player", Enum.PowerType.ComboPoints)
    local chargedList = GetUnitChargedPowerPoints and GetUnitChargedPowerPoints("player")
    local secret = (U.IsSecret and (U.IsSecret(cur) or U.IsSecret(max) or U.IsSecret(chargedList)))
    if secret or cur == nil or max == nil then
        row:Hide()
        HideFullCue()
        return
    end
    cur, max = tonumber(cur), tonumber(max)
    if not cur or not max or max <= 0 then
        row:Hide()
        HideFullCue()
        return
    end
    local charged = {}
    if type(chargedList) == "table" then
        for _, idx in ipairs(chargedList) do
            if U.IsSecret and U.IsSecret(idx) then
                row:Hide()
                HideFullCue()
                return
            end
            charged[tonumber(idx) or -1] = true
        end
    end
    local n = math.min(max, 7)
    local base = U.TEX_PIP or "Interface\\AddOns\\ToonAge\\Media\\icons\\util_pip_8.tga"
    local ring = U.TEX_PIP_RING or "Interface\\AddOns\\ToonAge\\Media\\icons\\util_pip_8_ring.tga"
    local glow = U.TEX_PIP_CHARGED or "Interface\\AddOns\\ToonAge\\Media\\icons\\util_pip_8_charged.tga"
    row:SetWidth(n * PIP_SIZE + math.max(n - 1, 0) * PIP_GAP)
    for i = 1, 7 do
        local tex = self.pips[i]
        if i <= n then
            if charged[i] then
                tex:SetTexture(glow)
                tex:SetVertexColor(1, 1, 1, 1)
            elseif i <= cur then
                tex:SetTexture(base)
                -- gold_accent #E8B35A
                tex:SetVertexColor(SLOT_GOLD[1], SLOT_GOLD[2], SLOT_GOLD[3], 1)
            else
                tex:SetTexture(ring)
                tex:SetVertexColor(0.70, 0.68, 0.62, 0.85)
            end
            tex:Show()
        else
            tex:Hide()
        end
    end
    row:Show()
    -- Full combo points: slot 1's border is the same gold at full alpha,
    -- plus the soft glow, so it reads apart from the 0.85 resting border.
    if slot and cur >= max then
        slot:SetBackdropBorderColor(SLOT_GOLD[1], SLOT_GOLD[2], SLOT_GOLD[3], 1)
        if slot.glow then slot.glow:Show() end
    else
        HideFullCue()
    end
end

function Rotation:ShowPredictBar()
    if not self.predictBar then
        self:InitPredictBar()
    end
    self.predictBar:Show()
    self:UpdatePrediction()
end

function Rotation:HidePredictBar()
    if self.predictBar then
        self.predictBar:Hide()
    end
end

function Rotation:TogglePredictBar()
    if not self.predictBar then
        self:InitPredictBar()
    end
    if self.predictBar:IsVisible() then
        self:HidePredictBar()
        if TA.charDB then
            TA.charDB.predictBar = TA.charDB.predictBar or {}
            TA.charDB.predictBar.visible = false
        end
        TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[TA Rotation]|r Prediction bar hidden.")
    else
        self:ShowPredictBar()
        if TA.charDB then
            TA.charDB.predictBar = TA.charDB.predictBar or {}
            TA.charDB.predictBar.visible = true
        end
        TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[TA Rotation]|r Prediction bar shown.")
    end
end

-- ── Inline "Next 3" in the Rotation tab content ───────────────────────────────

function Rotation:RenderPredictionInline(content, y, w, padL, rotData, level)
    local CS = TA:GetModule("CombatState")
    if not CS then
        return y
    end

    -- Same chain-vs-priorities fallback as the floating bar.
    local priorities = rotData and rotData.priorities
    if not priorities then
        priorities = self:GetPredictionPriorities(self.currentSpecID or U.GetPlayerSpec(), self.currentView)
    end
    if not priorities then
        return y
    end

    local next3 = CS:GetNextN(priorities, level, PREDICTION_COUNT)
    if #next3 == 0 then
        return y
    end

    -- Section header
    local L = TA.Layout
    local headerLbl = (L and L.AcquireFontString)
        and L:AcquireFontString(content, "OVERLAY")
        or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    headerLbl:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
    headerLbl:SetText("SIMULATED LOOKAHEAD")
    headerLbl:SetTextColor(0.62, 0.59, 0.55, 1)
    headerLbl:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    if not headerLbl._laRegion then table.insert(self.frames, headerLbl) end
    y = y - 14

    local line = (L and L.AcquireTexture)
        and L:AcquireTexture(content, "ARTWORK")
        or content:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    line:SetPoint("TOPRIGHT", content, "TOPRIGHT", -padL, y)
    line:SetColorTexture(0.30, 0.30, 0.35, 0.35)
    y = y - 10
    if not line._laRegion then table.insert(self.frames, line) end

    -- Render 3 icon buttons in a horizontal row
    local inlineSize = 44
    local inlineGap = 10
    local totalW2 = (inlineSize * PREDICTION_COUNT) + (inlineGap * (PREDICTION_COUNT - 1))
    local startX = padL + (w - totalW2) / 2 -- centered
    for i, prediction in ipairs(next3) do
        local entry = prediction.entry
        local frame = (L and L.Acquire)
            and L:Acquire("rot_inline_pred", content, function()
                local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
                f:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8X8",
                    edgeFile = "Interface\\Buttons\\WHITE8X8",
                    edgeSize = 1,
                })
                f:SetBackdropColor(0.06, 0.04, 0.00, 0.98)
                f:SetBackdropBorderColor(SLOT_GOLD[1], SLOT_GOLD[2], SLOT_GOLD[3], 0.85)
                local tex = f:CreateTexture(nil, "ARTWORK")
                tex:SetPoint("CENTER")
                tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                f._tex = tex
                local numLbl = f:CreateFontString(nil, "OVERLAY")
                numLbl:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
                numLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -2)
                f._numLbl = numLbl
                local nameLbl = f:CreateFontString(nil, "OVERLAY")
                nameLbl:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
                nameLbl:SetPoint("TOP", f, "BOTTOM", 0, -2)
                nameLbl:SetHeight(22)
                nameLbl:SetJustifyH("CENTER")
                nameLbl:SetJustifyV("TOP")
                nameLbl:SetWordWrap(true)
                if nameLbl.SetMaxLines then nameLbl:SetMaxLines(2) end
                f._nameLbl = nameLbl
                return f
            end)
            or CreateFrame("Frame", nil, content, "BackdropTemplate")
        frame:SetSize(inlineSize, inlineSize)
        frame:SetPoint("TOPLEFT", content, "TOPLEFT", startX + (i - 1) * (inlineSize + inlineGap), y)
        if frame._tex then
            frame._tex:SetSize(inlineSize - 6, inlineSize - 6)
            local texPath = entry.spellID and U.GetSpellTexture(entry.spellID)
            frame._tex:SetTexture(texPath or "Interface\\Icons\\INV_Misc_QuestionMark")
            frame._numLbl:SetText("|cFFFFD100" .. tostring(i) .. "|r")
            frame._nameLbl:SetWidth(inlineSize + 16)
            frame._nameLbl:SetText(entry.name or "")
            frame._nameLbl:SetTextColor(BODY_TEXT[1], BODY_TEXT[2], BODY_TEXT[3])
        end
        if not frame._laKind then
            table.insert(self.frames, frame)
        end
    end

    y = y - inlineSize - 20 -- space for icons + name labels

    return y
end

-- ── Extended event handling for prediction bar visibility ──────────────────────

-- The prediction bar's OnUpdate already refreshes at 0.15s.
-- We hook into it to auto-show/hide the bar based on combat state.
-- PLAYER_REGEN events are not on TA.eventFrame, so we check state directly.
Rotation._wasInCombat = false

-- ── Slash commands ────────────────────────────────────────────────────────────

Rotation.SlashCommands = {
    rotation = function(self)
        TA:OpenTab("rotation")
    end,
    predict = function(self)
        self:TogglePredictBar()
    end,
}
