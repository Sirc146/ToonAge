-- ToonAge/Modules/Pets.lua

local TA = ToonAge
local U  = TA.Utils

local Pets = {}
TA:RegisterModule("Pets", Pets)

Pets.frames      = {}
Pets.sideFrames  = {}
Pets.view        = "active"
Pets.filterRole  = "ALL"
Pets.lastContent = nil
Pets.lastSidebar = nil

-- ── Init ──────────────────────────────────────────────────────────────
function Pets:Init()
    if TA.charDB then
        TA.charDB.knownPets = TA.charDB.knownPets or {}
    end
end

-- ── Events ────────────────────────────────────────────────────────────
function Pets:OnEvent(event, ...)
    if event == "UNIT_PET" and (select(1, ...)) ~= "player" then return end
    self.lastContent = nil
    if TA.UI and TA.UI.activeTab == "pets" and TA.UI.contentChild then
        if TA.QueueUIRefresh then
            TA:QueueUIRefresh(event)
        elseif TA.UI.Refresh then
            TA.UI:Refresh()
        else
            if TA.Layout and TA.Layout.ReleasePane then
                TA.Layout:ReleasePane(TA.UI.contentChild)
                TA.Layout:ReleasePane(TA.UI.sideChild)
            end
            self:Render(TA.UI.contentChild, TA.UI.sideChild)
        end
    end
end

-- ── Stable helpers ────────────────────────────────────────────────────
function Pets:TrackPet(name, family)
    if not TA.charDB then return end
    TA.charDB.knownPets = TA.charDB.knownPets or {}
    for _, p in ipairs(TA.charDB.knownPets) do
        if p.name == name then return end
    end
    table.insert(TA.charDB.knownPets, { name = name, family = family })
end

function Pets:ForgetPet(name)
    if not TA.charDB then return end
    local t = TA.charDB.knownPets
    for i = #t, 1, -1 do
        if t[i].name == name then table.remove(t, i) end
    end
end

-- ── Color helpers ─────────────────────────────────────────────────────
local function RoleColor(role)
    if role == "FEROCITY" then return 1.00, 0.42, 0.29 end
    if role == "TENACITY" then return 0.29, 0.65, 1.00 end
    if role == "CUNNING"  then return 1.00, 0.82, 0.29 end
    return 0.78, 0.73, 0.48
end

local function RoleLabel(role)
    if role == "FEROCITY" then return "Ferocity  (DPS)"     end
    if role == "TENACITY" then return "Tenacity  (Tank)"    end
    if role == "CUNNING"  then return "Cunning  (Utility)"  end
    return role or "Unknown"
end

local function RarityColor(rarity)
    if rarity == "Rare"       then return 0.10, 0.44, 0.87 end
    if rarity == "Rare Elite" then return 0.60, 0.10, 0.80 end
    return 0.45, 0.45, 0.45
end

local function CompRoleColor(role)
    if role == "DPS"     then return 1.00, 0.42, 0.29 end
    if role == "TANK"    then return 0.29, 0.65, 1.00 end
    if role == "HEALING" then return 0.29, 1.00, 0.50 end
    if role == "CONTROL" then return 1.00, 0.82, 0.29 end
    if role == "UTILITY" then return 0.80, 0.50, 1.00 end
    if role == "SUPPORT" then return 0.50, 0.90, 1.00 end
    return 0.70, 0.70, 0.70
end

-- ── Frame factory ─────────────────────────────────────────────────────
local BD = {
    bgFile   = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
}

local function Card(parent, w, h, frames)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetSize(w, h)
    f:SetBackdrop(BD)
    f:SetBackdropColor(0.05, 0.05, 0.05, 1)
    f:SetBackdropBorderColor(0.20, 0.20, 0.20, 1)
    if frames then table.insert(frames, f) end
    return f
end

local function Lbl(parent, text, size, r, g, b, x, y, maxW)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetFont(STANDARD_TEXT_FONT, size or 10)
    fs:SetText(text or "")
    fs:SetTextColor(r or 1, g or 1, b or 1, 1)
    if x and y then fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y) end
    if maxW then
        fs:SetWidth(maxW)
        fs:SetJustifyH("LEFT")
    end
    return fs
end

local function AcquirePetFrame(kind, parent, frames, build)
    local L = TA.Layout
    local f = (L and L.Acquire) and L:Acquire(kind, parent, build) or build()
    if frames and not f._laKind then table.insert(frames, f) end
    return f
end

local function PetFS(parent, frames, layer)
    local L = TA.Layout
    local fs = (L and L.AcquireFontString)
        and L:AcquireFontString(parent, layer or "OVERLAY")
        or parent:CreateFontString(nil, layer or "OVERLAY", "GameFontNormal")
    if frames and not fs._laRegion then table.insert(frames, fs) end
    return fs
end

local function RefreshPetsContent(self, content)
    if TA.UI and TA.UI.Refresh then
        TA.UI:Refresh()
    elseif content then
        if TA.Layout and TA.Layout.ReleasePane then
            TA.Layout:ReleasePane(content)
            if self.lastSidebar then TA.Layout:ReleasePane(self.lastSidebar) end
        end
        self:Render(content, self.lastSidebar)
    end
end

