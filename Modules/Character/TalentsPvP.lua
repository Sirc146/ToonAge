-- ToonAge/Modules/Character/TalentsPvP.lua
-- Modern Azeroth PvP Advisor (Retail 12.x):
--   * Owns ONLY what is uniquely PvP: War Mode status, 3 live equipped PvP
--     talent slots, live available PvP talents 2-column grid, and class matchups.
--   * Drops duplicate Class/Spec/Hero vertical text lists (which live visually
--     in Sandbox Planner) and eliminates stale "Unknown / Unknown" rows.
--   * 100% pooled via Core/Layout.lua (0 frame/region leaks on redraw).
--   * Accessed via Talents -> PvP or /ta pvp.

local TA = ToonAge
local PVPD  = nil
local PVPMD = nil

local TalentsPvP = {}
TA:RegisterModule("TalentsPvP", TalentsPvP)

TalentsPvP.frames      = {}
TalentsPvP.activePanel = "pvp"   -- "pvp" | "matchups"
TalentsPvP.specID      = nil

-- ── Theme Helpers ────────────────────────────────────────────────────────────

local function Theme()
    local a = TA.Theme and TA.Theme.active
    local s = a and a.surface
    local ac = a and a.accent
    return {
        font      = (a and a.font) or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
        card      = (s and s.card) or { 0.071, 0.090, 0.122, 0.96 },
        well      = (s and s.content) or { 0.043, 0.055, 0.071, 0.96 },
        border    = (s and s.well_border) or { 0.290, 0.322, 0.361, 0.45 },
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

local function Try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f = pcall(fn, ...)
    if not ok then return nil end
    return a, b, c, d, e, f
end

local function IsSecret(v)
    if v == nil then return false end
    if type(issecretvalue) == "function" then
        local ok, sec = pcall(issecretvalue, v)
        if ok and sec == true then return true end
    end
    return false
end

local function PlainStr(v)
    if v == nil or IsSecret(v) then return nil end
    if type(v) == "string" then return v end
    local ok, s = pcall(tostring, v)
    return (ok and type(s) == "string") and s or nil
end

local function ClassDisplayName(classToken)
    local names = LOCALIZED_CLASS_NAMES_MALE
    return (names and names[classToken]) or tostring(classToken or "")
end

local function ColorizeClass(classToken)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken]
    local label = ClassDisplayName(classToken)
    if c and c.colorStr then
        return "|c" .. c.colorStr .. label .. "|r"
    end
    return "|cFFC9A46C" .. label .. "|r"
end

local function RefreshTalents()
    if TA.QueueUIRefresh then
        TA:QueueUIRefresh("TALENTS_PVP_REFRESH")
    elseif TA.UI and TA.UI.Refresh then
        TA.UI:Refresh()
    elseif TA.UI and TA.UI.contentChild then
        if TA.Layout and TA.Layout.ReleasePane then
            TA.Layout:ReleasePane(TA.UI.contentChild)
        end
        local TMod = TA:GetModule("Talents")
        if TMod and TMod.Render then
            TMod:Render(TA.UI.contentChild, TA.UI.sideChild)
        end
    end
end

-- ── Live PvP Talent Reads (Retail-safe, zero removed globals) ────────────────

local function ReadPvPTalentMeta(talentID)
    if not talentID or type(GetPvpTalentInfoByID) ~= "function" then
        return nil
    end
    local r1, r2, r3, r4, _, r6 = Try(GetPvpTalentInfoByID, talentID)
    if not r1 then return nil end
    local name, icon, selected, spellID
    if type(r1) == "table" then
        spellID  = r1.spellID
        name     = PlainStr(r1.name)
        icon     = r1.icon
        selected = r1.selected == true
    else
        name     = PlainStr(r2)
        icon     = r3
        selected = r4 == true
        spellID  = r6
    end
    if (not name or name == "") and spellID and C_Spell and type(C_Spell.GetSpellInfo) == "function" then
        local sp = Try(C_Spell.GetSpellInfo, spellID)
        if type(sp) == "table" then
            name = PlainStr(sp.name)
            icon = icon or sp.iconID
        end
    end
    if not name or name == "" then return nil end
    return {
        talentID = talentID,
        spellID  = spellID,
        name     = name,
        icon     = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
        selected = selected,
    }
