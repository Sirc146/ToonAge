-- ToonAge/Modules/Character/TalentLoadoutPill.lua
-- Original ToonAge Modern Azeroth Talent Loadout Quick-Switcher Pill,
-- live C_Traits tree reader, and non-destructive Talent Sandbox engine.
--
-- Design rules:
--   * 100% Blizzard-compliant: one hardware click = one action; every
--     loadout switch or import is blocked during InCombatLockdown().
--   * Silent coexistence: when an external talent switcher is already loaded,
--     the HUD pill stays off by default unless the player explicitly toggles
--     it on (/ta pill on). Never advertises unloaded addons in player UI.
--   * Honest data: trees and saved loadouts are read live from C_Traits /
--     C_ClassTalents. Sandbox plans never auto-spend points.

local TA = ToonAge
TA.modules = TA.modules or {}

local M = {}
TA.TalentLoadoutPill = M
TA:RegisterModule("TalentLoadoutPill", M)

M.SCHEMA_VERSION = 1
M._dropdownPool = {}
M._dropdownActive = {}
M._suppressed = false
M._dropdownOpen = false

-- ── Safe Guards ──────────────────────────────────────────────────────────────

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

local function PlainNum(v)
    if v == nil or IsSecret(v) then return nil end
    if type(v) == "number" then return v end
    local ok, n = pcall(function() return tonumber(tostring(v)) end)
    return (ok and type(n) == "number") and n or nil
end

local function Try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if not ok then return nil end
    return a, b, c, d
end

local function InCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

local function CurrentBuild()
    if type(GetBuildInfo) == "function" then
        local _, build = Try(GetBuildInfo)
        local s = PlainStr(build)
        if s and s ~= "" then return s end
    end
    return "unknown"
end

local function NowEpoch()
    if type(time) == "function" then
        local t = Try(time)
        if type(t) == "number" then return t end
    end
    return 0
end

local function FlavorKey()
    return (type(TA.flavor) == "string" and TA.flavor ~= "") and TA.flavor or "retail"
end

-- ── Theme Tokens ─────────────────────────────────────────────────────────────

local function Tokens()
    local a = TA.Theme and TA.Theme.active
    local g = a and a.glass
    local s = a and a.surface
    local ac = a and a.accent
    return {
        font      = (a and a.font) or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
        shellFill = (g and g.shell_fill) or { 0.059, 0.090, 0.122, 0.82 },
        sheetFill = (g and g.sheet_fill) or { 0.055, 0.082, 0.110, 0.94 },
        rim       = (g and g.rim) or { 0.722, 0.776, 0.820, 0.50 },
        card      = (s and s.card) or { 0.071, 0.090, 0.122, 0.96 },
        divider   = (s and s.divider) or { 0.137, 0.157, 0.173, 1.00 },
        accent    = (ac and ac.primary) or { 0.788, 0.643, 0.424, 1.00 },
        ctaBg     = (ac and ac.cta_bg) or { 0.12, 0.10, 0.06, 0.96 },
        text      = (a and a.text_primary) or { 0.961, 0.969, 0.980, 1.00 },
        sub       = (a and a.text_secondary) or { 0.788, 0.804, 0.824, 1.00 },
        dim       = (a and a.text_dim) or { 0.549, 0.576, 0.604, 1.00 },
        gold      = (a and a.gold_heading) or { 0.788, 0.643, 0.424, 1.00 },
        ok        = (a and a.text_success) or { 0.275, 0.784, 0.416, 1.00 },
        warn      = (a and a.text_warning) or { 0.949, 0.765, 0.298, 1.00 },
        danger    = (a and a.text_danger) or { 0.839, 0.353, 0.290, 1.00 },
        logo      = (a and a.tex and a.tex.title_icon) or "Interface\\AddOns\\ToonAge\\Media\\icons\\logo_mark_32.tga",
    }
end

local function SetColor(setterFn, target, c, alphaOverride)
    if target and setterFn and c then
        setterFn(target, c[1] or 1, c[2] or 1, c[3] or 1, alphaOverride or c[4] or 1)
    end
end

-- ── Silent Coexistence & Visibility Policy ───────────────────────────────────

function M.IsExternalTalentSwitcherLoaded()
    local AB = TA.AddonBridge
    if AB and type(AB.IsLoaded) == "function" then
        local ok, loaded = pcall(AB.IsLoaded, AB, "classcodex")
        if ok and loaded == true then return true end
    end
    return type(_G["ClassCodex"]) == "table"
end

function M.ShouldShowPill()
    local db = TA.db
    if type(db) == "table" and db.showLoadoutPill ~= nil then
        return db.showLoadoutPill == true
    end
    return not M.IsExternalTalentSwitcherLoaded()
end

-- ── Live Saved Loadouts (Retail C_ClassTalents) ─────────────────────────────

