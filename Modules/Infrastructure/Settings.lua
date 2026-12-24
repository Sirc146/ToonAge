-- ToonAge/Modules/Settings.lua
-- Unified settings panel rendered as a tab in the main ToonAge frame.
-- Exposes ALL features, toggles, and options in one place so users never
-- need to rely on slash commands.
--
-- ═══════════════════════════════════════════════════════════════════════════════

local TA = ToonAge
local U  = TA.Utils

local Settings = {}
TA:RegisterModule("Settings", Settings)

Settings.frames = {}
local _pool = {
    section = {}, toggle = {}, action = {}, choice = {},
    slider = {}, info = {}, sideBtn = {}, sideHdr = {}, btn = {},
}

local function AcquireWidget(kind, parent, creator)
    local list = _pool[kind]
    local f = list and table.remove(list)
    if f then
        f:SetParent(parent)
        f:ClearAllPoints()
        f:Show()
        return f
    end
    f = creator(parent)
    f._releasePool = list
    return f
end

-- ── Helpers ───────────────────────────────────────────────────────────────────

local function IsModern()
    return TA.Theme and TA.Theme.active and TA.Theme.active.name == "modern_azeroth"
end

local function AccentRGB()
    local a = TA.Theme and TA.Theme.active and TA.Theme.active.accent
    if type(a) == "table" and type(a.primary) == "table" then
        return a.primary[1], a.primary[2], a.primary[3]
    end
    return 0.25, 0.78, 0.92
end

local function AcquireRegion(parent, kind, layer)
    parent._stRegions = parent._stRegions or { FS = {}, Tex = {} }
    local list = parent._stRegions[kind]
    local r = table.remove(list)
    if r then
        r:ClearAllPoints()
        if kind == "FS" then
            if r.SetWidth then r:SetWidth(0) end
            if r.SetHeight then r:SetHeight(0) end
            if r.SetWordWrap then r:SetWordWrap(false) end
            if r.SetJustifyH then r:SetJustifyH("LEFT") end
            if r.SetJustifyV then r:SetJustifyV("TOP") end
        end
        r:Show()
    else
        if kind == "FS" then
            r = parent:CreateFontString(nil, layer or "OVERLAY", "GameFontNormal")
        else
            r = parent:CreateTexture(nil, layer or "ARTWORK")
        end
    end
    r._releasePool = list
    return r
end

local function MakeSection(parent, y, width, title)
    local modern = IsModern()
    local ar, ag, ab = AccentRGB()
    local hdr = AcquireRegion(parent, "FS", "OVERLAY")
    hdr:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    hdr:SetText(title)
    if modern then
        hdr:SetTextColor(ar, ag, ab, 1)
    else
        hdr:SetTextColor(0.55, 0.40, 0.08, 1)
    end
    hdr:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, y)

    local line = AcquireRegion(parent, "Tex", "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT",  parent, "TOPLEFT",  14, y - 16)
    line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -14, y - 16)
    if modern then
        line:SetColorTexture(1, 1, 1, 0.10)
    else
        line:SetColorTexture(0.40, 0.32, 0.08, 0.5)
    end

    table.insert(Settings.frames, hdr)
    table.insert(Settings.frames, line)
    return y - 24
end

--- Keep the label in the space left of the state text and grow the row
--- when that label wraps. Shared arithmetic lives on TA.Layout.
local function FitStateLabel(row, lbl, statusLbl)
    local L = TA.Layout
    local stateW = 28
    if statusLbl.GetStringWidth then
        local measured = statusLbl:GetStringWidth()
        if type(measured) == "number" and measured > 0 then stateW = measured end
    end
    local labelW = 40
    if L and L.ToggleLabelWidth then
        labelW = L:ToggleLabelWidth(row:GetWidth(), stateW)
    end
    lbl:ClearAllPoints()
    lbl:SetPoint("LEFT", row, "LEFT", L and L.TOGGLE_LABEL_LEFT or 22, 0)
    lbl:SetWidth(labelW)
    if lbl.SetWordWrap then lbl:SetWordWrap(true) end
    if lbl.SetNonSpaceWrap then lbl:SetNonSpaceWrap(false) end
    lbl:SetJustifyH("LEFT")
    if lbl.SetHeight then lbl:SetHeight(400) end
    local textH = (lbl.GetStringHeight and lbl:GetStringHeight()) or 14
    local paddedH = (type(textH) == "number" and textH or 14) + 4
    local rowH = 22
    if L and L.WrappedRowHeight then
        rowH = L:WrappedRowHeight(paddedH, 22)
    elseif paddedH + 6 > rowH then
        rowH = math.ceil(paddedH + 6)
    end
    if lbl.SetHeight then lbl:SetHeight(math.max(math.ceil(paddedH), 14)) end
    row:SetHeight(rowH)
    return rowH
end

local function MakeToggleRow(parent, y, width, label, getValue, onToggle)
    local modern = IsModern()
    local row = AcquireWidget("toggle", parent, function(p)
        local r = CreateFrame("Button", nil, p, "BackdropTemplate")
        r:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Buttons\\WHITE8X8", edgeSize=1})
        local indicator = r:CreateTexture(nil, "ARTWORK")
        indicator:SetSize(10, 10)
        indicator:SetPoint("LEFT", r, "LEFT", 6, 0)
        r._indicator = indicator

        local lbl = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        lbl:SetFont(STANDARD_TEXT_FONT, 10, "")
        r._lbl = lbl

        local statusLbl = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        statusLbl:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
        statusLbl:SetPoint("RIGHT", r, "RIGHT", -8, 0)
        r._statusLbl = statusLbl
        return r
    end)
    row:SetSize(width - 28, 22)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, y)
    if modern then
        row:SetBackdropColor(0.063, 0.082, 0.110, 0.94)
        row:SetBackdropBorderColor(1, 1, 1, 0.10)
    else
        row:SetBackdropColor(0.06, 0.06, 0.06, 1)
        row:SetBackdropBorderColor(0.30, 0.25, 0.08, 0.4)
    end

    local indicator = row._indicator
    local lbl = row._lbl
    local statusLbl = row._statusLbl
    lbl:SetText(label)
    if modern then
        lbl:SetTextColor(0.88, 0.90, 0.93, 1)
    else
        lbl:SetTextColor(0.88, 0.83, 0.65, 1)
    end

    local rowH = 22
    local function Refresh()
        local on = getValue()
        if on then
            indicator:SetColorTexture(0.27, 0.78, 0.42, 1)
            statusLbl:SetText("|cFF46C86AON|r")
            row:SetBackdropBorderColor(0.27, 0.78, 0.42, 0.55)
        else
            indicator:SetColorTexture(0.75, 0.28, 0.24, 0.90)
            statusLbl:SetText("|cFFE05850OFF|r")
            if modern then
                row:SetBackdropBorderColor(1, 1, 1, 0.10)
            else
                row:SetBackdropBorderColor(0.30, 0.25, 0.08, 0.4)
            end
        end
        rowH = FitStateLabel(row, lbl, statusLbl)
    end

    row:SetScript("OnClick", function()
        onToggle()
        Refresh()
    end)
    row:SetScript("OnEnter", function(f)
        if modern then f:SetBackdropColor(0.10, 0.14, 0.19, 0.96) else f:SetBackdropColor(0.12, 0.10, 0.04, 1) end
    end)
    row:SetScript("OnLeave", function(f)
        if modern then f:SetBackdropColor(0.063, 0.082, 0.110, 0.94) else f:SetBackdropColor(0.06, 0.06, 0.06, 1) end
    end)

    Refresh()
    table.insert(Settings.frames, row)
    return y - rowH - 4
end

local function MakeActionRow(parent, y, width, label, onClick)
    local modern = IsModern()
    local ar, ag, ab = AccentRGB()
    local row = AcquireWidget("action", parent, function(p)
        local r = CreateFrame("Button", nil, p, "BackdropTemplate")
        r:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Buttons\\WHITE8X8", edgeSize=1})
        local lbl = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        lbl:SetFont(STANDARD_TEXT_FONT, 10, "")
        lbl:SetPoint("LEFT", r, "LEFT", 8, 0)
        r._lbl = lbl
        return r
    end)
    row:SetSize(width - 28, 22)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, y)
    if modern then
        row:SetBackdropColor(ar * 0.16, ag * 0.16, ab * 0.16, 0.94)
        row:SetBackdropBorderColor(ar, ag, ab, 0.55)
    else
        row:SetBackdropColor(0.15, 0.12, 0.05, 0.95)
        row:SetBackdropBorderColor(0.55, 0.40, 0.08, 0.8)
    end
    local lbl = row._lbl
    lbl:SetText(label)
    if modern then
        lbl:SetTextColor(0.95, 0.97, 0.99, 1)
    else
        lbl:SetTextColor(1, 0.82, 0, 1)
    end
    row:SetScript("OnClick", onClick)
    row:SetScript("OnEnter", function(f)
        if modern then f:SetBackdropColor(ar * 0.26, ag * 0.26, ab * 0.26, 0.96) end
    end)
    row:SetScript("OnLeave", function(f)
        if modern then f:SetBackdropColor(ar * 0.16, ag * 0.16, ab * 0.16, 0.94) end
    end)
    table.insert(Settings.frames, row)
    return y - 26