end

local function ReadEquippedPvPTalents()
    local slots = { false, false, false }
    if not (C_SpecializationInfo and type(C_SpecializationInfo.GetAllSelectedPvpTalentIDs) == "function") then
        return slots
    end
    local ids = Try(C_SpecializationInfo.GetAllSelectedPvpTalentIDs)
    if type(ids) ~= "table" then return slots end
    for i = 1, 3 do
        local tid = ids[i]
        if tid and tid > 0 then
            local meta = ReadPvPTalentMeta(tid)
            if meta then
                meta.selected = true
                slots[i] = meta
            end
        end
    end
    return slots
end

local function ReadAvailablePvPTalents(equippedSlots)
    local out, seen = {}, {}
    local eqSet = {}
    for i = 1, 3 do
        if type(equippedSlots[i]) == "table" and equippedSlots[i].talentID then
            eqSet[equippedSlots[i].talentID] = true
        end
    end
    if not (C_SpecializationInfo and type(C_SpecializationInfo.GetPvpTalentSlotInfo) == "function") then
        return out
    end
    for slot = 1, 3 do
        local info = Try(C_SpecializationInfo.GetPvpTalentSlotInfo, slot)
        if type(info) == "table" and type(info.availableTalentIDs) == "table" then
            for _, tid in ipairs(info.availableTalentIDs) do
                if tid and not seen[tid] then
                    seen[tid] = true
                    local meta = ReadPvPTalentMeta(tid)
                    if meta then
                        if eqSet[tid] then meta.selected = true end
                        out[#out + 1] = meta
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.selected ~= b.selected then return a.selected end
        return a.name < b.name
    end)
    return out
end

local function IsWarModeOn()
    if C_PvP and type(C_PvP.IsWarModeDesired) == "function" then
        return Try(C_PvP.IsWarModeDesired) == true
    end
    return nil
end

-- ── Main Render ──────────────────────────────────────────────────────────────