-- ── Sidebar ───────────────────────────────────────────────────────────
function Pets:RenderSidebar(sideChild)
    for _, f in ipairs(self.sideFrames) do if not f._laKind and not f._laRegion then f:Hide(); f:SetParent(nil) end end
    self.sideFrames = {}
    if not sideChild then return end

    local P      = TA.Data.Pets
    local sW     = sideChild:GetWidth()
    if not sW or sW <= 0 then sW = 202 end
    local hasPet = UnitExists("pet")
    local sideY  = -10

    if hasPet then
        local model = AcquirePetFrame("retail_pets_side_model", sideChild, self.sideFrames, function()
            local ok, m = pcall(CreateFrame, "PlayerModel", nil, sideChild)
            if not ok or not m then m = CreateFrame("Frame", nil, sideChild) end
            m._grad = m:CreateTexture(nil, "OVERLAY")
            m._grad:SetAllPoints(m)
            m._grad:SetTexture("Interface\\Buttons\\WHITE8X8")
            if CreateColor and m._grad.SetGradient then
                pcall(m._grad.SetGradient, m._grad, "VERTICAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0.7))
            end
            m._nameLbl = m:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            m._nameLbl:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
            m._nameLbl:SetTextColor(1, 1, 1, 1)
            m._nameLbl:SetPoint("BOTTOMLEFT", m, "BOTTOMLEFT", 8, 26)
            m._famLbl = m:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            m._famLbl:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
            m._famLbl:SetTextColor(0.78, 0.73, 0.48, 1)
            m._famLbl:SetPoint("BOTTOMLEFT", m, "BOTTOMLEFT", 8, 10)
            return m
        end)
        model:SetSize(sW - 20, 200)
        model:SetPoint("TOP", sideChild, "TOP", 0, sideY)
        if model.SetUnit then pcall(model.SetUnit, model, "pet") end
        if model.RefreshUnit then pcall(model.RefreshUnit, model) end
        sideY = sideY - 204

        local petName    = UnitName("pet") or "Unknown"
        local family     = UnitCreatureFamily("pet") or "Unknown"
        local familyInfo = P:GetFamilyInfo(family)
        model._nameLbl:SetText(petName)
        model._famLbl:SetText(family)

        local anchor = model

        if familyInfo then
            local rr, rg, rb = RoleColor(familyInfo.role)

            local badge = AcquirePetFrame("retail_pets_side_badge", sideChild, self.sideFrames, function()
                local f = CreateFrame("Frame", nil, sideChild, "BackdropTemplate")
                f:SetBackdrop(BD)
                f._rl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f._rl:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
                f._rl:SetPoint("CENTER", f, "CENTER", 0, 0)
                return f
            end)
            badge:SetSize(sW - 20, 22)
            badge:SetPoint("TOP", anchor, "BOTTOM", 0, -4)
            badge:SetBackdropColor(rr * 0.12, rg * 0.12, rb * 0.12, 1)
            badge:SetBackdropBorderColor(rr, rg, rb, 0.7)
            badge._rl:SetText(RoleLabel(familyInfo.role))
            badge._rl:SetTextColor(rr, rg, rb, 1)
            anchor = badge
            sideY = sideY - 26

            local tags = {}
            if familyInfo.lust   then table.insert(tags, "|cFFFF8800Bloodlust|r") end
            if familyInfo.mw     then table.insert(tags, "|cFFFF4040Mortal Wounds|r") end
            if familyInfo.shield then table.insert(tags, "|cFF29A5FFShell Shield|r") end
            if familyInfo.exotic then table.insert(tags, "|cFFFF44FFExotic (BM)|r") end

            if #tags > 0 then
                local tagBox = AcquirePetFrame("retail_pets_side_tags", sideChild, self.sideFrames, function()
                    local f = CreateFrame("Frame", nil, sideChild, "BackdropTemplate")
                    f:SetBackdrop(BD)
                    f:SetBackdropColor(0.04, 0.04, 0.04, 1)
                    f:SetBackdropBorderColor(0.16, 0.16, 0.16, 1)
                    f._tl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                    f._tl:SetFont(STANDARD_TEXT_FONT, 9)
                    f._tl:SetPoint("CENTER", f, "CENTER", 0, 0)
                    return f
                end)
                tagBox:SetSize(sW - 20, 20)
                tagBox:SetPoint("TOP", anchor, "BOTTOM", 0, -2)
                tagBox._tl:SetText(table.concat(tags, "  "))
                anchor = tagBox
                sideY = sideY - 22
            end

            if familyInfo.bestFor then
                local bestBox = AcquirePetFrame("retail_pets_side_best", sideChild, self.sideFrames, function()
                    local f = CreateFrame("Frame", nil, sideChild, "BackdropTemplate")
                    f:SetBackdrop(BD)
                    f:SetBackdropColor(0.04, 0.04, 0.04, 1)
                    f:SetBackdropBorderColor(0.18, 0.18, 0.18, 1)
                    local hdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                    hdr:SetFont(STANDARD_TEXT_FONT, 8, "OUTLINE")
                    hdr:SetText("BEST FOR")
                    hdr:SetTextColor(0.44, 0.44, 0.44, 1)
                    hdr:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -5)
                    f._bTxt = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                    f._bTxt:SetFont(STANDARD_TEXT_FONT, 9)
                    f._bTxt:SetTextColor(0.88, 0.83, 0.65, 1)
                    f._bTxt:SetJustifyH("LEFT")
                    f._bTxt:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -17)
                    return f
                end)
                bestBox:SetSize(sW - 20, 60)
                bestBox:SetPoint("TOP", anchor, "BOTTOM", 0, -4)
                bestBox._bTxt:SetText(familyInfo.bestFor)
                bestBox._bTxt:SetWidth(sW - 32)
                sideY = sideY - 64
            end
        end
    else
        local class = U.GetPlayerClass()
        local msg   = class == "HUNTER"
            and "No pet summoned.\nCall a pet to view its stats."
            or  "No active companion."

        local ph = AcquirePetFrame("retail_pets_side_empty", sideChild, self.sideFrames, function()
            local f = CreateFrame("Frame", nil, sideChild, "BackdropTemplate")
            f:SetBackdrop(BD)
            f:SetBackdropColor(0.06, 0.06, 0.06, 1)
            f:SetBackdropBorderColor(0.16, 0.16, 0.16, 1)
            local icon = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            icon:SetFont(STANDARD_TEXT_FONT, 26, "OUTLINE")
            icon:SetText("?")
            icon:SetTextColor(0.26, 0.26, 0.26, 1)
            icon:SetPoint("TOP", f, "TOP", 0, -10)
            f._hint = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._hint:SetFont(STANDARD_TEXT_FONT, 9)
            f._hint:SetTextColor(0.45, 0.45, 0.45, 1)
            f._hint:SetJustifyH("CENTER")
            f._hint:SetPoint("BOTTOM", f, "BOTTOM", 0, 8)
            return f
        end)
        ph:SetSize(sW - 20, 80)
        ph:SetPoint("TOP", sideChild, "TOP", 0, -10)
        ph._hint:SetText(msg)
        ph._hint:SetWidth(sW - 30)
        sideY = sideY - 84
    end

    if sideChild.SetHeight then sideChild:SetHeight(math.max(math.abs(sideY) + 16, 100)) end