function M.GetSavedLoadouts(specID)
    local out = {}
    if not C_ClassTalents and not C_Traits then
        return out
    end
    if not specID then
        local U = TA.Utils
        if U and type(U.GetPlayerSpec) == "function" then
            specID = PlainNum(Try(U.GetPlayerSpec))
        end
    end

    local activeID = nil
    if specID and C_ClassTalents and type(C_ClassTalents.GetLastSelectedSavedConfigID) == "function" then
        activeID = PlainNum(Try(C_ClassTalents.GetLastSelectedSavedConfigID, specID))
    end
    if not activeID and C_ClassTalents and type(C_ClassTalents.GetActiveConfigID) == "function" then
        activeID = PlainNum(Try(C_ClassTalents.GetActiveConfigID))
    end

    local ids = nil
    if specID and C_ClassTalents and type(C_ClassTalents.GetConfigIDsBySpecID) == "function" then
        ids = Try(C_ClassTalents.GetConfigIDsBySpecID, specID)
    elseif C_Traits and type(C_Traits.GetConfigsByType) == "function" then
        ids = Try(C_Traits.GetConfigsByType, 1)
    elseif C_ClassTalents and type(C_ClassTalents.GetConfigIDsBySpecID) == "function" then
        ids = Try(C_ClassTalents.GetConfigIDsBySpecID)
    end
    if type(ids) ~= "table" then return out end

    for _, rawID in ipairs(ids) do
        local cfgID = PlainNum(rawID)
        if cfgID then
            local name = "Loadout " .. tostring(cfgID)
            if C_Traits and type(C_Traits.GetConfigInfo) == "function" then
                local info = Try(C_Traits.GetConfigInfo, cfgID)
                if type(info) == "table" then
                    local nm = PlainStr(info.name)
                    if nm and nm ~= "" then name = nm end
                end
            end
            out[#out + 1] = {
                configID = cfgID,
                name     = name,
                isActive = (activeID ~= nil and cfgID == activeID),
            }
        end
    end
    table.sort(out, function(a, b)
        if a.isActive ~= b.isActive then return a.isActive end
        return a.name < b.name
    end)
    return out
end

function M.SwitchSavedLoadout(configID)
    local id = PlainNum(configID)
    if not id then return false, "Invalid loadout ID." end
    if InCombat() then return false, "Cannot switch talent loadouts during combat." end
    if not (C_ClassTalents and type(C_ClassTalents.LoadConfig) == "function") then
        return false, "Talent loadout API unavailable on this client."
    end
    local ok, res = pcall(C_ClassTalents.LoadConfig, id, true)
    if not ok then
        return false, PlainStr(res) or "Failed to switch loadout."
    end
    if res == false then
        return false, "Client declined loadout switch."
    end
    return true, nil
end

function M.ApplyImportString(importStr, buildName)
    local s = PlainStr(importStr)
    if s then s = s:match("^%s*(.-)%s*$") end
    if not s or #s < 20 then
        return false, "Talent string is missing or too short."
    end
    if InCombat() then
        return false, "Cannot apply a talent build during combat."
    end
    if not (C_ClassTalents and type(C_ClassTalents.ImportLoadout) == "function"
        and type(C_ClassTalents.GetActiveConfigID) == "function") then
        return false, "Talent import API unavailable on this client."
    end
    local cfgID = PlainNum(Try(C_ClassTalents.GetActiveConfigID))
    if not cfgID then
        return false, "No active talent config found."
    end
    local name = PlainStr(buildName) or "ToonAge"
    local ok, res = pcall(C_ClassTalents.ImportLoadout, cfgID, s, name)
    if not ok then
        return false, PlainStr(res) or "Client rejected talent import."
    end
    if res == false then
        return false, "Could not import this talent string for your active spec."
    end
    return true, nil
end

-- ── Live C_Traits Tree Reader (Retail Sandbox) ───────────────────────────────

local function ResolveSpellMeta(spellID)
    local sid = PlainNum(spellID)
    if not sid then return nil, nil end
    local name, icon
    if C_Spell and type(C_Spell.GetSpellInfo) == "function" then
        local info = Try(C_Spell.GetSpellInfo, sid)
        if type(info) == "table" then
            name = PlainStr(info.name)
            icon = info.iconID or info.originalIconID
        end
    elseif TA.Compat and type(TA.Compat.GetSpellInfo) == "function" then
        local info = Try(TA.Compat.GetSpellInfo, sid)
        if type(info) == "table" then
            name = PlainStr(info.name)
            icon = info.iconID
        elseif type(info) == "string" then
            name = PlainStr(info)
        end
    end
    if (not name or name == "") and C_Spell and type(C_Spell.GetSpellName) == "function" then
        name = PlainStr(Try(C_Spell.GetSpellName, sid))
    end
    return name, icon
end