end

--- A row that cycles through a fixed set of values on click, for settings with
--- more than two states. Mirrors MakeToggleRow's (parent, y, width, ...) -> newY
--- convention so it drops into the same layout flow.
--- @param options table array of { value = string, text = string }
local function MakeChoiceRow(parent, y, width, label, options, getValue, setValue)
    local modern = IsModern()
    local ar, ag, ab = AccentRGB()
    local row = AcquireWidget("choice", parent, function(p)
        local r = CreateFrame("Button", nil, p, "BackdropTemplate")
        r:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Buttons\\WHITE8X8", edgeSize=1})
        local indicator = r:CreateTexture(nil, "ARTWORK")
        indicator:SetSize(10, 10)
        indicator:SetPoint("LEFT", r, "LEFT", 6, 0)
        r._indicator = indicator

        local lbl = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        lbl:SetFont(STANDARD_TEXT_FONT, 10, "")
        r._lbl = lbl

        local statusLbl = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        statusLbl:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
        statusLbl:SetPoint("RIGHT", r, "RIGHT", -8, 0)
        r._statusLbl = statusLbl
        return r
    end)
    row:SetSize(width - 28, 22)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, y)
    if modern then
        row:SetBackdropColor(0.063, 0.082, 0.110, 0.94)
        row:SetBackdropBorderColor(1, 1, 1, 0.12)
    else
        row:SetBackdropColor(0.06, 0.06, 0.06, 1)
        row:SetBackdropBorderColor(0.30, 0.25, 0.08, 0.4)
    end

    local indicator = row._indicator
    if modern then
        indicator:SetColorTexture(ar, ag, ab, 1)
    else
        indicator:SetColorTexture(0.85, 0.70, 0.20, 1)
    end

    local lbl = row._lbl
    local statusLbl = row._statusLbl
    lbl:SetText(label)
    if modern then
        lbl:SetTextColor(0.88, 0.90, 0.93, 1)
    else
        lbl:SetTextColor(0.88, 0.83, 0.65, 1)
    end

    local function IndexOf(value)
        for i, opt in ipairs(options) do
            if opt.value == value then return i end
        end
        return 1
    end

    local rowH = 22
    local function Refresh()
        statusLbl:SetText(options[IndexOf(getValue())].text)
        rowH = FitStateLabel(row, lbl, statusLbl)
    end

    row:SetScript("OnClick", function()
        -- Wrap round to the first option past the end.
        local nextIdx = (IndexOf(getValue()) % #options) + 1
        setValue(options[nextIdx].value)
        Refresh()
    end)
    row:SetScript("OnEnter", function(f)
        if modern then f:SetBackdropColor(0.10, 0.14, 0.19, 0.96) else f:SetBackdropColor(0.12, 0.10, 0.04, 1) end
    end)
    row:SetScript("OnLeave", function(f)
        if modern then f:SetBackdropColor(0.063, 0.082, 0.110, 0.94) else f:SetBackdropColor(0.06, 0.06, 0.06, 1) end
    end)

    Refresh()
    table.insert(Settings.frames, row)
    return y - rowH - 4
end

--- A labeled slider row for numeric settings (scale, opacity, etc.).
--- Mirrors MakeToggleRow's (parent, y, width, ...) -> newY convention.
local function QuietSliderText(slider)
    for _, key in ipairs({ "Low", "High", "Text" }) do
        local fs = slider[key]
        if type(fs) == "table" or type(fs) == "userdata" then
            if fs.SetText then fs:SetText("") end
            if fs.Hide then fs:Hide() end
        end
    end
end

local function MakeSliderRow(parent, y, width, label, minVal, maxVal, step, getValue, setValue)
    local blockH = (TA.Layout and TA.Layout.SliderBlockHeight and TA.Layout:SliderBlockHeight()) or 53
    local box = AcquireWidget("slider", parent, function(p)
        local f = CreateFrame("Frame", nil, p)
        local lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        lbl:SetFont(STANDARD_TEXT_FONT, 10, "")
        lbl:SetTextColor(0.88, 0.83, 0.65, 1)
        lbl:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        if lbl.SetWordWrap then lbl:SetWordWrap(true) end
        lbl:SetJustifyH("LEFT")
        f._lbl = lbl

        local slider = CreateFrame("Slider", nil, f, "OptionsSliderTemplate")
        slider:SetOrientation("HORIZONTAL")
        slider:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -18)
        f._slider = slider
        return f
    end)
    box:SetSize(math.max(width - 28, 120), blockH)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, y)

    local lbl = box._lbl
    lbl:SetWidth(math.max(width - 28, 40))

    local slider = box._slider
    slider:SetSize(math.max(width - 40, 120), 17)
    slider:SetScript("OnValueChanged", nil)
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    QuietSliderText(slider)

    local function Refresh()
        local v = getValue()
        slider:SetValue(v)
        lbl:SetText(label .. "  |cFFFFD100" .. string.format("%.2f", v) .. "|r")
        QuietSliderText(slider)
    end

    Refresh()
    slider:SetScript("OnValueChanged", function(self, v)
        setValue(v)
        lbl:SetText(label .. "  |cFFFFD100" .. string.format("%.2f", v) .. "|r")
        QuietSliderText(slider)
    end)

    table.insert(Settings.frames, box)
    return y - blockH
end

local function MakeInfoRow(parent, y, width, label, value)
    local box = AcquireWidget("info", parent, function(p)
        local f = CreateFrame("Frame", nil, p)
        local lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        lbl:SetFont(STANDARD_TEXT_FONT, 10, "")
        lbl:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        lbl:SetJustifyH("LEFT")
        f._lbl = lbl
        return f
    end)
    box:SetSize(math.max(width - 28, 40), 16)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, y)
    box._lbl:SetWidth(math.max(width - 28, 40))
    box._lbl:SetText("|cFF8B7040" .. label .. "|r  " .. (value or ""))
    table.insert(Settings.frames, box)
    return y - 16
end

-- ── Render ────────────────────────────────────────────────────────────────────

-- ── Which sections this client actually has ───────────────────────────────
--
-- Settings.lua is shared: retail, TBC and Forever all render this same file.
-- Rows for modules a flavour does not ship used to draw anyway -- on Forever
-- that meant toggles for the guide stack, the arrow, dungeon gear and combat
-- state, none of which exist here, several of which silently did nothing when
-- clicked. Deleting them was not an option: retail ships every one.
--
-- So each section asks whether ANY of the modules it controls is actually
-- registered on this client. A module only registers when its file is in the
-- TOC, so this is a fact about the running build rather than a guess about the
-- flavour, and it needs no maintenance when a flavour's module set changes.
local function Has(...)
    if not TA.GetRegisteredModule then return true end   -- can't tell: show, don't hide
    -- Registered and part of this flavor's product -- NOT "currently running".
    -- GetModule returns nil for a module the player switched off, which made its
    -- own toggle row vanish after the reload, leaving only /ta toggle to undo it.
    for i = 1, select("#", ...) do
        local m = TA:GetRegisteredModule((select(i, ...)))
        if m and not m._profileSkipped then return true end
    end
    return false
end

