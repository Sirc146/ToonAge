-- ToonAge/Modules/Character/ClassicTalents.lua
-- Shared Modern Azeroth Talents tab for non-Retail, non-Forever clients:
--   * TBC Anniversary (2.5.x): Classic 3-tree reader (dual-shape safe) +
--     verified TBC PvE/PvP Build cards & Secondary Roles + Sandbox Planner.
--   * Classic Era / HC / SoD (1.15.x): Classic 3-tree reader (dual-shape safe) +
--     Live & Sandbox Planner (zero invented BiS build cards).
--   * Mists Classic (5.5.x): 6-tier x 3-choice reader (dual-shape safe) +
--     live Major/Minor Glyphs + Sandbox Planner.
--   * 100% pooled via Core/Layout.lua (0 frame/region leaks on redraw).
--   * Non-destructive sandbox: never auto-spends talent points.

local TA = ToonAge or {}
ToonAge = TA
local U = TA.Utils

local M = {}
TA.ClassicTalents = M
if type(TA.RegisterModule) == "function" then
    TA:RegisterModule("ClassicTalents", M)
end

M.viewMode   = "builds"   -- "builds" | "sandbox" (TBC uses "builds" when data exists)
M.activeTab  = nil        -- 1..3 for Classic 3-tree sandbox
M._cache     = nil
M._sandbox   = nil
M.frames     = {}

local MISTS_TIER_LEVELS = { 15, 30, 45, 60, 75, 90 }
local CONFIDENCE_STATUS = { CONFIRMED = "ok", APPROX = "warn", DISPUTED = "danger" }
local ROLE_TAG = { dps = "DPS", tank = "TANK", healer = "HEALER" }

-- ── Safe Helpers ─────────────────────────────────────────────────────────────

local function Try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local res = { pcall(fn, ...) }
    if not res[1] then return nil end
    return select(2, unpack(res))
end

local function TryAll(fn, ...)
    if type(fn) ~= "function" then return false end
    local res = { pcall(fn, ...) }
    return unpack(res)
end

local function IsSecret(v)
    if v == nil then return false end
    if type(issecretvalue) == "function" then
        local ok, sec = pcall(issecretvalue, v)
        if ok and sec == true then return true end
    end
    return false
end

local function PlainNum(v)
    if v == nil or IsSecret(v) then return nil end
    return tonumber(tostring(v))
end

local function PlainStr(v)
    if v == nil or IsSecret(v) then return nil end
    if type(v) == "string" then return v end
    local ok, s = pcall(tostring, v)
    return (ok and type(s) == "string") and s or nil
end

-- ── Theme Tokens (Modern Azeroth — matches Retail Talents.lua) ───────────────