end

-- ── Main render ───────────────────────────────────────────────────────
function Pets:Render(content, sidebar)
    for _, f in ipairs(self.frames) do if not f._laKind and not f._laRegion then f:Hide(); f:SetParent(nil) end end
    self.frames = {}

    if sidebar then self.lastSidebar = sidebar end
    local sideRef = sidebar or self.lastSidebar
    if sideRef then self:RenderSidebar(sideRef) end

    local P      = TA.Data.Pets
    local class  = U.GetPlayerClass()
    local specID = U.GetPlayerSpec()
    local isBM   = (specID == 253)
    local w      = content:GetWidth() - 20
    local padL   = 10

    local isHunter    = (class == "HUNTER")
    local hasPetClass = (P.ClassPetDB[class] ~= nil)

    local tabs
    if isHunter then
        tabs = {
            { id = "active",  label = "Active Pet"  },
            { id = "zone",    label = "Zone Pets"   },
            { id = "stable",  label = "My Stable"   },
            { id = "finder",  label = "Pet Finder"  },
        }
    elseif hasPetClass then
        tabs = {
            { id = "active",     label = "Active"           },
            { id = "companions", label = "Companion Guide"  },
        }
    else
        tabs = {
            { id = "active", label = "Companion" },
        }
    end

    local valid = false
    for _, t in ipairs(tabs) do if t.id == self.view then valid = true; break end end
    if not valid then self.view = tabs[1].id end

    -- Pooled tab row
    local btnW = math.floor((w - (#tabs - 1) * 4) / #tabs)
    local tx   = padL
    for _, tab in ipairs(tabs) do
        local active = (tab.id == self.view)
        local btn = AcquirePetFrame("retail_pets_tab_btn", content, self.frames, function()
            local b = CreateFrame("Button", nil, content, "BackdropTemplate")
            b:SetBackdrop(BD)
            b._lbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            b._lbl:SetPoint("CENTER", b, "CENTER", 0, 0)
            return b
        end)
        btn:SetSize(btnW, 24)
        btn:SetPoint("TOPLEFT", content, "TOPLEFT", tx, -10)
        if active then
            btn:SetBackdropColor(0.10, 0.38, 0.68, 0.30)
            btn:SetBackdropBorderColor(0.30, 0.65, 1.00, 0.80)
        else
            btn:SetBackdropColor(0.08, 0.08, 0.08, 1)
            btn:SetBackdropBorderColor(0.18, 0.18, 0.18, 1)
        end
        btn._lbl:SetFont(STANDARD_TEXT_FONT, 10, active and "OUTLINE" or "")
        btn._lbl:SetText(tab.label)
        btn._lbl:SetTextColor(active and 0.55 or 0.44, active and 0.88 or 0.44, active and 1.00 or 0.44, 1)

        local tid = tab.id
        btn:SetScript("OnClick", function()
            self.view = tid
            RefreshPetsContent(self, content)
        end)

        tx = tx + btnW + 4
    end

    local yBase = -44
    local endY = yBase

    if     self.view == "active"     then endY = self:RenderActiveView(content, P, class, isHunter, isBM, w, padL, yBase) or yBase
    elseif self.view == "zone"       then endY = self:RenderZoneView(content, P, isBM, w, padL, yBase) or yBase
    elseif self.view == "stable"     then endY = self:RenderStableView(content, P, w, padL, yBase) or yBase
    elseif self.view == "finder"     then endY = self:RenderFinderView(content, P, isBM, w, padL, yBase) or yBase
    elseif self.view == "companions" then endY = self:RenderCompanionView(content, P, class, w, padL, yBase) or yBase
    end

    content:SetHeight(math.max(math.floor(math.abs(endY) + 20), 60))
end

-- ── View: Active Pet ──────────────────────────────────────────────────
function Pets:RenderActiveView(content, P, class, isHunter, isBM, w, padL, y)
    local hasPet = UnitExists("pet")

    if not hasPet then
        local card = AcquirePetFrame("retail_pets_msg_card", content, self.frames, function()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f:SetBackdrop(BD)
            f:SetBackdropColor(0.05, 0.05, 0.05, 1)
            f._lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._lbl:SetFont(STANDARD_TEXT_FONT, 10)
            f._lbl:SetJustifyH("CENTER")
            f._lbl:SetPoint("CENTER", f, "CENTER", 0, 0)
            return f
        end)
        card:SetSize(w, 54)
        card:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        card:SetBackdropBorderColor(0.18, 0.18, 0.18, 1)
        local msg = isHunter
            and "No pet summoned. Visit Zone Pets or Pet Finder to find a companion."
            or  "No active companion. Check the Companion Guide tab for available summons."
        card._lbl:SetText(msg)
        card._lbl:SetTextColor(0.50, 0.50, 0.50, 1)
        card._lbl:SetWidth(w - 20)
        return y - 60
    end

    local petName    = UnitName("pet") or "Unknown"
    local family     = UnitCreatureFamily("pet") or "Unknown"
    local familyInfo = P:GetFamilyInfo(family)
    local rr, rg, rb = 0.35, 0.35, 0.35
    if familyInfo then rr, rg, rb = RoleColor(familyInfo.role) end

    local nameH = familyInfo and 72 or 44
    local nameCard = AcquirePetFrame("retail_pets_active_card", content, self.frames, function()
        local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
        f:SetBackdrop(BD)
        f:SetBackdropColor(0.05, 0.05, 0.05, 1)
        f._nLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._nLbl:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
        f._nLbl:SetTextColor(1, 1, 1, 1)
        f._nLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -7)
        f._fLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._fLbl:SetFont(STANDARD_TEXT_FONT, 10)
        f._fLbl:SetTextColor(0.78, 0.73, 0.48, 1)
        f._fLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -25)
        f._roleLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._roleLbl:SetFont(STANDARD_TEXT_FONT, 10)
        f._roleLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -40)
        f._tLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._tLbl:SetFont(STANDARD_TEXT_FONT, 9)
        f._tLbl:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -40)
        return f
    end)
    nameCard:SetSize(w, nameH)
    nameCard:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    nameCard:SetBackdropBorderColor(rr * 0.55, rg * 0.55, rb * 0.55, 0.8)
    nameCard._nLbl:SetText(petName)
    nameCard._fLbl:SetText("Family: " .. family)

    if familyInfo then
        nameCard._roleLbl:SetText(RoleLabel(familyInfo.role))
        nameCard._roleLbl:SetTextColor(rr, rg, rb, 1)
        nameCard._roleLbl:Show()
        local tags = {}
        if familyInfo.lust   then table.insert(tags, "|cFFFF8800Bloodlust|r") end
        if familyInfo.mw     then table.insert(tags, "|cFFFF4040Mortal Wounds|r") end
        if familyInfo.shield then table.insert(tags, "|cFF29A5FFShell Shield|r") end
        if familyInfo.exotic then table.insert(tags, "|cFFFF44FFExotic|r") end
        if #tags > 0 then
            nameCard._tLbl:SetText(table.concat(tags, "  "))
            nameCard._tLbl:Show()
        else
            nameCard._tLbl:SetText("")
            nameCard._tLbl:Hide()
        end
    else
        nameCard._roleLbl:Hide()
        nameCard._tLbl:Hide()
    end
    y = y - nameH - 6

    if familyInfo and familyInfo.bestFor then
        local bCard = AcquirePetFrame("retail_pets_best_card", content, self.frames, function()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f:SetBackdrop(BD)
            f:SetBackdropColor(0.05, 0.05, 0.05, 1)
            f:SetBackdropBorderColor(0.20, 0.20, 0.20, 1)
            local hdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            hdr:SetFont(STANDARD_TEXT_FONT, 8, "OUTLINE")
            hdr:SetText("BEST FOR")
            hdr:SetTextColor(0.42, 0.42, 0.42, 1)
            hdr:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -6)
            f._bTxt = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._bTxt:SetFont(STANDARD_TEXT_FONT, 10)
            f._bTxt:SetTextColor(0.88, 0.83, 0.65, 1)
            f._bTxt:SetJustifyH("LEFT")
            f._bTxt:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -20)
            return f
        end)
        bCard:SetSize(w, 50)
        bCard:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        bCard._bTxt:SetText(familyInfo.bestFor)
        bCard._bTxt:SetWidth(w - 20)
        y = y - 56
    end

    if familyInfo and familyInfo.prereq and familyInfo.prereq ~= "BM" then
        local pCard = AcquirePetFrame("retail_pets_prereq_card", content, self.frames, function()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f:SetBackdrop(BD)
            f:SetBackdropColor(0.06, 0.04, 0.00, 1)
            f:SetBackdropBorderColor(0.70, 0.50, 0.10, 0.5)
            f._pTxt = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._pTxt:SetFont(STANDARD_TEXT_FONT, 9)
            f._pTxt:SetTextColor(0.90, 0.80, 0.50, 1)
            f._pTxt:SetJustifyH("LEFT")
            f._pTxt:SetPoint("CENTER", f, "CENTER", 4, 0)
            return f
        end)
        pCard:SetSize(w, 36)
        pCard:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        pCard._pTxt:SetText("|cFFFFCC00***|r " .. (P:GetPrereqText(familyInfo.prereq) or "Special requirement"))
        pCard._pTxt:SetWidth(w - 20)
        y = y - 42
    end
    return y
