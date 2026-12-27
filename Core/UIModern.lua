-- ToonAge/Core/UIModern.lua
-- Modernization layer: typography, backdrop helpers, animation utilities,
-- collapsible sections, and side-drawer integration.
--
-- Loaded AFTER Core/UI.lua (added to TOC below UI.lua).
-- All utilities hang off TA.Modern so modules can opt-in incrementally.

local TA = ToonAge
TA.Modern = TA.Modern or {}
local M = TA.Modern

-- =============================================================================
-- SECTION 1 — TYPOGRAPHY
-- =============================================================================
-- WoW ships several clean fonts. We pick sans-serif options that render well
-- at small sizes without looking dated. FRIZQT is the cleanest built-in sans.
-- NumberFont_OutlineThick_Mono_Small is monospace for data columns.

M.FONT_HEADER  = "Fonts\\FRIZQT__.TTF"   -- clean sans-serif, bold via OUTLINE
M.FONT_BODY    = "Fonts\\FRIZQT__.TTF"   -- same face, normal weight (no outline)
M.FONT_CAPTION = "Fonts\\FRIZQT__.TTF"   -- small captions
M.FONT_MONO    = "Fonts\\ARIALN.TTF"     -- monospace-like for numbers/data

-- Size hierarchy (establishes visual weight without relying on color alone)
M.SIZE_H1      = 14
M.SIZE_H2      = 12
M.SIZE_H3      = 11
M.SIZE_BODY    = 10
M.SIZE_CAPTION = 9
M.SIZE_TINY    = 8

-- Color palette — live-synced references to TA.Theme.active where available
local _T = TA.Theme and TA.Theme.active
M.CLR_TEXT_PRIMARY   = (_T and _T.text_primary)   or { 0.92, 0.90, 0.87, 1.00 }  -- warm white
M.CLR_TEXT_SECONDARY = (_T and _T.text_secondary) or { 0.62, 0.59, 0.55, 1.00 }  -- muted gray
M.CLR_TEXT_ACCENT    = (_T and _T.text_accent)    or { 0.40, 0.75, 1.00, 1.00 }  -- cool blue accent
M.CLR_TEXT_SUCCESS   = (_T and _T.text_success)   or { 0.30, 0.92, 0.40, 1.00 }  -- green
M.CLR_TEXT_WARNING   = (_T and _T.text_warning)   or { 1.00, 0.65, 0.20, 1.00 }  -- orange
M.CLR_TEXT_DANGER    = (_T and _T.text_danger)    or { 1.00, 0.35, 0.30, 1.00 }  -- red

-- =============================================================================
-- SECTION 2 — BACKDROP HELPERS
-- =============================================================================
-- Modern flat backdrops: slightly translucent, thin 1px borders, no textures.

M.BACKDROP_FLAT = {
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
}

--- Apply a modern translucent backdrop to a frame.
--- @param frame Frame - must inherit BackdropTemplate
--- @param style string|nil - "panel", "card", "input", "header", or nil (default panel)
function M:ApplyBackdrop(frame, style)
    if not frame or not frame.SetBackdrop then return end
    frame:SetBackdrop(self.BACKDROP_FLAT)

    if style == "card" then
        frame:SetBackdropColor(0.08, 0.08, 0.10, 0.92)
        frame:SetBackdropBorderColor(0.28, 0.28, 0.32, 0.60)
    elseif style == "input" then
        frame:SetBackdropColor(0.04, 0.04, 0.05, 0.95)
        frame:SetBackdropBorderColor(0.22, 0.22, 0.26, 0.50)
    elseif style == "header" then
        frame:SetBackdropColor(0.12, 0.12, 0.14, 0.96)
        frame:SetBackdropBorderColor(0.30, 0.30, 0.35, 0.50)
    elseif style == "success" then
        frame:SetBackdropColor(0.04, 0.10, 0.04, 0.92)
        frame:SetBackdropBorderColor(0.20, 0.80, 0.30, 0.55)
    elseif style == "danger" then
        frame:SetBackdropColor(0.10, 0.04, 0.04, 0.92)
        frame:SetBackdropBorderColor(0.90, 0.30, 0.25, 0.55)
    elseif style == "warning" then
        frame:SetBackdropColor(0.10, 0.07, 0.02, 0.92)
        frame:SetBackdropBorderColor(0.90, 0.60, 0.15, 0.50)
    else  -- "panel" / default
        frame:SetBackdropColor(0.06, 0.06, 0.08, 0.94)
        frame:SetBackdropBorderColor(0.24, 0.24, 0.28, 0.50)
    end
end


-- =============================================================================
-- SECTION 2B — DOUBLE-PANE GLASS BACKDROP
-- =============================================================================
-- The premium "frosted glass" look: a solid dark base layer for text readability,
-- a frosted texture overlay for depth, a crisp 1px opaque border, and a drop
-- shadow frame behind the panel for perceived elevation.
--
-- This is the primary styling call for all major panels (main frame, drawer,
-- options). Card-level elements should continue using M:ApplyBackdrop("card").

M.GLASS_BACKDROP_BASE = {
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
}

M.GLASS_BACKDROP_FROST = {
    bgFile   = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "",
    edgeSize = 0,
}

M.GLASS_SHADOW_BACKDROP = {
    bgFile   = "",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12,
}