local function NormalizeGrid(nodes)
    local xs, ys, seenX, seenY = {}, {}, {}, {}
    for _, n in ipairs(nodes) do
        local x, y = n.posX or 0, n.posY or 0
        if not seenX[x] then seenX[x] = true; xs[#xs + 1] = x end
        if not seenY[y] then seenY[y] = true; ys[#ys + 1] = y end
    end
    table.sort(xs)
    table.sort(ys)
    local mapX, mapY = {}, {}
    for i, x in ipairs(xs) do mapX[x] = i end
    for i, y in ipairs(ys) do mapY[y] = i end
    for _, n in ipairs(nodes) do
        n.col = mapX[n.posX or 0] or 1
        n.row = mapY[n.posY or 0] or 1
    end
    table.sort(nodes, function(a, b)
        if a.row ~= b.row then return a.row < b.row end
        if a.col ~= b.col then return a.col < b.col end
        return a.nodeID < b.nodeID
    end)
    return {
        nodes = nodes,
        cols  = math.max(#xs, 1),
        rows  = math.max(#ys, 1),
    }
end

local function SplitClassAndSpec(mainNodes)
    if #mainNodes == 0 then return {}, {} end
    local xs, seen = {}, {}
    for _, n in ipairs(mainNodes) do
        local x = n.posX or 0
        if not seen[x] then seen[x] = true; xs[#xs + 1] = x end
    end
    table.sort(xs)
    if #xs <= 1 then return mainNodes, {} end

    -- Retail combines Class + Spec trees under one treeID with a wide horizontal
    -- gap between the two columns. Find the largest X gap to split cleanly.
    local bestGap, splitX = -1, xs[math.floor(#xs / 2)]
    for i = 1, #xs - 1 do
        local gap = xs[i + 1] - xs[i]
        if gap > bestGap then
            bestGap = gap
            splitX = (xs[i] + xs[i + 1]) * 0.5
        end
    end

    local classNodes, specNodes = {}, {}
    for _, n in ipairs(mainNodes) do
        if (n.posX or 0) <= splitX then
            classNodes[#classNodes + 1] = n
        else
            specNodes[#specNodes + 1] = n
        end
    end
    return classNodes, specNodes
end

function M.ReadLiveTrees(configID)
    local empty = {
        trees = {
            class = { nodes = {}, cols = 1, rows = 1 },
            spec  = { nodes = {}, cols = 1, rows = 1 },
            hero  = { nodes = {}, cols = 1, rows = 1 },
        },
        heroSubTrees = {},
        heroName = "Hero Tree",
        nodesByID = {},
        activeSpent = { class = 0, spec = 0, hero = 0, total = 0 },
        available = false,
    }
    if not (C_Traits and type(C_Traits.GetConfigInfo) == "function"
        and type(C_Traits.GetTreeNodes) == "function"
        and type(C_Traits.GetNodeInfo) == "function") then
        return empty
    end

    local cfgID = PlainNum(configID)
    if not cfgID and C_ClassTalents and type(C_ClassTalents.GetActiveConfigID) == "function" then
        cfgID = PlainNum(Try(C_ClassTalents.GetActiveConfigID))
    end
    if not cfgID then return empty end

    local cfg = Try(C_Traits.GetConfigInfo, cfgID)
    if type(cfg) ~= "table" or type(cfg.treeIDs) ~= "table" then return empty end

    local mainNodes, heroNodes, nodesByID = {}, {}, {}
    local heroBySubTree, heroSubNames = {}, {}

    for _, rawTreeID in ipairs(cfg.treeIDs) do
        local treeID = PlainNum(rawTreeID)
        if treeID then
            local nodeIDs = Try(C_Traits.GetTreeNodes, treeID)
            if type(nodeIDs) == "table" then
                for _, rawNodeID in ipairs(nodeIDs) do
                    local nodeID = PlainNum(rawNodeID)
                    if nodeID and not nodesByID[nodeID] then
                        local info = Try(C_Traits.GetNodeInfo, cfgID, nodeID)
                        if type(info) == "table" and (PlainNum(info.maxRanks) or 0) > 0 then
                            local entries = {}
                            local activeIdx = 1
                            local activeEntryID = info.activeEntry and PlainNum(info.activeEntry.entryID)
                            if type(info.entryIDs) == "table" then
                                for i, rawEntryID in ipairs(info.entryIDs) do
                                    local eid = PlainNum(rawEntryID)
                                    local eName, eIcon, eSpell
                                    if eid and type(C_Traits.GetEntryInfo) == "function" then
                                        local einfo = Try(C_Traits.GetEntryInfo, cfgID, eid)
                                        local defID = type(einfo) == "table" and PlainNum(einfo.definitionID)
                                        if defID and type(C_Traits.GetDefinitionInfo) == "function" then
                                            local def = Try(C_Traits.GetDefinitionInfo, defID)
                                            if type(def) == "table" then
                                                eSpell = PlainNum(def.spellID)
                                                eName, eIcon = ResolveSpellMeta(eSpell)
                                                if not eName or eName == "" then
                                                    eName = PlainStr(def.overrideName)
                                                end
                                            end
                                        end
                                    end
                                    entries[#entries + 1] = {
                                        entryID = eid,
                                        spellID = eSpell,
                                        name    = eName or ("Talent " .. tostring(nodeID)),
                                        icon    = eIcon or "Interface\\Icons\\INV_Misc_QuestionMark",
                                    }
                                    if activeEntryID and eid == activeEntryID then
                                        activeIdx = #entries
                                    end
                                end
                            end
                            if #entries == 0 then
                                entries[1] = {
                                    entryID = activeEntryID,
                                    spellID = nil,
                                    name    = "Node " .. tostring(nodeID),
                                    icon    = "Interface\\Icons\\INV_Misc_QuestionMark",
                                }
                            end
                            local activeEntry = entries[activeIdx] or entries[1]
                            local subTreeID = PlainNum(info.subTreeID)
                            local isHero = (subTreeID ~= nil and subTreeID > 0)
                            if isHero and not heroSubNames[subTreeID] then
                                local resolvedName = nil
                                if type(C_Traits.GetSubTreeInfo) == "function" then
                                    local si = Try(C_Traits.GetSubTreeInfo, cfgID, subTreeID)
                                    local sn = type(si) == "table" and PlainStr(si.name)
                                    if sn and sn ~= "" then resolvedName = sn end
                                end
                                heroSubNames[subTreeID] = resolvedName or ("Hero " .. tostring(subTreeID))
                            end
                            local edges = {}
                            if type(info.visibleEdges) == "table" then
                                for _, rawEdge in ipairs(info.visibleEdges) do
                                    local targetID = nil
                                    if type(rawEdge) == "table" then
                                        targetID = PlainNum(rawEdge.targetNode)
                                    else
                                        targetID = PlainNum(rawEdge)
                                    end
                                    if targetID then
                                        edges[#edges + 1] = targetID
                                    end
                                end
                            end
                            local node = {
                                nodeID          = nodeID,
                                treeID          = treeID,
                                subTreeID       = subTreeID,
                                isHero          = isHero,
                                posX            = PlainNum(info.posX) or 0,
                                posY            = PlainNum(info.posY) or 0,
                                activeRank      = PlainNum(info.activeRank) or PlainNum(info.ranksPurchased) or 0,
                                maxRanks        = PlainNum(info.maxRanks) or 1,
                                activeChoiceIdx = activeIdx,
                                entries         = entries,
                                edges           = edges,
                                name            = activeEntry.name,
                                spellID         = activeEntry.spellID,
                                icon            = activeEntry.icon,
                                isChoice        = (#entries > 1),
                            }
                            nodesByID[nodeID] = node
                            if isHero then
                                heroNodes[#heroNodes + 1] = node
                                if not heroBySubTree[subTreeID] then heroBySubTree[subTreeID] = {} end
                                heroBySubTree[subTreeID][#heroBySubTree[subTreeID] + 1] = node
                            else
                                mainNodes[#mainNodes + 1] = node
                            end
                        end
                    end
                end
            end
        end
    end

    local classNodes, specNodes = SplitClassAndSpec(mainNodes)
    for _, n in ipairs(classNodes) do n.group = "class" end
    for _, n in ipairs(specNodes) do n.group = "spec" end
    for _, n in ipairs(heroNodes) do n.group = "hero" end

    local spent = { class = 0, spec = 0, hero = 0, total = 0 }
    for _, n in ipairs(classNodes) do spent.class = spent.class + n.activeRank end
    for _, n in ipairs(specNodes) do spent.spec = spent.spec + n.activeRank end
    for _, n in ipairs(heroNodes) do spent.hero = spent.hero + n.activeRank end
    spent.total = spent.class + spent.spec + spent.hero

    local heroSubTrees = {}
    for subID, list in pairs(heroBySubTree) do
        local copy = {}
        local subSpent = 0
        for i, n in ipairs(list) do
            copy[i] = n
            subSpent = subSpent + (n.activeRank or 0)
        end
        heroSubTrees[#heroSubTrees + 1] = {
            subTreeID   = subID,
            name        = heroSubNames[subID] or ("Hero " .. tostring(subID)),
            grid        = NormalizeGrid(copy),
            activeSpent = subSpent,
        }
    end
    table.sort(heroSubTrees, function(a, b)
        local aAct = (a.activeSpent or 0) > 0
        local bAct = (b.activeSpent or 0) > 0
        if aAct ~= bAct then return aAct end
        return (a.name or "") < (b.name or "")
    end)

    -- Compute combined hero grid on a shallow copy so NormalizeGrid doesn't
    -- clobber the per-subtree col/row coordinates stored in heroSubTrees.
    local heroAllCopy = {}
    for i, n in ipairs(heroNodes) do
        heroAllCopy[i] = n
    end
    local heroGrid = (#heroSubTrees == 1) and heroSubTrees[1].grid or {
        nodes = heroAllCopy,
        cols  = (heroSubTrees[1] and heroSubTrees[1].grid.cols) or 1,
        rows  = (heroSubTrees[1] and heroSubTrees[1].grid.rows) or 1,
    }
    local heroName = (heroSubTrees[1] and heroSubTrees[1].name) or "Hero Tree"

    return {
        configID     = cfgID,
        trees        = {
            class = NormalizeGrid(classNodes),
            spec  = NormalizeGrid(specNodes),
            hero  = heroGrid,
        },
        heroSubTrees = heroSubTrees,
        heroName     = heroName,
        nodesByID    = nodesByID,
        activeSpent  = spent,
        available    = (#classNodes + #specNodes + #heroNodes) > 0,
    }
end

function M.SandboxHeroSpent(sandbox, heroSubTree)
    local total = 0
    if type(sandbox) ~= "table" or type(heroSubTree) ~= "table" or not heroSubTree.grid then
        return 0
    end
    local ranks = sandbox.ranks or {}
    for _, node in ipairs(heroSubTree.grid.nodes or {}) do
        total = total + (tonumber(ranks[node.nodeID]) or 0)
    end
    return total
end

-- ── Non-Destructive Sandbox State & Persistence ──────────────────────────────

function M.NewSandbox(treeData, mode)
    local ranks, choices = {}, {}
    if type(treeData) == "table" and type(treeData.nodesByID) == "table" then
        for nodeID, node in pairs(treeData.nodesByID) do
            if mode == "empty" then
                ranks[nodeID] = 0
                choices[nodeID] = 1
            else
                ranks[nodeID] = node.activeRank or 0
                choices[nodeID] = node.activeChoiceIdx or 1
            end
        end
    end
    return {
        ranks   = ranks,
        choices = choices,
        name    = (mode == "empty") and "Blank Draft" or "Active Clone",
    }
end

function M.SandboxStepNode(sandbox, treeData, nodeID, delta)
    if type(sandbox) ~= "table" or type(treeData) ~= "table" then return 0 end
    local node = treeData.nodesByID and treeData.nodesByID[nodeID]
    if not node then return 0 end
    sandbox.ranks = sandbox.ranks or {}
    local cur = tonumber(sandbox.ranks[nodeID]) or 0
    local maxR = tonumber(node.maxRanks) or 1
    local nxt = cur + (tonumber(delta) or 1)
    if nxt < 0 then nxt = 0 end
    if nxt > maxR then nxt = maxR end
    sandbox.ranks[nodeID] = nxt
    return nxt
end

function M.SandboxCycleChoice(sandbox, treeData, nodeID)
    if type(sandbox) ~= "table" or type(treeData) ~= "table" then return 1 end
    local node = treeData.nodesByID and treeData.nodesByID[nodeID]
    if not node or type(node.entries) ~= "table" or #node.entries <= 1 then return 1 end
    sandbox.choices = sandbox.choices or {}
    local cur = tonumber(sandbox.choices[nodeID]) or 1
    local nxt = (cur % #node.entries) + 1
    sandbox.choices[nodeID] = nxt
    return nxt
end

function M.SandboxSpent(sandbox, treeData)
    local out = { class = 0, spec = 0, hero = 0, total = 0 }
    if type(sandbox) ~= "table" or type(treeData) ~= "table" then return out end
    local ranks = sandbox.ranks or {}
    for _, key in ipairs({ "class", "spec", "hero" }) do
        local t = treeData.trees and treeData.trees[key]
        if t and type(t.nodes) == "table" then
            for _, node in ipairs(t.nodes) do
                local r = tonumber(ranks[node.nodeID]) or 0
                out[key] = out[key] + r
            end
        end
    end
    out.total = out.class + out.spec + out.hero
    return out
end

function M.SandboxDiff(sandbox, treeData)
    local added, removed, changed = {}, {}, {}
    local plannedTotal, liveTotal = 0, 0
    if type(sandbox) == "table" and type(treeData) == "table" and type(treeData.nodesByID) == "table" then
        for nodeID, node in pairs(treeData.nodesByID) do
            local liveR = tonumber(node.activeRank) or 0
            local planR = tonumber(sandbox.ranks and sandbox.ranks[nodeID]) or 0
            local liveC = tonumber(node.activeChoiceIdx) or 1
            local planC = tonumber(sandbox.choices and sandbox.choices[nodeID]) or liveC
            liveTotal = liveTotal + liveR
            plannedTotal = plannedTotal + planR
            if planR > liveR then
                added[#added + 1] = { nodeID = nodeID, name = node.name, from = liveR, to = planR }
            elseif planR < liveR then
                removed[#removed + 1] = { nodeID = nodeID, name = node.name, from = liveR, to = planR }
            elseif planR > 0 and planC ~= liveC then
                local e = node.entries and node.entries[planC]
                changed[#changed + 1] = { nodeID = nodeID, name = (e and e.name) or node.name, from = liveC, to = planC }
            end
        end
    end
    table.sort(added, function(a, b) return a.name < b.name end)
    table.sort(removed, function(a, b) return a.name < b.name end)
    table.sort(changed, function(a, b) return a.name < b.name end)
    return {
        added        = added,
        removed      = removed,
        changed      = changed,
        totalAdded   = #added,
        totalRemoved = #removed,
        totalChanged = #changed,
        plannedTotal = plannedTotal,
        liveTotal    = liveTotal,
    }
end

local function PlanBucket(specID, create)
    if type(TA.db) ~= "table" then return nil end
    local fl = FlavorKey()
    local sk = tostring(specID or 0)
    if not TA.db.talentSandboxPlans then
        if not create then return nil end
        TA.db.talentSandboxPlans = {}
    end
    if not TA.db.talentSandboxPlans[fl] then
        if not create then return nil end
        TA.db.talentSandboxPlans[fl] = {}
    end
    if not TA.db.talentSandboxPlans[fl][sk] then
        if not create then return nil end
        TA.db.talentSandboxPlans[fl][sk] = {}
    end
    return TA.db.talentSandboxPlans[fl][sk]
end

function M.SaveSandboxPlan(specID, name, sandbox)
    if type(sandbox) ~= "table" then return false, "No sandbox draft to save." end
    local clean = PlainStr(name)
    if clean then clean = clean:match("^%s*(.-)%s*$") end
    if not clean or clean == "" then return false, "Plan name cannot be empty." end
    local bucket = PlanBucket(specID, true)
    if not bucket then return false, "SavedVariables unavailable." end

    local ranksCopy, choicesCopy = {}, {}
    for k, v in pairs(sandbox.ranks or {}) do ranksCopy[k] = v end
    for k, v in pairs(sandbox.choices or {}) do choicesCopy[k] = v end

    bucket[clean] = {
        schemaVersion = M.SCHEMA_VERSION,
        name          = clean,
        savedAt       = NowEpoch(),
        build         = CurrentBuild(),
        ranks         = ranksCopy,
        choices       = choicesCopy,
    }
    return true, nil
end

function M.ListSandboxPlans(specID)
    local out = {}
    local bucket = PlanBucket(specID, false)
    if not bucket then return out end
    for _, p in pairs(bucket) do
        if type(p) == "table" and p.name then
            out[#out + 1] = p
        end
    end
    table.sort(out, function(a, b)
        return (a.savedAt or 0) > (b.savedAt or 0)
    end)
    return out
end

function M.DeleteSandboxPlan(specID, name)
    local bucket = PlanBucket(specID, false)
    if not bucket or not name or not bucket[name] then return false end
    bucket[name] = nil
    return true
end

-- ── Forever Saved Plans Helper ───────────────────────────────────────────────

local function ListForeverPlans()
    local out = {}
    local root = TA.charDB and TA.charDB.talentPlans
    if type(root) ~= "table" then return out end
    for k, p in pairs(root) do
        if type(p) == "table" then
            out[#out + 1] = { name = PlainStr(p.name) or tostring(k), key = k }
        elseif type(k) == "string" then
            out[#out + 1] = { name = k, key = k }
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- ── HUD Loadout Quick-Switcher Pill (Original ToonAge Modern Azeroth) ────────

local function ReleaseDropdownRows()
    for i = #M._dropdownActive, 1, -1 do
        local row = M._dropdownActive[i]
        M._dropdownActive[i] = nil
        row:Hide()
        row:ClearAllPoints()
        row:SetScript("OnClick", nil)
        row:SetScript("OnEnter", nil)
        row:SetScript("OnLeave", nil)
        M._dropdownPool[#M._dropdownPool + 1] = row
    end
end

local function AcquireDropdownRow(parent)
    local t = Tokens()
    local row = table.remove(M._dropdownPool)
    if not row then
        row = CreateFrame("Button", nil, parent, "BackdropTemplate")
        row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
        row._bar = row:CreateTexture(nil, "OVERLAY")
        row._bar:SetWidth(2)
        row._bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
        row._bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 2)
        row._lbl = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row._lbl:SetFont(t.font, 10, "")
        row._lbl:SetPoint("LEFT", row, "LEFT", 10, 0)
        row._lbl:SetPoint("RIGHT", row, "RIGHT", -24, 0)
        row._lbl:SetJustifyH("LEFT")
        row._lbl:SetWordWrap(false)
        row._badge = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row._badge:SetFont(t.font, 9, "OUTLINE")
        row._badge:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row._badge:SetJustifyH("RIGHT")
    else
        row:SetParent(parent)
    end
    row._bar:Hide()
    row._badge:SetText("")
    row:SetBackdropColor(0, 0, 0, 0)
    row:Show()
    M._dropdownActive[#M._dropdownActive + 1] = row
    return row
end

local function CurrentPillLabel()
    if TA.IsForever then
        local plans = ListForeverPlans()
        if #plans > 0 then return "Plan: " .. plans[1].name end
        return "Talent Plans"
    end
    local U = TA.Utils
    local specID = U and U.GetPlayerSpec and PlainNum(Try(U.GetPlayerSpec))
    local loadouts = M.GetSavedLoadouts(specID)
    for _, lo in ipairs(loadouts) do
        if lo.isActive then return lo.name end
    end
    if specID and GetSpecializationInfoByID then
        local _, specName = Try(GetSpecializationInfoByID, specID)
        local sn = PlainStr(specName)
        if sn and sn ~= "" then return sn .. " Loadouts" end
    end
    return "Talents"
end

function M:CloseDropdown()
    self._dropdownOpen = false
    ReleaseDropdownRows()
    if self.dropdown then self.dropdown:Hide() end
end

local function OpenTalentsTab(viewMode, sandboxPlan)
    local UI = TA.UI
    if not UI then return end
    local TMod = TA:GetModule("Talents")
    if TMod and viewMode then
        TMod.viewMode = viewMode
        if sandboxPlan then
            TMod._pendingPlan = sandboxPlan
        end
    end
    if UI.Show then UI:Show() end
    if UI.SelectTab then
        UI:SelectTab("talents")
    elseif UI.Refresh then
        UI:Refresh()
    end
end

function M:OpenDropdown()
    if not self.pill or type(CreateFrame) ~= "function" then return end
    local t = Tokens()
    if not self.dropdown then
        local d = CreateFrame("Frame", "ToonAgeLoadoutDropdown", UIParent, "BackdropTemplate")
        d:SetBackdrop({
            bgFile   = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
        })
        d:SetFrameStrata("DIALOG")
        d:EnableMouse(true)
        self.dropdown = d
    end

    local d = self.dropdown
    SetColor(d.SetBackdropColor, d, t.sheetFill)
    SetColor(d.SetBackdropBorderColor, d, t.rim)
    ReleaseDropdownRows()

    local items = {}
    local function AddHeader(label)
        items[#items + 1] = { header = true, label = label }
    end
    local function AddAction(label, badge, active, onClick)
        items[#items + 1] = { label = label, badge = badge, active = active, onClick = onClick }
    end

    if TA.IsForever then
        AddHeader("SAVED TALENT PLANS")
        local plans = ListForeverPlans()
        if #plans == 0 then
            AddAction("No saved plans yet", "", false, function()
                OpenTalentsTab()
                M:CloseDropdown()
            end)
        else
            for _, p in ipairs(plans) do
                local nm = p.name
                AddAction(nm, "Open", false, function()
                    OpenTalentsTab()
                    M:CloseDropdown()
                end)
            end
        end
        AddHeader("QUICK ACTIONS")
        AddAction("Open Talents & Plan Mode", "", false, function()
            OpenTalentsTab()
            M:CloseDropdown()
        end)
    else
        local U = TA.Utils
        local specID = U and U.GetPlayerSpec and PlainNum(Try(U.GetPlayerSpec))
        AddHeader("SAVED LOADOUTS")
        local loadouts = M.GetSavedLoadouts(specID)
        if #loadouts == 0 then
            AddAction("No saved loadouts found", "", false, function()
                OpenTalentsTab("builds")
                M:CloseDropdown()
            end)
        else
            for _, lo in ipairs(loadouts) do
                local cfgID = lo.configID
                local loName = lo.name
                AddAction(loName, lo.isActive and "Active" or "Switch", lo.isActive, function()
                    local ok, err = M.SwitchSavedLoadout(cfgID)
                    if not ok and err then
                        TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r " .. err)
                    else
                        M:UpdatePill()
                    end
                    M:CloseDropdown()
                end)
            end
        end

        local plans = M.ListSandboxPlans(specID)
        if #plans > 0 then
            AddHeader("SANDBOX PLANS")
            for i = 1, math.min(#plans, 6) do
                local plan = plans[i]
                AddAction(plan.name, "Edit", false, function()
                    OpenTalentsTab("sandbox", plan)
                    M:CloseDropdown()
                end)
            end
        end

        local TData = TA.Data and TA.Data.Talents
        local specData = (TData and specID and TData.GetBySpecID) and Try(TData.GetBySpecID, TData, specID)
        if specData and type(specData.builds) == "table" then
            AddHeader("REFERENCE & SAVED BUILDS")
            local types = TData.BuildTypes or {
                { key = "mplus", label = "Mythic+" },
                { key = "raid", label = "Raid" },
                { key = "delves", label = "Delves" },
                { key = "pvp", label = "PvP" },
                { key = "solo", label = "Leveling" },
            }
            for _, bt in ipairs(types) do
                local customStr = TA.charDB and TA.charDB.customBuilds
                    and TA.charDB.customBuilds[specID]
                    and TA.charDB.customBuilds[specID][bt.key]
                local b = specData.builds[bt.key]
                local str = (customStr and customStr ~= "") and customStr or (b and b.string)
                if str and str ~= "" then
                    local capStr, capLabel = str, bt.label
                    AddAction(capLabel, (customStr and customStr ~= "") and "Saved" or "Apply", false, function()
                        local ok, err = M.ApplyImportString(capStr, "ToonAge " .. capLabel)
                        if not ok and err then
                            TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r " .. err)
                        else
                            M:UpdatePill()
                        end
                        M:CloseDropdown()
                    end)
                end
            end
        end

        AddHeader("TOONAGE")
        AddAction("Open Sandbox Planner", "", false, function()
            OpenTalentsTab("sandbox")
            M:CloseDropdown()
        end)
    end

    AddAction("Hide HUD Pill (/ta pill)", "", false, function()
        if type(TA.db) == "table" then TA.db.showLoadoutPill = false end
        M:CloseDropdown()
        M:UpdatePill()
    end)

    local rowH = 22
    local w = 248
    local y = -6
    for _, item in ipairs(items) do
        local row = AcquireDropdownRow(d)
        row:SetSize(w - 8, item.header and 18 or rowH)
        row:SetPoint("TOPLEFT", d, "TOPLEFT", 4, y)
        if item.header then
            row._lbl:SetFont(t.font, 8, "OUTLINE")
            row._lbl:SetText(item.label)
            SetColor(row._lbl.SetTextColor, row._lbl, t.gold)
            row._badge:SetText("")
            row:EnableMouse(false)
            y = y - 19
        else
            row:EnableMouse(true)
            row._lbl:SetFont(t.font, 10, "")
            row._lbl:SetText(item.label)
            if item.active then
                SetColor(row._lbl.SetTextColor, row._lbl, t.ok)
                SetColor(row._bar.SetColorTexture, row._bar, t.accent)
                row._bar:Show()
                row._badge:SetText(item.badge or "")
                SetColor(row._badge.SetTextColor, row._badge, t.ok)
            else
                SetColor(row._lbl.SetTextColor, row._lbl, t.text)
                row._badge:SetText(item.badge or "")
                SetColor(row._badge.SetTextColor, row._badge, t.dim)
            end
            row:SetScript("OnEnter", function(self)
                SetColor(self.SetBackdropColor, self, t.ctaBg)
            end)
            row:SetScript("OnLeave", function(self)
                self:SetBackdropColor(0, 0, 0, 0)
            end)
            row:SetScript("OnClick", function()
                if item.onClick then item.onClick() end
            end)
            y = y - (rowH + 1)
        end
    end

    d:SetSize(w, math.abs(y) + 6)
    d:ClearAllPoints()
    d:SetPoint("TOPLEFT", self.pill, "BOTTOMLEFT", 0, -4)
    d:Show()
    self._dropdownOpen = true
end

function M:EnsurePill()
    if self.pill or type(CreateFrame) ~= "function" then return self.pill end
    local t = Tokens()
    local f = CreateFrame("Button", "ToonAgeLoadoutPill", UIParent, "BackdropTemplate")
    f:SetSize(224, 28)
    f:SetFrameStrata("MEDIUM")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })

    local pos = TA.db and TA.db.loadoutPillPos
    if type(pos) == "table" and pos.point then
        f:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or -120)
    else
        f:SetPoint("TOP", UIParent, "TOP", 0, -18)
    end

    f._accent = f:CreateTexture(nil, "OVERLAY")
    f._accent:SetWidth(2)
    f._accent:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -2)
    f._accent:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 2)

    f._icon = f:CreateTexture(nil, "ARTWORK")
    f._icon:SetSize(16, 16)
    f._icon:SetPoint("LEFT", f, "LEFT", 8, 0)
    f._icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f._icon:SetTexture(t.logo)

    f._lbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f._lbl:SetFont(t.font, 10, "OUTLINE")
    f._lbl:SetPoint("LEFT", f._icon, "RIGHT", 6, 0)
    f._lbl:SetPoint("RIGHT", f, "RIGHT", -20, 0)
    f._lbl:SetJustifyH("LEFT")
    f._lbl:SetWordWrap(false)

    f._chev = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f._chev:SetFont(t.font, 9, "OUTLINE")
    f._chev:SetPoint("RIGHT", f, "RIGHT", -7, 0)
    f._chev:SetText("v")

    f:SetScript("OnDragStart", function(self)
        if TA.db and TA.db.loadoutPillLocked then return end
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        if type(TA.db) == "table" and point then
            TA.db.loadoutPillPos = { point = point, relPoint = relPoint, x = x, y = y }
        end
    end)
    f:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            OpenTalentsTab(TA.IsForever and nil or "builds")
            return
        end
        if M._dropdownOpen then
            M:CloseDropdown()
        else
            M:OpenDropdown()
        end
    end)
    f:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("ToonAge Loadouts", t.gold[1], t.gold[2], t.gold[3])
        GameTooltip:AddLine("Left-click: switch loadout or plan", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("Right-click: open Talents tab", 0.7, 0.7, 0.7)
        GameTooltip:AddLine("Drag to move · /ta pill to toggle", 0.55, 0.55, 0.55)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    self.pill = f
    return f
end

function M:UpdatePill()
    if self._suppressed or not M.ShouldShowPill() then
        self:CloseDropdown()
        if self.pill then self.pill:Hide() end
        return
    end
    local f = self:EnsurePill()
    if not f then return end
    local t = Tokens()
    SetColor(f.SetBackdropColor, f, t.shellFill)
    SetColor(f.SetBackdropBorderColor, f, t.rim)
    SetColor(f._accent.SetColorTexture, f._accent, t.accent)
    SetColor(f._lbl.SetTextColor, f._lbl, t.text)
    SetColor(f._chev.SetTextColor, f._chev, t.gold)
    f._lbl:SetText(CurrentPillLabel())
    f:Show()
end

function M:TogglePill(forceVal)
    if type(TA.db) ~= "table" then return end
    if forceVal == true then
        TA.db.showLoadoutPill = true
    elseif forceVal == false then
        TA.db.showLoadoutPill = false
    else
        TA.db.showLoadoutPill = not M.ShouldShowPill()
    end
    self:UpdatePill()
end

-- ── Events & Slash Command ───────────────────────────────────────────────────

function M:OnEvent(event)
    if event == "ENCOUNTER_START"
    or event == "UNIT_ENTERED_VEHICLE"
    or event == "PET_BATTLE_OPENING_START" then
        self._suppressed = true
        self:CloseDropdown()
        if self.pill then self.pill:Hide() end
        return
    end
    if event == "ENCOUNTER_END"
    or event == "UNIT_EXITED_VEHICLE"
    or event == "PET_BATTLE_OVER" then
        self._suppressed = false
        self:UpdatePill()
        return
    end
    if event == "PLAYER_LOGIN"
    or event == "PLAYER_ENTERING_WORLD"
    or event == "PLAYER_SPECIALIZATION_CHANGED"
    or event == "PLAYER_TALENT_UPDATE"
    or event == "TRAIT_CONFIG_UPDATED"
    or event == "TRAIT_CONFIG_LIST_UPDATED"
    or event == "PLAYER_REGEN_ENABLED" then
        self:UpdatePill()
    end
end

M.SlashCommands = {
    pill = function(_, arg)
        local cmd = (PlainStr(arg) or ""):lower():match("^%s*(.-)%s*$")
        if cmd == "on" then
            M:TogglePill(true)
        elseif cmd == "off" then
            M:TogglePill(false)
        elseif cmd == "reset" then
            if type(TA.db) == "table" then
                TA.db.loadoutPillPos = nil
                TA.db.showLoadoutPill = nil
            end
            if M.pill then
                M.pill:ClearAllPoints()
                M.pill:SetPoint("TOP", UIParent, "TOP", 0, -18)
            end
            M:UpdatePill()
        else
            M:TogglePill()
        end
        local state = M.ShouldShowPill() and "ON" or "OFF"
        TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r Talent Loadout HUD Pill: " .. state)
    end,
}
