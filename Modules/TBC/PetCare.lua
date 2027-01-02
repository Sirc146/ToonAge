-- ToonAge/Modules/Character/PetCare.lua (Anniversary — TBC Classic / Interface 20506)
--
-- Happiness/loyalty readout and a one-click Feed Pet button, in the spirit of
-- the classic Hunter addon Feed-O-Matic. This client still runs the pre-
-- Cataclysm pet model (GetPetHappiness/GetPetLoyalty, Feed Pet spell + a
-- food item), which is why this tab exists at all — retail's Pets.lua has no
-- equivalent because that mechanic was removed from later expansions.
--
-- NOTE: GetPetHappiness/GetPetLoyalty are confirmed present on this client
-- family (TBC Classic Anniversary / Classic Era / MoP Classic all still ship
-- the API), but every call is still pcall-guarded below — if a future patch
-- pulls the API, this tab degrades to "unavailable" instead of erroring.

local TA = ToonAge
local U = TA.Utils

local PetCare = {}
TA:RegisterModule("PetCare", PetCare)

PetCare.frames = {}

-- ─── Bag Scanning ───────────────────────────────────────────────────────

local _GetContainerItemInfo = (C_Container and C_Container.GetContainerItemInfo) or GetContainerItemInfo

local function SlotCount(bag, slot)
    if not _GetContainerItemInfo then
        return 0
    end
    if C_Container and C_Container.GetContainerItemInfo then
        local info = _GetContainerItemInfo(bag, slot)
        return (info and info.stackCount) or 0
    end
    local ok, _, itemCount = pcall(_GetContainerItemInfo, bag, slot)
    return (ok and itemCount) or 0
end

--- Scan all bags for the best food the pet will actually eat. Preference:
--- food at or above the pet's level (cheapest such food first), then the
--- highest-level food still within 30 levels, then unknown-level food, then
--- conjured food; within a rank the smallest stack first, as Feed-O-Matic does.
--- @param dietSet table  set of diet strings the active pet accepts
--- @return table|nil  { bag, slot, name, icon, level, weak, count }
local function FindBestFood(dietSet)
    local F = TA.Data.PetFoods
    local petLevel = UnitLevel and UnitLevel("pet") or nil
    if petLevel and petLevel <= 0 then petLevel = nil end
    local best

    for bag = 0, 4 do
        local numSlots = U.GetContainerNumSlots(bag)
        for slot = 1, numSlots do
            local link = U.GetContainerItemLink(bag, slot)
            if link then
                local name, _, _, _, _, _, _, _, _, icon = U.GetItemInfo(link)
                local entry = name and F:Get(name)
                if entry and dietSet[entry.diet] and F:IsEdible(entry, petLevel) then
                    local count = SlotCount(bag, slot)
                    local r1, r2 = F:Rank(entry, petLevel)
                    if not best
                        or r1 < best.r1
                        or (r1 == best.r1 and r2 < best.r2)
                        or (r1 == best.r1 and r2 == best.r2 and count < best.count)
                    then
                        best = { bag = bag, slot = slot, name = name, icon = icon,
                                 level = entry.level, count = count, r1 = r1, r2 = r2,
                                 weak = (r1 == 2) }
                    end
                end
            end
        end
    end

    return best
end

-- ─── Init & Events ──────────────────────────────────────────────────────

function PetCare:Init() end

function PetCare:OnEvent(event, ...)
    if event == "UNIT_PET" and (select(1, ...)) ~= "player" then
        return
    end
    -- Actual re-render on a relevant event is driven by Core/UI.lua's
    -- TAB_EVENTS-gated Refresh(); nothing to do here beyond the module
    -- contract's expectation that OnEvent exists.
end

-- ─── Render ─────────────────────────────────────────────────────────────

local BD = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
}

local function HappinessInfo(happiness)
    if happiness == 1 then
        return "Unhappy", "bad"
    elseif happiness == 2 then
        return "Content", "warn"
    elseif happiness == 3 then
        return "Happy", "good"
    end
    return "Unknown", "neutral"
end

-- ── Class Quests: Mandatory Pet-Acquisition Chains ────────────────────
-- Every checked-for ability is granted by completing a mandatory,
-- kill-a-demon/tame-a-beast class quest chain, not by leveling alone.
-- Checking IsSpellKnown(spellID) instead of a quest-ID sidesteps needing a
-- per-race/per-faction quest ID table (several of these quests have a
-- different ID for nearly every starting race) and works identically
-- whether the quest happens to be flagged complete or the spell was
-- granted some other way (race change, trainer refund, etc.).
--
-- NOTE: Warlock's Imp (spell 688) is deliberately excluded — it's the
-- starting demon, known from level 1 with no quest in this era, so
-- checking it would only ever produce false-reassurance, never a useful
-- warning.
--
-- WARN: this whole list applies to TBC (this install) but NOT to the
-- Classic/Cata build — Blizzard's patch 4.0.3a auto-granted all three
-- Warlock pet spells and removed their quest chains outright, while
-- Hunter's Taming the Beast survived. If this file is ever used as a
-- template for another install, that split must be preserved, not copied
-- wholesale.
local CLASS_PET_QUESTS = {
    HUNTER = {
        { spellID = 1515, minLevel = 10, label = "Taming the Beast", pet = "Tame Beast" },
    },
    WARLOCK = {
        { spellID = 697, minLevel = 10, label = "Summon Voidwalker quest", pet = "Voidwalker" },
        { spellID = 712, minLevel = 20, label = "Summon Succubus quest", pet = "Succubus" },
        { spellID = 691, minLevel = 30, label = "Summon Felhunter quest", pet = "Felhunter" },
    },
}