local function Theme()
    local a = TA.Theme and TA.Theme.active
    local s = a and a.surface
    local ac = a and a.accent
    return {
        font      = (a and a.font) or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
        card      = (s and s.card) or { 0.071, 0.090, 0.122, 0.96 },
        well      = (s and s.content) or { 0.043, 0.055, 0.071, 0.96 },
        border    = (s and s.well_border) or { 0.290, 0.322, 0.361, 0.45 },
        divider   = (s and s.divider) or { 0.137, 0.157, 0.173, 1.00 },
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

local function Trunc(s, n)
    if U and type(U.Truncate) == "function" then
        return U.Truncate(s, n)
    end
    local str = tostring(s or "")
    n = n or 24
    if #str <= n then return str end
    return str:sub(1, math.max(1, n - 3)) .. "..."
end

local function PlayerClassInfo()
    local locName, tok = nil, nil
    if type(UnitClass) == "function" then
        local ok, a, b = pcall(UnitClass, "player")
        if ok then locName, tok = PlainStr(a), PlainStr(b) end
    end
    if not tok and U and type(U.GetPlayerClass) == "function" then
        tok = PlainStr(Try(U.GetPlayerClass))
    end
    return locName or tostring(tok or "Character"), tok and tok:upper() or ""
end

local function RefreshUI()
    local L = TA.Layout
    if L and type(L.RefreshUI) == "function" then
        L:RefreshUI()
    elseif TA.QueueUIRefresh then
        TA:QueueUIRefresh("CLASSIC_TALENTS_REFRESH")
    elseif TA.UI and type(TA.UI.Refresh) == "function" then
        TA.UI:Refresh()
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
        b._lbl:SetFont(t.font, 9, "OUTLINE")
        b._lbl:SetAllPoints(b)
        b._lbl:SetJustifyH("CENTER")
        b._lbl:SetWordWrap(false)
        return b
    end
    local btn = (L and L.Acquire) and L:Acquire(kind, parent, Build) or Build()
    btn._accent:Hide()
    btn._lbl:SetFont(t.font, 9, "OUTLINE")
    return btn
end

-- ── Pure Readers (Unit-Tested) ───────────────────────────────────────────────

--- Dual-shape Classic 3-tree reader (TBC Anniversary 2.5.x & Classic Era 1.15.x).
--- Handles both GetTalentTabInfo shapes:
---   (name, icon, pointsSpent, ...)                          [original 1.x/2.x]
---   (id, name, desc, icon, pointsSpent, ...)                [4.4+/Anniversary]
function M.ReadClassicTrees()
    local out = {
        mode        = "classic",
        available   = false,
        trees       = {},
        totalSpent  = 0,
        unspent     = 0,
        splitText   = "0 / 0 / 0",
        deepestTree = nil,
        activeTab   = 1,
    }
    if type(GetNumTalentTabs) ~= "function" or type(GetTalentTabInfo) ~= "function" then
        return out
    end
    local numTabs = PlainNum(Try(GetNumTalentTabs)) or 0
    if numTabs <= 0 then return out end

    if type(GetUnspentTalentPoints) == "function" then
        out.unspent = PlainNum(Try(GetUnspentTalentPoints)) or 0
    elseif type(UnitCharacterPoints) == "function" then
        out.unspent = PlainNum(Try(UnitCharacterPoints, "player")) or 0
    end

    local splitParts = {}
    local bestPts = -1
    for tab = 1, numTabs do
        local r = { TryAll(GetTalentTabInfo, tab) }
        local tName, tIcon, tPoints = "Tree " .. tab, nil, 0
        if r[1] then
            if type(r[2]) == "number" and type(r[3]) == "string" then
                tName   = PlainStr(r[3]) or tName
                tIcon   = r[5]
                tPoints = PlainNum(r[6]) or 0
            else
                tName   = PlainStr(r[2]) or tName
                tIcon   = r[3]
                tPoints = PlainNum(r[4]) or 0
            end
        end

        local nodes, sumRank, maxTier, maxCol = {}, 0, 1, 4
        if type(GetNumTalents) == "function" and type(GetTalentInfo) == "function" then
            local nTal = PlainNum(Try(GetNumTalents, tab)) or 0
            for idx = 1, nTal do
                local ok, name, icon, tier, col, rank, maxRank, _, available = TryAll(GetTalentInfo, tab, idx)
                if ok and name then
                    local tr = PlainNum(tier) or 1
                    local cl = PlainNum(col) or 1
                    local rk = PlainNum(rank) or 0
                    local mx = PlainNum(maxRank) or 1
                    if tr > maxTier then maxTier = tr end
                    if cl > maxCol then maxCol = cl end
                    sumRank = sumRank + rk
                    nodes[#nodes + 1] = {
                        key       = tostring(tab) .. ":" .. tostring(idx),
                        tab       = tab,
                        index     = idx,
                        name      = PlainStr(name) or ("Talent " .. idx),
                        icon      = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
                        tier      = tr,
                        col       = cl,
                        rank      = rk,
                        maxRank   = (mx > 0) and mx or 1,
                        available = (available == true),
                    }
                end
            end
        end
        if tPoints == 0 and sumRank > 0 then tPoints = sumRank end

        out.trees[#out.trees + 1] = {
            tab     = tab,
            name    = tName,
            icon    = tIcon or "Interface\\Icons\\INV_Misc_QuestionMark",
            points  = tPoints,
            nodes   = nodes,
            maxTier = maxTier,
            maxCol  = maxCol,
        }
        splitParts[#splitParts + 1] = tostring(tPoints)
        out.totalSpent = out.totalSpent + tPoints
        if tPoints > bestPts then
            bestPts = tPoints
            out.activeTab = tab
            out.deepestTree = (tPoints > 0) and tName or nil
        end
    end

    out.available = #out.trees > 0
    out.splitText = table.concat(splitParts, " / ")
    return out
end

--- Dual-shape Mists Classic 6-tier x 3-choice + live Glyphs reader.
--- Supports both GetTalentInfo(tier, col, group) [5.4+/5.5] and flat GetTalentInfo(1..18) [5.0.4].
function M.ReadMistsTalents()
    local specName, specIcon = nil, "Interface\\Icons\\INV_Misc_QuestionMark"
    if type(GetSpecialization) == "function" and type(GetSpecializationInfo) == "function" then
        local idx = PlainNum(Try(GetSpecialization))
        if idx then
            local ok, _, nm, _, ic = TryAll(GetSpecializationInfo, idx)
            if ok then
                specName = PlainStr(nm)
                if ic then specIcon = ic end
            end
        end
    end
    if not specName and U and type(U.GetPlayerSpec) == "function" then
        local ok, _, nm = TryAll(U.GetPlayerSpec)
        if ok then specName = PlainStr(nm) end
    end

    local out = {
        mode          = "mists",
        available     = false,
        specName      = specName,
        specIcon      = specIcon,
        tiers         = {},
        selectedCount = 0,
        glyphs        = {},
    }
    if type(GetTalentInfo) ~= "function" then
        return out
    end

    local activeGroup = 1
    if type(GetActiveSpecGroup) == "function" then
        activeGroup = PlainNum(Try(GetActiveSpecGroup)) or 1
    end

    -- Build empty tier shells (6 rows x 3 choices)
    for t = 1, 6 do
        out.tiers[t] = { tier = t, level = MISTS_TIER_LEVELS[t], choices = {}, selectedCol = 0 }
    end

    local probe = { TryAll(GetTalentInfo, 1, 1, activeGroup) }
    local shapeTierCol = probe[1] and (type(probe[2]) == "number" and type(probe[3]) == "string")
    local anyTalent = false

    if shapeTierCol then
        for t = 1, 6 do
            for c = 1, 3 do
                local ok, tid, name, icon, selected, available, spellID = TryAll(GetTalentInfo, t, c, activeGroup)
                if ok and name then
                    anyTalent = true
                    local sel = (selected == true)
                    out.tiers[t].choices[c] = {
                        tier      = t,
                        col       = c,
                        talentID  = PlainNum(tid),
                        spellID   = PlainNum(spellID),
                        name      = PlainStr(name) or ("Choice " .. c),
                        icon      = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
                        selected  = sel,
                        available = (available == true),
                    }
                    if sel then
                        out.tiers[t].selectedCol = c
                        out.selectedCount = out.selectedCount + 1
                    end
                end
            end
        end
    else
        local probeFlat = { TryAll(GetTalentInfo, 1) }
        if probeFlat[1] and type(probeFlat[2]) == "string" then
            for idx = 1, 18 do
                local ok, name, icon, tier, col, selected, available, spellID = TryAll(GetTalentInfo, idx)
                local t = PlainNum(tier) or math.ceil(idx / 3)
                local c = PlainNum(col) or (((idx - 1) % 3) + 1)
                if ok and name and out.tiers[t] then
                    anyTalent = true
                    local sel = (selected == true)
                    out.tiers[t].choices[c] = {
                        tier      = t,
                        col       = c,
                        spellID   = PlainNum(spellID),
                        name      = PlainStr(name) or ("Choice " .. c),
                        icon      = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
                        selected  = sel,
                        available = (available == true),
                    }
                    if sel then
                        out.tiers[t].selectedCol = c
                        out.selectedCount = out.selectedCount + 1
                    end
                end
            end
        end
    end

    out.available = anyTalent

    -- Optional live Glyphs (gracefully empty if GetGlyphSocketInfo is absent)
    if type(GetGlyphSocketInfo) == "function" then
        for slot = 1, 6 do
            local ok, enabled, glyphType, _, spellID, icon = TryAll(GetGlyphSocketInfo, slot)
            if ok and enabled then
                local gName = nil
                local sid = PlainNum(spellID)
                if sid and C_Spell and type(C_Spell.GetSpellName) == "function" then
                    gName = PlainStr(Try(C_Spell.GetSpellName, sid))
                elseif sid and type(GetSpellInfo) == "function" then
                    gName = PlainStr(Try(GetSpellInfo, sid))
                end
                local gLabel = (PlainNum(glyphType) == 1) and "Major" or "Minor"
                out.glyphs[#out.glyphs + 1] = {
                    slot      = slot,
                    glyphType = gLabel,
                    spellID   = sid,
                    name      = gName or (sid and ("Glyph " .. sid) or "Empty Slot"),
                    icon      = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
                    filled    = (sid ~= nil and sid > 0),
                }
            end
        end
    end

    return out
end

function M.ReadLiveData()
    if TA.IsMists or TA.flavor == "mists" then
        return M.ReadMistsTalents()
    end
    return M.ReadClassicTrees()
end

-- ── Non-Destructive Sandbox State & Per-Character Saved Plans ────────────────

function M.NewSandbox(data, initMode)
    if not data then return { mode = "classic", name = "Draft", ranks = {}, picks = {} } end
    if data.mode == "mists" then
        local picks = {}
        for t = 1, 6 do
            local tier = data.tiers and data.tiers[t]
            picks[t] = (initMode == "empty") and 0 or (tier and tier.selectedCol or 0)
        end
        return {
            mode  = "mists",
            name  = (initMode == "empty") and "Blank Plan" or "Live Clone",
            picks = picks,
        }
    end
    local ranks = {}
    for _, tree in ipairs(data.trees or {}) do
        for _, n in ipairs(tree.nodes or {}) do
            ranks[n.key] = (initMode == "empty") and 0 or (n.rank or 0)
        end
    end
    return {
        mode  = "classic",
        name  = (initMode == "empty") and "Blank Plan" or "Live Clone",
        ranks = ranks,
    }
end

function M.SandboxStepClassic(draft, data, tabIdx, talentIdx, delta)
    if not (draft and data and draft.mode == "classic") then return 0 end
    local key = tostring(tabIdx) .. ":" .. tostring(talentIdx)
    local tree = data.trees and data.trees[tabIdx]
    local target = nil
    if tree then
        for _, n in ipairs(tree.nodes or {}) do
            if n.index == talentIdx then target = n; break end
        end
    end
    if not target then return 0 end
    local cur = draft.ranks[key] or 0
    local nxt = math.max(0, math.min(target.maxRank or 1, cur + (delta or 0)))
    draft.ranks[key] = nxt
    return nxt
end

function M.SandboxPickMists(draft, tier, col)
    if not (draft and draft.mode == "mists") then return 0 end
    draft.picks = draft.picks or {}
    local cur = draft.picks[tier] or 0
    local nxt = (cur == col) and 0 or col
    draft.picks[tier] = nxt
    return nxt
end

function M.SandboxDiff(draft, data)
    local added, removed, spent = 0, 0, 0
    if not (draft and data) then return { totalAdded = 0, totalRemoved = 0, totalSpent = 0 } end
    if data.mode == "mists" then
        for t = 1, 6 do
            local live = (data.tiers and data.tiers[t] and data.tiers[t].selectedCol) or 0
            local plan = (draft.picks and draft.picks[t]) or 0
            if plan > 0 then spent = spent + 1 end
            if plan ~= live then
                if plan > 0 then added = added + 1 end
                if live > 0 then removed = removed + 1 end
            end
        end
    else
        for _, tree in ipairs(data.trees or {}) do
            for _, n in ipairs(tree.nodes or {}) do
                local live = n.rank or 0
                local plan = (draft.ranks and draft.ranks[n.key]) or 0
                spent = spent + plan
                if plan > live then
                    added = added + (plan - live)
                elseif plan < live then
                    removed = removed + (live - plan)
                end
            end
        end
    end
    return { totalAdded = added, totalRemoved = removed, totalSpent = spent }
end

local function PlanKey()
    local _, tok = PlayerClassInfo()
    return (TA.flavor or "classic") .. ":" .. (tok ~= "" and tok or "CLASS")
end

function M.SavePlan(planKey, name, draft)
    if type(draft) ~= "table" then return false, "No active draft." end
    local clean = PlainStr(name)
    if not clean or clean == "" then return false, "Plan name required." end
    TA.charDB = TA.charDB or {}
    TA.charDB.classicTalentPlans = TA.charDB.classicTalentPlans or {}
    local bucket = TA.charDB.classicTalentPlans[planKey] or {}
    TA.charDB.classicTalentPlans[planKey] = bucket
    local rCopy, pCopy = {}, {}
    for k, v in pairs(draft.ranks or {}) do rCopy[k] = v end
    for k, v in pairs(draft.picks or {}) do pCopy[k] = v end
    for i, p in ipairs(bucket) do
        if p.name == clean then
            bucket[i] = { name = clean, mode = draft.mode, ranks = rCopy, picks = pCopy }
            return true, nil
        end
    end
    bucket[#bucket + 1] = { name = clean, mode = draft.mode, ranks = rCopy, picks = pCopy }
    return true, nil
end

function M.ListPlans(planKey)
    local store = TA.charDB and TA.charDB.classicTalentPlans
    local bucket = store and store[planKey]
    return (type(bucket) == "table") and bucket or {}
end

function M.DeletePlan(planKey, name)
    local store = TA.charDB and TA.charDB.classicTalentPlans
    local bucket = store and store[planKey]
    if type(bucket) ~= "table" then return false end
    for i, p in ipairs(bucket) do
        if p.name == name then
            table.remove(bucket, i)
            return true
        end
    end
    return false
end

-- ── TBC Helper ───────────────────────────────────────────────────────────────

local function BuildTreeName(label)
    local str = tostring(label or "")
    local dash = str:find(" — ", 1, true)
    return dash and str:sub(1, dash - 1) or str
end

local function HasTBCBuilds()
    local _, tok = PlayerClassInfo()
    local tbl = TA.Data and TA.Data.TalentBuilds
    local list = tbl and (tbl[tok] or (U and U.GetPlayerClass and tbl[U.GetPlayerClass()]))
    return type(list) == "table" and #list > 0
end

-- ── Modern Azeroth Render ────────────────────────────────────────────────────

function M:Render(content, side, opts)
    local L = TA.Layout
    if L and side and type(L.CharacterSidebar) == "function" then
        pcall(L.CharacterSidebar, L, side)
    end

    local t = Theme()
    local padL = 12
    local y = -10
    local w = math.max(((content and content.GetWidth and content:GetWidth()) or 640) - 24, 300)

    local function Track(f)
        if f and not f._laKind and not f._laRegion then
            self.frames[#self.frames + 1] = f
        end
        return f
    end

    if not self._cache then
        self._cache = M.ReadLiveData()
    end
    local data = self._cache

    local showBuilds = (opts and opts.showBuilds == true) or HasTBCBuilds()
    if not showBuilds then
        self.viewMode = "sandbox"
    elseif self.viewMode ~= "builds" and self.viewMode ~= "sandbox" then
        self.viewMode = "builds"
    end

    local className, classTok = PlayerClassInfo()
    local modeTag = (type(TA.ModeTag) == "function" and TA.ModeTag()) or nil
    local pvpMode = (TA.db and TA.db.pvpMode == true)

    -- ── Hero Header Card ─────────────────────────────────────────────────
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
        f._pvxBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
        f._pvxBtn:SetSize(98, 24)
        f._pvxBtn:SetPoint("RIGHT", f, "RIGHT", -10, 0)
        f._pvxLbl = f._pvxBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f._pvxLbl:SetFont(t.font, 9, "OUTLINE")
        f._pvxLbl:SetAllPoints(f._pvxBtn)
        f._pvxLbl:SetJustifyH("CENTER")
        return f
    end
    local hero = (L and L.Acquire) and L:Acquire("classic_talents_hero_card", content, BuildHero) or BuildHero()
    hero:SetSize(w, 50)
    hero:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    SetBD(hero, t.card, t.border)
    SetCT(hero._bar, t.accent)
    SetCT(hero._icoFrame, t.accent, 0.65)
    local heroIcon = (data.mode == "mists" and data.specIcon)
        or (data.trees and data.trees[data.activeTab or 1] and data.trees[data.activeTab or 1].icon)
        or "Interface\\Icons\\INV_Misc_QuestionMark"
    hero._ico:SetTexture(heroIcon)

    local heading = (data.mode == "mists" and data.specName)
        or data.deepestTree
        or className
    local badgeTxt = ""
    if modeTag then
        local bCol = (modeTag == "Hardcore") and "FFD166" or "46C86A"
        badgeTxt = "  |cFF" .. bCol .. modeTag:upper() .. "|r"
    end
    hero._title:SetText(heading:upper() .. badgeTxt)
    SetTC(hero._title, t.text)

    if data.mode == "mists" then
        hero._sub:SetText(string.format("Mists Classic  ·  %d/6 tiers chosen  ·  %d glyphs",
            data.selectedCount or 0, #(data.glyphs or {})))
    else
        hero._sub:SetText(string.format("%s  ·  %s  ·  %d unspent",
            className, data.splitText or "0 / 0 / 0", data.unspent or 0))
    end
    SetTC(hero._sub, t.sub)

    if showBuilds then
        SetBD(hero._pvxBtn, pvpMode and t.ctaBg or t.well, pvpMode and t.danger or t.border)
        hero._pvxLbl:SetText(pvpMode and "Mode: PvP" or "Mode: PvE")
        SetTC(hero._pvxLbl, pvpMode and t.danger or t.ok)
        hero._pvxBtn:SetScript("OnClick", function()
            TA.db = TA.db or {}
            TA.db.pvpMode = not pvpMode
            RefreshUI()
        end)
        hero._pvxBtn:Show()
    else
        hero._pvxBtn:Hide()
    end
    Track(hero)
    y = y - 58

    -- ── Mode Tabs (only when Builds data exists, i.e. TBC) ───────────────
    if showBuilds then
        local modes = {
            { key = "builds",  label = "Builds & Roles"  },
            { key = "sandbox", label = "Sandbox Planner" },
        }
        local mw = math.floor((w - 6) / 2)
        for i, md in ipairs(modes) do
            local isAct = (self.viewMode == md.key)
            local btn = AcquireStyledButton(L, "classic_talents_mode_btn", content, t)
            btn:SetSize(mw, 26)
            btn:SetPoint("TOPLEFT", content, "TOPLEFT", padL + (i - 1) * (mw + 6), y)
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
                RefreshUI()
            end)
            Track(btn)
        end
        y = y - 34
    end

    if showBuilds and self.viewMode == "builds" then
        y = self:RenderTBCBuilds(content, padL, w, y, t, classTok, pvpMode, Track)
    elseif data.mode == "mists" then
        y = self:RenderMistsSandbox(content, padL, w, y, t, data, Track)
    else
        y = self:RenderClassicSandbox(content, padL, w, y, t, data, Track)
    end

    if L and L.Finish then
        L:Finish(content, y - 10)
    else
        content:SetHeight(math.max(math.abs(y) + 20, 220))
    end
end

-- ── TBC Builds & Secondary Roles (Modern Azeroth 2-Col Cards) ────────────────

function M:RenderTBCBuilds(content, padL, w, y, t, classTok, pvpMode, Track)
    local L = TA.Layout
    local allBuilds = TA.Data and TA.Data.TalentBuilds and (TA.Data.TalentBuilds[classTok] or (U and U.GetPlayerClass and TA.Data.TalentBuilds[U.GetPlayerClass()])) or {}
    local wantContext = pvpMode and "pvp" or "pve"

    local builds = {}
    for _, b in ipairs(allBuilds) do
        if b.context == wantContext then builds[#builds + 1] = b end
    end

    local ROLE_GROUP = { TANK = "tank", HEALER = "healer" }
    local liveRole = (U and type(U.InferRole) == "function") and Try(U.InferRole) or nil
    local myRoleGroup = ROLE_GROUP[liveRole] or "dps"
    local mine, other = {}, {}
    for _, b in ipairs(builds) do
        if b.role == myRoleGroup then mine[#mine + 1] = b else other[#other + 1] = b end
    end
    builds = {}
    for _, b in ipairs(mine) do builds[#builds + 1] = b end
    for _, b in ipairs(other) do builds[#builds + 1] = b end

    local hdr = (L and L.AcquireFontString) and L:AcquireFontString(content, "OVERLAY")
        or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hdr:SetFont(t.font, 8, "OUTLINE")
    hdr:SetText(pvpMode and "RECOMMENDED PVP BUILDS  (your role first)" or "RECOMMENDED PVE BUILDS  (your role first)")
    SetTC(hdr, t.gold)
    hdr:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    Track(hdr)
    y = y - 16

    if #builds == 0 then
        local empty = (L and L.AcquireFontString) and L:AcquireFontString(content, "OVERLAY")
            or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        empty:SetFont(t.font, 10, "")
        empty:SetText("No " .. wantContext:upper() .. " build data available for this class yet.")
        SetTC(empty, t.warn)
        empty:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        Track(empty)
        return y - 24
    end

    local specName = (U and type(U.GetTalentSummary) == "function") and Try(U.GetTalentSummary) or ""
    local gap = 8
    local cols = (#builds == 1) and 1 or 2
    local cardW = math.floor((w - (cols - 1) * gap) / cols)

    for idx = 1, #builds, cols do
        local rowH = 112
        for c = 0, cols - 1 do
            local b = builds[idx + c]
            if b then
                local isCurrent = specName and specName ~= "" and specName ~= "No talents spent"
                    and BuildTreeName(b.label):lower() == tostring(specName):lower()
                local function BuildCard()
                    local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
                    f._stripe = f:CreateTexture(nil, "OVERLAY")
                    f._stripe:SetWidth(3)
                    f._stripe:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
                    f._stripe:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
                    f._title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                    f._title:SetFont(t.font, 10, "OUTLINE")
                    f._title:SetPoint("TOPLEFT", f, "TOPLEFT", 11, -9)
                    f._title:SetJustifyH("LEFT")
                    f._title:SetWordWrap(false)
                    f._badge = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                    f._badge:SetFont(t.font, 8, "OUTLINE")
                    f._badge:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -10)
                    f._alloc = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                    f._alloc:SetFont(t.font, 9, "")
                    f._alloc:SetPoint("TOPLEFT", f, "TOPLEFT", 11, -26)
                    f._notes = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                    f._notes:SetFont(t.font, 8, "")
                    f._notes:SetPoint("TOPLEFT", f, "TOPLEFT", 11, -42)
                    f._notes:SetJustifyH("LEFT")
                    f._notes:SetWordWrap(true)
                    f._sbBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
                    f._sbBtn:SetSize(84, 20)
                    f._sbBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 11, 8)
                    f._sbLbl = f._sbBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                    f._sbLbl:SetFont(t.font, 8, "OUTLINE")
                    f._sbLbl:SetText("Open Sandbox")
                    f._sbLbl:SetAllPoints(f._sbBtn)
                    f._sbLbl:SetJustifyH("CENTER")
                    return f
                end
                local card = (L and L.Acquire) and L:Acquire("classic_talents_build_card", content, BuildCard) or BuildCard()
                card:SetSize(cardW, rowH)
                card:SetPoint("TOPLEFT", content, "TOPLEFT", padL + c * (cardW + gap), y)
                local stKey = CONFIDENCE_STATUS[b.confidence] or "sub"
                local stCol = t[stKey] or t.sub
                SetBD(card, t.card, isCurrent and t.ok or t.border)
                SetCT(card._stripe, isCurrent and t.ok or stCol)

                local rTag = ROLE_TAG[b.role] or tostring(b.role or "")
                card._title:SetWidth(math.max(cardW - 110, 80))
                card._title:SetText(Trunc(BuildTreeName(b.label) .. " [" .. rTag .. "]", 24))
                SetTC(card._title, t.text)
                card._badge:SetText(isCurrent and "YOUR SPEC" or tostring(b.confidence or ""))
                SetTC(card._badge, isCurrent and t.ok or stCol)
                card._alloc:SetText(tostring(b.allocation or ""))
                SetTC(card._alloc, t.gold)

                local noteParts = {}
                if b.keyTalents and #b.keyTalents > 0 then
                    noteParts[#noteParts + 1] = "Key: " .. Trunc(table.concat(b.keyTalents, ", "), 72)
                elseif b.notes then
                    noteParts[#noteParts + 1] = Trunc(b.notes, 96)
                end
                if b.verifyPoints then
                    noteParts[#noteParts + 1] = "Spot-check secondary points."
                end
                card._notes:SetWidth(cardW - 22)
                card._notes:SetText(table.concat(noteParts, "\n"))
                SetTC(card._notes, t.sub)

                SetBD(card._sbBtn, t.well, t.plan)
                SetTC(card._sbLbl, t.plan)
                card._sbBtn:SetScript("OnClick", function()
                    self.viewMode = "sandbox"
                    RefreshUI()
                end)
                Track(card)
            end
        end
        y = y - rowH - gap
    end

    -- Secondary & Hybrid Roles (gated by live tree points)
    local secRoles = TA.Data and TA.Data.SecondaryRoles and (TA.Data.SecondaryRoles[classTok] or (U and U.GetPlayerClass and TA.Data.SecondaryRoles[U.GetPlayerClass()]))
    if type(secRoles) == "table" and #secRoles > 0 then
        y = y - 6
        local sHdr = (L and L.AcquireFontString) and L:AcquireFontString(content, "OVERLAY")
            or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        sHdr:SetFont(t.font, 8, "OUTLINE")
        sHdr:SetText("SECONDARY & HYBRID OPTIONS  (from your live points)")
        SetTC(sHdr, t.gold)
        sHdr:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        Track(sHdr)
        y = y - 14

        for _, r in ipairs(secRoles) do
            local have = 0
            local need = r.requiredPoints or 0
            local ready = (r.requiredTree == "none")
            if not ready and U and type(U.GetTalentPointsInTree) == "function" then
                have = PlainNum(Try(U.GetTalentPointsInTree, r.requiredTree)) or 0
                ready = (have >= need)
            end
            local function BuildSecCard()
                local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
                f._stripe = f:CreateTexture(nil, "OVERLAY")
                f._stripe:SetWidth(3)
                f._stripe:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
                f._stripe:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
                f._lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f._lbl:SetFont(t.font, 9, "OUTLINE")
                f._lbl:SetPoint("TOPLEFT", f, "TOPLEFT", 11, -7)
                f._tag = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f._tag:SetFont(t.font, 8, "OUTLINE")
                f._tag:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -8)
                f._desc = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f._desc:SetFont(t.font, 8, "")
                f._desc:SetPoint("TOPLEFT", f, "TOPLEFT", 11, -22)
                f._desc:SetJustifyH("LEFT")
                f._desc:SetWordWrap(true)
                return f
            end
            local sc = (L and L.Acquire) and L:Acquire("classic_talents_sec_card", content, BuildSecCard) or BuildSecCard()
            sc:SetSize(w, 42)
            sc:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
            SetBD(sc, t.card, ready and t.ok or t.border)
            SetCT(sc._stripe, ready and t.ok or t.dim)
            sc._lbl:SetText(tostring(r.label or ""))
            SetTC(sc._lbl, ready and t.text or t.sub)
            sc._tag:SetText(ready and "AVAILABLE" or string.format("%d/%d %s", have, need, tostring(r.requiredTree or "")))
            SetTC(sc._tag, ready and t.ok or t.dim)
            sc._desc:SetWidth(w - 22)
            sc._desc:SetText(Trunc(tostring(r.description or r.context or ""), 115))
            SetTC(sc._desc, t.sub)
            Track(sc)
            y = y - 48
        end
    end

    return y
end

-- ── Classic 3-Tree Sandbox (TBC Anniversary & Classic Era) ───────────────────

function M:RenderClassicSandbox(content, padL, w, y, t, data, Track)
    local L = TA.Layout
    if not data or not data.available or #(data.trees or {}) == 0 then
        local msg = (L and L.AcquireFontString) and L:AcquireFontString(content, "OVERLAY")
            or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        msg:SetFont(t.font, 10, "")
        msg:SetText("Live talent trees are unavailable right now. Reach level 10 or open your Talent window once.")
        SetTC(msg, t.dim)
        msg:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        msg:SetWidth(w)
        msg:SetWordWrap(true)
        Track(msg)
        return y - 34
    end

    if not self._sandbox or self._sandbox.mode ~= "classic" then
        self._sandbox = M.NewSandbox(data, "current")
    end
    if not self.activeTab or not data.trees[self.activeTab] then
        self.activeTab = data.activeTab or 1
    end

    local diff = M.SandboxDiff(self._sandbox, data)

    -- Tree selector tabs
    local numT = #data.trees
    local tw = math.floor((w - (numT - 1) * 4) / numT)
    for i, tr in ipairs(data.trees) do
        local planPts = 0
        for _, n in ipairs(tr.nodes or {}) do
            planPts = planPts + ((self._sandbox.ranks and self._sandbox.ranks[n.key]) or 0)
        end
        local act = (self.activeTab == i)
        local b = AcquireStyledButton(L, "classic_talents_tree_btn", content, t)
        b:SetSize(tw, 24)
        b:SetPoint("TOPLEFT", content, "TOPLEFT", padL + (i - 1) * (tw + 4), y)
        SetBD(b, act and t.ctaBg or t.card, act and t.plan or t.border)
        local cnt = (planPts == tr.points) and tostring(planPts) or (tostring(tr.points) .. "->" .. tostring(planPts))
        b._lbl:SetText(Trunc(tr.name, 14) .. "  (" .. cnt .. ")")
        SetTC(b._lbl, act and t.text or t.sub)
        local capI = i
        b:SetScript("OnClick", function()
            self.activeTab = capI
            RefreshUI()
        end)
        Track(b)
    end
    y = y - 30

    -- Toolbar
    local actions = {
        { label = "Clone Active", bw = 92, col = t.sub, fn = function()
            self._sandbox = M.NewSandbox(data, "current")
            RefreshUI()
        end },
        { label = "Reset Empty", bw = 88, col = t.warn, fn = function()
            self._sandbox = M.NewSandbox(data, "empty")
            RefreshUI()
        end },
        { label = "Save Plan", bw = 80, col = t.ok, fn = function()
            local pk = PlanKey()
            local existing = M.ListPlans(pk)
            local name = "Draft " .. tostring(#existing + 1)
            M.SavePlan(pk, name, self._sandbox)
            RefreshUI()
        end },
    }
    local ax = padL
    for _, act in ipairs(actions) do
        local b = AcquireStyledButton(L, "classic_talents_sb_btn", content, t)
        b:SetSize(act.bw, 22)
        b:SetPoint("TOPLEFT", content, "TOPLEFT", ax, y)
        SetBD(b, t.well, act.col)
        b._lbl:SetText(act.label)
        SetTC(b._lbl, act.col)
        b:SetScript("OnClick", act.fn)
        Track(b)
        ax = ax + act.bw + 5
    end
    y = y - 28

    -- Diff bar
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
    local dbar = (L and L.Acquire) and L:Acquire("classic_talents_diff_bar", content, BuildDiffBar) or BuildDiffBar()
    dbar:SetSize(w, 22)
    dbar:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    SetBD(dbar, t.card, t.border)
    dbar._left:SetText("Draft: " .. tostring(self._sandbox.name or "Draft") .. "  ·  Left +1  ·  Right -1  (non-destructive)")
    SetTC(dbar._left, t.sub)
    dbar._right:SetText(string.format("+%d  ·  -%d vs live", diff.totalAdded, diff.totalRemoved))
    SetTC(dbar._right, (diff.totalAdded > 0 or diff.totalRemoved > 0) and t.plan or t.dim)
    Track(dbar)
    y = y - 28

    -- Tree well + node buttons
    local tree = data.trees[self.activeTab]
    local cols = math.max(tree.maxCol or 4, 4)
    local rows = math.max(tree.maxTier or 1, 1)
    local padG = 12
    local cellW = math.min(62, math.max(40, math.floor((w - padG * 2) / cols)))
    local cellH = 42
    local nodeSz = math.min(34, cellW - 8)
    local wellH = rows * cellH + padG * 2
    local function BuildWell()
        return CreateFrame("Frame", nil, content, "BackdropTemplate")
    end
    local well = (L and L.Acquire) and L:Acquire("classic_talents_well", content, BuildWell) or BuildWell()
    well:SetSize(w, wellH)
    well:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    SetBD(well, t.well, t.border)
    Track(well)

    local offX = math.max(padG, math.floor((w - cols * cellW) * 0.5))
    for _, n in ipairs(tree.nodes or {}) do
        local function BuildNode()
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
        local nb = (L and L.Acquire) and L:Acquire("classic_talents_node_btn", well, BuildNode) or BuildNode()
        nb:SetSize(nodeSz, nodeSz)
        nb:ClearAllPoints()
        local gx = offX + (n.col - 1) * cellW + math.floor((cellW - nodeSz) * 0.5)
        local gy = -(padG + (n.tier - 1) * cellH + math.floor((cellH - nodeSz) * 0.5))
        nb:SetPoint("TOPLEFT", well, "TOPLEFT", gx, gy)
        nb._ico:SetTexture(n.icon)

        local liveR = n.rank or 0
        local planR = (self._sandbox.ranks and self._sandbox.ranks[n.key]) or 0
        local bCol, rCol = t.border, t.dim
        if planR > liveR then
            bCol, rCol = t.plan, t.plan
            nb._ico:SetVertexColor(1, 1, 1, 1)
        elseif planR < liveR then
            bCol, rCol = t.danger, t.danger
            nb._ico:SetVertexColor(0.85, 0.45, 0.45, 0.75)
        elseif planR > 0 then
            bCol, rCol = t.ok, t.ok
            nb._ico:SetVertexColor(1, 1, 1, 1)
        else
            nb._ico:SetVertexColor(0.45, 0.45, 0.48, 0.65)
        end
        SetBD(nb, t.card, bCol, 1)
        nb._rank:SetText(planR .. "/" .. n.maxRank)
        SetTC(nb._rank, rCol)

        local capN = n
        nb:SetScript("OnClick", function(_, button)
            local delta = (button == "RightButton") and -1 or 1
            M.SandboxStepClassic(self._sandbox, data, capN.tab, capN.index, delta)
            RefreshUI()
        end)
        nb:SetScript("OnEnter", function(selfBtn)
            if not GameTooltip then return end
            GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
            if GameTooltip.SetTalent then
                local ok = pcall(GameTooltip.SetTalent, GameTooltip, capN.tab, capN.index)
                if not ok then GameTooltip:AddLine(capN.name, 1, 0.82, 0) end
            else
                GameTooltip:AddLine(capN.name, 1, 0.82, 0)
            end
            GameTooltip:AddLine(string.format("Sandbox: %d/%d  (Live: %d/%d)", planR, capN.maxRank, liveR, capN.maxRank), 0.31, 0.68, 1.0)
            GameTooltip:Show()
        end)
        nb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        Track(nb)
    end
    y = y - wellH - 10

    return self:RenderSavedPlansStrip(content, padL, y, t, data, Track)
end

-- ── Mists Classic 6x3 Tier Sandbox + Live Glyphs ─────────────────────────────

function M:RenderMistsSandbox(content, padL, w, y, t, data, Track)
    local L = TA.Layout
    if not data or not data.available then
        local msg = (L and L.AcquireFontString) and L:AcquireFontString(content, "OVERLAY")
            or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        msg:SetFont(t.font, 10, "")
        msg:SetText("Live Mists talent data is unavailable right now. Reach level 15 or open your Talent window once.")
        SetTC(msg, t.dim)
        msg:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        msg:SetWidth(w)
        msg:SetWordWrap(true)
        Track(msg)
        return y - 34
    end

    if not self._sandbox or self._sandbox.mode ~= "mists" then
        self._sandbox = M.NewSandbox(data, "current")
    end
    local diff = M.SandboxDiff(self._sandbox, data)

    -- Toolbar
    local actions = {
        { label = "Clone Active", bw = 92, col = t.sub, fn = function()
            self._sandbox = M.NewSandbox(data, "current")
            RefreshUI()
        end },
        { label = "Reset Empty", bw = 88, col = t.warn, fn = function()
            self._sandbox = M.NewSandbox(data, "empty")
            RefreshUI()
        end },
        { label = "Save Plan", bw = 80, col = t.ok, fn = function()
            local pk = PlanKey()
            local existing = M.ListPlans(pk)
            M.SavePlan(pk, "Draft " .. tostring(#existing + 1), self._sandbox)
            RefreshUI()
        end },
    }
    local ax = padL
    for _, act in ipairs(actions) do
        local b = AcquireStyledButton(L, "classic_talents_sb_btn", content, t)
        b:SetSize(act.bw, 22)
        b:SetPoint("TOPLEFT", content, "TOPLEFT", ax, y)
        SetBD(b, t.well, act.col)
        b._lbl:SetText(act.label)
        SetTC(b._lbl, act.col)
        b:SetScript("OnClick", act.fn)
        Track(b)
        ax = ax + act.bw + 5
    end
    y = y - 28

    -- Diff bar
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
    local dbar = (L and L.Acquire) and L:Acquire("classic_talents_diff_bar", content, BuildDiffBar) or BuildDiffBar()
    dbar:SetSize(w, 22)
    dbar:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    SetBD(dbar, t.card, t.border)
    dbar._left:SetText("Draft: " .. tostring(self._sandbox.name or "Draft") .. "  ·  Click any choice to draft-pick")
    SetTC(dbar._left, t.sub)
    dbar._right:SetText(string.format("%d/6 picked  ·  +%d/-%d vs live", diff.totalSpent, diff.totalAdded, diff.totalRemoved))
    SetTC(dbar._right, (diff.totalAdded > 0 or diff.totalRemoved > 0) and t.plan or t.dim)
    Track(dbar)
    y = y - 28

    -- 6 tier rows x 3 choices
    local lvlColW = 46
    local gap = 6
    local chW = math.floor((w - lvlColW - gap * 3) / 3)
    for tIdx = 1, 6 do
        local tier = data.tiers[tIdx]
        local function BuildTierRow()
            local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
            f._lvl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            f._lvl:SetFont(t.font, 9, "OUTLINE")
            f._lvl:SetPoint("LEFT", f, "LEFT", 8, 0)
            return f
        end
        local row = (L and L.Acquire) and L:Acquire("classic_talents_tier_row", content, BuildTierRow) or BuildTierRow()
        row:SetSize(w, 38)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        SetBD(row, t.well, t.border)
        row._lvl:SetText("Lv " .. tostring(tier.level))
        SetTC(row._lvl, t.gold)
        Track(row)

        local liveCol = tier.selectedCol or 0
        local planCol = (self._sandbox.picks and self._sandbox.picks[tIdx]) or 0
        for c = 1, 3 do
            local ch = tier.choices and tier.choices[c]
            local function BuildChoice()
                local b = CreateFrame("Button", nil, row, "BackdropTemplate")
                b._ico = b:CreateTexture(nil, "ARTWORK")
                b._ico:SetSize(22, 22)
                b._ico:SetPoint("LEFT", b, "LEFT", 6, 0)
                b._ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                b._lbl = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                b._lbl:SetFont(t.font, 9, "")
                b._lbl:SetPoint("LEFT", b._ico, "RIGHT", 6, 0)
                b._lbl:SetPoint("RIGHT", b, "RIGHT", -6, 0)
                b._lbl:SetJustifyH("LEFT")
                b._lbl:SetWordWrap(false)
                return b
            end
            local cb = (L and L.Acquire) and L:Acquire("classic_talents_choice_btn", row, BuildChoice) or BuildChoice()
            cb:SetSize(chW, 30)
            cb:ClearAllPoints()
            cb:SetPoint("LEFT", row, "LEFT", lvlColW + (c - 1) * (chW + gap), 0)
            if ch then
                cb._ico:SetTexture(ch.icon)
                cb._lbl:SetText(Trunc(ch.name, 20))
                local isPlan = (planCol == c)
                local isLive = (liveCol == c)
                local bCol, txtCol = t.border, t.sub
                if isPlan and isLive then
                    bCol, txtCol = t.ok, t.text
                elseif isPlan then
                    bCol, txtCol = t.plan, t.text
                elseif isLive then
                    bCol, txtCol = t.danger, t.dim
                end
                SetBD(cb, t.card, bCol, 1)
                SetTC(cb._lbl, txtCol)
                local capT, capC, capCh = tIdx, c, ch
                cb:SetScript("OnClick", function()
                    M.SandboxPickMists(self._sandbox, capT, capC)
                    RefreshUI()
                end)
                cb:SetScript("OnEnter", function(selfBtn)
                    if not GameTooltip then return end
                    GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
                    if capCh.spellID and GameTooltip.SetSpellByID then
                        GameTooltip:SetSpellByID(capCh.spellID)
                    else
                        GameTooltip:AddLine(capCh.name, 1, 0.82, 0)
                    end
                    GameTooltip:Show()
                end)
                cb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            else
                cb._ico:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                cb._lbl:SetText("Locked")
                SetBD(cb, t.well, t.border, 1)
                SetTC(cb._lbl, t.dim)
                cb:SetScript("OnClick", nil)
            end
            Track(cb)
        end
        y = y - 44
    end

    -- Live Glyphs (2-col Major & Minor)
    if data.glyphs and #data.glyphs > 0 then
        y = y - 6
        local gHdr = (L and L.AcquireFontString) and L:AcquireFontString(content, "OVERLAY")
            or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        gHdr:SetFont(t.font, 8, "OUTLINE")
        gHdr:SetText("GLYPHS  (live)")
        SetTC(gHdr, t.gold)
        gHdr:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
        Track(gHdr)
        y = y - 14

        local gw = math.floor((w - gap) / 2)
        for i, g in ipairs(data.glyphs) do
            local col = (i - 1) % 2
            local rowIdx = math.floor((i - 1) / 2)
            local function BuildGlyph()
                local f = CreateFrame("Frame", nil, content, "BackdropTemplate")
                f._ico = f:CreateTexture(nil, "ARTWORK")
                f._ico:SetSize(20, 20)
                f._ico:SetPoint("LEFT", f, "LEFT", 7, 0)
                f._ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                f._lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f._lbl:SetFont(t.font, 9, "")
                f._lbl:SetPoint("LEFT", f._ico, "RIGHT", 6, 0)
                f._lbl:SetPoint("RIGHT", f, "RIGHT", -48, 0)
                f._lbl:SetJustifyH("LEFT")
                f._lbl:SetWordWrap(false)
                f._type = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                f._type:SetFont(t.font, 8, "OUTLINE")
                f._type:SetPoint("RIGHT", f, "RIGHT", -8, 0)
                return f
            end
            local gc = (L and L.Acquire) and L:Acquire("classic_talents_glyph_card", content, BuildGlyph) or BuildGlyph()
            gc:SetSize(gw, 30)
            gc:SetPoint("TOPLEFT", content, "TOPLEFT", padL + col * (gw + gap), y - rowIdx * 35)
            SetBD(gc, t.card, g.filled and t.ok or t.border)
            gc._ico:SetTexture(g.icon)
            gc._lbl:SetText(Trunc(g.name, 22))
            SetTC(gc._lbl, g.filled and t.text or t.dim)
            gc._type:SetText(g.glyphType:upper())
            SetTC(gc._type, (g.glyphType == "Major") and t.gold or t.sub)
            Track(gc)
        end
        y = y - math.ceil(#data.glyphs / 2) * 35 - 6
    end

    return self:RenderSavedPlansStrip(content, padL, y, t, data, Track)
end

-- ── Saved Plans Strip ────────────────────────────────────────────────────────

function M:RenderSavedPlansStrip(content, padL, y, t, data, Track)
    local L = TA.Layout
    local plans = M.ListPlans(PlanKey())
    if #plans == 0 then return y end

    local hdr = (L and L.AcquireFontString) and L:AcquireFontString(content, "OVERLAY")
        or content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hdr:SetFont(t.font, 8, "OUTLINE")
    hdr:SetText("SAVED SANDBOX PLANS  (click to load)")
    SetTC(hdr, t.gold)
    hdr:SetPoint("TOPLEFT", content, "TOPLEFT", padL, y)
    Track(hdr)
    y = y - 14

    local px = padL
    for i = 1, math.min(#plans, 4) do
        local p = plans[i]
        local b = AcquireStyledButton(L, "classic_talents_plan_chip", content, t)
        b:SetSize(118, 22)
        b:SetPoint("TOPLEFT", content, "TOPLEFT", px, y)
        SetBD(b, t.card, t.border)
        b._lbl:SetText(Trunc(p.name, 16))
        SetTC(b._lbl, t.text)
        local capP = p
        b:SetScript("OnClick", function()
            local rc, pc = {}, {}
            for k, v in pairs(capP.ranks or {}) do rc[k] = v end
            for k, v in pairs(capP.picks or {}) do pc[k] = v end
            self._sandbox = { mode = data.mode, name = capP.name, ranks = rc, picks = pc }
            RefreshUI()
        end)
        Track(b)
        px = px + 124
    end
    return y - 28
end

-- ── Events ───────────────────────────────────────────────────────────────────

function M:OnEvent(event)
    if event == "PLAYER_TALENT_UPDATE"
    or event == "ACTIVE_TALENT_GROUP_CHANGED"
    or event == "CHARACTER_POINTS_CHANGED"
    or event == "PLAYER_LEVEL_UP" then
        self._cache = nil
    end
end

M.Events = {
    "PLAYER_TALENT_UPDATE",
    "ACTIVE_TALENT_GROUP_CHANGED",
    "CHARACTER_POINTS_CHANGED",
    "PLAYER_LEVEL_UP",
}

return M