--- Apply the double-pane frosted glass backdrop to a major panel frame.
--- Creates: base layer (solid dark) → frosted overlay → 1px opaque border → drop shadow.
--- @param frame Frame - must inherit BackdropTemplate
--- @param opts table|nil - optional overrides { noShadow=bool, baseTint={r,g,b,a}, frostTint={r,g,b,a} }
function M:ApplyGlassBackdrop(frame, opts)
    if not frame or not frame.SetBackdrop then return end
    opts = opts or {}

    local activeTheme = TA.Theme and TA.Theme.active
    local isModern = activeTheme and activeTheme.name == "modern_azeroth" and type(activeTheme.glass) == "table"

    -- ── Layer 1: Base backdrop ────────────────────────────────────────
    frame:SetBackdrop(self.GLASS_BACKDROP_BASE)
    local bt = opts.baseTint or (isModern and activeTheme.glass.shell_fill) or { 0.05, 0.05, 0.06, 0.90 }
    frame:SetBackdropColor(bt[1], bt[2], bt[3], bt[4])
    local bc = opts.borderColor or (isModern and (activeTheme.glass.shell_rim or activeTheme.glass.rim)) or { 0.30, 0.30, 0.35, 1.00 }
    frame:SetBackdropBorderColor(bc[1], bc[2], bc[3], bc[4])

    -- ── Layer 2: Frosted glass overlay texture (Classic glass only) ───
    -- Modern Azeroth uses a clean translucent shell (#0F171F @ 0.78) + top
    -- specular highlight + solid dark content/sidebar wells (zero glass-on-glass).
    if isModern or opts.noFrost then
        if frame._glassFrost then frame._glassFrost:Hide() end
    else
        if not frame._glassFrost then
            local frost = CreateFrame("Frame", nil, frame, "BackdropTemplate")
            frost:SetAllPoints(frame)
            frost:SetFrameLevel(frame:GetFrameLevel())
            frame._glassFrost = frost
        end
        frame._glassFrost:SetBackdrop(self.GLASS_BACKDROP_FROST)
        local ft = opts.frostTint or { 0.08, 0.08, 0.10, 0.60 }
        frame._glassFrost:SetBackdropColor(ft[1], ft[2], ft[3], ft[4])
        frame._glassFrost:Show()
    end

    -- ── Layer 3: Drop shadow (perceived elevation) ────────────────────
    if not opts.noShadow then
        if not frame._glassShadow then
            local shadow = CreateFrame("Frame", nil, frame, "BackdropTemplate")
            shadow:SetPoint("TOPLEFT", frame, "TOPLEFT", -4, 4)
            shadow:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 4, -4)
            shadow:SetFrameLevel(math.max(frame:GetFrameLevel() - 1, 0))
            frame._glassShadow = shadow
        end
        frame._glassShadow:SetBackdrop(self.GLASS_SHADOW_BACKDROP)
        frame._glassShadow:SetBackdropBorderColor(0, 0, 0, isModern and 0.65 or 0.70)
        frame._glassShadow:Show()
    elseif frame._glassShadow then
        frame._glassShadow:Hide()
    end
end

--- Remove glass backdrop layers (useful when switching styles dynamically).
function M:ClearGlassBackdrop(frame)
    if not frame then return end
    if frame._glassFrost then frame._glassFrost:Hide() end
    if frame._glassShadow then frame._glassShadow:Hide() end
end


--- Apply a colored glow border (2px inset glow texture around a frame).
--- Used for gear slot status indicators instead of text brackets.
--- @param frame Frame
--- @param r number
--- @param g number
--- @param b number
--- @param a number|nil
function M:ApplyGlowBorder(frame, r, g, b, a)
    a = a or 0.7
    if not frame._modernGlow then
        local glow = frame:CreateTexture(nil, "OVERLAY")
        glow:SetTexture("Interface\\Buttons\\WHITE8X8")
        glow:SetAllPoints(frame)
        glow:SetBlendMode("ADD")
        frame._modernGlow = glow

        -- Create inner mask to make it a border effect (inset by 2px)
        local mask = frame:CreateTexture(nil, "OVERLAY", nil, 1)
        mask:SetTexture("Interface\\Buttons\\WHITE8X8")
        mask:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
        mask:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
        frame._modernGlowMask = mask
    end
    frame._modernGlow:SetVertexColor(r, g, b, a * 0.35)
    frame._modernGlow:Show()
    -- The mask uses the frame's own backdrop color to punch through
    frame._modernGlowMask:SetVertexColor(0.06, 0.06, 0.08, 0.94)
    frame._modernGlowMask:Show()
end

--- Remove glow border from a frame.
function M:ClearGlowBorder(frame)
    if frame._modernGlow then frame._modernGlow:Hide() end
    if frame._modernGlowMask then frame._modernGlowMask:Hide() end
end

-- =============================================================================
-- SECTION 3 — GRADIENT STATUS STRIP
-- =============================================================================
-- A thin gradient bar at the bottom of a card frame indicating status at a glance.

--- Add a status gradient strip to the bottom of a frame.
--- @param frame Frame
--- @param status string - "ok", "warning", "danger", "upgrade"
--- @param height number|nil - defaults to 3
function M:ApplyStatusStrip(frame, status, height)
    height = height or 3
    if not frame._statusStrip then
        local strip = frame:CreateTexture(nil, "ARTWORK", nil, 2)
        strip:SetHeight(height)
        strip:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
        strip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
        frame._statusStrip = strip
    end

    local strip = frame._statusStrip
    strip:SetHeight(height)
    strip:Show()

    if status == "ok" then
        strip:SetGradient("HORIZONTAL",
            CreateColor(0.15, 0.70, 0.30, 0.8),
            CreateColor(0.15, 0.70, 0.30, 0.0))
    elseif status == "upgrade" then
        strip:SetGradient("HORIZONTAL",
            CreateColor(0.12, 1.00, 0.00, 0.9),
            CreateColor(0.12, 1.00, 0.00, 0.0))
    elseif status == "warning" then
        strip:SetGradient("HORIZONTAL",
            CreateColor(1.00, 0.65, 0.10, 0.8),
            CreateColor(1.00, 0.65, 0.10, 0.0))
    elseif status == "danger" then
        strip:SetGradient("HORIZONTAL",
            CreateColor(1.00, 0.30, 0.25, 0.9),
            CreateColor(1.00, 0.30, 0.25, 0.0))
    else
        strip:Hide()
    end