end

-- ── View: Zone Pets ───────────────────────────────────────────────────
function Pets:RenderZoneView(content, P, isBM, w, padL, y)
    local zoneID   = U.GetCurrentMapID and U.GetCurrentMapID() or 0
    local mapInfo  = C_Map.GetMapInfo(zoneID)
    local zoneName = mapInfo and mapInfo.name or ("Zone " .. zoneID)

    local hdr = PetFS(content, self.frames, "OVERLAY")
    hdr:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    hdr:SetText(zoneName .. "  ·  Tameable Pets")
    hdr:SetTextColor(0.88, 0.83, 0.65, 1)
    hdr:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)

    local zidLbl = PetFS(content, self.frames, "OVERLAY")
    zidLbl:SetFont(STANDARD_TEXT_FONT, 8)
    zidLbl:SetText("Zone ID " .. zoneID .. "  ·  /script print(C_Map.GetBestMapForUnit(\"player\")) to verify")
    zidLbl:SetTextColor(0.30, 0.30, 0.30, 1)
    zidLbl:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y - 14)

    y = y - 32

    local zonePets = P:GetZonePets(zoneID)

    if #zonePets == 0 then
        local card = AcquirePetFrame("retail_pets_msg_card", content, self.frames, function()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f:SetBackdrop(BD)
            f:SetBackdropColor(0.05, 0.05, 0.05, 1)
            f._lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._lbl:SetFont(STANDARD_TEXT_FONT, 10)
            f._lbl:SetJustifyH("CENTER")
            f._lbl:SetPoint("CENTER", f, "CENTER", 0, 0)
            return f
        end)
        card:SetSize(w, 54)
        card:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        card:SetBackdropBorderColor(0.20, 0.20, 0.20, 1)
        card._lbl:SetText("No tameable pet data for this zone yet.\nID: " .. zoneID)
        card._lbl:SetTextColor(0.45, 0.45, 0.45, 1)
        card._lbl:SetWidth(w - 20)
        return y - 60
    end

    local shown = 0
    for _, pet in ipairs(zonePets) do
        local familyInfo = P:GetFamilyInfo(pet.family)
        if familyInfo and (not familyInfo.exotic or isBM) then
            local hasPrereqs = pet.prereqs and #pet.prereqs > 0
            local hasNote    = pet.note and pet.note ~= ""
            local cardH      = 56 + (hasPrereqs and (#pet.prereqs * 17) or 0) + (hasNote and 14 or 0)
            local rr, rg, rb = RoleColor(familyInfo.role)

            local card = AcquirePetFrame("retail_pets_zone_card", content, self.frames, function()
                local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
                f:SetBackdrop(BD)
                f:SetBackdropColor(0.05, 0.05, 0.05, 1)
                f._rarLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f._rarLbl:SetFont(STANDARD_TEXT_FONT, 8, "OUTLINE")
                f._rarLbl:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -8)
                f._nameLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f._nameLbl:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
                f._nameLbl:SetTextColor(1, 1, 1, 1)
                f._nameLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -7)
                f._subLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f._subLbl:SetFont(STANDARD_TEXT_FONT, 9)
                f._subLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -22)
                f._bLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f._bLbl:SetFont(STANDARD_TEXT_FONT, 9)
                f._bLbl:SetTextColor(0.62, 0.58, 0.44, 1)
                f._bLbl:SetJustifyH("LEFT")
                f._bLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -36)
                f._extraLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f._extraLbl:SetFont(STANDARD_TEXT_FONT, 9)
                f._extraLbl:SetJustifyH("LEFT")
                f._extraLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -50)

                local sBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
                sBtn:SetSize(52, 18)
                sBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 6)
                sBtn:SetBackdrop(BD)
                sBtn:SetBackdropColor(0.06, 0.18, 0.06, 1)
                sBtn:SetBackdropBorderColor(0.20, 0.55, 0.20, 0.8)
                local sbL = sBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                sbL:SetFont(STANDARD_TEXT_FONT, 9)
                sbL:SetText("+ Stable")
                sbL:SetTextColor(0.38, 0.90, 0.38, 1)
                sbL:SetPoint("CENTER", sBtn, "CENTER", 0, 0)
                f._sBtn = sBtn
                return f
            end)
            card:SetSize(w, cardH)
            card:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
            card:SetBackdropBorderColor(rr * 0.40, rg * 0.40, rb * 0.40, 0.8)

            local br, bg, bb = RarityColor(pet.rarity)
            card._rarLbl:SetText(pet.rarity)
            card._rarLbl:SetTextColor(br, bg, bb, 1)
            card._nameLbl:SetText(pet.name)
            card._subLbl:SetText(pet.family .. "  ·  " .. RoleLabel(familyInfo.role))
            card._subLbl:SetTextColor(rr, rg, rb, 0.85)

            if familyInfo.bestFor then
                local bText = familyInfo.bestFor
                local stop  = bText:find("%.")
                card._bLbl:SetText(stop and bText:sub(1, stop) or bText)
                card._bLbl:SetWidth(w - 80)
                card._bLbl:Show()
            else
                card._bLbl:SetText("")
                card._bLbl:Hide()
            end

            local pN, pF = pet.name, pet.family
            card._sBtn:SetScript("OnClick", function()
                self:TrackPet(pN, pF)
                TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[TA]|r Added |cFF00FF00" .. pN .. "|r to stable list.")
            end)

            local extras = {}
            if hasPrereqs then
                for _, pKey in ipairs(pet.prereqs) do
                    extras[#extras + 1] = "|cFFFFCC00***|r " .. (P:GetPrereqText(pKey) or "")
                end
            end
            if hasNote then
                extras[#extras + 1] = "|cFF777777" .. pet.note .. "|r"
            end
            if #extras > 0 then
                card._extraLbl:SetText(table.concat(extras, "\n"))
                card._extraLbl:SetTextColor(0.88, 0.78, 0.40, 1)
                card._extraLbl:SetWidth(w - 70)
                card._extraLbl:Show()
            else
                card._extraLbl:SetText("")
                card._extraLbl:Hide()
            end

            y = y - cardH - 6
            shown = shown + 1
        end
    end

    if shown == 0 then
        local card = AcquirePetFrame("retail_pets_msg_card", content, self.frames, function()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f:SetBackdrop(BD)
            f:SetBackdropColor(0.05, 0.05, 0.05, 1)
            f._lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._lbl:SetFont(STANDARD_TEXT_FONT, 10)
            f._lbl:SetJustifyH("CENTER")
            f._lbl:SetPoint("CENTER", f, "CENTER", 0, 0)
            return f
        end)
        card:SetSize(w, 44)
        card:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        card:SetBackdropBorderColor(0.20, 0.20, 0.20, 1)
        card._lbl:SetText("No tameable pets available for your spec in this zone.")
        card._lbl:SetTextColor(0.44, 0.44, 0.44, 1)
        card._lbl:SetWidth(w - 20)
        y = y - 50
    end
    return y
end

-- ── View: My Stable ───────────────────────────────────────────────────
function Pets:RenderStableView(content, P, w, padL, y)
    local known = (TA.charDB and TA.charDB.knownPets) or {}

    local hdr = PetFS(content, self.frames, "OVERLAY")
    hdr:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    hdr:SetText("Tracked Pets  (" .. #known .. ")")
    hdr:SetTextColor(0.88, 0.83, 0.65, 1)
    hdr:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)

    local sub = PetFS(content, self.frames, "OVERLAY")
    sub:SetFont(STANDARD_TEXT_FONT, 9)
    sub:SetText(("Add pets via Zone Pets " .. ToonAge.Utils.Glyph("arrow") .. " + Stable. Saved per character."))
    sub:SetTextColor(0.38, 0.38, 0.38, 1)
    sub:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y - 14)

    y = y - 34

    if #known == 0 then
        local card = AcquirePetFrame("retail_pets_msg_card", content, self.frames, function()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f:SetBackdrop(BD)
            f:SetBackdropColor(0.05, 0.05, 0.05, 1)
            f._lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._lbl:SetFont(STANDARD_TEXT_FONT, 10)
            f._lbl:SetJustifyH("CENTER")
            f._lbl:SetPoint("CENTER", f, "CENTER", 0, 0)
            return f
        end)
        card:SetSize(w, 50)
        card:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        card:SetBackdropBorderColor(0.20, 0.20, 0.20, 1)
        card._lbl:SetText(("No pets tracked yet. Use Zone Pets " .. ToonAge.Utils.Glyph("arrow") .. " + Stable."))
        card._lbl:SetTextColor(0.44, 0.44, 0.44, 1)
        card._lbl:SetWidth(w - 20)
        return y - 56
    end

    for _, pet in ipairs(known) do
        local fi = P:GetFamilyInfo(pet.family)
        local rr, rg, rb = 0.38, 0.38, 0.38
        if fi then rr, rg, rb = RoleColor(fi.role) end

        local row = AcquirePetFrame("retail_pets_stable_row", content, self.frames, function()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f:SetBackdrop(BD)
            f:SetBackdropColor(0.05, 0.05, 0.05, 1)
            f._nLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._nLbl:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
            f._nLbl:SetTextColor(1, 1, 1, 1)
            f._nLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -6)
            f._iLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._iLbl:SetFont(STANDARD_TEXT_FONT, 9)
            f._iLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -21)
            local rmBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
            rmBtn:SetSize(50, 18)
            rmBtn:SetPoint("RIGHT", f, "RIGHT", -8, 0)
            rmBtn:SetBackdrop(BD)
            rmBtn:SetBackdropColor(0.18, 0.04, 0.04, 1)
            rmBtn:SetBackdropBorderColor(0.55, 0.14, 0.14, 0.8)
            local rmL = rmBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            rmL:SetFont(STANDARD_TEXT_FONT, 9)
            rmL:SetText("Remove")
            rmL:SetTextColor(0.90, 0.38, 0.38, 1)
            rmL:SetPoint("CENTER", rmBtn, "CENTER", 0, 0)
            f._rmBtn = rmBtn
            return f
        end)
        row:SetSize(w, 38)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        row:SetBackdropBorderColor(rr * 0.40, rg * 0.40, rb * 0.40, 0.8)
        row._nLbl:SetText(pet.name)
        row._iLbl:SetText(pet.family .. (fi and ("  ·  " .. RoleLabel(fi.role)) or ""))
        row._iLbl:SetTextColor(rr, rg, rb, 0.85)

        local pName = pet.name
        row._rmBtn:SetScript("OnClick", function()
            self:ForgetPet(pName)
            RefreshPetsContent(self, content)
        end)

        y = y - 44
    end
    return y
