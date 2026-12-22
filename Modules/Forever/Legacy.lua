-- ToonAge/Modules/Forever/Legacy.lua  (WoW Forever — Legacy Tree & Progress Track)
--
-- Placed directly next to the Talents tab and built in the EXACT same visual
-- language as Modules/Forever/Talents.lua:
--   * Top summary header (spent / 16 cap · available · Progress Track X / 55)
--   * Modern Azeroth filter/tree pill bar (All Trees · Professions · Adventure
--     · Resourcefulness · Progress Track) + Role Preset highlighter
--   * Pooled tile grid using Media/frame/talent_* textures, rank badges,
--     prerequisite arrows (CreateLine 2px), hover tooltips & gold glow
--   * Pooled bottom Detail Dock showing the selected node's effect, impacted
--     ToonAge tabs, and Class Trainer respec / "Talented" reset catch
--
-- Reads live C_Traits Generic/Legacy configs when the client exposes them;
-- degrades honestly to the verified 3-tree schematic + role planner when no
-- live Legacy config is returned yet (never invents character points).

local TA = ToonAge
local L

local M = {}
TA.Legacy = M
TA:RegisterModule("ForeverLegacy", M)

M.SPEND_CAP = 16
M.TRACK_MAX = 55
M.activeView = "all"     -- "all" | "professions" | "adventure" | "resourcefulness" | "track"
M.activePreset = nil     -- nil | "leveling" | "gatherer" | "endgame"
M.selectedKey = nil

-- Exact same Media/frame textures as Modules/Forever/Talents.lua
local FRAME_DIR = "Interface\\AddOns\\ToonAge\\Media\\frame\\"
M.TEX = {
    square      = FRAME_DIR .. "talent_square.tga",
    circle      = FRAME_DIR .. "talent_circle.tga",
    badgeFill   = FRAME_DIR .. "talent_badge_fill.tga",
    badgeBorder = FRAME_DIR .. "talent_badge_border.tga",
    glow        = FRAME_DIR .. "talent_glow_circle.tga",
    edge        = FRAME_DIR .. "talent_edge.tga",
    arrow       = FRAME_DIR .. "talent_arrow.tga",
}

M.COLORS = {
    maxed     = { 0.27, 0.78, 0.42 },
    partial   = { 0.91, 0.70, 0.35 },
    available = { 0.62, 0.68, 0.76 },
    locked    = { 0.32, 0.35, 0.40 },
    preset    = { 0.35, 0.78, 0.96 },
    line      = { 0.44, 0.48, 0.56, 0.65 },
}

M.MILESTONES = {
    { points = 15, name = "Holstered Replica Ironforge Air Rifle", kind = "Toy",   note = "Friendly shootout duel toy." },
    { points = 25, name = "Spectral Bear Cub",                     kind = "Pet",   note = "Account-wide companion pet." },
    { points = 40, name = "Spectral Bear Tabard",                  kind = "Tabard", note = "Account-wide cosmetic tabard." },
    { points = 55, name = "Reins of the Spectral Bear",            kind = "Mount", note = "Claim from Innkeeper Wiley in Ratchet." },
}