end

--- Remove status strip from a frame.
function M:ClearStatusStrip(frame)
    if frame._statusStrip then frame._statusStrip:Hide() end
end


-- =============================================================================
-- SECTION 4 — ANIMATION UTILITIES
-- =============================================================================
-- Smooth width/height transitions using WoW's AnimationGroup API.
-- These avoid the snap-open feel of raw Show()/Hide().

--- Animate a frame's width from current to target over duration seconds.
--- @param frame Frame
--- @param targetWidth number
--- @param duration number (seconds, default 0.25)
--- @param onFinish function|nil - callback when animation completes
function M:AnimateWidth(frame, targetWidth, duration, onFinish)
    duration = duration or 0.25
    local startWidth = frame:GetWidth()
    if (TA.Theme and TA.Theme.IsReducedMotion and TA.Theme:IsReducedMotion())
        or math.abs(startWidth - targetWidth) < 1 then
        frame:SetWidth(targetWidth)
        if onFinish then onFinish() end
        return
    end

    -- Kill any existing width animation on this frame
    if frame._widthAnimTicker then
        frame._widthAnimTicker:Cancel()
        frame._widthAnimTicker = nil
    end

    local elapsed = 0
    local TICK = 0.016  -- ~60fps
    frame._widthAnimTicker = C_Timer.NewTicker(TICK, function(ticker)
        elapsed = elapsed + TICK
        local progress = math.min(elapsed / duration, 1.0)
        -- Ease-out cubic for smooth deceleration
        local eased = 1 - (1 - progress) ^ 3
        local w = startWidth + (targetWidth - startWidth) * eased
        frame:SetWidth(w)
        if progress >= 1.0 then
            ticker:Cancel()
            frame._widthAnimTicker = nil
            frame:SetWidth(targetWidth)
            if onFinish then onFinish() end
        end
    end)
end

--- Animate a frame's height from current to target over duration seconds.
--- @param frame Frame
--- @param targetHeight number
--- @param duration number (seconds, default 0.20)
--- @param onFinish function|nil
function M:AnimateHeight(frame, targetHeight, duration, onFinish)
    duration = duration or 0.20
    local startHeight = frame:GetHeight()
    if (TA.Theme and TA.Theme.IsReducedMotion and TA.Theme:IsReducedMotion())
        or math.abs(startHeight - targetHeight) < 1 then
        frame:SetHeight(targetHeight)
        if onFinish then onFinish() end
        return
    end

    if frame._heightAnimTicker then
        frame._heightAnimTicker:Cancel()
        frame._heightAnimTicker = nil
    end

    local elapsed = 0
    local TICK = 0.016
    frame._heightAnimTicker = C_Timer.NewTicker(TICK, function(ticker)
        elapsed = elapsed + TICK
        local progress = math.min(elapsed / duration, 1.0)
        local eased = 1 - (1 - progress) ^ 3
        local h = startHeight + (targetHeight - startHeight) * eased
        frame:SetHeight(h)
        if progress >= 1.0 then
            ticker:Cancel()
            frame._heightAnimTicker = nil
            frame:SetHeight(targetHeight)
            if onFinish then onFinish() end
        end
    end)
end

--- Animate alpha (fade in/out).
--- @param frame Frame
--- @param targetAlpha number (0-1)
--- @param duration number
--- @param onFinish function|nil
function M:AnimateAlpha(frame, targetAlpha, duration, onFinish)
    duration = duration or 0.15
    if TA.Theme and TA.Theme.IsReducedMotion and TA.Theme:IsReducedMotion() then
        frame:SetAlpha(targetAlpha)
        if onFinish then onFinish() end
        return
    end
    local startAlpha = frame:GetAlpha()

    if frame._alphaAnimTicker then
        frame._alphaAnimTicker:Cancel()
        frame._alphaAnimTicker = nil
    end

    local elapsed = 0
    local TICK = 0.016
    frame._alphaAnimTicker = C_Timer.NewTicker(TICK, function(ticker)
        elapsed = elapsed + TICK
        local progress = math.min(elapsed / duration, 1.0)
        local eased = 1 - (1 - progress) ^ 3
        local a = startAlpha + (targetAlpha - startAlpha) * eased
        frame:SetAlpha(a)
        if progress >= 1.0 then
            ticker:Cancel()
            frame._alphaAnimTicker = nil
            frame:SetAlpha(targetAlpha)
            if onFinish then onFinish() end
        end
    end)
end


-- =============================================================================
-- SECTION 5 — COLLAPSIBLE SECTION (ACCORDION)
-- =============================================================================
-- Reusable widget: a clickable header that expands/collapses its content body.
-- Used in Character, Gear, and other tabs to save vertical space.
--
-- Usage:
--   local section = TA.Modern:CreateCollapsibleSection(parent, {
--       title       = "Secondary Stats",
--       width       = 400,
--       startOpen   = true,       -- optional, default true
--       contentHeight = 120,      -- optional fixed height, or omit for auto
--       anchorTo    = someFrame,  -- optional, what to anchor below
--       offsetY     = -8,         -- optional vertical offset from anchorTo
--   })
--   -- section.content is the child frame to parent your widgets into
--   -- section:SetCollapsed(true/false) to programmatically toggle
--   -- section:GetCollapsed() returns current state