function Settings:Render(content, sidebar)
    -- Return pooled frames instead of orphaning them (zero leaks on Settings refresh)
    for _, f in ipairs(self.frames) do
        if f.Hide then f:Hide() end
        if f.ClearAllPoints then f:ClearAllPoints() end
        if f._releasePool then
            f._releasePool[#f._releasePool + 1] = f
        elseif f.SetParent then
            f:SetParent(nil)
        end
    end
    wipe(self.frames)

    local y = -10
    local w = content:GetWidth()

    local function GuideToggle(rowY, key, label)
        if not (TA.AddonBridge and TA.AddonBridge.GuideDeferEnabled) then return rowY end
        return MakeToggleRow(content, rowY, w, label, function()
            return TA.AddonBridge:GuideDeferEnabled(key)
        end, function()
            TA.AddonBridge:ToggleGuideDefer(key)
        end)
    end

    -- Appearance: window skin, accent pack, and reduced motion. Applies live.
    if TA.Theme then
        y = MakeSection(content, y, w, "APPEARANCE")

        y = MakeChoiceRow(content, y, w, "Window style", {
            { value = "modern_azeroth", text = "|cFF3FC7EBMODERN AZEROTH|r" },
            { value = "classic",        text = "|cFFFFD100CLASSIC|r" },
        }, function()
            return (TA.db and TA.db.themeSkin) or (TA.Theme.active and TA.Theme.active.name) or "modern_azeroth"
        end, function(v)
            if TA.ApplyTheme then
                TA:ApplyTheme(v, nil, nil)
            elseif TA.Theme and TA.Theme.Select then
                if TA.db then TA.db.themeSkin = v end
                TA.Theme:Select(v)
            end
        end)

        if IsModern() then
            y = MakeChoiceRow(content, y, w, "Accent theme pack", {
                { value = "class",        text = "|cFF3FC7EBCLASS COLOR|r" },
                { value = "toonage_gold", text = "|cFFE8B35ATOONAGE GOLD|r" },
                { value = "blizzard",     text = "|cFFF0C45ABLIZZARD MODERN|r" },
            }, function()
                return (TA.db and TA.db.themePack) or (TA.Theme.active and TA.Theme.active.pack) or "class"
            end, function(v)
                if TA.ApplyTheme then
                    TA:ApplyTheme(nil, v, nil)
                elseif TA.Theme and TA.Theme.SelectPack then
                    if TA.db then TA.db.themePack = v end
                    TA.Theme:SelectPack(v)
                end
            end)
        end

        y = MakeToggleRow(content, y, w, "Reduced Motion (snap drawers and transitions instantly)", function()
            return TA.db and TA.db.reducedMotion == true
        end, function()
            local nextVal = not (TA.db and TA.db.reducedMotion == true)
            if TA.ApplyTheme then
                TA:ApplyTheme(nil, nil, nextVal)
            else
                if TA.db then TA.db.reducedMotion = nextVal end
                if TA.Theme and TA.Theme.SetReducedMotion then TA.Theme:SetReducedMotion(nextVal) end
            end
        end)

        y = MakeSliderRow(content, y, w, "Background Opacity", 0.50, 1.00, 0.05,
            function() return (TA.GetBgOpacity and TA:GetBgOpacity()) or 1.00 end,
            function(v) if TA.SetBgOpacity then TA:SetBgOpacity(v) end end)

        y = y - 8
    end

    -- Waypoints, HUD and map pins: guide-era navigation, not shipped on every flavour.
    if Has("Arrow", "NavHud", "MapPins", "TravelRouter") then
        -- ═══════════════════════════════════════════════════════════════════
        -- NAVIGATION & HUD
        -- ═══════════════════════════════════════════════════════════════════
        y = MakeSection(content, y, w, "NAVIGATION & HUD")

        if Has("Arrow") then
            y = MakeToggleRow(content, y, w, "Navigation Arrow (compass arrow pointing to waypoint)", function()
                local A = TA:GetModule("Arrow")
                return A and A.frame and A.frame:IsVisible()
            end, function()
                local A = TA:GetModule("Arrow")
                if A then A:Toggle() end
            end)

            y = MakeActionRow(content, y, w, "Clear waypoint", function()
                local A = TA:GetModule("Arrow")
                if A and A.ClearActiveWaypoint then
                    A:ClearActiveWaypoint("settings")
                elseif A and A.ClearWaypoint then
                    A:ClearWaypoint()
                end
            end)
        end

        if Has("NavHud") then
            y = MakeToggleRow(content, y, w, "NavHud (transparent FarmHud-style overlay with nodes & waypoints)", function()
                local NH = TA:GetModule("NavHud")
                return NH and NH:IsVisible()
            end, function()
                local NH = TA:GetModule("NavHud")
                if NH then NH:Toggle() end
            end)

            -- NavHud sub-options wrapped cleanly inside 14..-14 margins.
            local navHudGroupTop = y + 4
            do
                local NH = TA:GetModule("NavHud")
                local function NHGet(key) return NH and NH.GetSetting and NH.GetSetting(key) end
                local function NHSet(key, v)
                    if NH and NH.SetSetting then NH.SetSetting(key, v) end
                    if NH and NH.ApplySettings then NH:ApplySettings() end
                end

                y = MakeSliderRow(content, y, w, "  NavHud Scale", 0.5, 2.5, 0.1,
                    function() return NHGet("scale") or 1.4 end,
                    function(v) NHSet("scale", v) end)

                y = MakeSliderRow(content, y, w, "  NavHud Opacity", 0.1, 1.0, 0.05,
                    function() return NHGet("opacity") or 0.85 end,
                    function(v) NHSet("opacity", v) end)

                y = MakeToggleRow(content, y, w, "  Show Cardinal Points (N/S/E/W)", function() return NHGet("showCardinals") end,
                    function() NHSet("showCardinals", not NHGet("showCardinals")) end)

                y = MakeToggleRow(content, y, w, "  Show Coordinates", function() return NHGet("showCoords") end,
                    function() NHSet("showCoords", not NHGet("showCoords")) end)

                y = MakeToggleRow(content, y, w, "  Show Distance to Waypoint", function() return NHGet("showDistance") end,
                    function() NHSet("showDistance", not NHGet("showDistance")) end)

                y = MakeToggleRow(content, y, w, "  Show Step Description", function() return NHGet("showStepText") end,
                    function() NHSet("showStepText", not NHGet("showStepText")) end)

                y = MakeToggleRow(content, y, w, "  Show Proximity Ring", function() return NHGet("showRing") end,
                    function() NHSet("showRing", not NHGet("showRing")) end)

                y = MakeToggleRow(content, y, w, "  Show Waypoint Pins", function() return NHGet("showPins") end,
                    function() NHSet("showPins", not NHGet("showPins")) end)
            end

            do
                local card = AcquireRegion(content, "Tex", "BACKGROUND")
                card:SetPoint("TOPLEFT",     content, "TOPLEFT",  14, navHudGroupTop)
                card:SetPoint("BOTTOMRIGHT", content, "TOPRIGHT", -14, y - 2)
                card:SetColorTexture(1, 1, 1, 0.04)
                table.insert(Settings.frames, card)
            end
        end

        if Has("MapPins") then
            y = MakeToggleRow(content, y, w, "World Map Pins (numbered step markers on world map)", function()
                return TA.db and TA.db.modules and TA.db.modules.MapPins ~= false
            end, function()
                if TA.db and TA.db.modules then
                    TA.db.modules.MapPins = (TA.db.modules.MapPins == false)
                end
            end)
        end

        if Has("TravelRouter") then
            y = MakeToggleRow(content, y, w, "Travel Route Suggestions (portal/flight suggestions for cross-zone steps)", function()
                return TA.db and TA.db.modules and TA.db.modules.TravelRouter ~= false
            end, function()
                if TA.db and TA.db.modules then
                    TA.db.modules.TravelRouter = (TA.db.modules.TravelRouter == false)
                end
            end)
        end

        y = y - 8
    end


    -- Show Wago usage-stats opt-in only when the Wago App's analytics addon is installed.
    if _G.WagoAnalytics ~= nil and TA.Analytics then
        y = MakeSection(content, y, w, "PRIVACY")
        y = MakeToggleRow(content, y, w,
            "Share anonymous usage stats (off unless you turn this on; uses the Wago App)",
            function()
                return TA.Analytics:IsOptedIn()
            end,
            function()
                TA.Analytics:SetOptIn(not TA.Analytics:IsOptedIn())
            end)
        y = y - 8
    end

    if Has("BagTriage") then
        y = MakeSection(content, y, w, "BAG TRIAGE (KEEP / SELL / ALT)")

        y = MakeToggleRow(content, y, w, "Bag Triage Tooltips (show Keep / Next Tier / Outleveled / AH-or-Alt / Junk on items)", function()
            return not (TA.db and TA.db.bagTriageTooltip == false)
        end, function()
            if not TA.db then return end
            TA.db.bagTriageTooltip = (TA.db.bagTriageTooltip == false)
        end)

        y = MakeToggleRow(content, y, w, "Bag Slot Dimming & Badges (dim junk, outleveled mats & off-profession Trade Goods)", function()
            return not (TA.db and TA.db.bagTriageOverlay == false)
        end, function()
            if not TA.db then return end
            TA.db.bagTriageOverlay = (TA.db.bagTriageOverlay == false)
            if TA.BagTriage and TA.BagTriage.QueueRefresh then
                pcall(TA.BagTriage.QueueRefresh, TA.BagTriage)
            end
        end)

        y = y - 8
    end

    -- Forever gear suggestions. The module file is Forever's TOC only, so
    -- this section does not draw on a client that never registered ForeverGear.
    if Has("ForeverGear") then
        y = MakeSection(content, y, w, "GEAR SUGGESTIONS")

        y = MakeToggleRow(content, y, w, "Suggest gear upgrades on item tooltips", function()
            return not (TA.db and TA.db.foreverGearTooltip == false)
        end, function()
            if not TA.db then return end
            local on = not (TA.db.foreverGearTooltip == false)
            TA.db.foreverGearTooltip = not on
        end)

        y = MakeToggleRow(content, y, w, "Suggest gear upgrades with arrows on bags, loot and quest rewards", function()
            return not (TA.db and TA.db.foreverGearArrows == false)
        end, function()
            if not TA.db then return end
            local on = not (TA.db.foreverGearArrows == false)
            TA.db.foreverGearArrows = not on
            local advice = TA.GearAdvice
            if advice and advice.RefreshArrows then pcall(advice.RefreshArrows, advice) end
        end)

        if TA.StatPriority and TA.StatPriority.View and TA.StatPriority.SetView then
            y = MakeChoiceRow(content, y, w, "Gear Guide Source (when Icy Veins & Wowhead disagree)", {
                { value = "both", text = "Both" },
                { value = "iv",   text = "Icy Veins" },
                { value = "wh",   text = "Wowhead" },
            }, function()
                return TA.StatPriority:View() or "both"
            end, function(val)
                TA.StatPriority:SetView(val)
                if TA.GearAdvice and TA.GearAdvice.RefreshArrows then
                    pcall(TA.GearAdvice.RefreshArrows, TA.GearAdvice)
                end
                if TA.QueueUIRefresh then TA:QueueUIRefresh("STAT_PRIORITY_VIEW") end
            end)
        end

        y = MakeToggleRow(content, y, w, "Vendor Highlights (glow upgrades, grey out unusable & already-known items)", function()
            return not (TA.db and TA.db.vendorHighlights == false)
        end, function()
            if not TA.db then return end
            local on = not (TA.db.vendorHighlights == false)
            TA.db.vendorHighlights = not on
            local fg = TA:GetModule("ForeverGear")
            if fg and fg.FlagVendor then pcall(fg.FlagVendor, fg) end
        end)

        y = y - 8
    end

    local function BridgeLoaded(id)
        local AB = TA.AddonBridge
        if AB and type(AB.IsLoaded) == "function" then
            local ok, loaded = pcall(AB.IsLoaded, AB, id)
            if ok and loaded then return true end
        end
        if id == "zygor" and U and type(U.ZygorLoaded) == "function" then
            local ok, loaded = pcall(U.ZygorLoaded)
            if ok and loaded then return true end
        end
        return false
    end

    -- Quest automation: the protected-action features. Absent from builds that removed them.
    local hasGuideDefer = Has("AutoQuest", "AutoEquip", "QuestTracker", "Arrow")
    local guideHosts = Has("AutoQuest", "AutoEquip", "QuestTracker", "VendorAssist")
    local zygorOn  = BridgeLoaded("zygor")
    local mittenOn = BridgeLoaded("mittenquest")
    local melloOn  = BridgeLoaded("melloquest")
    if guideHosts then
        y = MakeSection(content, y, w, "QUEST AUTOMATION")

        if hasGuideDefer then
            -- Silent coexistence: show each deferral toggle ONLY when that addon
            -- is actually loaded. Saved off values stay intact in SavedVariables.
            if zygorOn then
                y = MakeToggleRow(content, y, w, "Let Zygor handle questing, arrow and auto-equip when it's loaded", function()
                    local t = TA.charDB and TA.charDB.tracker
                    return not (t and t.deferToZygor == false)
                end, function()
                    if TA.charDB then
                        TA.charDB.tracker = TA.charDB.tracker or {}
                        local on = TA.charDB.tracker.deferToZygor ~= false
                        TA.charDB.tracker.deferToZygor = not on
                    end
                end)
            end
            if mittenOn then
                y = GuideToggle(y, "deferToMittenQuest", "Let MittenQuest handle questing, arrow and auto-equip when it's loaded")
            end
            if melloOn then
                y = GuideToggle(y, "deferToMelloQuestList", "Let MelloUI Quest List handle questing, arrow and auto-equip when it's loaded")
            end
        end

        -- Direct opt-in automation switches (always start OFF; Shift pauses).
        if Has("AutoQuest", "QuestTracker") then
            y = MakeToggleRow(content, y, w, "Auto-accept & auto-turn-in quests (hold Shift to pause)", function()
                return TA.charDB and TA.charDB.tracker and TA.charDB.tracker.autoQuest == true
            end, function()
                if TA.charDB then
                    TA.charDB.tracker = TA.charDB.tracker or {}
                    TA.charDB.tracker.autoQuest = not (TA.charDB.tracker.autoQuest == true)
                end
            end)

            y = MakeToggleRow(content, y, w, "Auto-pick quest rewards (off = pause on the choice and show the best pick)", function()
                return TA.charDB and TA.charDB.tracker and TA.charDB.tracker.autoRewardPick == true
            end, function()
                if TA.charDB then
                    TA.charDB.tracker = TA.charDB.tracker or {}
                    TA.charDB.tracker.autoRewardPick = not (TA.charDB.tracker.autoRewardPick == true)
                end
            end)
        end

        if Has("AutoEquip") then
            y = MakeToggleRow(content, y, w, "Auto-equip gear upgrades on loot (hold Shift to pause)", function()
                return TA.charDB and TA.charDB.tracker and TA.charDB.tracker.autoEquip == true
            end, function()
                if TA.charDB then
                    TA.charDB.tracker = TA.charDB.tracker or {}
                    TA.charDB.tracker.autoEquip = not (TA.charDB.tracker.autoEquip == true)
                end
            end)
        end

        if Has("VendorAssist") then
            y = MakeToggleRow(content, y, w, "Auto-sell grey junk at vendors", function()
                return TA.charDB and TA.charDB.tracker and TA.charDB.tracker.autoSellJunk == true
            end, function()
                if TA.charDB then
                    TA.charDB.tracker = TA.charDB.tracker or {}
                    TA.charDB.tracker.autoSellJunk = not (TA.charDB.tracker.autoSellJunk == true)
                end
            end)

            y = MakeToggleRow(content, y, w, "Auto-repair gear at vendors", function()
                return TA.charDB and TA.charDB.tracker and TA.charDB.tracker.autoRepair == true
            end, function()
                if TA.charDB then
                    TA.charDB.tracker = TA.charDB.tracker or {}
                    TA.charDB.tracker.autoRepair = not (TA.charDB.tracker.autoRepair == true)
                end
            end)

            y = MakeToggleRow(content, y, w, "Repair from guild bank when available", function()
                return not (TA.charDB and TA.charDB.tracker and TA.charDB.tracker.repairFromGuild == false)
            end, function()
                if TA.charDB then
                    TA.charDB.tracker = TA.charDB.tracker or {}
                    local on = not (TA.charDB.tracker.repairFromGuild == false)
                    TA.charDB.tracker.repairFromGuild = not on
                end
            end)
        end

        y = y - 8
    end


    if Has("ContextAction") and Has("QuestContext", "ProfessionOverload") then
        y = MakeSection(content, y, w, "CONTEXT ACTION")
        local CA = TA.ContextAction
        if CA and CA.DrawKeybindRow then
            y = CA:DrawKeybindRow(content, y, w, function(f)
                self.frames[#self.frames + 1] = f
            end)
        end
        y = y - 8
    end

    if Has("ForeverMageSuggest") then
        y = MakeSection(content, y, w, "COMBAT SUGGESTION HUD")
        y = MakeToggleRow(content, y, w, "Show live Combat Suggest HUD (opt-in: Prep out of combat, Blizzard Assisted Combat in combat)", function()
            local mod = TA:GetModule("ForeverMageSuggest")
            if mod and mod.IsEnabled then return mod:IsEnabled() end
            return TA.db and TA.db.mageSuggest and TA.db.mageSuggest.enabled == true or false
        end, function()
            local mod = TA:GetModule("ForeverMageSuggest")
            if mod and mod.ToggleEnabled then
                mod:ToggleEnabled()
            elseif TA.db then
                TA.db.mageSuggest = TA.db.mageSuggest or {}
                TA.db.mageSuggest.enabled = not (TA.db.mageSuggest.enabled == true)
            end
        end)
        y = MakeToggleRow(content, y, w, "Lock the Combat Suggest HUD position", function()
            return TA.db and TA.db.mageSuggest and TA.db.mageSuggest.locked and true or false
        end, function()
            if not TA.db then return end
            TA.db.mageSuggest = TA.db.mageSuggest or {}
            TA.db.mageSuggest.locked = not TA.db.mageSuggest.locked
            local mod = TA:GetModule("ForeverMageSuggest")
            if mod and mod.ApplyLock then mod:ApplyLock() end
        end)
        y = y - 8
    end

    -- Combat: rotation prediction and nameplate markers.
    if Has("CombatState", "SpecAdaptive", "NameplateObjectives", "TooltipScorer", "ProfessionOverload") then
        -- ═══════════════════════════════════════════════════════════════════
        -- COMBAT & ROTATION
        -- ═══════════════════════════════════════════════════════════════════
        y = MakeSection(content, y, w, "COMBAT & ROTATION")

        if Has("CombatState") then
            y = MakeToggleRow(content, y, w, "Combat State Tracking (enables 'NEXT' ability highlighting in Rotation tab)", function()
                return TA.db and TA.db.modules and TA.db.modules.CombatState ~= false
            end, function()
                if TA.db and TA.db.modules then
                    TA.db.modules.CombatState = (TA.db.modules.CombatState == false)
                end
            end)
        end

        if Has("Rotation") then
            y = MakeToggleRow(content, y, w, "Floating 'Next 3' Prediction Bar (shows next abilities during combat)", function()
                return TA.charDB and TA.charDB.predictBar and TA.charDB.predictBar.visible
            end, function()
                local Rot = TA:GetModule("Rotation")
                if Rot and Rot.TogglePredictBar then Rot:TogglePredictBar() end
            end)
        end

        if Has("ProfessionOverload") then
            y = MakeToggleRow(content, y, w, "Gathering Overload reminder (context action button above the action bars)", function()
                return not (TA.db and TA.db.overloadReminder == false)
            end, function()
                if not TA.db then return end
                local on = not (TA.db.overloadReminder == false)
                TA.db.overloadReminder = not on
                local mod = TA:GetModule("ProfessionOverload")
                if mod and mod.Refresh then mod:Refresh() end
            end)
        end

        if Has("NameplateObjectives") then
            y = MakeToggleRow(content, y, w, ("Nameplate Quest Markers (X on kill targets, " .. ToonAge.Utils.Glyph("star") .. " on loot targets)"), function()
                return TA.db and TA.db.modules and TA.db.modules.NameplateObjectives ~= false
            end, function()
                if TA.db and TA.db.modules then
                    TA.db.modules.NameplateObjectives = not (TA.db.modules.NameplateObjectives ~= false)
                end
            end)
        end

        if Has("TooltipScorer") then
            y = MakeToggleRow(content, y, w, "Tooltip Upgrade Scoring (show +% upgrade on item hover)", function()
                return TA.db and TA.db.modules and TA.db.modules.TooltipScorer ~= false
            end, function()
                if TA.db and TA.db.modules then
                    TA.db.modules.TooltipScorer = not (TA.db.modules.TooltipScorer ~= false)
                end
            end)
        end

        y = y - 8
    end


    -- Gear automation: dungeon suggestions and set swapping.
    if Has("DungeonGear", "GearSets") then
        -- ═══════════════════════════════════════════════════════════════════
        -- GEAR & DUNGEONS
        -- ═══════════════════════════════════════════════════════════════════
        y = MakeSection(content, y, w, "GEAR & DUNGEONS")

        if Has("DungeonGear") then
            y = MakeToggleRow(content, y, w, "Dungeon Gear Suggestions (shows best upgrade per slot from M+ dungeons)", function()
                return TA.db and TA.db.modules and TA.db.modules.DungeonGear ~= false
            end, function()
                if TA.db and TA.db.modules then
                    TA.db.modules.DungeonGear = (TA.db.modules.DungeonGear == false)
                end
            end)
        end

        if Has("GearSets") then
            y = MakeToggleRow(content, y, w, "Gear Sets Auto-Swap (auto-equip sets on spec change or PvP entry)", function()
                return TA.db and TA.db.modules and TA.db.modules.GearSets ~= false
            end, function()
                if TA.db and TA.db.modules then
                    TA.db.modules.GearSets = not (TA.db.modules.GearSets ~= false)
                end
            end)
        end

        y = y - 8
    end


    if Has("ForeverLootWatch") then
        y = MakeSection(content, y, w, "DUNGEON LOOT WATCH")
        y = MakeToggleRow(content, y, w, "Loot Watch Toast (alerts on off-class, BoE, repeat, or contested Need rolls)", function()
            return not (TA.db and TA.db.lootWatch == false)
        end, function()
            if not TA.db then return end
            TA.db.lootWatch = (TA.db.lootWatch == false)
        end)
        y = MakeActionRow(content, y, w, "Preview Loot Watch Toast", function()
            local lw = TA:GetModule("ForeverLootWatch")
            if lw and lw.SlashCommands and lw.SlashCommands.lootwatch then
                lw.SlashCommands.lootwatch()
            end
        end)
        if Has("ForeverDungeonPins") then
            y = MakeChoiceRow(content, y, w, "Dungeon Quest Map Pins (items, objects, escorts & bosses)", {
                { value = "all",    text = "All" },
                { value = "active", text = "Active Only" },
                { value = "off",    text = "Off" },
            }, function()
                local dp = TA:GetModule("ForeverDungeonPins")
                return (dp and dp.GetMode and dp.GetMode()) or "all"
            end, function(val)
                local dp = TA:GetModule("ForeverDungeonPins")
                if dp and dp.SetMode then dp.SetMode(val) end
            end)
        end
        y = y - 8
    end

    -- Developer Tools (all flavors): hides Harvest tab & dev buttons by default.
    y = MakeSection(content, y, w, "DEVELOPER TOOLS")
    y = MakeToggleRow(content, y, w, "Developer Tools (show debug buttons & Harvest tab)", function()
        return (TA.IsDevMode and TA:IsDevMode()) or false
    end, function()
        if TA.SetDevMode then
            TA:SetDevMode(not TA:IsDevMode())
        elseif TA.db then
            TA.db.devMode = not (TA.db.devMode == true)
        end
        if TA.RefreshSettingsDrawer then TA:RefreshSettingsDrawer() end
    end)
    y = y - 8

    -- Layout: only meaningful when QuestTracker ships on this flavor.
    if Has("QuestTracker") then
        -- ═══════════════════════════════════════════════════════════════════
        -- UI & LAYOUT
        -- ═══════════════════════════════════════════════════════════════════
        y = MakeSection(content, y, w, "UI & LAYOUT")

        y = MakeToggleRow(content, y, w, "Unified HUD Layout (arrow + tracker in one frame vs. independent windows)", function()
            return TA.db and TA.db.useUnifiedUI
        end, function()
            if TA.db then
                TA.db.useUnifiedUI = not TA.db.useUnifiedUI
                if TA.ApplyLayout then TA:ApplyLayout() end
            end
        end)

        y = MakeToggleRow(content, y, w, "Hide Default Blizzard Quest Tracker", function()
            return TA.charDB and TA.charDB.tracker and TA.charDB.tracker.replaceBlizzTracker
        end, function()
            if TA.charDB and TA.charDB.tracker then
                TA.charDB.tracker.replaceBlizzTracker = not TA.charDB.tracker.replaceBlizzTracker
                local QT = TA:GetModule("QuestTracker")
                if QT then QT:UpdateBlizzardTrackerVisibility() end
            end
        end)

        y = y - 8
    end


    -- Every row in this section drives the Onboarding module: the first-login
    -- behaviour, the preset it applies, and a button whose whole job is to run
    -- /ta onboard. On a build that does not ship Onboarding the choices save a
    -- setting nothing reads, and the button answers "Unknown command: onboard"
    -- in chat -- which is what it did on Forever.
    if Has("Onboarding") then
        -- ═══════════════════════════════════════════════════════════════════
        -- NEW CHARACTERS (account-wide — governs alts you have not rolled yet)
        -- ═══════════════════════════════════════════════════════════════════
        y = MakeSection(content, y, w, "NEW CHARACTERS (account-wide)")

        y = MakeChoiceRow(content, y, w, "On first login", {
            { value = "wizard",  text = "|cFFFFD100SETUP WIZARD|r" },
            { value = "inherit", text = "|cFF4AFF7AINHERIT SILENTLY|r" },
            { value = "off",     text = "|cFF888780DO NOTHING|r" },
        }, function()
            return (TA.db and TA.db.newCharBehavior) or "wizard"
        end, function(v)
            if TA.db then TA.db.newCharBehavior = v end
        end)

        y = MakeChoiceRow(content, y, w, "Preset new characters inherit", {
            { value = "auto",   text = "|cFF4AFF7AFULL AUTO|r" },
            { value = "manual", text = "|cFFFFD100MANUAL|r" },
        }, function()
            return (TA.db and TA.db.defaultPreset) or "auto"
        end, function(v)
            if TA.db then TA.db.defaultPreset = v end
        end)

        y = y - 4
        local ncNote = AcquireRegion(content, "FS", "OVERLAY")
        ncNote:SetFont(STANDARD_TEXT_FONT, 9, "")
        ncNote:SetText("|cFF888780Inherit applies the preset above with no popup — automation, "
                     .. "prediction bar and arrow only. Window positions and per-character tuning "
                     .. "are not copied. The button runs the setup wizard on this character now.|r")
        ncNote:SetPoint("TOPLEFT", content, "TOPLEFT", 14, y)
        ncNote:SetWidth(math.max(w - 28, 60))
        if ncNote.SetWordWrap then ncNote:SetWordWrap(true) end
        ncNote:SetJustifyH("LEFT")
        if ncNote.SetHeight then ncNote:SetHeight(400) end
        local ncH = math.max(24, math.ceil(((ncNote.GetStringHeight and ncNote:GetStringHeight()) or 32) + 4))
        if ncNote.SetHeight then ncNote:SetHeight(ncH) end
        table.insert(self.frames, ncNote)
        y = y - ncH - 6

        local wizBtn = AcquireWidget("btn", content, function(p)
            return CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
        end)
        wizBtn:SetSize(150, 22)
        wizBtn:SetPoint("TOPLEFT", content, "TOPLEFT", 14, y)
        wizBtn:SetText("Run setup wizard")
        wizBtn:SetScript("OnClick", function() TA:SlashCommand("onboard") end)
        table.insert(self.frames, wizBtn)
        y = y - 28

        y = y - 8
    end

    -- Visible tabs: instant tab visibility control (replaces legacy OpenOptionsFrame).
    do
        local tabs = (TA.ProfileTabs and TA:ProfileTabs()) or TA.DEFAULT_TABS or {}
        local toggleTabs = {}
        for _, t in ipairs(tabs) do
            if t.id ~= "character" and (not TA.IsTabAvailable or TA:IsTabAvailable(t.id)) then
                toggleTabs[#toggleTabs + 1] = t
            end
        end
        if #toggleTabs > 0 then
            y = MakeSection(content, y, w, "VISIBLE TABS (applies instantly)")
            for _, t in ipairs(toggleTabs) do
                local tabID = t.id
                y = MakeToggleRow(content, y, w, t.label or tabID, function()
                    return not (TA.db and TA.db.disabledTabs and TA.db.disabledTabs[tabID])
                end, function()
                    if not TA.db then return end
                    TA.db.disabledTabs = TA.db.disabledTabs or {}
                    if TA.db.disabledTabs[tabID] then
                        TA.db.disabledTabs[tabID] = nil
                    else
                        TA.db.disabledTabs[tabID] = true
                    end
                    if TA.UI and TA.UI.RebuildTabs then TA.UI:RebuildTabs() end
                end)
            end
            y = y - 8
        end
    end

    -- ═══════════════════════════════════════════════════════════════════
    -- MODULES (advanced — disable modules that don't have a row above)
    -- ═══════════════════════════════════════════════════════════════════
    local moduleList = {}
    for _, name in ipairs({ "NavHud", "Onboarding" }) do
        if Has(name) then moduleList[#moduleList + 1] = name end
    end

    if #moduleList > 0 then
        y = MakeSection(content, y, w, "MODULES (toggle features — reload to apply)")
        for _, modName in ipairs(moduleList) do
            y = MakeToggleRow(content, y, w, modName, function()
                return TA.db and TA.db.modules and TA.db.modules[modName] ~= false
            end, function()
                if TA.db and TA.db.modules then
                    TA.db.modules[modName] = not (TA.db.modules[modName] ~= false)
                end
            end)
        end
        y = y - 16
    end

    -- Forever only. The module file is not in any other TOC, so Has is false
    -- everywhere else and this block does not draw.
    if Has("ForeverJourney") then
        y = MakeSection(content, y, w, "SESSION JOURNAL")
        y = MakeInfoRow(content, y, w, "Storage",
            "On this computer only. Never uploaded.")

        local copyBtn = AcquireWidget("btn", content, function(p)
            return CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
        end)
        copyBtn:SetSize(220, 22)
        copyBtn:SetPoint("TOPLEFT", content, "TOPLEFT", 14, y)
        copyBtn:SetText("Copy recent sessions")
        copyBtn:SetScript("OnClick", function()
            local M = TA:GetRegisteredModule("ForeverJourney")
            if M and M.ShowSummary then M:ShowSummary() end
        end)
        table.insert(self.frames, copyBtn)
        y = y - 26

        local clearBtn = AcquireWidget("btn", content, function(p)
            return CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
        end)
        clearBtn:SetSize(220, 22)
        clearBtn:SetPoint("TOPLEFT", content, "TOPLEFT", 14, y)
        local function ClearLabel()
            local M = TA:GetRegisteredModule("ForeverJourney")
            if M and M._confirmClear then return "Really clear journal?" end
            return "Clear journal"
        end
        clearBtn:SetText(ClearLabel())
        clearBtn:SetScript("OnClick", function(btn)
            local M = TA:GetRegisteredModule("ForeverJourney")
            if M and M.RequestClear then M:RequestClear() end
            btn:SetText(ClearLabel())
        end)
        table.insert(self.frames, clearBtn)
        y = y - 30
    end

    if not guideHosts and hasGuideDefer and (zygorOn or mittenOn or melloOn) then
        y = MakeSection(content, y, w, "GUIDE ADDONS")
        if zygorOn then
            y = GuideToggle(y, "deferToZygor", "Let Zygor handle questing, arrow and auto-equip when it's loaded")
        end
        if mittenOn then
            y = GuideToggle(y, "deferToMittenQuest", "Let MittenQuest handle questing, arrow and auto-equip when it's loaded")
        end
        if melloOn then
            y = GuideToggle(y, "deferToMelloQuestList", "Let MelloUI Quest List handle questing, arrow and auto-equip when it's loaded")
        end
        y = y - 8
    end

    if TA.AddonBridge and TA.AddonBridge.DrawReport then
        y = TA.AddonBridge:DrawReport(content, y, w, self.frames)
    end

    local restock = TA.GetModule and TA:GetModule("ForeverRestock")
    if restock and type(restock.DrawSettings) == "function" then
        y = MakeSection(content, y, w, "REAGENT RESTOCK")
        y = restock:DrawSettings(content, y, w, function(frame)
            table.insert(self.frames, frame)
        end)
        y = y - 8
    end

    -- ═══════════════════════════════════════════════════════════════════
    -- INFO / ABOUT
    -- ═══════════════════════════════════════════════════════════════════
    y = MakeSection(content, y, w, "MODULE HEALTH")

    local report = TA.GetHealthReport and TA:GetHealthReport() or {}
    local loaded, disabled, errored = 0, 0, 0
    for _, entry in ipairs(report) do
        if entry.status == "loaded" then loaded = loaded + 1
        elseif entry.status == "disabled" then disabled = disabled + 1
        elseif entry.status == "errored" then errored = errored + 1 end
    end

    y = MakeInfoRow(content, y, w, "Status",
        string.format("|cFF4AFF7A%d loaded|r  |cFF888780%d disabled|r  %s",
            loaded, disabled,
            errored > 0 and string.format("|cFFFF4444%d errored|r", errored) or ""))

    -- Show errored modules with their error messages
    if errored > 0 then
        for _, entry in ipairs(report) do
            if entry.status == "errored" then
                y = MakeInfoRow(content, y, w, ("  " .. ToonAge.Utils.Glyph("cross") .. " ") .. entry.name, "|cFFFF4444" .. (entry.error or "unknown") .. "|r")
            end
        end
    end

    y = y - 8
    y = MakeSection(content, y, w, "ABOUT")
    y = MakeInfoRow(content, y, w, "Version", TA.version or "1.0.0")
    -- From the TOC, which is the one place the author is actually declared
    -- (## Author: Sirc). A second copy in here is a second thing to get wrong,
    -- and it was wrong -- it said "Chris".
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or _G.GetAddOnMetadata
    local author = getMeta and getMeta("ToonAge", "Author")
    y = MakeInfoRow(content, y, w, "Author", (author ~= nil and author ~= "") and author or "Sirc")
    y = MakeInfoRow(content, y, w, "Modules", string.format("%d total (%d active)", loaded + disabled + errored, loaded))
    -- Only where a guide stack ships. TBC and Forever have none, and a
    -- permanent "Guides loaded: 0" reads as something that failed to load.
    if Has("QuestTracker", "GuideParser") then
        y = MakeInfoRow(content, y, w, "Guides loaded", tostring(U.TableLength(TA.Guides or {})))
    end

    y = y - 16
    local note = AcquireRegion(content, "FS", "OVERLAY")
    note:SetFont(STANDARD_TEXT_FONT, 9, "")
    local instantExamples = Has("Arrow", "NavHud") and "Arrow, NavHud, Auto-Quest, Theme" or "Theme, Tabs, Automation"
    note:SetText("|cFF888780Settings are saved per-character except where a section says otherwise. Module toggles require /reload to take effect.\nFeature toggles (" .. instantExamples .. ") apply instantly.|r")
    note:SetPoint("TOPLEFT", content, "TOPLEFT", 14, y)
    note:SetWidth(math.max(w - 28, 60))
    if note.SetWordWrap then note:SetWordWrap(true) end
    note:SetJustifyH("LEFT")
    if note.SetHeight then note:SetHeight(400) end
    local noteH = math.max(24, math.ceil(((note.GetStringHeight and note:GetStringHeight()) or 30) + 4))
    if note.SetHeight then note:SetHeight(noteH) end
    table.insert(self.frames, note)
    y = y - noteH - 10

    content:SetHeight(math.abs(y) + 32)

    -- ── Sidebar: quick actions ────────────────────────────────────────
    self:RenderSidebar(sidebar)
end

function Settings:RenderSidebar(parent)
    local modern = IsModern()
    local ar, ag, ab = AccentRGB()
    local y = -6

    local function AddBtn(label, onClick)
        local btn = AcquireWidget("sideBtn", parent, function(p)
            local b = CreateFrame("Button", nil, p, "BackdropTemplate")
            b:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Buttons\\WHITE8X8", edgeSize=1})
            local lbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            lbl:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
            lbl:SetAllPoints()
            lbl:SetJustifyH("CENTER")
            b._lbl = lbl
            return b
        end)
        btn:SetHeight(20)
        btn:SetPoint("TOPLEFT",  parent, "TOPLEFT",  4, y)
        btn:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, y)
        if modern then
            btn:SetBackdropColor(0.063, 0.082, 0.110, 0.94)
            btn:SetBackdropBorderColor(1, 1, 1, 0.12)
        else
            btn:SetBackdropColor(0.10, 0.08, 0.02, 1)
            btn:SetBackdropBorderColor(0.55, 0.40, 0.08, 0.6)
        end
        local lbl = btn._lbl
        lbl:SetText(label)
        if modern then
            lbl:SetTextColor(0.92, 0.94, 0.96, 1)
        else
            lbl:SetTextColor(1, 0.82, 0, 1)
        end
        btn:SetScript("OnClick", onClick)
        btn:SetScript("OnEnter", function(f)
            if modern then
                f:SetBackdropColor(ar * 0.22, ag * 0.22, ab * 0.22, 0.96)
                f:SetBackdropBorderColor(ar, ag, ab, 0.70)
            else
                f:SetBackdropColor(0.20, 0.15, 0.04, 1)
            end
        end)
        btn:SetScript("OnLeave", function(f)
            if modern then
                f:SetBackdropColor(0.063, 0.082, 0.110, 0.94)
                f:SetBackdropBorderColor(1, 1, 1, 0.12)
            else
                f:SetBackdropColor(0.10, 0.08, 0.02, 1)
            end
        end)
        table.insert(self.frames, btn)
        y = y - 23
    end

    local function AddHdr(text)
        y = y - 6
        local box = AcquireWidget("sideHdr", parent, function(p)
            local f = CreateFrame("Frame", nil, p)
            local h = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            h:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
            h:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
            f._h = h
            return f
        end)
        box:SetSize(150, 14)
        box:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, y)
        box._h:SetText(text)
        if modern then
            box._h:SetTextColor(ar, ag, ab, 1)
        else
            box._h:SetTextColor(0.55, 0.40, 0.08, 1)
        end
        table.insert(self.frames, box)
        y = y - 16
    end

    -- Feature shortcuts only exist on clients that ship those features;
    -- Forever has none, so it gets no empty heading.
    if Has("NavHud") or Has("Arrow") or Has("QuestTracker") or Has("DungeonGear") then
        AddHdr("QUICK ACTIONS")
    end

    -- Each button only when the module it drives ships on this client. On
    -- Forever every one of these used to draw and do nothing.
    if Has("NavHud") then
        AddBtn("Toggle NavHud", function()
            local NH = TA:GetModule("NavHud")
            if NH then NH:Toggle() end
        end)
    end

    if Has("Arrow") then
        AddBtn("Toggle Arrow", function()
            local A = TA:GetModule("Arrow")
            if A then A:Toggle() end
        end)
    end

    if Has("QuestTracker") then
        AddBtn("Toggle Tracker", function()
            local QT = TA:GetModule("QuestTracker")
            if QT then QT:ToggleWindow() end
        end)

        AddBtn("Re-sync Guide", function()
            local QT = TA:GetModule("QuestTracker")
            if QT then QT:FastForward(false) end
        end)

        AddBtn("Auto-Select Guide", function()
            local QT = TA:GetModule("QuestTracker")
            if QT then QT:AutoSelectGuide() end
        end)
    end

    if Has("DungeonGear") then
        AddBtn("Dungeon Gear Check", function()
            local DG = TA:GetModule("DungeonGear")
            if DG and DG.SlashCommands and DG.SlashCommands.dungear then
                DG.SlashCommands.dungear(DG)
            end
        end)
    end

    if Has("QuestTracker") then
        AddBtn("Switch Layout", function()
            if TA.db then
                TA.db.useUnifiedUI = not TA.db.useUnifiedUI
                if TA.ApplyLayout then TA:ApplyLayout() end
                local mode = TA.db.useUnifiedUI and "Unified HUD" or "Fragmented Windows"
                TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r Layout: " .. mode)
            end
        end)
    end

    -- ── Options ───────────────────────────────────────────────────
    AddHdr("OPTIONS")
    do
        -- One button walks the four levels; the label shows the current one.
        local ORDER = { "error", "warn", "info", "debug" }
        local cur = ORDER[TA.logLevel or 2] or "warn"
        AddBtn("Chat: " .. cur, function()
            local i = (TA.logLevel or 2) % #ORDER + 1
            TA:SlashCommand("verbose " .. ORDER[i])
            if TA.RefreshSettingsDrawer then
                TA:RefreshSettingsDrawer()
            elseif TA.ToggleOptionsPanel then
                TA:ToggleOptionsPanel(); TA:ToggleOptionsPanel()
            end
        end)
    end
    AddBtn("Safe Mode", function() TA:SlashCommand("safemode") end)
    -- Profile copy between characters: previously /ta profile only.
    AddBtn("Export Settings", function() self:ShowExportFrame() end)
    AddBtn("Import Settings", function() self:ShowImportFrame() end)

    -- ── Debug ─────────────────────────────────────────────────────
    AddHdr("DEBUG")
    if TA.TestHarness and TA.TestHarness.Run then
        AddBtn("Run Self-test", function() TA.TestHarness:Run() end)
        AddBtn("Test for Discord", function() TA.TestHarness:Run("discord") end)
    end
    AddBtn("Error Log", function() TA:SlashCommand("errors copy") end)
    if (TA.IsDevMode and TA:IsDevMode()) or (TA.debug == true) then
        AddBtn("Module Health", function() TA:SlashCommand("health") end)
        AddBtn("Debug Mode", function() TA:SlashCommand("debug") end)
        AddBtn("State Keys", function() TA:SlashCommand("state") end)
        if TA.ScrollProbe and TA.ScrollProbe.Open and (TA.IsForever or TA.flavor == "forever") then
            AddBtn("Scroll Probe", function() TA.ScrollProbe:Open() end)
        end
    end

    -- ── System ────────────────────────────────────────────────────
    AddHdr("SYSTEM")
    AddBtn("Reload UI", function() ReloadUI() end)

    AddBtn("Reset All Settings", function()
        StaticPopup_Show("TOONAGE_RESET_CONFIRM")
    end)

    -- Register static popup for reset confirmation
    if not StaticPopupDialogs["TOONAGE_RESET_CONFIRM"] then
        StaticPopupDialogs["TOONAGE_RESET_CONFIRM"] = {
            text = "Reset all ToonAge settings? This requires a /reload.",
            button1 = "Reset",
            button2 = "Cancel",
            OnAccept = function()
                -- Tell the reset tripwire this was deliberate (Core/Init.lua).
                if ToonAge and ToonAge.GuardSnapshot then pcall(ToonAge.GuardSnapshot, ToonAge, "Settings: Reset All Settings") end
                ToonAgeDB = nil
                ReloadUI()
            end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
        }
    end

    parent:SetHeight(math.abs(y) + 10)
end

-- ── Init (no-op — renders on demand when tab is selected) ─────────────────────

function Settings:Init() end

-- ══════════════════════════════════════════════════════════════════════════════
-- PROFILE IMPORT/EXPORT
-- Serializes player settings to a compact string for sharing between characters
-- or accounts. Uses a simple key=value format that's human-readable.
-- ══════════════════════════════════════════════════════════════════════════════

--- Keys exported in a profile (subset of charDB that constitutes "preferences")
local PROFILE_KEYS = {

    "tracker.deferToZygor",
    "tracker.deferToMittenQuest",
    "tracker.deferToMelloQuestList",
    "tracker.autoQuest",
    "tracker.autoRewardPick",
    "tracker.autoEquip",
    "tracker.autoSellJunk",
    "tracker.autoRepair",
    "tracker.repairFromGuild",
    "tracker.replaceBlizzTracker",
    "predictBar.visible",
    "arrow.visible",
    "pvxMode",
    "navhud.visible",
    "navhud.scale",
    "navhud.opacity",
    "navhud.showCardinals",
    "navhud.showCoords",
    "navhud.showDistance",
    "navhud.showRing",
    "navhud.showPins",
}

--- Read a dotted key from charDB (e.g. "tracker.autoQuest" → charDB.tracker.autoQuest)
local function ReadKey(key)
    local parts = { strsplit(".", key) }
    local tbl = TA.charDB
    for i = 1, #parts - 1 do
        tbl = tbl and tbl[parts[i]]
    end
    return tbl and tbl[parts[#parts]]
end

--- Write a dotted key to charDB
local function WriteKey(key, value)
    local parts = { strsplit(".", key) }
    local tbl = TA.charDB
    for i = 1, #parts - 1 do
        tbl[parts[i]] = tbl[parts[i]] or {}
        tbl = tbl[parts[i]]
    end
    tbl[parts[#parts]] = value
end

--- Export current settings as a profile string.
function Settings:ExportProfile()
    if not TA.charDB then return "" end
    local lines = { "TOONAGE_PROFILE_V1" }
    for _, key in ipairs(PROFILE_KEYS) do
        local val = ReadKey(key)
        if val ~= nil then
            table.insert(lines, key .. "=" .. tostring(val))
        end
    end
    -- Also export account-wide module toggles
    if TA.db and TA.db.modules then
        for name, enabled in pairs(TA.db.modules) do
            table.insert(lines, "mod." .. name .. "=" .. tostring(enabled))
        end
    end
    return table.concat(lines, "\n")
end

--- Import a profile string, overwriting current settings.
--- @param str string — the profile data
--- @return boolean success, string message
function Settings:ImportProfile(str)
    if not str or str == "" then return false, "Empty profile string." end
    if not TA.charDB then return false, "Character data not loaded." end

    str = str:gsub("\r\n", "\n"):gsub("\r", "\n")
    local lines = { strsplit("\n", str) }
    if lines[1] ~= "TOONAGE_PROFILE_V1" then
        return false, "Invalid profile format (missing header)."
    end

    local allowedKeys = {}
    for _, k in ipairs(PROFILE_KEYS) do allowedKeys[k] = true end

    local applied = 0
    for i = 2, #lines do
        local line = lines[i]
        if line and line ~= "" then
            local key, val = line:match("^(.-)=(.+)$")
            if key and val then
                -- Parse value
                local parsed
                if val == "true" then parsed = true
                elseif val == "false" then parsed = false
                elseif tonumber(val) then parsed = tonumber(val)
                else parsed = val end

                -- Module toggles go to TA.db.modules (validated against known modules)
                if key:match("^mod%.") then
                    local modName = key:sub(5)
                    if type(parsed) == "boolean" and TA.db and TA.db.modules
                        and (TA.db.modules[modName] ~= nil or (TA.GetRegisteredModule and TA:GetRegisteredModule(modName))) then
                        TA.db.modules[modName] = parsed
                        applied = applied + 1
                    end
                elseif allowedKeys[key] then
                    WriteKey(key, parsed)
                    applied = applied + 1
                end
            end
        end
    end

    return true, applied .. " settings imported. /reload to apply fully."
end

--- Show a copy frame with the exported profile.
function Settings:ShowExportFrame()
    local text = self:ExportProfile()
    if text == "" then
        TA:Print(TA.LOG.OUTPUT, nil, "Nothing to export.")
        return
    end

    if TA.ShowCopyWindow then
        TA:ShowCopyWindow("ToonAge Profile Export", text)
        return
    end
    -- Reuse ErrorLog's copy frame pattern
    local EL = TA:GetModule("ErrorLog")
    if EL and EL.ShowCopyFrame then
        -- Temporarily override the format function
        local origFn = EL.FormatLog
        EL.FormatLog = function() return text end
        EL:ShowCopyFrame()
        EL.FormatLog = origFn
    else
        -- Fallback: print to chat
        TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge Profile Export]|r")
        TA:Raw(TA.LOG.OUTPUT, text)
    end
end

Settings.SlashCommands = {
    profile = function(self, args)
        args = args and args:lower():match("^%s*(.-)%s*$") or ""
        if args == "export" then
            self:ShowExportFrame()
        elseif args == "import" then
            TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r Paste your profile string into the edit box that appears.")
            TA:Raw(TA.LOG.OUTPUT, "|cFF888780Use /ta profile export on the source character to get the string.|r")
            -- Show import frame (simple editbox)
            self:ShowImportFrame()
        else
            TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge Profile]|r")
            TA:Raw(TA.LOG.OUTPUT, "  |cFFFFD100/ta profile export|r — copy settings to clipboard")
            TA:Raw(TA.LOG.OUTPUT, "  |cFFFFD100/ta profile import|r — paste settings from another character")
        end
    end,
}

--- Show an import frame (edit box for pasting).
function Settings:ShowImportFrame()
    if self._importFrame then self._importFrame:Show(); return end

    local f = CreateFrame("Frame", "TAProfileImportFrame", UIParent, "BackdropTemplate")
    f:SetSize(500, 300)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Buttons\\WHITE8X8", edgeSize=2})
    f:SetBackdropColor(0.06, 0.06, 0.08, 0.97)
    f:SetBackdropBorderColor(0.55, 0.40, 0.08, 1)

    local title = f:CreateFontString(nil, "OVERLAY")
    title:SetFont("Fonts\\FRIZQT__.TTF", 13, "OUTLINE")
    title:SetText("|cFFFFD100ToonAge|r — Import Profile")
    title:SetPoint("TOP", f, "TOP", 0, -12)

    local scroll = CreateFrame("ScrollFrame", "TAProfileImportScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -40)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -30, 50)

    local editBox = CreateFrame("EditBox", "TAProfileImportEditBox", scroll)
    editBox:SetMultiLine(true)
    editBox:SetAutoFocus(false)
    editBox:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
    editBox:SetTextColor(0.9, 0.9, 0.9, 1)
    editBox:SetWidth(math.max((scroll:GetWidth() or 0) - 10, 440))
    editBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(editBox)
    if type(UISpecialFrames) == "table" then
        tinsert(UISpecialFrames, "TAProfileImportFrame")
    end

    local importBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
    importBtn:SetSize(120, 28)
    importBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 12)
    importBtn:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Buttons\\WHITE8X8", edgeSize=1})
    importBtn:SetBackdropColor(0.05, 0.15, 0.05, 1)
    importBtn:SetBackdropBorderColor(0.20, 0.92, 0.40, 0.9)
    local btnLbl = importBtn:CreateFontString(nil, "OVERLAY")
    btnLbl:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
    btnLbl:SetText("|cFF4AFF7AImport|r")
    btnLbl:SetAllPoints(importBtn)
    btnLbl:SetJustifyH("CENTER")
    importBtn:SetScript("OnClick", function()
        local text = editBox:GetText()
        local ok, msg = Settings:ImportProfile(text)
        if ok then
            TA:Print(TA.LOG.OUTPUT, nil, "|cFF4AFF7A" .. msg .. "|r")
        else
            TA:Print(TA.LOG.ERROR, nil, msg)
        end
    end)

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(24, 24)
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -3, -3)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    self._importFrame = f
end