function TalentsPvP:Render(content, _, startY)
    self:Hide()
    self.frames = {}

    PVPD  = TA.Data and TA.Data.TalentsPvP
    PVPMD = TA.Data and TA.Data.PvPMatchups

    local L = TA.Layout
    local t = Theme()
    local padL = 12
    local y = startY or -10
    local w = math.max((content:GetWidth() or 640) - 24, 300)

    local function Track(f)
        if f and not f._laKind and not f._laRegion then
            self.frames[#self.frames + 1] = f
        end
        return f
    end

    local specIndex = (type(GetSpecialization) == "function") and Try(GetSpecialization)
    if not specIndex then
        local fs = (L and L.AcquireFontString) and L:AcquireFontString(content, "OVERLAY")
            or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetFont(t.font, 10, "")
        fs:SetText("Specialization data unavailable right now.")
        SetTC(fs, t.dim)
        fs:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        Track(fs)
        content:SetHeight(math.abs(y) + 40)
        return
    end
    local specID, specName = Try(GetSpecializationInfo, specIndex)
    if not specID then return end
    self.specID = specID

    if self.activePanel ~= "pvp" and self.activePanel ~= "matchups" then
        self.activePanel = "pvp"
    end

    -- ── War Mode & Hero Reference Card ───────────────────────────────────
    local pvpData = (PVPD and PVPD.GetForSpec) and Try(PVPD.GetForSpec, PVPD, specID)
    local wm = IsWarModeOn()
    local function BuildStatusCard()
        local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
        f._stripe = f:CreateTexture(nil, "OVERLAY")
        f._stripe:SetWidth(3)
        f._stripe:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
        f._stripe:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
        f._title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._title:SetFont(t.font, 11, "OUTLINE")
        f._title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -8)
        f._sub = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._sub:SetFont(t.font, 9, "")
        f._sub:SetPoint("TOPLEFT", f._title, "BOTTOMLEFT", 0, -2)
        f._sbBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
        f._sbBtn:SetSize(106, 24)
        f._sbBtn:SetPoint("RIGHT", f, "RIGHT", -10, 0)
        f._sbLbl = f._sbBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._sbLbl:SetFont(t.font, 9, "OUTLINE")
        f._sbLbl:SetText("Open Sandbox")
        f._sbLbl:SetAllPoints(f._sbBtn)
        f._sbLbl:SetJustifyH("CENTER")
        return f
    end
    local scard = (L and L.Acquire) and L:Acquire("retail_pvp_status_card", content, BuildStatusCard) or BuildStatusCard()
    scard:SetSize(w, 46)
    scard:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    SetBD(scard, t.card, wm and t.ok or t.border)
    SetCT(scard._stripe, wm and t.ok or t.accent)

    local wmTxt = (wm == true) and "|cFF46C86AWar Mode: ON|r"
        or ((wm == false) and "|cFF8C939AWar Mode: OFF|r" or "|cFF8C939AWar Mode: N/A|r")
    scard._title:SetText("PVP  ·  " .. tostring(specName or "") .. "  " .. wmTxt)
    SetTC(scard._title, t.text)
    local heroHint = (pvpData and pvpData.heroSpec)
        and ("Reference Hero: " .. tostring(pvpData.heroSpec) .. "  ·  Class/Spec/Hero trees edit in Sandbox")
        or  "Class, Spec, and Hero trees live in Sandbox Planner"
    scard._sub:SetText(heroHint)
    SetTC(scard._sub, t.sub)

    SetBD(scard._sbBtn, t.well, t.plan)
    SetTC(scard._sbLbl, t.plan)
    scard._sbBtn:SetScript("OnClick", function()
        local TMod = TA:GetModule("Talents")
        if TMod then
            TMod.viewMode = "sandbox"
            RefreshTalents()
        end
    end)
    Track(scard)
    y = y - 54

    -- ── 2 Clean Sub-Tabs: PvP Talents | Matchups ─────────────────────────
    local subTabs = {
        { key = "pvp",      label = "PvP Talents" },
        { key = "matchups", label = "Matchups"    },
    }
    local subW = math.floor((w - 6) / 2)
    for i, st in ipairs(subTabs) do
        local isAct = (self.activePanel == st.key)
        local function BuildSubBtn()
            local b = CreateFrame("Button", nil, content, "BackdropTemplate")
            b._lbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            b._lbl:SetFont(t.font, 9, "OUTLINE")
            b._lbl:SetAllPoints(b)
            b._lbl:SetJustifyH("CENTER")
            return b
        end
        local btn = (L and L.Acquire) and L:Acquire("retail_pvp_sub_btn", content, BuildSubBtn) or BuildSubBtn()
        btn:SetSize(subW, 24)
        btn:SetPoint("TOPLEFT", content, "TOPLEFT", padL + (i - 1) * (subW + 6), y)
        SetBD(btn, isAct and t.ctaBg or t.well, isAct and t.accent or t.border)
        btn._lbl:SetText(st.label)
        SetTC(btn._lbl, isAct and t.gold or t.sub)
        local capKey = st.key
        btn:SetScript("OnClick", function()
            self.activePanel = capKey
            RefreshTalents()
        end)
        Track(btn)
    end
    y = y - 32

    if self.activePanel == "matchups" then
        y = self:RenderMatchupsPanel(content, y, w, padL, specID, t, Track)
    else
        y = self:RenderPvPTalentPanel(content, y, w, padL, t, Track)
    end

    content:SetHeight(math.max(math.abs(y) + 20, 220))