--- @param parent Frame
--- @param opts table
--- @return table section object with .frame, .content, .header fields
function M:CreateCollapsibleSection(parent, opts)
    opts = opts or {}
    local title         = opts.title or "Section"
    local width         = opts.width or (parent:GetWidth() - 20)
    local startOpen     = opts.startOpen ~= false
    local contentHeight = opts.contentHeight or 80
    local HEADER_H      = 24
    local ANIM_DURATION = 0.18

    local function BuildContainer()
        local c = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        local h = CreateFrame("Button", nil, c, "BackdropTemplate")
        h:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
        local a = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        a:SetFont(self.FONT_BODY, self.SIZE_BODY, "OUTLINE")
        a:SetPoint("LEFT", h, "LEFT", 8, 0)
        local t = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        t:SetFont(self.FONT_HEADER, self.SIZE_H3, "OUTLINE")
        t:SetPoint("LEFT", a, "RIGHT", 6, 0)
        local body = CreateFrame("Frame", nil, c, "BackdropTemplate")
        body:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -1)
        c._header  = h
        c._arrow   = a
        c._titleF  = t
        c._content = body
        return c
    end

    local L = TA.Layout
    local container = (L and L.Acquire)
        and L:Acquire("modern_collapsible_section", parent, BuildContainer)
        or BuildContainer()
    local header  = container._header
    local arrow   = container._arrow
    local titleF  = container._titleF
    local content = container._content

    container:SetWidth(width)
    container:SetHeight(startOpen and (HEADER_H + contentHeight) or HEADER_H)
    container:ClearAllPoints()
    if opts.anchorTo then
        container:SetPoint("TOPLEFT", opts.anchorTo, "BOTTOMLEFT", 0, opts.offsetY or -8)
    end

    header:SetSize(width, HEADER_H)
    self:ApplyBackdrop(header, "header")

    arrow:SetTextColor(unpack(self.CLR_TEXT_SECONDARY))
    titleF:SetText(title)
    titleF:SetTextColor(unpack(self.CLR_TEXT_PRIMARY))

    content:SetSize(width, contentHeight)
    self:ApplyBackdrop(content, "card")

    -- State
    local section = {
        frame         = container,
        header        = header,
        content       = content,
        titleF        = titleF,
        arrow         = arrow,
        collapsed     = not startOpen,
        contentHeight = contentHeight,
    }

    local function UpdateVisual()
        if section.collapsed then
            arrow:SetText(ToonAge.Utils.Glyph("arrow"))
            content:Hide()
            container:SetHeight(HEADER_H)
        else
            arrow:SetText(ToonAge.Utils.Glyph("arrowDown"))
            content:Show()
            container:SetHeight(HEADER_H + section.contentHeight)
        end
    end

    function section:SetCollapsed(collapsed)
        self.collapsed = collapsed
        UpdateVisual()
    end

    function section:GetCollapsed()
        return self.collapsed
    end

    function section:SetContentHeight(h)
        self.contentHeight = h
        content:SetHeight(h)
        if not self.collapsed then
            container:SetHeight(HEADER_H + h)
        end
    end

    function section:Toggle()
        self.collapsed = not self.collapsed
        if self.collapsed then
            content:Hide()
            M:AnimateHeight(container, HEADER_H, ANIM_DURATION)
        else
            content:Show()
            M:AnimateHeight(container, HEADER_H + self.contentHeight, ANIM_DURATION)
        end
        if self.collapsed then
            arrow:SetText(ToonAge.Utils.Glyph("arrow"))
        else
            arrow:SetText(ToonAge.Utils.Glyph("arrowDown"))
        end
    end

    -- Click handler
    header:SetScript("OnClick", function() section:Toggle() end)

    -- Hover highlight
    header:SetScript("OnEnter", function()
        titleF:SetTextColor(unpack(M.CLR_TEXT_ACCENT))
    end)
    header:SetScript("OnLeave", function()
        titleF:SetTextColor(unpack(M.CLR_TEXT_PRIMARY))
    end)

    -- Initial state
    UpdateVisual()

    return section
end


-- =============================================================================
-- SECTION 6 — SIDE-DRAWER (QUEST TRACKER INTEGRATION)
-- =============================================================================
-- Anchors the QuestTracker to the right edge of ToonAgeFrame as a slide-out
-- drawer with a toggle arrow button. Eliminates the floating window clutter.
--
-- Architecture:
--   - A drawer frame is created, anchored to the RIGHT edge of ToonAgeFrame.
--   - A toggle button sits on the border between main frame and drawer.
--   - When toggled open, the drawer slides out with AnimateWidth.
--   - QuestTracker renders its content into the drawer's scroll child.
--   - When the main frame is hidden, the drawer hides too.

M.DRAWER_WIDTH    = 280
M.DRAWER_MIN_W    = 0     -- collapsed width
M.DRAWER_ANIM_DUR = 0.25