end

-- ── View: Pet Finder ──────────────────────────────────────────────────
function Pets:RenderFinderView(content, P, isBM, w, padL, y)
    local filters = {
        { id = "ALL",      label = "All Families" },
        { id = "FEROCITY", label = "Ferocity" },
        { id = "TENACITY", label = "Tenacity" },
        { id = "CUNNING",  label = "Cunning"  },
    }

    local fBtnW = math.floor((w - 12) / 4)
    local fx = padL
    for _, f in ipairs(filters) do
        local isActive = (self.filterRole == f.id)
        local fr, fg, fb = RoleColor(f.id)
        if f.id == "ALL" then fr, fg, fb = 0.70, 0.70, 0.70 end

        local btn = AcquirePetFrame("retail_pets_filter_btn", content, self.frames, function()
            local b = CreateFrame("Button", nil, content, "BackdropTemplate")
            b:SetBackdrop(BD)
            b._fl = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            b._fl:SetPoint("CENTER", b, "CENTER", 0, 0)
            return b
        end)
        btn:SetSize(fBtnW, 22)
        btn:SetPoint("TOPLEFT", content, "TOPLEFT", fx, y)
        if isActive then
            btn:SetBackdropColor(fr * 0.16, fg * 0.16, fb * 0.16, 1)
            btn:SetBackdropBorderColor(fr, fg, fb, 0.80)
        else
            btn:SetBackdropColor(0.07, 0.07, 0.07, 1)
            btn:SetBackdropBorderColor(0.18, 0.18, 0.18, 1)
        end
        btn._fl:SetFont(STANDARD_TEXT_FONT, 9, isActive and "OUTLINE" or "")
        btn._fl:SetText(f.label)
        btn._fl:SetTextColor(isActive and fr or 0.44, isActive and fg or 0.44, isActive and fb or 0.44, 1)

        local fid = f.id
        btn:SetScript("OnClick", function()
            self.filterRole = fid
            RefreshPetsContent(self, content)
        end)

        fx = fx + fBtnW + 4
    end

    y = y - 30

    local sorted = {}
    for name, info in pairs(P.FamilyDB) do
        if self.filterRole == "ALL" or info.role == self.filterRole then
            table.insert(sorted, { name = name, info = info })
        end
    end
    table.sort(sorted, function(a, b) return a.name < b.name end)

    for _, entry in ipairs(sorted) do
        local name      = entry.name
        local info      = entry.info
        local locked    = info.exotic and not isBM
        local hasPrereq = info.prereq and info.prereq ~= "BM"
        local cardH     = 50 + (hasPrereq and 16 or 0)
        local rr, rg, rb = RoleColor(info.role)

        local card = AcquirePetFrame("retail_pets_finder_card", content, self.frames, function()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f:SetBackdrop(BD)
            f._nLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._nLbl:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
            f._nLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -7)
            f._rLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._rLbl:SetFont(STANDARD_TEXT_FONT, 9)
            f._rLbl:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -7)
            f._bLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._bLbl:SetFont(STANDARD_TEXT_FONT, 9)
            f._bLbl:SetJustifyH("LEFT")
            f._bLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -22)
            f._subLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._subLbl:SetJustifyH("LEFT")
            f._subLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -36)
            return f
        end)
        card:SetSize(w, cardH)
        card:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        if locked then
            card:SetBackdropColor(0.04, 0.04, 0.04, 1)
            card:SetBackdropBorderColor(0.18, 0.18, 0.18, 0.4)
        else
            card:SetBackdropColor(0.05, 0.05, 0.05, 1)
            card:SetBackdropBorderColor(rr * 0.35, rg * 0.35, rb * 0.35, 0.8)
        end

        card._nLbl:SetText(name .. (info.exotic and "  |cFFFF44FFExotic|r" or ""))
        card._nLbl:SetTextColor(locked and 0.40 or 1, locked and 0.40 or 1, locked and 0.40 or 1, 1)
        card._rLbl:SetText(RoleLabel(info.role))
        card._rLbl:SetTextColor(locked and 0.28 or rr, locked and 0.28 or rg, locked and 0.28 or rb, 1)

        local tags = {}
        if info.lust   then table.insert(tags, "|cFFFF8800Lust|r") end
        if info.mw     then table.insert(tags, "|cFFFF4040MW|r")   end
        if info.shield then table.insert(tags, "|cFF29A5FFShield|r") end
        local tagStr = #tags > 0 and (table.concat(tags, " ") .. "  ") or ""
        local bText  = info.bestFor or ""
        local stop   = bText:find("%.")
        local bShort = stop and bText:sub(1, stop) or bText
        card._bLbl:SetText(tagStr .. bShort)
        card._bLbl:SetTextColor(locked and 0.30 or 0.65, locked and 0.30 or 0.60, locked and 0.30 or 0.44, 1)
        card._bLbl:SetWidth(w - 20)

        if locked then
            card._subLbl:SetFont(STANDARD_TEXT_FONT, 8)
            card._subLbl:SetText("Beast Mastery specialization required")
            card._subLbl:SetTextColor(0.55, 0.35, 0.75, 0.85)
            card._subLbl:SetWidth(w - 20)
            card._subLbl:Show()
        elseif hasPrereq then
            card._subLbl:SetFont(STANDARD_TEXT_FONT, 9)
            card._subLbl:SetText("|cFFFFCC00***|r " .. (P:GetPrereqText(info.prereq) or ""))
            card._subLbl:SetTextColor(0.88, 0.78, 0.40, 1)
            card._subLbl:SetWidth(w - 20)
            card._subLbl:Show()
        else
            card._subLbl:SetText("")
            card._subLbl:Hide()
        end

        y = y - cardH - 4
    end
    return y