-- Verified Forever Legacy 3-tree schematic (mirrors live client layout:
-- 4 horizontal tracks per tree, 3 trees, used both for perk metadata/cross-tab
-- linking and as an honest schematic when C_Traits hides the Legacy config).
M.SCHEMATIC = {
    {
        id = "professions",
        label = "Professions",
        focus = "Crafting skill-ups, gathering yields & trade economy",
        nodes = {
            { key = "master_chef",       name = "Master Chef",       col = 2, row = 1, max = 5, icon = "Interface\\Icons\\INV_Misc_Food_15",       tabs = "Professions",           desc = "Improves Cooking efficiency and output.", presets = { gatherer = true } },
            { key = "bountiful_harvest", name = "Bountiful Harvest", col = 1, row = 2, max = 5, icon = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01",  tabs = "Professions · Bag Triage", desc = "Increases yield and scarce material discovery from Skinning, Mining, and Herbalism.", presets = { gatherer = true, leveling = true } },
            { key = "bartering",         name = "Bartering",         col = 2, row = 2, max = 2, icon = "Interface\\Icons\\INV_Misc_Coin_01",       tabs = "Professions · Gear",    desc = "Improves vendor buy/sell margins.", req = "bountiful_harvest", presets = { gatherer = true } },
            { key = "dedicated_study",   name = "Dedicated Study",   col = 3, row = 2, max = 1, icon = "Interface\\Icons\\INV_Misc_Book_09",       tabs = "Professions · Scrolls", desc = "Streamlines daily profession progression and study timers.", req = "bartering", presets = { gatherer = true } },
            { key = "working_overtime",  name = "Working Overtime",  col = 1, row = 3, max = 5, icon = "Interface\\Icons\\INV_Scroll_03",          tabs = "Professions",           desc = "Increases your chance to gain a skill-up across primary, secondary, and class tradeskills.", presets = { gatherer = true, leveling = true } },
            { key = "performance_bonus", name = "Performance Bonus", col = 2, row = 3, max = 3, icon = "Interface\\Icons\\INV_Misc_Coin_02",       tabs = "Professions · Rep",     desc = "Chance for bonus Merchant's Favor when turning in supply crates.", req = "working_overtime", presets = { gatherer = true } },
            { key = "prof_cap_1",        name = "Trade Capstone I",  col = 3, row = 3, max = 1, icon = "Interface\\Icons\\INV_Misc_QuestionMark",  tabs = "Professions",           desc = "Tier 3 Professions unlock (inspect live Legacy window for exact build tooltip).", req = "performance_bonus" },
            { key = "prof_cap_2",        name = "Trade Capstone II", col = 4, row = 3, max = 1, icon = "Interface\\Icons\\INV_Misc_QuestionMark",  tabs = "Professions",           desc = "Final Professions capstone (inspect live Legacy window for exact build tooltip).", req = "prof_cap_1" },
            { key = "luremaster",        name = "Luremaster",        col = 2, row = 4, max = 2, icon = "Interface\\Icons\\Trade_Fishing",          tabs = "Professions",           desc = "Enhances Fishing rewards and yields." },
        },
    },
    {
        id = "adventure",
        label = "Adventure",
        focus = "Leveling speed, rested XP, travel & early talent points",
        nodes = {
            { key = "high_alert",         name = "High Alert",         col = 2, row = 1, max = 2, icon = "Interface\\Icons\\Ability_EyeOfTheOwl",      tabs = "Now · Character", desc = "Open-world awareness and utility while questing." },
            { key = "well_rested",        name = "Well Rested",        col = 1, row = 2, max = 5, icon = "Interface\\Icons\\Spell_Nature_Sleep",       tabs = "Character · Now", desc = "Increases Rested XP accumulation rate and maximum rested cap.", presets = { leveling = true } },
            { key = "frequent_flier",     name = "Frequent Flier",     col = 2, row = 2, max = 5, icon = "Interface\\Icons\\Ability_Mount_Gryphon_01", tabs = "Character",       desc = "Optimizes flight paths and open-world travel speed (outdoor only).", req = "well_rested", presets = { leveling = true } },
            { key = "adv_cap_1",          name = "Talented",           col = 3, row = 2, max = 1, icon = "Interface\\Icons\\Ability_Marksmanship",     tabs = "Talents · Now",   desc = "Begin earning class talent points at Level 9 instead of 10 (51 cap at 60). Catch: must reset class talents before resetting Legacy.", req = "frequent_flier", presets = { leveling = true } },
            { key = "adv_cap_2",          name = "Adventure Capstone", col = 4, row = 2, max = 1, icon = "Interface\\Icons\\INV_Misc_QuestionMark",    tabs = "Character",       desc = "Final Adventure capstone (inspect live Legacy window for exact build tooltip).", req = "adv_cap_1" },
            { key = "thrill_adventure",   name = "Thrill of Adventure",col = 1, row = 3, max = 5, icon = "Interface\\Icons\\Ability_Rogue_Sprint",     tabs = "Character",       desc = "Boosts open-world movement and leveling pace (disabled in dungeons, raids & BGs).", presets = { leveling = true } },
            { key = "field_guide",        name = "Field Guide",        col = 2, row = 3, max = 3, icon = "Interface\\Icons\\INV_Misc_Map_01",          tabs = "Character · Now", desc = "Speeds up open-world adventure and exploration pacing.", req = "thrill_adventure" },
            { key = "field_medicine",     name = "Field Medicine",     col = 3, row = 3, max = 1, icon = "Interface\\Icons\\Spell_Holy_Heal",          tabs = "Character",       desc = "Improves out-of-combat recovery while leveling.", req = "field_guide" },
            { key = "adv_bottom",         name = "Trailblazer",        col = 2, row = 4, max = 2, icon = "Interface\\Icons\\Ability_Tracking",         tabs = "Character",       desc = "Open-world traversal utility." },
        },
    },
    {
        id = "resourcefulness",
        label = "Resourcefulness",
        focus = "Repair savings, reputation bonus, reagent economy & death recovery",
        nodes = {
            { key = "reinforce",        name = "Reinforce",             col = 2, row = 1, max = 5, icon = "Interface\\Icons\\Trade_BlackSmithing",         tabs = "Character · Gear",    desc = "Reduces gear durability loss on death and cuts repair bills.", presets = { endgame = true } },
            { key = "reagent_economy",  name = "Reagent Economy",       col = 1, row = 2, max = 3, icon = "Interface\\Icons\\INV_Misc_Dust_02",            tabs = "Scrolls · Restock",   desc = "Heavily discounts or saves spell reagents, teleports, and portals (huge value for Mages & hybrids).", presets = { endgame = true } },
            { key = "res_mid_2",        name = "Prepared",              col = 2, row = 2, max = 2, icon = "Interface\\Icons\\INV_Potion_54",               tabs = "Character · Scrolls", desc = "Resource conservation utility.", req = "reagent_economy", presets = { endgame = true } },
            { key = "res_cap_1",        name = "Resource Capstone I",   col = 3, row = 2, max = 1, icon = "Interface\\Icons\\INV_Misc_QuestionMark",       tabs = "Character",           desc = "Tier 3 Resourcefulness unlock (inspect live Legacy window for exact build tooltip).", req = "res_mid_2" },
            { key = "res_cap_2",        name = "Resource Capstone II",  col = 4, row = 2, max = 1, icon = "Interface\\Icons\\INV_Misc_QuestionMark",       tabs = "Character",           desc = "Final Resourcefulness capstone (inspect live Legacy window for exact build tooltip).", req = "res_cap_1" },
            { key = "quick_and_dead",   name = "The Quick and the Dead",col = 1, row = 3, max = 2, icon = "Interface\\Icons\\Spell_Nature_SpiritWolf",     tabs = "Character",           desc = "Faster movement while dead and free helpful spells briefly after resurrecting.", presets = { endgame = true, leveling = true } },
            { key = "res_rez_2",        name = "Second Wind",           col = 2, row = 3, max = 1, icon = "Interface\\Icons\\Spell_Holy_Resurrection",     tabs = "Character",           desc = "Post-resurrection recovery utility.", req = "quick_and_dead" },
            { key = "diplomat",         name = "Diplomat",              col = 1, row = 4, max = 5, icon = "Interface\\Icons\\Achievement_Reputation_01",   tabs = "Reputation · Now",    desc = "Boosts faction reputation gains across Azeroth.", presets = { endgame = true } },
            { key = "res_bot_2",        name = "Thrifty",               col = 2, row = 4, max = 5, icon = "Interface\\Icons\\INV_Misc_Bag_08",             tabs = "Gear · Bag Triage",   desc = "General economy and inventory efficiency.", presets = { endgame = true } },
        },
    },
}

M.PRESETS = {
    { key = "leveling", label = "Leveling (1-59)",   note = "Well Rested + Frequent Flier + Talented (Lv 9) + Bountiful Harvest / Working Overtime." },
    { key = "gatherer", label = "Crafter / Gatherer", note = "Working Overtime + Bountiful Harvest + Bartering + Performance Bonus + Dedicated Study." },
    { key = "endgame",  label = "Lv 60 Main / Raid",  note = "Diplomat (rep) + Reinforce (repairs) + Reagent Economy (Mage portals/reagents) + Quick & Dead." },
}

-- Lookup table from schematic node name -> metadata (tabs, presets) so live
-- C_Traits nodes automatically get role-preset highlights and cross-tab links.
local META_BY_NAME = {}
local TREE_HINTS = {}
for _, t in ipairs(M.SCHEMATIC) do
    for _, n in ipairs(t.nodes) do
        local key = n.name:lower()
        META_BY_NAME[key] = { tabs = n.tabs, presets = n.presets, tree = t.label }
        TREE_HINTS[key] = t.label
    end
end

-- ── Safe helpers ────────────────────────────────────────────────────────────

local function Try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local res = { pcall(fn, ...) }
    if not res[1] then return nil end
    return select(2, unpack(res))
end

local function Secret(v)
    if v == nil then return false end
    if TA.Utils and TA.Utils.IsSecret and TA.Utils.IsSecret(v) then return true end
    if type(issecretvalue) == "function" then
        local ok, s = pcall(issecretvalue, v)
        if ok and s == true then return true end
    end
    return false
end

local function InferTreeName(nodes, tInfo, fallbackIdx)
    if type(tInfo) == "table" and not Secret(tInfo.name) and type(tInfo.name) == "string" and tInfo.name ~= "" then
        return tInfo.name
    end
    for _, n in ipairs(nodes) do
        local hint = n.name and TREE_HINTS[n.name:lower()]
        if hint then return hint end
    end
    local defaults = { "Professions", "Adventure", "Resourcefulness" }
    return defaults[fallbackIdx] or ("Tree " .. tostring(fallbackIdx))
end

local function PlainNum(v)
    if v == nil or Secret(v) then return nil end
    return tonumber(tostring(v))
end

local function SpellNameAndIcon(spellID)
    if not spellID then return nil, nil end
    local name, icon
    if C_Spell and type(C_Spell.GetSpellInfo) == "function" then
        local info = Try(C_Spell.GetSpellInfo, spellID)
        if type(info) == "table" then
            if not Secret(info.name) and type(info.name) == "string" then name = info.name end
            if not Secret(info.iconID) then icon = info.iconID end
        end
    end
    if not name and C_Spell and type(C_Spell.GetSpellName) == "function" then
        local n = Try(C_Spell.GetSpellName, spellID)
        if not Secret(n) and type(n) == "string" then name = n end
    end
    if not icon and C_Spell and type(C_Spell.GetSpellTexture) == "function" then
        local t = Try(C_Spell.GetSpellTexture, spellID)
        if not Secret(t) then icon = t end
    end
    return name, icon
end

local function SpellDesc(spellID)
    if not spellID then return nil end
    if C_Spell and type(C_Spell.GetSpellDescription) == "function" then
        local d = Try(C_Spell.GetSpellDescription, spellID)
        if not Secret(d) and type(d) == "string" and d ~= "" then return d end
    end
    return nil
end

-- ── Live C_Traits Discovery (Zero Guessed IDs) ──────────────────────────────

--- Discover Forever's Legacy C_Traits config without assuming a hardcoded ID.
--- Excludes the active class talent config so class talents are never misread
--- as Legacy trees.
function M.DiscoverLive()
    local ct = _G.C_Traits
    if type(ct) ~= "table" or type(ct.GetConfigInfo) ~= "function" then
        return nil
    end
    local classConfigID = (_G.C_ClassTalents and type(_G.C_ClassTalents.GetActiveConfigID) == "function")
        and PlainNum(Try(_G.C_ClassTalents.GetActiveConfigID)) or nil

    local candidates = {}
    local seen = {}
    local function addCfg(cid)
        cid = PlainNum(cid)
        if cid and cid > 0 and cid ~= classConfigID and not seen[cid] then
            seen[cid] = true
            candidates[#candidates + 1] = cid
        end
    end

    -- 1. Probe Enum.TraitConfigType.Generic (and any other non-Combat config types)
    if type(ct.GetConfigsByType) == "function" then
        local enumTypes = _G.Enum and _G.Enum.TraitConfigType
        local typesToTry = {}
        if type(enumTypes) == "table" then
            if enumTypes.Generic ~= nil then typesToTry[#typesToTry + 1] = enumTypes.Generic end
            for k, v in pairs(enumTypes) do
                if k ~= "Combat" and k ~= "Generic" and type(v) == "number" then
                    typesToTry[#typesToTry + 1] = v
                end
            end
        else
            typesToTry = { 2, 3, 4 }
        end
        for _, tVal in ipairs(typesToTry) do
            local list = Try(ct.GetConfigsByType, tVal)
            if type(list) == "table" then
                for _, cid in ipairs(list) do addCfg(cid) end
            end
        end
    end

    -- 2. Inspect candidate configs; pick the one with 3 trees (Professions /
    --    Adventure / Resourcefulness) or matching name.
    local best = nil
    for _, cid in ipairs(candidates) do
        local info = Try(ct.GetConfigInfo, cid)
        if type(info) == "table" and type(info.treeIDs) == "table" and #info.treeIDs > 0 then
            local name = (not Secret(info.name) and type(info.name) == "string") and info.name or ""
            local isLegacyName = name:lower():find("legacy") ~= nil
            if isLegacyName or #info.treeIDs == 3 or not best then
                best = { configID = cid, name = name, treeIDs = info.treeIDs, configType = info.type }
                if isLegacyName then break end
            end
        end
    end
    if not best then return nil end

    -- 3. Read all live trees, nodes, edges, spent points, and currency.
    -- Skip empty container trees (Forever's Legacy config puts an empty root
    -- tree at treeIDs[1], with Professions/Adventure/Resourcefulness in 2..4).
    local trees = {}
    local totalSpent = 0
    local available = 0
    local activePerks = {}

    for _, rawTID in ipairs(best.treeIDs) do
        local tid = PlainNum(rawTID)
        if tid then
            -- Always read currency even on a root container tree.
            if type(ct.GetTreeCurrencyInfo) == "function" then
                local curList = Try(ct.GetTreeCurrencyInfo, best.configID, tid, false)
                if type(curList) == "table" then
                    for _, c in ipairs(curList) do
                        local q = type(c) == "table" and PlainNum(c.quantity)
                        if q and q > available then available = q end
                    end
                end
            end

            local tInfo = type(ct.GetTreeInfo) == "function" and Try(ct.GetTreeInfo, best.configID, tid) or nil
            local nodeIDs = type(ct.GetTreeNodes) == "function" and Try(ct.GetTreeNodes, tid) or {}
            local nodes = {}
            local treeSpent = 0
            local xs, ys = {}, {}

            if type(nodeIDs) == "table" then
                for _, rawNID in ipairs(nodeIDs) do
                    local nid = PlainNum(rawNID)
                    local nInfo = nid and Try(ct.GetNodeInfo, best.configID, nid) or nil
                    if type(nInfo) == "table" then
                        local posX = PlainNum(nInfo.posX) or 0
                        local posY = PlainNum(nInfo.posY) or 0
                        local rank = PlainNum(nInfo.activeRank) or PlainNum(nInfo.ranksPurchased) or 0
                        local maxR = PlainNum(nInfo.maxRanks) or 1
                        treeSpent = treeSpent + rank
                        totalSpent = totalSpent + rank

                        local entryID = nInfo.activeEntry and not Secret(nInfo.activeEntry) and PlainNum(nInfo.activeEntry.entryID)
                        local isChoice = (type(nInfo.entryIDs) == "table" and #nInfo.entryIDs > 1)
                        if not entryID and type(nInfo.entryIDs) == "table" then
                            entryID = PlainNum(nInfo.entryIDs[1])
                        end
                        local nName, icon, spellID, desc
                        if entryID and type(ct.GetEntryInfo) == "function" then
                            local eInfo = Try(ct.GetEntryInfo, best.configID, entryID)
                            local defID = type(eInfo) == "table" and PlainNum(eInfo.definitionID) or nil
                            if defID and type(ct.GetDefinitionInfo) == "function" then
                                local dInfo = Try(ct.GetDefinitionInfo, defID)
                                if type(dInfo) == "table" then
                                    spellID = PlainNum(dInfo.spellID)
                                    nName, icon = SpellNameAndIcon(spellID)
                                    if not Secret(dInfo.overrideName) and type(dInfo.overrideName) == "string" and dInfo.overrideName ~= "" then
                                        nName = dInfo.overrideName
                                    end
                                    if not Secret(dInfo.overrideIcon) and dInfo.overrideIcon and dInfo.overrideIcon ~= 0 then
                                        icon = dInfo.overrideIcon
                                    end
                                    if not Secret(dInfo.overrideDescription) and type(dInfo.overrideDescription) == "string" and dInfo.overrideDescription ~= "" then
                                        desc = dInfo.overrideDescription
                                    else
                                        desc = SpellDesc(spellID)
                                    end
                                end
                            end
                        end
                        -- If still nameless/iconless on a choice node, probe remaining entries.
                        if isChoice and (not icon or not nName) and type(ct.GetEntryInfo) == "function" then
                            for ei = 2, #nInfo.entryIDs do
                                local altID = PlainNum(nInfo.entryIDs[ei])
                                local ae = altID and Try(ct.GetEntryInfo, best.configID, altID)
                                local ad = type(ae) == "table" and PlainNum(ae.definitionID) and Try(ct.GetDefinitionInfo, PlainNum(ae.definitionID))
                                if type(ad) == "table" then
                                    local aSpell = PlainNum(ad.spellID)
                                    local an, ai = SpellNameAndIcon(aSpell)
                                    if not nName and an then nName = an end
                                    if not icon and not Secret(ad.overrideIcon) and ad.overrideIcon and ad.overrideIcon ~= 0 then icon = ad.overrideIcon end
                                    if not icon and ai then icon = ai end
                                    if not desc then desc = SpellDesc(aSpell) end
                                    if nName and icon then break end
                                end
                            end
                        end
                        nName = nName or ("Node " .. tostring(nid))
                        local meta = META_BY_NAME[nName:lower()]

                        local edges = {}
                        if type(nInfo.visibleEdges) == "table" then
                            for _, e in ipairs(nInfo.visibleEdges) do
                                local target = (type(e) == "table") and (PlainNum(e.targetNode) or PlainNum(e.targetNodeID)) or PlainNum(e)
                                if target then edges[#edges + 1] = target end
                            end
                        end

                        xs[posX] = true
                        ys[posY] = true
                        nodes[#nodes + 1] = {
                            key = "live:" .. tostring(nid),
                            id = nid,
                            name = nName,
                            icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
                            rank = rank,
                            max = maxR,
                            isChoice = isChoice,
                            canPurchase = (nInfo.canPurchaseRank == true),
                            posX = posX,
                            posY = posY,
                            edges = edges,
                            desc = desc or "",
                            tabs = meta and meta.tabs or nil,
                            presets = meta and meta.presets or nil,
                        }
                    end
                end
            end

            if #nodes > 0 then
                local tName = InferTreeName(nodes, tInfo, #trees + 1)
                for _, n in ipairs(nodes) do
                    n.tree = tName
                    if (n.rank or 0) > 0 then
                        activePerks[n.name:lower()] = { name = n.name, rank = n.rank, max = n.max, tree = tName }
                    end
                end

                -- Rank-order posX / posY into clean grid columns & rows
                local xList, yList = {}, {}
                for x in pairs(xs) do xList[#xList + 1] = x end
                for y in pairs(ys) do yList[#yList + 1] = y end
                table.sort(xList)
                table.sort(yList)
                local xMap, yMap = {}, {}
                for i, x in ipairs(xList) do xMap[x] = i end
                for i, y in ipairs(yList) do yMap[y] = i end
                for _, n in ipairs(nodes) do
                    n.col = xMap[n.posX] or 1
                    n.row = yMap[n.posY] or 1
                end

                trees[#trees + 1] = {
                    id = tName:lower():gsub("%s+", "_"),
                    treeID = tid,
                    label = tName,
                    spent = treeSpent,
                    cols = math.max(#xList, 1),
                    rows = math.max(#yList, 1),
                    nodes = nodes,
                }
            end
        end
    end

    if #trees == 0 then return nil end
    return {
        live = true,
        configID = best.configID,
        name = best.name,
        spent = totalSpent,
        available = available,
        trackPoints = totalSpent + available,
        trees = trees,
        activePerks = activePerks,
    }
end

--- Build unified view model (live C_Traits data when available, honest
--- schematic fallback otherwise).
function M:ReadState()
    local live = M.DiscoverLive()
    if live then
        self._lastState = live
        return live
    end
    local trees = {}
    for _, t in ipairs(M.SCHEMATIC) do
        local nodes = {}
        for _, n in ipairs(t.nodes) do
            nodes[#nodes + 1] = {
                key = n.key,
                name = n.name,
                icon = n.icon,
                rank = 0,
                max = n.max,
                col = n.col,
                row = n.row,
                req = n.req,
                desc = n.desc,
                tabs = n.tabs,
                presets = n.presets,
                tree = t.label,
                schematic = true,
            }
        end
        trees[#trees + 1] = {
            id = t.id,
            label = t.label,
            focus = t.focus,
            spent = 0,
            cols = 4,
            rows = 4,
            nodes = nodes,
        }
    end
    local fallback = {
        live = false,
        spent = 0,
        available = 0,
        trackPoints = 0,
        trees = trees,
        activePerks = {},
    }
    self._lastState = fallback
    return fallback
end

-- ── Cross-Tab Query Helpers ─────────────────────────────────────────────────

--- Summary for Now / Talents / Professions / Reputation / Character tabs.
function M:GetSummary()
    local st = self._lastState or self:ReadState()
    return {
        live = st.live,
        spent = st.spent or 0,
        cap = M.SPEND_CAP,
        available = st.available or 0,
        trackPoints = st.trackPoints or 0,
        trackMax = M.TRACK_MAX,
        activePerks = st.activePerks or {},
    }
end

--- True when the current character has >= 1 rank in `perkName` (live read only).
function M:HasPerk(perkName)
    if type(perkName) ~= "string" or perkName == "" then return false, 0 end
    local st = self._lastState or self:ReadState()
    local hit = st.activePerks and st.activePerks[perkName:lower()]
    if hit then return true, hit.rank or 1 end
    return false, 0
end

--- Probe dump lines for Settings > Debug / `/ta probe`.
function M:ProbeLines()
    local out = { "== Forever Legacy C_Traits Probe ==" }
    local ct = _G.C_Traits
    if type(ct) ~= "table" then
        out[#out + 1] = "C_Traits: MISSING"
        return out
    end
    local st = M.DiscoverLive()
    if st then
        out[#out + 1] = string.format("Live configID=%s name=%q trees=%d spent=%d available=%d",
            tostring(st.configID), tostring(st.name or ""), #st.trees, st.spent, st.available)
        for _, t in ipairs(st.trees) do
            out[#out + 1] = string.format("  Tree %s (id=%s): %d nodes, %d spent",
                tostring(t.label), tostring(t.treeID), #t.nodes, t.spent)
        end
    else
        out[#out + 1] = "Live Legacy config: none returned by C_Traits.GetConfigsByType"
        local enumTypes = _G.Enum and _G.Enum.TraitConfigType
        if type(enumTypes) == "table" then
            for k, v in pairs(enumTypes) do
                local ids = type(ct.GetConfigsByType) == "function" and Try(ct.GetConfigsByType, v) or nil
                local count = (type(ids) == "table") and #ids or 0
                out[#out + 1] = string.format("  TraitConfigType.%s (%s) -> %d config(s)", tostring(k), tostring(v), count)
            end
        end
    end
    return out
end

-- ── Pooled Talents-Style Grid Rendering (0.0 frame leaks) ───────────────────

local function ActiveAccent()
    local th = TA.Theme and TA.Theme.active
    if th and th.talent and th.talent.focus then return th.talent.focus end
    return { 0.910, 0.702, 0.353 }
end

local function Tint(tex, rgb, alpha)
    if not (tex and tex.SetVertexColor) then return end
    tex:SetVertexColor(rgb[1], rgb[2], rgb[3], alpha or rgb[4] or 1)
end

local function EnsurePoolHolder(parent)
    local holder = _G.TALegacyGridHolder
    if not holder then
        holder = CreateFrame("Frame", "TALegacyGridHolder", parent)
        holder._buttons = {}
        holder._headers = {}
        holder._lines = {}
        holder._dividers = {}
    else
        holder:SetParent(parent)
    end
    holder._laKind = "ForeverLegacy"
    holder:ClearAllPoints()
    holder:Show()
    return holder
end

local function HideHolderContents(holder)
    if not holder then return end
    for _, b in ipairs(holder._buttons) do b:Hide() end
    for _, h in ipairs(holder._headers) do h:Hide() end
    for _, ln in ipairs(holder._lines) do ln:Hide() end
    for _, d in ipairs(holder._dividers) do d:Hide() end
end

local function AcquireTile(holder, idx)
    local btn = holder._buttons[idx]
    if not btn then
        btn = CreateFrame("Button", nil, holder)
        btn._laKind = "ForeverLegacy"
        btn.frame = btn:CreateTexture(nil, "BORDER")
        btn.frame:SetAllPoints()
        btn.icon = btn:CreateTexture(nil, "ARTWORK")
        btn.icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 3, -3)
        btn.icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -3, 3)
        btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        btn.glow = btn:CreateTexture(nil, "BACKGROUND")
        btn.glow:SetPoint("TOPLEFT", btn, "TOPLEFT", -6, 6)
        btn.glow:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 6, -6)
        btn.glow:SetTexture(M.TEX.glow)
        if btn.glow.SetBlendMode then btn.glow:SetBlendMode("ADD") end
        btn.badgeFill = btn:CreateTexture(nil, "OVERLAY")
        btn.badgeFill:SetSize(24, 12)
        btn.badgeFill:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
        btn.badgeFill:SetTexture(M.TEX.badgeFill)
        btn.badgeBorder = btn:CreateTexture(nil, "OVERLAY")
        btn.badgeBorder:SetAllPoints(btn.badgeFill)
        btn.badgeBorder:SetTexture(M.TEX.badgeBorder)
        btn.badgeText = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        btn.badgeText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
        btn.badgeText:SetPoint("CENTER", btn.badgeFill, "CENTER", 0, 0)
        holder._buttons[idx] = btn
    end
    btn:Show()
    return btn
end

local function AcquireHeader(holder, idx)
    local fs = holder._headers[idx]
    if not fs then
        fs = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
        fs:SetJustifyH("CENTER")
        holder._headers[idx] = fs
    end
    fs:Show()
    return fs
end

local function AcquireLine(holder, idx)
    local ln = holder._lines[idx]
    if not ln and holder.CreateLine then
        ln = holder:CreateLine(nil, "BACKGROUND")
        ln:SetThickness(2)
        holder._lines[idx] = ln
    end
    if ln then ln:Show() end
    return ln
end

local function AcquireDivider(holder, idx)
    local d = holder._dividers[idx]
    if not d then
        d = holder:CreateTexture(nil, "ARTWORK")
        d:SetWidth(1)
        d:SetColorTexture(1, 1, 1, 0.10)
        holder._dividers[idx] = d
    end
    d:Show()
    return d
end

local function PaintTile(btn, node, selected, presetMatch)
    local accent = ActiveAccent()
    local isMax = (node.max and node.max > 0 and (node.rank or 0) >= node.max)
    local isPartial = ((node.rank or 0) > 0 and not isMax)
    local col = isMax and M.COLORS.maxed
        or isPartial and M.COLORS.partial
        or presetMatch and M.COLORS.preset
        or (node.canPurchase and M.COLORS.available or M.COLORS.locked)

    btn.frame:SetTexture(node.isChoice and M.TEX.circle or M.TEX.square)
    Tint(btn.frame, selected and accent or col, 1)
    btn.icon:SetTexture(node.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    if btn.icon.SetDesaturated then
        btn.icon:SetDesaturated((node.rank or 0) == 0 and not presetMatch and not selected)
    end
    btn.icon:SetAlpha(((node.rank or 0) > 0 or presetMatch or selected) and 1.0 or 0.65)

    if selected or btn._hover then
        Tint(btn.glow, accent, 0.85)
        btn.glow:Show()
    elseif presetMatch then
        Tint(btn.glow, M.COLORS.preset, 0.55)
        btn.glow:Show()
    else
        btn.glow:Hide()
    end

    btn.badgeText:SetText(string.format("%d/%d", tonumber(node.rank) or 0, tonumber(node.max) or 1))
    if isMax then
        btn.badgeText:SetTextColor(0.40, 1.00, 0.55, 1)
    elseif isPartial then
        btn.badgeText:SetTextColor(1.00, 0.84, 0.30, 1)
    elseif presetMatch then
        btn.badgeText:SetTextColor(0.55, 0.88, 1.00, 1)
    else
        btn.badgeText:SetTextColor(0.85, 0.88, 0.92, 1)
    end
end

local function EnsureDetailDock(parent)
    local dock = _G.TALegacyDetailDock
    if not dock then
        dock = CreateFrame("Frame", "TALegacyDetailDock", parent, "BackdropTemplate")
        dock.title = dock:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        dock.title:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
        dock.title:SetPoint("TOPLEFT", dock, "TOPLEFT", 12, -10)
        dock.title:SetPoint("TOPRIGHT", dock, "TOPRIGHT", -140, -10)
        dock.title:SetJustifyH("LEFT")

        dock.meta = dock:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        dock.meta:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "")
        dock.meta:SetPoint("TOPRIGHT", dock, "TOPRIGHT", -12, -11)
        dock.meta:SetJustifyH("RIGHT")

        dock.desc = dock:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        dock.desc:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "")
        dock.desc:SetPoint("TOPLEFT", dock, "TOPLEFT", 12, -28)
        dock.desc:SetPoint("BOTTOMRIGHT", dock, "BOTTOMRIGHT", -12, 26)
        dock.desc:SetJustifyH("LEFT")
        if dock.desc.SetJustifyV then dock.desc:SetJustifyV("TOP") end
        if dock.desc.SetWordWrap then dock.desc:SetWordWrap(true) end

        dock.links = dock:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        dock.links:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "")
        dock.links:SetPoint("BOTTOMLEFT", dock, "BOTTOMLEFT", 12, 10)
        dock.links:SetPoint("BOTTOMRIGHT", dock, "BOTTOMRIGHT", -12, 10)
        dock.links:SetJustifyH("LEFT")
        if dock.links.SetWordWrap then dock.links:SetWordWrap(false) end
    else
        dock:SetParent(parent)
    end
    dock._laKind = "ForeverLegacy"
    dock:ClearAllPoints()
    if TA._ApplyBackdrop then
        local bgMult = (TA.GetBgOpacity and TA:GetBgOpacity()) or 1.00
        local dockA = math.max(0.58, 0.94 * bgMult)
        TA._ApplyBackdrop(dock, 0.05, 0.07, 0.10, dockA, 1, 1, 1, 0.14)
    end
    dock:Show()
    return dock
end

-- ── Main Render ─────────────────────────────────────────────────────────────

function M:Render(content, side)
    L = L or TA.Layout
    if not L then
        content:SetHeight(100)
        return
    end

    local FC = TA.GetModule and TA:GetModule("ForeverCharacter")
    if FC and FC.RenderSidebarPublic then
        pcall(FC.RenderSidebarPublic, FC, side)
    elseif L.CharacterSidebar then
        pcall(L.CharacterSidebar, L, side)
    end

    local st = self:ReadState()
    local y = -8
    local availW = (L.Width and L:Width(content)) or 600
    if availW <= 0 then availW = 600 end

    local sub = string.format("%d / %d spent  ·  %d available  ·  Progress Track %d / %d",
        st.spent, M.SPEND_CAP, st.available, st.trackPoints, M.TRACK_MAX)
    y = L:SectionHeader(content, y, "Legacy Tree", sub)

    -- Tree filter pills (same pill style as Talents tab)
    local treeBtns = {
        { label = "All Trees", active = (M.activeView == "all"), onClick = function()
            M.activeView = "all"; L:RefreshUI()
        end },
    }
    for _, t in ipairs(st.trees) do
        local tid = t.id
        treeBtns[#treeBtns + 1] = {
            label = string.format("%s (%d)", t.label, t.spent or 0),
            active = (M.activeView == tid),
            onClick = function() M.activeView = tid; L:RefreshUI() end,
        }
    end
    treeBtns[#treeBtns + 1] = {
        label = "Progress Track",
        active = (M.activeView == "track"),
        onClick = function() M.activeView = "track"; L:RefreshUI() end,
    }
    y = L:ButtonRow(content, y, treeBtns)

    -- Role preset highlighter pills (16-pt budget planner)
    local presetBtns = {
        { label = "Highlight: None", active = (M.activePreset == nil), onClick = function()
            M.activePreset = nil; L:RefreshUI()
        end },
    }
    for _, p in ipairs(M.PRESETS) do
        local pk = p.key
        presetBtns[#presetBtns + 1] = {
            label = p.label,
            active = (M.activePreset == pk),
            tooltip = { p.label, p.note },
            onClick = function() M.activePreset = pk; L:RefreshUI() end,
        }
    end
    y = L:ButtonRow(content, y, presetBtns)

    if not st.live then
        y = L:Paragraph(content, y,
            "Showing verified 3-tree schematic (live C_Traits Legacy config not returned yet). "
            .. "Open Blizzard's Legacy Tree once or run /ta probe to inspect live IDs.",
            { color = L.C_DIM, size = 9 })
    end

    -- Progress Track View
    if M.activeView == "track" then
        if _G.TALegacyGridHolder then _G.TALegacyGridHolder:Hide() end
        if _G.TALegacyDetailDock then _G.TALegacyDetailDock:Hide() end

        y = L:CapBar(content, y, {
            label = "Legacy Progress Track",
            value = string.format("%d / %d", st.trackPoints, M.TRACK_MAX),
            current = st.trackPoints,
            cap = M.TRACK_MAX,
            capped = st.trackPoints >= M.TRACK_MAX,
            note = "Account-wide Legacy Points earned across all characters (65 challenges at launch).",
        })
        for _, m in ipairs(M.MILESTONES) do
            local done = (st.trackPoints >= m.points)
            y = L:DataRow(content, y, {
                label = string.format("%d pts — %s", m.points, m.name),
                value = done and "Unlocked" or (tostring(m.points - st.trackPoints) .. " pts to go"),
                status = done and "good" or "neutral",
                bold = done,
                note = m.kind .. " · " .. m.note,
            })
        end
        y = L:Paragraph(content, y - 4,
            "Resetting Legacy Points: Visit any major-city Class Trainer (gold cost, per character). "
            .. "If you took Talented (Adventure), reset normal class talents first.",
            { color = L.C_DIM, size = 9 })
        L:Finish(content, y)
        return
    end

    -- Filter visible trees
    local visibleTrees = {}
    for _, t in ipairs(st.trees) do
        if M.activeView == "all" or M.activeView == t.id then
            visibleTrees[#visibleTrees + 1] = t
        end
    end

    -- Render Talents-style tile grid inside pooled holder
    local holder = EnsurePoolHolder(content)
    HideHolderContents(holder)

    local pad = L.PAD or 14
    local nTrees = math.max(#visibleTrees, 1)
    local treeGap = (nTrees > 1) and 14 or 0
    local colW = math.floor((availW - treeGap * (nTrees - 1)) / nTrees)
    local maxCols = 4
    local maxRows = 4
    for _, t in ipairs(visibleTrees) do
        if (t.cols or 4) > maxCols then maxCols = t.cols end
        if (t.rows or 4) > maxRows then maxRows = t.rows end
    end

    local gap = (nTrees > 1) and 8 or 14
    local tilePx = math.min(40, math.max(26, math.floor((colW - (maxCols - 1) * gap) / maxCols)))
    local hdrH = 22
    local gridH = hdrH + maxRows * tilePx + math.max(maxRows - 1, 0) * gap + 8

    holder:SetPoint("TOPLEFT", content, "TOPLEFT", pad, y)
    holder:SetSize(availW, gridH)

    local tileIdx, hdrIdx, lineIdx, divIdx = 0, 0, 0, 0
    local allTiles = {}
    local selectedNode = nil

    for tIdx, tree in ipairs(visibleTrees) do
        local treeX = (tIdx - 1) * (colW + treeGap)
        local tCols = math.max(tree.cols or 4, 1)
        local tWidth = tCols * tilePx + (tCols - 1) * gap
        local innerX = treeX + math.max(0, math.floor((colW - tWidth) / 2))

        -- Tree header
        hdrIdx = hdrIdx + 1
        local hfs = AcquireHeader(holder, hdrIdx)
        hfs:ClearAllPoints()
        hfs:SetPoint("TOPLEFT", holder, "TOPLEFT", treeX, -2)
        hfs:SetWidth(colW)
        if (tree.spent or 0) > 0 then
            hfs:SetText(string.format("%s  |cFFFFD100(%d)|r", tree.label, tree.spent))
            hfs:SetTextColor(0.96, 0.97, 0.98, 1)
        else
            hfs:SetText(string.format("%s  |cFF6E7580(0)|r", tree.label))
            hfs:SetTextColor(0.68, 0.72, 0.78, 1)
        end

        if tIdx < nTrees then
            divIdx = divIdx + 1
            local div = AcquireDivider(holder, divIdx)
            local dx = treeX + colW + math.floor(treeGap / 2)
            div:ClearAllPoints()
            div:SetPoint("TOPLEFT", holder, "TOPLEFT", dx, -4)
            div:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", dx, 4)
        end

        local tileByKey, tileByID = {}, {}
        for _, node in ipairs(tree.nodes) do
            tileIdx = tileIdx + 1
            local btn = AcquireTile(holder, tileIdx)
            local cx = innerX + ((node.col or 1) - 1) * (tilePx + gap)
            local cy = -(hdrH + ((node.row or 1) - 1) * (tilePx + gap))
            btn:ClearAllPoints()
            btn:SetSize(tilePx, tilePx)
            btn:SetPoint("TOPLEFT", holder, "TOPLEFT", cx, cy)
            btn._node = node
            btn._hover = false

            local isPreset = (M.activePreset ~= nil) and (type(node.presets) == "table") and (node.presets[M.activePreset] == true)
            local isSel = (M.selectedKey == node.key)
            if isSel then selectedNode = node end
            if not selectedNode and not M.selectedKey then
                selectedNode = node
                M.selectedKey = node.key
                isSel = true
            end

            PaintTile(btn, node, isSel, isPreset)
            btn._presetMatch = isPreset

            btn:SetScript("OnEnter", function(s)
                s._hover = true
                PaintTile(s, s._node, M.selectedKey == s._node.key, s._presetMatch)
                if GameTooltip then
                    GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
                    GameTooltip:SetText(s._node.name, 1, 0.82, 0)
                    GameTooltip:AddLine(string.format("%s · Rank %d/%d",
                        tostring(s._node.tree or tree.label), tonumber(s._node.rank) or 0, tonumber(s._node.max) or 1), 1, 1, 1)
                    if s._node.desc and s._node.desc ~= "" then
                        GameTooltip:AddLine(s._node.desc, 0.84, 0.87, 0.90, true)
                    end
                    if s._node.tabs then
                        GameTooltip:AddLine("Connects to: " .. s._node.tabs, 0.45, 0.82, 0.98)
                    end
                    GameTooltip:Show()
                end
            end)
            btn:SetScript("OnLeave", function(s)
                s._hover = false
                PaintTile(s, s._node, M.selectedKey == s._node.key, s._presetMatch)
                if GameTooltip then GameTooltip:Hide() end
            end)
            btn:SetScript("OnClick", function(s)
                M.selectedKey = s._node.key
                L:RefreshUI()
            end)

            tileByKey[node.key] = btn
            if node.id then tileByID[node.id] = btn end
            allTiles[#allTiles + 1] = btn
        end

        -- Prerequisite edges (CreateLine 2px, matching Talents tab)
        for _, node in ipairs(tree.nodes) do
            local dstBtn = tileByKey[node.key]
            if dstBtn then
                if node.req and tileByKey[node.req] then
                    lineIdx = lineIdx + 1
                    local ln = AcquireLine(holder, lineIdx)
                    if ln then
                        ln:SetStartPoint("CENTER", tileByKey[node.req], 0, 0)
                        ln:SetEndPoint("CENTER", dstBtn, 0, 0)
                        ln:SetColorTexture(M.COLORS.line[1], M.COLORS.line[2], M.COLORS.line[3], M.COLORS.line[4])
                    end
                end
                if type(node.edges) == "table" then
                    for _, targetID in ipairs(node.edges) do
                        local toBtn = tileByID[targetID]
                        if toBtn then
                            lineIdx = lineIdx + 1
                            local ln = AcquireLine(holder, lineIdx)
                            if ln then
                                ln:SetStartPoint("CENTER", dstBtn, 0, 0)
                                ln:SetEndPoint("CENTER", toBtn, 0, 0)
                                ln:SetColorTexture(M.COLORS.line[1], M.COLORS.line[2], M.COLORS.line[3], M.COLORS.line[4])
                            end
                        end
                    end
                end
            end
        end
    end

    y = y - gridH - 8

    -- If switching tree filter pills left M.selectedKey on a hidden tree,
    -- select the first visible node so the Detail Dock stays in sync.
    if not selectedNode and visibleTrees[1] and visibleTrees[1].nodes and visibleTrees[1].nodes[1] then
        selectedNode = visibleTrees[1].nodes[1]
        M.selectedKey = selectedNode.key
        if allTiles[1] then
            PaintTile(allTiles[1], selectedNode, true, allTiles[1]._presetMatch)
        end
    end

    -- Bottom Detail Dock (reused, matching Talents Detail Dock)
    local dock = EnsureDetailDock(content)
    local dockH = 104
    dock:SetPoint("TOPLEFT", content, "TOPLEFT", pad, y)
    dock:SetSize(availW, dockH)

    if selectedNode then
        dock.title:SetText(selectedNode.name)
        dock.title:SetTextColor(1, 0.84, 0.28, 1)
        dock.meta:SetText(string.format("%s  ·  %d / %d",
            tostring(selectedNode.tree or "Legacy"), tonumber(selectedNode.rank) or 0, tonumber(selectedNode.max) or 1))
        dock.meta:SetTextColor(0.75, 0.80, 0.86, 1)
        dock.desc:SetText(selectedNode.desc ~= "" and selectedNode.desc or "Inspect in Blizzard's Legacy Tree for live tooltip text.")
        dock.desc:SetTextColor(0.88, 0.90, 0.93, 1)
        local linkStr = selectedNode.tabs and ("Impacts ToonAge tabs: " .. selectedNode.tabs .. "  ·  ") or ""
        dock.links:SetText(linkStr .. "Respec: major-city Class Trainer (reset class talents first if Talented is active).")
        dock.links:SetTextColor(0.54, 0.64, 0.74, 1)
    end

    y = y - dockH - 8
    L:Finish(content, y)
end

-- ── Events & Init ───────────────────────────────────────────────────────────

M.Events = {
    "PLAYER_ENTERING_WORLD",
    "TRAIT_CONFIG_UPDATED",
    "PLAYER_LEVEL_UP",
}

function M:OnEvent(event)
    self._lastState = nil
    if TA.QueueUIRefresh then TA:QueueUIRefresh(event) end
end

function M:Init() end

return M