end

-- ── PvP Talents Panel (3 Live Slots + 2-Col Available Grid) ──────────────────

function TalentsPvP:RenderPvPTalentPanel(content, y, w, padL, t, Track)
    local L = TA.Layout
    local equipped = ReadEquippedPvPTalents()

    local hdr1 = (L and L.AcquireFontString) and L:AcquireFontString(content, "OVERLAY")
        or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hdr1:SetFont(t.font, 8, "OUTLINE")
    hdr1:SetText("EQUIPPED PVP TALENTS  (live)")
    SetTC(hdr1, t.gold)
    hdr1:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    Track(hdr1)
    y = y - 14

    -- 3-column live equipped slots
    local gap = 6
    local slotW = math.floor((w - 2 * gap) / 3)
    for i = 1, 3 do
        local meta = equipped[i]
        local function BuildSlotCard()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f._ico = f:CreateTexture(nil, "ARTWORK")
            f._ico:SetSize(24, 24)
            f._ico:SetPoint("LEFT", f, "LEFT", 8, 0)
            f._ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            f._lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._lbl:SetFont(t.font, 9, "OUTLINE")
            f._lbl:SetPoint("TOPLEFT", f._ico, "TOPRIGHT", 8, -1)
            f._lbl:SetPoint("RIGHT", f, "RIGHT", -8, 0)
            f._lbl:SetJustifyH("LEFT")
            f._lbl:SetWordWrap(false)
            f._slot = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._slot:SetFont(t.font, 8, "")
            f._slot:SetPoint("BOTTOMLEFT", f._ico, "BOTTOMRIGHT", 8, 1)
            return f
        end
        local card = (L and L.Acquire) and L:Acquire("retail_pvp_slot_card", content, BuildSlotCard) or BuildSlotCard()
        card:SetSize(slotW, 42)
        card:SetPoint("TOPLEFT", content, "TOPLEFT", padL + (i - 1) * (slotW + gap), y)
        if type(meta) == "table" then
            SetBD(card, t.card, t.ok)
            card._ico:SetTexture(meta.icon)
            card._ico:SetVertexColor(1, 1, 1, 1)
            card._lbl:SetText(meta.name)
            SetTC(card._lbl, t.text)
            card._slot:SetText("SLOT " .. i .. " · ACTIVE")
            SetTC(card._slot, t.ok)
            card:EnableMouse(true)
            card:SetScript("OnEnter", function(selfCard)
                if not GameTooltip then return end
                GameTooltip:SetOwner(selfCard, "ANCHOR_RIGHT")
                if meta.spellID and GameTooltip.SetSpellByID then
                    GameTooltip:SetSpellByID(meta.spellID)
                else
                    GameTooltip:AddLine(meta.name, 1, 0.82, 0)
                end
                GameTooltip:Show()
            end)
            card:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        else
            SetBD(card, t.well, t.border)
            card._ico:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
            card._ico:SetVertexColor(0.35, 0.35, 0.38, 0.5)
            card._lbl:SetText("Empty Slot")
            SetTC(card._lbl, t.dim)
            card._slot:SetText("SLOT " .. i)
            SetTC(card._slot, t.dim)
            card:SetScript("OnEnter", nil)
            card:SetScript("OnLeave", nil)
        end
        Track(card)
    end
    y = y - 52

    -- Available PvP talents 2-column grid
    local avail = ReadAvailablePvPTalents(equipped)
    local hdr2 = (L and L.AcquireFontString) and L:AcquireFontString(content, "OVERLAY")
        or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hdr2:SetFont(t.font, 8, "OUTLINE")
    hdr2:SetText("AVAILABLE PVP TALENTS  (" .. #avail .. ")")
    SetTC(hdr2, t.gold)
    hdr2:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    Track(hdr2)
    y = y - 14

    if #avail == 0 then
        local note = (L and L.AcquireFontString) and L:AcquireFontString(content, "OVERLAY")
            or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        note:SetFont(t.font, 9, "")
        note:SetText("No live PvP talents reported. PvP talents unlock at level 20 and display with War Mode or PvP data loaded.")
        SetTC(note, t.dim)
        note:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        note:SetWidth(w)
        note:SetWordWrap(true)
        Track(note)
        return y - 28
    end

    local cols = 2
    local aw = math.floor((w - gap) / 2)
    local rowH = 34
    for i, meta in ipairs(avail) do
        local col = (i - 1) % cols
        local row = math.floor((i - 1) / cols)
        local function BuildAvailCard()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f._ico = f:CreateTexture(nil, "ARTWORK")
            f._ico:SetSize(22, 22)
            f._ico:SetPoint("LEFT", f, "LEFT", 7, 0)
            f._ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            f._lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._lbl:SetFont(t.font, 9, "")
            f._lbl:SetPoint("LEFT", f._ico, "RIGHT", 7, 0)
            f._lbl:SetPoint("RIGHT", f, "RIGHT", -50, 0)
            f._lbl:SetJustifyH("LEFT")
            f._lbl:SetWordWrap(false)
            f._tag = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._tag:SetFont(t.font, 8, "OUTLINE")
            f._tag:SetPoint("RIGHT", f, "RIGHT", -8, 0)
            return f
        end
        local card = (L and L.Acquire) and L:Acquire("retail_pvp_avail_card", content, BuildAvailCard) or BuildAvailCard()
        card:SetSize(aw, rowH)
        card:SetPoint("TOPLEFT", content, "TOPLEFT", padL + col * (aw + gap), y - row * (rowH + 5))
        SetBD(card, t.card, meta.selected and t.ok or t.border)
        card._ico:SetTexture(meta.icon)
        card._ico:SetVertexColor(meta.selected and 1 or 0.85, meta.selected and 1 or 0.85, meta.selected and 1 or 0.88, 1)
        card._lbl:SetText(meta.name)
        SetTC(card._lbl, meta.selected and t.text or t.sub)
        card._tag:SetText(meta.selected and "ACTIVE" or "")
        SetTC(card._tag, t.ok)
        card:EnableMouse(true)
        card:SetScript("OnEnter", function(selfCard)
            if not GameTooltip then return end
            GameTooltip:SetOwner(selfCard, "ANCHOR_RIGHT")
            if meta.spellID and GameTooltip.SetSpellByID then
                GameTooltip:SetSpellByID(meta.spellID)
            else
                GameTooltip:AddLine(meta.name, 1, 0.82, 0)
            end
            GameTooltip:Show()
        end)
        card:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        Track(card)
    end
    local totalRows = math.ceil(#avail / cols)
    return y - totalRows * (rowH + 5) - 6
end

-- ── Matchups Panel (Modern Azeroth Pooled Cards) ─────────────────────────────

function TalentsPvP:RenderMatchupsPanel(content, y, w, padL, specID, t, Track)
    local L = TA.Layout
    local data = (PVPMD and PVPMD.GetForSpec) and Try(PVPMD.GetForSpec, PVPMD, specID)
    if not data then
        local note = (L and L.AcquireFontString) and L:AcquireFontString(content, "OVERLAY")
            or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        note:SetFont(t.font, 10, "")
        note:SetText("No matchup notes available for this spec yet.")
        SetTC(note, t.dim)
        note:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        Track(note)
        return y - 24
    end

    if type(data.favorable) == "table" and #data.favorable > 0 then
        local function BuildFavCard()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f._stripe = f:CreateTexture(nil, "OVERLAY")
            f._stripe:SetWidth(3)
            f._stripe:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
            f._stripe:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
            f._hdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._hdr:SetFont(t.font, 9, "OUTLINE")
            f._hdr:SetText("STRONG AGAINST")
            f._hdr:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -8)
            f._body = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._body:SetFont(t.font, 10, "")
            f._body:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -24)
            f._body:SetJustifyH("LEFT")
            f._body:SetWordWrap(true)
            return f
        end
        local fc = (L and L.Acquire) and L:Acquire("retail_pvp_fav_card", content, BuildFavCard) or BuildFavCard()
        local list = {}
        for _, tok in ipairs(data.favorable) do list[#list + 1] = ColorizeClass(tok) end
        fc._body:SetWidth(w - 24)
        fc._body:SetText(table.concat(list, "  ·  "))
        local fh = 32 + (fc._body:GetStringHeight() or 16)
        fc:SetSize(w, fh)
        fc:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        SetBD(fc, t.card, t.ok)
        SetCT(fc._stripe, t.ok)
        SetTC(fc._hdr, t.ok)
        Track(fc)
        y = y - fh - 10
    end

    if type(data.unfavorable) == "table" and #data.unfavorable > 0 then
        local uHdr = (L and L.AcquireFontString) and L:AcquireFontString(content, "OVERLAY")
            or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        uHdr:SetFont(t.font, 8, "OUTLINE")
        uHdr:SetText("WEAK AGAINST  —  HOW TO COUNTER")
        SetTC(uHdr, t.danger)
        uHdr:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        Track(uHdr)
        y = y - 14

        for _, entry in ipairs(data.unfavorable) do
            local function BuildCounterCard()
                local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
                f._stripe = f:CreateTexture(nil, "OVERLAY")
                f._stripe:SetWidth(3)
                f._stripe:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
                f._stripe:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
                f._cls = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f._cls:SetFont(t.font, 10, "OUTLINE")
                f._cls:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -7)
                f._tip = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f._tip:SetFont(t.font, 9, "")
                f._tip:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -23)
                f._tip:SetJustifyH("LEFT")
                f._tip:SetWordWrap(true)
                return f
            end
            local cc = (L and L.Acquire) and L:Acquire("retail_pvp_counter_card", content, BuildCounterCard) or BuildCounterCard()
            cc._cls:SetText(ColorizeClass(entry.class))
            cc._tip:SetWidth(w - 24)
            cc._tip:SetText("Counter: " .. tostring(entry.tip or ""))
            SetTC(cc._tip, t.sub)
            local ch = 30 + (cc._tip:GetStringHeight() or 14)
            cc:SetSize(w, ch)
            cc:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
            SetBD(cc, t.card, t.danger)
            SetCT(cc._stripe, t.danger)
            Track(cc)
            y = y - ch - 6
        end
    end

    return y
end

-- ── Init / Hide / Events / Slash ─────────────────────────────────────────────

function TalentsPvP:Init()
    PVPD  = TA.Data and TA.Data.TalentsPvP
    PVPMD = TA.Data and TA.Data.PvPMatchups
end

function TalentsPvP:Hide()
    for _, f in ipairs(self.frames) do
        if f and not f._laKind and not f._laRegion then
            if f.Hide then f:Hide() end
            if f.SetParent then f:SetParent(nil) end
        end
    end
    self.frames = {}
end

function TalentsPvP:OnEvent(event)
    if event == "PLAYER_SPECIALIZATION_CHANGED" or event == "TRAIT_CONFIG_UPDATED" then
        self.specID = nil
    end
end

TalentsPvP.SlashCommands = {
    pvp = function()
        if TA.UI then
            TA.UI:Show()
            local Talents = TA:GetModule("Talents")
            if Talents then
                Talents.viewMode = "pvp"
                Talents.viewBuildType = "pvp"
            end
            if TA.UI.SelectTab then
                TA.UI:SelectTab("talents")
            elseif TA.UI.SetTab then
                TA.UI:SetTab("talents")
            end
        end
    end,
}