--- Initialize the side-drawer system. Called once from TA:InitUI() after
--- the main frame exists.
function M:InitDrawer()
    local mainFrame = TA.UI
    if not mainFrame then return end
    if self.drawer then return end  -- already initialized

    -- The drawer only exists where the Guide tab does: a client whose profile
    -- includes it AND that has guide content with steps (Retail today). TBC
    -- Anniversary has no Guide tab; Mists has one but no guides yet.
    if TA.IsTabAvailable and not TA:IsTabAvailable("guide") then
        self._guideDisabled = true
        return nil
    end

    -- ── Drawer frame ──────────────────────────────────────────────────
    local drawer = CreateFrame("Frame", "ToonAgeDrawer", mainFrame, "BackdropTemplate")
    drawer:SetPoint("TOPLEFT", mainFrame, "TOPRIGHT", 0, 0)
    drawer:SetPoint("BOTTOMLEFT", mainFrame, "BOTTOMRIGHT", 0, 0)
    drawer:SetWidth(self.DRAWER_WIDTH)
    self:ApplyGlassBackdrop(drawer)
    drawer:SetFrameStrata("HIGH")
    drawer:SetClampedToScreen(true)

    -- Drawer title bar
    local drawerTitle = CreateFrame("Frame", nil, drawer, "BackdropTemplate")
    drawerTitle:SetPoint("TOPLEFT", drawer, "TOPLEFT", 0, 0)
    drawerTitle:SetPoint("TOPRIGHT", drawer, "TOPRIGHT", 0, 0)
    drawerTitle:SetHeight(28)
    self:ApplyBackdrop(drawerTitle, "header")

    local drawerLabel = drawerTitle:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    drawerLabel:SetFont(self.FONT_HEADER, self.SIZE_H3, "OUTLINE")
    drawerLabel:SetText("Guide Tracker")
    drawerLabel:SetTextColor(unpack(self.CLR_TEXT_PRIMARY))
    drawerLabel:SetPoint("LEFT", drawerTitle, "LEFT", 10, 0)

    -- Arrow toggle button (top-right of drawer title bar)
    local arrowBtn = CreateFrame("Button", nil, drawerTitle, "BackdropTemplate")
    arrowBtn:SetSize(54, 20)
    arrowBtn:SetPoint("RIGHT", drawerTitle, "RIGHT", -6, 0)
    self:ApplyBackdrop(arrowBtn, "card")

    local arrowLbl = arrowBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    arrowLbl:SetFont(self.FONT_BODY, self.SIZE_CAPTION, "OUTLINE")
    arrowLbl:SetAllPoints(arrowBtn)
    arrowLbl:SetJustifyH("CENTER")
    arrowLbl:SetJustifyV("MIDDLE")
    arrowLbl:SetTextColor(unpack(self.CLR_TEXT_ACCENT))
    arrowLbl:SetText(("Show " .. ToonAge.Utils.Glyph("arrowUp")))

    local function UpdateArrowBtnLabel()
        local Arrow = TA:GetModule("Arrow")
        if Arrow and Arrow.frame and Arrow.frame:IsVisible() then
            arrowLbl:SetText(("Hide " .. ToonAge.Utils.Glyph("arrowUp")))
        else
            arrowLbl:SetText(("Show " .. ToonAge.Utils.Glyph("arrowUp")))
        end
    end

    arrowBtn:SetScript("OnClick", function()
        local Arrow = TA:GetModule("Arrow")
        if Arrow and Arrow.Toggle then
            Arrow:Toggle()
        end
        UpdateArrowBtnLabel()
    end)
    arrowBtn:SetScript("OnEnter", function(f)
        arrowLbl:SetTextColor(1, 1, 1, 1)
        GameTooltip:SetOwner(f, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Toggle Arrow", 1, 0.82, 0)
        GameTooltip:AddLine("Show/hide the HUD navigation arrow", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    arrowBtn:SetScript("OnLeave", function()
        arrowLbl:SetTextColor(unpack(M.CLR_TEXT_ACCENT))
        GameTooltip:Hide()
    end)

    -- Update label on show (in case arrow state changed while drawer was closed)
    drawer:HookScript("OnShow", function() UpdateArrowBtnLabel() end)
    C_Timer.After(0.1, UpdateArrowBtnLabel)

    -- Drawer scroll area (QuestTracker renders here)
    local drawerScroll = CreateFrame("ScrollFrame", "TADrawerScrollFrame", drawer, "UIPanelScrollFrameTemplate")
    drawerScroll:SetPoint("TOPLEFT", drawerTitle, "BOTTOMLEFT", 4, -4)
    drawerScroll:SetPoint("BOTTOMRIGHT", drawer, "BOTTOMRIGHT", -20, 4)

    local drawerChild = CreateFrame("Frame", nil, drawerScroll)
    drawerChild:SetSize(self.DRAWER_WIDTH - 28, 400)
    drawerScroll:SetScrollChild(drawerChild)

    -- ── Toggle button (sits outside the right edge — never overlaps drawer content) ──
    local toggle = CreateFrame("Button", nil, mainFrame, "BackdropTemplate")
    toggle:SetSize(18, 48)
    toggle:SetFrameStrata("HIGH")
    toggle:SetFrameLevel(mainFrame:GetFrameLevel() + 10)
    self:ApplyBackdrop(toggle, "header")

    local toggleArrow = toggle:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    toggleArrow:SetFont(self.FONT_BODY, 14, "OUTLINE")
    toggleArrow:SetAllPoints(toggle)
    toggleArrow:SetJustifyH("CENTER")
    toggleArrow:SetJustifyV("MIDDLE")
    toggleArrow:SetTextColor(unpack(self.CLR_TEXT_SECONDARY))

    -- State
    local isOpen = true

    local function UpdateToggleArrow()
        toggle:ClearAllPoints()
        if isOpen and drawer:IsShown() then
            toggle:SetPoint("LEFT", drawer, "RIGHT", 0, 0)
            toggleArrow:SetText(ToonAge.Utils.Glyph("arrowLeft"))
        else
            toggle:SetPoint("LEFT", mainFrame, "RIGHT", 0, 0)
            toggleArrow:SetText(ToonAge.Utils.Glyph("arrow"))
        end
    end

    local function SetDrawerOpen(open)
        isOpen = open
        if open then
            drawer:Show()
            drawer:SetAlpha(0)
            UpdateToggleArrow()
            self:AnimateWidth(drawer, self.DRAWER_WIDTH, self.DRAWER_ANIM_DUR)
            self:AnimateAlpha(drawer, 1.0, self.DRAWER_ANIM_DUR)
        else
            self:AnimateWidth(drawer, self.DRAWER_MIN_W, self.DRAWER_ANIM_DUR, function()
                drawer:Hide()
                UpdateToggleArrow()
            end)
            self:AnimateAlpha(drawer, 0, self.DRAWER_ANIM_DUR * 0.8)
            UpdateToggleArrow()
        end

        -- Persist state
        if TA.db then
            TA.db.drawerOpen = open
        end
    end

    toggle:SetScript("OnClick", function()
        SetDrawerOpen(not isOpen)
    end)
    toggle:SetScript("OnEnter", function(btn)
        toggleArrow:SetTextColor(unpack(M.CLR_TEXT_ACCENT))
        if GameTooltip and GameTooltip.SetOwner then
            GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
            GameTooltip:SetText(isOpen and "Collapse Guide Tracker" or "Expand Guide Tracker", 1, 0.82, 0)
            GameTooltip:Show()
        end
    end)
    toggle:SetScript("OnLeave", function()
        toggleArrow:SetTextColor(unpack(M.CLR_TEXT_SECONDARY))
        if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
    end)

    -- Keep edge handle synced whenever the drawer is shown/hidden externally
    drawer:HookScript("OnShow", function() UpdateToggleArrow() end)
    drawer:HookScript("OnHide", function() UpdateToggleArrow() end)

    -- Restore state from DB
    local savedOpen = TA.db and TA.db.drawerOpen
    if savedOpen == nil then savedOpen = true end
    isOpen = savedOpen
    if not isOpen then
        drawer:SetWidth(self.DRAWER_MIN_W)
        drawer:Hide()
    end
    UpdateToggleArrow()

    -- Hide drawer when main frame hides
    mainFrame:HookScript("OnHide", function()
        drawer:Hide()
    end)
    mainFrame:HookScript("OnShow", function()
        if isOpen and not TA._drawerSuppressed and not M._guideDisabled then
            drawer:Show()
            drawer:SetWidth(M.DRAWER_WIDTH)
            drawer:SetAlpha(1)
        end
    end)

    -- Store references
    self.drawer       = drawer
    self.drawerScroll = drawerScroll
    self.drawerChild  = drawerChild
    self.drawerToggle = toggle
    self.SetDrawerOpen = SetDrawerOpen
    self:UpdateDrawerAvailability()

    -- ── Activate QuestTracker drawer mode ─────────────────────────────
    -- QT:Init() runs before InitDrawer (modules init before UI), so the
    -- drawer-mode activation must happen here, after the drawer exists.
    if TA.db and TA.db.useUnifiedUI then
        local QT = TA:GetModule("QuestTracker")
        if QT and QT.InitDrawerMode then
            QT:InitDrawerMode()
        end
    end

    return drawer
end

--- Hides the drawer and its edge toggle when the Guide tab is switched off in
--- options (or doesn't exist on this client); restores them when it's back on.
function M:UpdateDrawerAvailability()
    local enabled = (not TA.IsTabEnabled) or TA:IsTabEnabled("guide")
    self._guideDisabled = not enabled
    if not self.drawer then return end
    if enabled then
        if self.drawerToggle then self.drawerToggle:Show() end
        local open = not (TA.db and TA.db.drawerOpen == false)
        if open and TA.UI and TA.UI:IsVisible() and not TA._drawerSuppressed then
            self.drawer:Show()
            self.drawer:SetWidth(self.DRAWER_WIDTH)
            self.drawer:SetAlpha(1)
        end
    else
        self.drawer:Hide()
        if self.drawerToggle then self.drawerToggle:Hide() end
    end
end

--- Get the drawer content frame (for QuestTracker to render into).
--- Returns nil if drawer not initialized or the unified UI is disabled.
function M:GetDrawerContent()
    if not self.drawer then return nil end
    return self.drawerChild
end

--- Rebuild the drawer scroll child (pooled so redraws leak 0 frames).
function M:RebuildDrawerChild()
    if not self.drawerScroll then return nil end
    self._drawerChildPool = self._drawerChildPool or {}
    local old = self.drawerScroll:GetScrollChild()
    if old then
        if TA.Layout and TA.Layout.ReleasePane then
            pcall(TA.Layout.ReleasePane, TA.Layout, old)
        end
        old:Hide()
        for _, region in ipairs({ old:GetRegions() }) do
            region:Hide()
            if region.SetText then region:SetText("") end
        end
        local inCombat = (type(InCombatLockdown) == "function") and InCombatLockdown()
        local heldSecure = false
        for _, c in ipairs({ old:GetChildren() }) do
            if c._laSecure and inCombat then
                heldSecure = true
            else
                c:Hide()
                c:SetParent(nil)
            end
        end
        if not heldSecure then
            old:SetParent(nil)
            self._drawerChildPool[#self._drawerChildPool + 1] = old
        end
    end
    local child = table.remove(self._drawerChildPool)
    if child then
        child:SetParent(self.drawerScroll)
        child:SetSize(self.DRAWER_WIDTH - 28, 1)
        child:Show()
        for _, region in ipairs({ child:GetRegions() }) do
            region:Hide()
            if region.SetText then region:SetText("") end
        end
        local inCombat = (type(InCombatLockdown) == "function") and InCombatLockdown()
        for _, c in ipairs({ child:GetChildren() }) do
            if not (c._laSecure and inCombat) then
                c:Hide()
                c:SetParent(nil)
            end
        end
    else
        child = CreateFrame("Frame", nil, self.drawerScroll)
        child:SetSize(self.DRAWER_WIDTH - 28, 1)
    end
    child._laPane = true
    self.drawerScroll:SetScrollChild(child)
    self.drawerScroll:SetVerticalScroll(0)
    self.drawerChild = child
    return child
end


-- =============================================================================
-- SECTION 7 — TYPOGRAPHY HELPERS
-- =============================================================================
-- Shorthand functions for creating consistently-styled FontStrings.

--- Create a header FontString (bold, larger).
--- @param parent Frame
--- @param text string
--- @param level number|nil - 1, 2, or 3 (default 2)
--- @return FontString
function M:CreateHeader(parent, text, level)
    level = level or 2
    local size = (level == 1) and self.SIZE_H1
              or (level == 2) and self.SIZE_H2
              or self.SIZE_H3
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetFont(self.FONT_HEADER, size, "OUTLINE")
    fs:SetText(text)
    fs:SetTextColor(unpack(self.CLR_TEXT_PRIMARY))
    return fs
end

--- Create a body text FontString (regular weight).
--- @param parent Frame
--- @param text string
--- @return FontString
function M:CreateBody(parent, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetFont(self.FONT_BODY, self.SIZE_BODY, "OUTLINE")
    fs:SetText(text or "")
    fs:SetTextColor(unpack(self.CLR_TEXT_PRIMARY))
    return fs
end

--- Create a caption FontString (small, muted).
--- @param parent Frame
--- @param text string
--- @return FontString
function M:CreateCaption(parent, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetFont(self.FONT_CAPTION, self.SIZE_CAPTION, "OUTLINE")
    fs:SetText(text or "")
    fs:SetTextColor(unpack(self.CLR_TEXT_SECONDARY))
    return fs
end

--- Create a data/number FontString (monospace-like).
--- @param parent Frame
--- @param text string
--- @return FontString
function M:CreateData(parent, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetFont(self.FONT_MONO, self.SIZE_BODY, "OUTLINE")
    fs:SetText(text or "")
    fs:SetTextColor(unpack(self.CLR_TEXT_PRIMARY))
    return fs
end

--- Create a status indicator FontString (colored by status).
--- @param parent Frame
--- @param text string
--- @param status string - "ok", "warning", "danger", "upgrade"
--- @return FontString
function M:CreateStatus(parent, text, status)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetFont(self.FONT_BODY, self.SIZE_CAPTION, "OUTLINE")
    fs:SetText(text or "")
    local clr = self.CLR_TEXT_PRIMARY
    if status == "ok"      then clr = self.CLR_TEXT_SUCCESS end
    if status == "warning" then clr = self.CLR_TEXT_WARNING end
    if status == "danger"  then clr = self.CLR_TEXT_DANGER  end
    if status == "upgrade" then clr = self.CLR_TEXT_SUCCESS end
    fs:SetTextColor(unpack(clr))
    return fs
end

-- =============================================================================
-- SECTION 8 — UNIFIED COMPONENT FACTORY
-- =============================================================================
-- Standardized UI components for all tabs. Every module Render() should prefer
-- these over hand-rolling backdrops, font strings, and rows. This ensures:
--   1. Consistent 14px side padding
--   2. Consistent 8px row spacing
--   3. Same typography hierarchy everywhere
--   4. Same hover/click behavior
--   5. Same color language
--
-- Usage pattern inside a Render():
--   local UI = TA.Modern
--   local y = UI:SectionHeader(content, y, w, "GREAT VAULT")
--   local card, y = UI:InfoCard(content, y, w, { ... })
--   local row, y = UI:DataRow(content, y, w, { ... })

local PAD  = 14
local RPAD = 8

--- Section header — uppercase gold text with a separator line below.
--- @param parent Frame
--- @param y number current vertical offset
--- @param w number available width
--- @param title string
--- @return number newY
function M:SectionHeader(parent, y, w, title)
    local hdr = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hdr:SetFont(self.FONT_HEADER, self.SIZE_H2, "OUTLINE")
    hdr:SetText(title)
    hdr:SetTextColor(1.00, 0.82, 0.00, 1)
    hdr:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, y)
    y = y - 16

    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT",  parent, "TOPLEFT",  PAD, y)
    line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -PAD, y)
    line:SetColorTexture(0.55, 0.40, 0.08, 0.25)
    y = y - RPAD

    return y
end

--- Sub-header — smaller, muted, no separator.
--- @return number newY
function M:SubHeader(parent, y, w, title)
    local hdr = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hdr:SetFont(self.FONT_HEADER, self.SIZE_H3, "OUTLINE")
    hdr:SetText(title)
    hdr:SetTextColor(0.55, 0.40, 0.08, 1)
    hdr:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, y)
    return y - 16
end

--- Info card — a styled container frame for a group of related content.
--- Returns the card frame and the new Y offset below it.
--- @param parent Frame
--- @param y number
--- @param w number
--- @param opts table { height=N, style="card"|"success"|"warning"|"danger" }
--- @return Frame card, number newY
function M:InfoCard(parent, y, w, opts)
    opts = opts or {}
    local h = opts.height or 48

    local card = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    card:SetSize(w - PAD * 2, h)
    card:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, y)
    self:ApplyBackdrop(card, opts.style or "card")

    return card, y - h - RPAD
end

--- Data row — a single-line key/value display with optional status color.
--- @param parent Frame
--- @param y number
--- @param w number
--- @param opts table { label=str, value=str, status="ok"|"warning"|"danger"|nil }
--- @return Frame row, number newY
function M:DataRow(parent, y, w, opts)
    opts = opts or {}
    local rowH = 22

    local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    row:SetSize(w - PAD * 2, rowH)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, y)
    row:SetBackdrop(self.BACKDROP_FLAT)
    row:SetBackdropColor(0.05, 0.05, 0.06, 0.8)
    row:SetBackdropBorderColor(0.20, 0.20, 0.22, 0.4)

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetFont(self.FONT_BODY, self.SIZE_BODY, "")
    label:SetText(opts.label or "")
    label:SetTextColor(unpack(self.CLR_TEXT_SECONDARY))
    label:SetPoint("LEFT", row, "LEFT", 10, 0)

    local value = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    value:SetFont(self.FONT_MONO, self.SIZE_BODY, "OUTLINE")
    value:SetText(opts.value or "")
    value:SetPoint("RIGHT", row, "RIGHT", -10, 0)

    if opts.status == "ok" then
        value:SetTextColor(unpack(self.CLR_TEXT_SUCCESS))
    elseif opts.status == "warning" then
        value:SetTextColor(unpack(self.CLR_TEXT_WARNING))
    elseif opts.status == "danger" then
        value:SetTextColor(unpack(self.CLR_TEXT_DANGER))
    else
        value:SetTextColor(unpack(self.CLR_TEXT_PRIMARY))
    end

    return row, y - rowH - 4
end

--- Progress bar — a horizontal fill bar with label and percentage.
--- @param parent Frame
--- @param y number
--- @param w number
--- @param opts table { label=str, current=N, max=N, color={r,g,b} }
--- @return Frame bar, number newY
function M:ProgressBar(parent, y, w, opts)
    opts = opts or {}
    local barH = 26
    local barW = w - PAD * 2

    local container = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    container:SetSize(barW, barH)
    container:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, y)
    container:SetBackdrop(self.BACKDROP_FLAT)
    container:SetBackdropColor(0.04, 0.04, 0.05, 0.9)
    container:SetBackdropBorderColor(0.20, 0.20, 0.22, 0.4)

    -- Label
    local label = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetFont(self.FONT_BODY, self.SIZE_CAPTION, "")
    label:SetText(opts.label or "")
    label:SetTextColor(unpack(self.CLR_TEXT_SECONDARY))
    label:SetPoint("TOPLEFT", container, "TOPLEFT", 8, -3)

    -- Fill
    local current = opts.current or 0
    local max = opts.max or 1
    local pct = max > 0 and math.min(1, current / max) or 0
    local fillW = math.max(2, math.floor((barW - 4) * pct))
    local clr = opts.color or { 0.40, 0.75, 1.00 }

    local fill = container:CreateTexture(nil, "ARTWORK")
    fill:SetSize(fillW, 6)
    fill:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", 2, 4)
    fill:SetColorTexture(clr[1], clr[2], clr[3], 0.9)

    -- Percentage text
    local pctF = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pctF:SetFont(self.FONT_MONO, self.SIZE_CAPTION, "OUTLINE")
    pctF:SetText(math.floor(pct * 100) .. "%")
    pctF:SetTextColor(unpack(self.CLR_TEXT_PRIMARY))
    pctF:SetPoint("RIGHT", container, "RIGHT", -8, 0)

    return container, y - barH - 4
end

--- Clickable action button — styled consistent with the addon's look.
--- @param parent Frame
--- @param y number
--- @param w number
--- @param opts table { text=str, onClick=fn, style="primary"|"secondary"|"danger" }
--- @return Button btn, number newY
function M:ActionButton(parent, y, w, opts)
    opts = opts or {}
    local btnH = 28
    local btnW = opts.width or (w - PAD * 2)

    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(btnW, btnH)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, y)

    local style = opts.style or "primary"
    if style == "primary" then
        self:ApplyBackdrop(btn, "success")
    elseif style == "danger" then
        self:ApplyBackdrop(btn, "danger")
    else
        self:ApplyBackdrop(btn, "card")
    end

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetFont(self.FONT_HEADER, self.SIZE_BODY, "OUTLINE")
    label:SetText(opts.text or "Button")
    label:SetAllPoints(btn)
    label:SetJustifyH("CENTER")

    if style == "primary" then
        label:SetTextColor(unpack(self.CLR_TEXT_SUCCESS))
    elseif style == "danger" then
        label:SetTextColor(unpack(self.CLR_TEXT_DANGER))
    else
        label:SetTextColor(unpack(self.CLR_TEXT_PRIMARY))
    end

    if opts.onClick then
        btn:SetScript("OnClick", opts.onClick)
    end

    -- Hover feedback
    btn:SetScript("OnEnter", function(f)
        f:SetBackdropColor(0.12, 0.12, 0.14, 1)
        label:SetTextColor(1, 1, 1, 1)
    end)
    btn:SetScript("OnLeave", function(f)
        if style == "primary" then
            M:ApplyBackdrop(f, "success")
            label:SetTextColor(unpack(M.CLR_TEXT_SUCCESS))
        elseif style == "danger" then
            M:ApplyBackdrop(f, "danger")
            label:SetTextColor(unpack(M.CLR_TEXT_DANGER))
        else
            M:ApplyBackdrop(f, "card")
            label:SetTextColor(unpack(M.CLR_TEXT_PRIMARY))
        end
    end)

    return btn, y - btnH - RPAD
end

--- Badge/chip — a small inline tag element.
--- @param parent Frame or FontString (for inline anchoring)
--- @param text string
--- @param color table {r,g,b}
--- @return FontString badge
function M:Badge(parent, text, color)
    color = color or self.CLR_TEXT_ACCENT
    local badge = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    badge:SetFont(self.FONT_CAPTION, self.SIZE_TINY, "OUTLINE")
    badge:SetText(text)
    badge:SetTextColor(color[1], color[2], color[3], 1)
    return badge
end

--- Divider — a thin horizontal line for visual separation.
--- @param parent Frame
--- @param y number
--- @param w number
--- @return number newY
function M:Divider(parent, y, w)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT",  parent, "TOPLEFT",  PAD, y)
    line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -PAD, y)
    line:SetColorTexture(0.25, 0.25, 0.28, 0.3)
    return y - 6
end

--- Spacer — just returns a new Y with padding.
--- @param y number
--- @param amount number|nil (default 8)
--- @return number newY
function M:Spacer(y, amount)
    return y - (amount or RPAD)
end

--- Empty state message — centered muted text for tabs with no content.
--- @param parent Frame
--- @param text string
function M:EmptyState(parent, text)
    local msg = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    msg:SetFont(self.FONT_BODY, self.SIZE_H3, "")
    msg:SetText(text)
    msg:SetTextColor(unpack(self.CLR_TEXT_SECONDARY))
    msg:SetPoint("CENTER", parent, "CENTER", 0, 20)
    msg:SetWidth(parent:GetWidth() - 60)
    msg:SetWordWrap(true)
    msg:SetJustifyH("CENTER")
    return msg
end