end

-- ── View: Companion Guide (non-Hunter pet classes) ────────────────────
function Pets:RenderCompanionView(content, P, class, w, padL, y)
    local companions = P:GetClassPets(class)
    local specIdx    = GetSpecialization()
    local specName   = specIdx and select(2, GetSpecializationInfo(specIdx)) or ""

    local hdr = PetFS(content, self.frames, "OVERLAY")
    hdr:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    hdr:SetText("Companion Guide  —  " .. (specName ~= "" and specName or class))
    hdr:SetTextColor(0.88, 0.83, 0.65, 1)
    hdr:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)

    y = y - 24

    if #companions == 0 then
        local card = AcquirePetFrame("retail_pets_msg_card", content, self.frames, function()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f:SetBackdrop(BD)
            f:SetBackdropColor(0.05, 0.05, 0.05, 1)
            f._lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._lbl:SetFont(STANDARD_TEXT_FONT, 10)
            f._lbl:SetJustifyH("CENTER")
            f._lbl:SetPoint("CENTER", f, "CENTER", 0, 0)
            return f
        end)
        card:SetSize(w, 44)
        card:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        card:SetBackdropBorderColor(0.20, 0.20, 0.20, 1)
        card._lbl:SetText("No companion data for this class.")
        card._lbl:SetTextColor(0.44, 0.44, 0.44, 1)
        card._lbl:SetWidth(w - 20)
        return y - 50
    end

    for _, comp in ipairs(companions) do
        local isSpecific = comp.spec and comp.spec ~= "All"
        local specMatch  = not isSpecific or (comp.spec == specName)
        local dimmed     = not specMatch
        local rr, rg, rb = CompRoleColor(comp.role)
        local cardH      = 56

        local card = AcquirePetFrame("retail_pets_companion_card", content, self.frames, function()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f:SetBackdrop(BD)
            f._nLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._nLbl:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
            f._nLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -7)
            f._typeLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._typeLbl:SetFont(STANDARD_TEXT_FONT, 8, "OUTLINE")
            f._typeLbl:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -7)
            f._roleLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._roleLbl:SetFont(STANDARD_TEXT_FONT, 9)
            f._roleLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -21)
            f._dLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._dLbl:SetFont(STANDARD_TEXT_FONT, 9)
            f._dLbl:SetJustifyH("LEFT")
            f._dLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -36)
            return f
        end)
        card:SetSize(w, cardH)
        card:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        if dimmed then
            card:SetBackdropColor(0.04, 0.04, 0.04, 1)
            card:SetBackdropBorderColor(0.16, 0.16, 0.16, 0.4)
        else
            card:SetBackdropColor(0.05, 0.05, 0.05, 1)
            card:SetBackdropBorderColor(rr * 0.35, rg * 0.35, rb * 0.35, 0.8)
        end

        card._nLbl:SetText(comp.name)
        card._nLbl:SetTextColor(dimmed and 0.38 or 1, dimmed and 0.38 or 1, dimmed and 0.38 or 1, 1)
        local typeStr = comp.summonType .. (comp.duration and (" (" .. comp.duration .. "s)") or "")
        card._typeLbl:SetText(typeStr)
        card._typeLbl:SetTextColor(
            comp.summonType == "Permanent" and 0.29 or 1.00,
            comp.summonType == "Permanent" and 1.00 or 0.82,
            comp.summonType == "Permanent" and 0.40 or 0.29, 1)
        card._roleLbl:SetText(comp.role .. (isSpecific and ("  ·  " .. comp.spec) or ""))
        card._roleLbl:SetTextColor(dimmed and 0.28 or rr, dimmed and 0.28 or rg, dimmed and 0.28 or rb, 1)
        card._dLbl:SetText(comp.desc or "")
        card._dLbl:SetTextColor(dimmed and 0.30 or 0.68, dimmed and 0.30 or 0.62, dimmed and 0.30 or 0.44, 1)
        card._dLbl:SetWidth(w - 20)

        y = y - cardH - 5
    end
    return y
end