local function RenderClassQuestReminder(L, content, y)
    local class = TA.Utils.GetPlayerClass and TA.Utils.GetPlayerClass()
    local quests = class and CLASS_PET_QUESTS[class]
    if not quests then
        return y
    end

    local level = UnitLevel("player") or 0

    for _, q in ipairs(quests) do
        if level >= q.minLevel then
            local okKnown, known = pcall(IsSpellKnown, q.spellID)
            if okKnown and not known then
                y = L:DataRow(content, y, {
                    label = q.label,
                    value = "Missing",
                    status = "warn",
                    bold = true,
                    note = "See your class trainer to learn " .. q.pet .. ".",
                })
            end
        end
    end

    return y
end

local function BuildFeedButton()
    local btn = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate,BackdropTemplate")
    btn._laSecure = true
    btn:SetBackdrop(BD)
    btn:RegisterForClicks("AnyUp")

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT", btn, "LEFT", 8, 0)
    btn._icon = icon

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    btn._label = label

    return btn
end

function PetCare:Render(content, sidebar)
    for _, f in ipairs(self.frames) do
        f:Hide()
        f:SetParent(nil)
    end
    self.frames = {}

    local L = TA.Layout
    if sidebar and L and L.CharacterSidebar then
        L:CharacterSidebar(sidebar)
    end
    if not L then
        content:SetHeight(80)
        return
    end

    local y = -8
    local eraLabel = (TA.IsClassicEra and TA.ClassicModeLabel and TA.ClassicModeLabel())
        or (TA.IsTBC and "TBC Classic Anniversary")
        or "Classic"
    y = L:SectionHeader(content, y, "Pet Care", eraLabel)
    y = RenderClassQuestReminder(L, content, y)

    if not UnitExists("pet") then
        y = L:Paragraph(content, y,
            "No pet summoned. Call your pet to see its happiness, loyalty, and feed it.",
            { color = L.C_DIM })
        L:Finish(content, y)
        return
    end

    local petName = UnitName("pet") or "Unknown"
    local family = UnitCreatureFamily("pet") or "Unknown"

    local ok, happiness, dmgPct = pcall(GetPetHappiness)
    if not ok then
        happiness = nil
    end
    local okL, loyaltyText = pcall(GetPetLoyalty)
    if not okL then
        loyaltyText = nil
    end

    y = L:DataRow(content, y, {
        label = petName,
        value = family,
        bold = true,
        status = "good",
    })

    if happiness then
        local hLabel, hStatus = HappinessInfo(happiness)
        local detail = (dmgPct or 100) .. "% pet damage"
        if loyaltyText and loyaltyText ~= "" then
            detail = detail .. "  ·  " .. loyaltyText
        end
        y = L:DataRow(content, y, {
            label = "Happiness",
            value = hLabel,
            status = hStatus,
            bold = true,
            note = detail,
        })
    else
        y = L:Paragraph(content, y,
            "Happiness data unavailable on this client.",
            { color = L.C_DIM })
    end

    -- ── Feed button (Hunter only — Feed Pet targets a Hunter pet) ───
    local class = U.GetPlayerClass and U.GetPlayerClass()
    if class == "HUNTER" then
        local okDiet, d1, d2, d3, d4, d5 = pcall(GetPetFoodTypes)
        local dietSet, dietList = {}, {}
        if okDiet then
            for _, diet in ipairs({ d1, d2, d3, d4, d5 }) do
                if diet and diet ~= "" then
                    dietSet[diet] = true
                    table.insert(dietList, diet)
                end
            end
        end

        local food = next(dietSet) and FindBestFood(dietSet) or nil
        y = L:SectionHeader(content, y - 4, "Feeding",
            "Eats: " .. (#dietList > 0 and table.concat(dietList, ", ") or "unknown"))

        local inCombat = (type(InCombatLockdown) == "function") and InCombatLockdown() or false
        if inCombat then
            y = L:Paragraph(content, y,
                "One-click Feed Pet is unavailable during combat.",
                { color = L.C_DIM })
        elseif food and L.Acquire then
            local rowW = math.max((content:GetWidth() or 520) - 24, 200)
            local btn = L:Acquire("PetCareFeedBtn", content, BuildFeedButton)
            btn:SetSize(rowW, 30)
            btn:SetPoint("TOPLEFT", content, "TOPLEFT", 12, y)
            btn:SetAttribute("type1", "spell")
            local feedSpell = (type(GetSpellInfo) == "function" and select(1, GetSpellInfo(6991)))
                or (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(6991))
                or "Feed Pet"
            btn:SetAttribute("spell1", feedSpell)
            btn:SetAttribute("target-bag", food.bag)
            btn:SetAttribute("target-slot", food.slot)
            btn:SetBackdropColor(0.06, 0.16, 0.08, 0.96)
            btn:SetBackdropBorderColor(0.24, 0.62, 0.30, 0.88)

            btn._icon:Show()
            btn._icon:SetTexture(food.icon)
            btn._label:ClearAllPoints()
            btn._label:SetPoint("LEFT", btn._icon, "RIGHT", 8, 0)
            btn._label:SetJustifyH("LEFT")
            btn._label:SetText(("Feed  %s  (x%d)%s"):format(food.name, food.count,
                food.weak and "  |cFFFFAA33low level — little happiness|r" or ""))
            btn._label:SetTextColor(0.55, 1.00, 0.55, 1)
            y = y - 38
        else
            y = L:Paragraph(content, y,
                "No compatible food found in your bags.",
                { color = L.C_DIM })
        end
    else
        y = L:Paragraph(content, y - 4,
            "One-click feeding is available for Hunter pets.",
            { color = L.C_DIM })
    end

    L:Finish(content, y)
end
