-- ToonAge/Modules/Arrow.lua (Classic — MoP 50504)
-- Draggable, scroll-to-resize, right-click-lockable HUD arrow.
-- Layout: arrow -> white distance -> grey ETA -> gold objective title.
-- A typed /way label sits 2px under the distance, in body text, and hides on arrival.
--
-- Classic adaptation:
--   - Removed C_QuestLog.GetNextWaypoint (doesn't exist in MoP Classic)
--   - Removed C_SuperTrack references
--   - Removed C_Navigation references
--   - Resolves coords from guide steps + CoordResolver only
--   - GetPlayerFacing() works in MoP Classic
--   - C_Map.GetBestMapForUnit exists in MoP Classic
--
-- Bearing math (WoW specifics):
--   World x is north and world y is west, already in yards. Bearing is
--   atan2(dW, dN), counter-clockwise from north, minus GetPlayerFacing.
--   If that world position is missing, map Y increases south and the
--   fallback is atan2(-dx, -dy): North 0, West +pi/2, East -pi/2.
--   Facing comes from GetPlayerFacing only. A nil result hides the arrow
--   unless a real step can stand in for it. The minimap rotation is not used.

local TA = ToonAge
local U  = TA.Utils

local Arrow = {}
TA:RegisterModule("Arrow", Arrow)

Arrow.frame        = nil
Arrow.throttle     = 0
Arrow.currentAngle = nil   -- lerped rotation state; nil = snap on next Tick
Arrow.manualWaypoint = nil -- { map=mapID, x=0-1, y=0-1, title=string } — set by /ta way
local UPDATE_HZ  = 0.03   -- ~33 Hz for smooth rotation
local LERP_RATE  = 0.35   -- fraction of the remaining angle closed per tick

local ARROW_W, ARROW_H = 80, 100

-- Shortest-path angle interpolation
local function LerpAngle(current, target, factor)
    local twoPi = math.pi * 2
    local diff  = (target - current + math.pi) % twoPi - math.pi
    return current + diff * factor
end

-- ── Helpers ───────────────────────────────────────────────────────────────

local function GetTargetStep()
    local QT = TA:GetModule("QuestTracker")
    if not QT then return nil end
    if not (QT.guideID and QT.stepIdx) then return nil end
    local guide = TA.Guides and TA.Guides[QT.guideID]
    if not guide then return nil end
    return guide.steps[QT.stepIdx]
end

local function PaintEstimate(f, step)
    f._estimateStep = step
end

local function HideArrowArt(f)
    if f.arrowTex then f.arrowTex:Hide() end
    if f.arrivedTex then f.arrivedTex:Hide() end
end

local function GetTravelSpeed()
    local TM = TA:GetModule("TravelModes")
    return (TM and TM:GetSpeed()) or 7
end

--- Map-fraction fallback bearing. dx is east, dy is south.
--- Used only when world position is missing. Same circle as GetPlayerFacing:
--- north 0, west +pi/2, east -pi/2.
function Arrow.Bearing(dx, dy)
    return math.atan2(-(dx or 0), -(dy or 0))
end

-- GetPlayerFacing, or the direction of the last real step.
-- north/west are world yards (x north, y west). Without them the step is
-- read in map fractions. Nil hides the arrow instead of aiming north.
local function ResolveFacing(self, px, py, north, west)
    if type(GetPlayerFacing) == "function" then
        local ok, raw = pcall(GetPlayerFacing)
        if ok and raw ~= nil then
            local n = tonumber(tostring(raw))
            if n then return n end
        end
    end
    if north ~= nil and west ~= nil and self._lastNorth ~= nil and self._lastWest ~= nil then
        local dN = north - self._lastNorth
        local dW = west - self._lastWest
        if math.sqrt(dN * dN + dW * dW) > 1 then
            return math.atan2(dW, dN)
        end
        if self._lastFacing then return self._lastFacing end
    elseif self._lastPx and self._lastPy then
        local mdx = px - self._lastPx
        local mdy = py - self._lastPy
        if math.sqrt(mdx * mdx + mdy * mdy) > 0.0001 then
            return Arrow.Bearing(mdx, mdy)
        end
        if self._lastFacing then return self._lastFacing end
    end
    return nil
end

-- Resolve a step's map/x/y using CoordResolver (Classic priority chain)
-- No C_QuestLog.GetNextWaypoint or C_SuperTrack in MoP Classic.
local function GetEffectiveCoord(step)
    -- PRIORITY 1: CoordResolver (QuestPOI + guide coords + adjacent steps)
    local CR = TA:GetModule("CoordResolver")
    if CR and step.questID then
        local resolved = CR:Resolve(step.questID, step, step.objectiveIndex)
        if resolved and resolved.map and resolved.map > 0
           and resolved.x and (resolved.x > 0 or resolved.y > 0)
           and resolved.x <= 1 and resolved.y <= 1 then
            return resolved.map, resolved.x, resolved.y
        end
    end

    -- PRIORITY 2: Manual guide coords
    if step.coord then
        local coordMap = step.coord.map or 0
        local cx, cy   = step.coord.x or 0, step.coord.y or 0
        if coordMap ~= 0 or cx ~= 0 or cy ~= 0 then
            return coordMap, cx, cy
        end
    end

    -- Nothing available
    return 0, 0, 0
end

-- Exposed so QuestTracker can reuse the same resolution
Arrow.GetEffectiveCoord = GetEffectiveCoord

-- ── Frame construction ────────────────────────────────────────────────────

function Arrow:InitFrame()
    local f = CreateFrame("Button", "TAWaypointArrow", UIParent)
    f:SetSize(ARROW_W, ARROW_H)
    f:SetFrameStrata("HIGH")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetClampedToScreen(true)

    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(fr)
        fr:StopMovingOrSizing()
        if TA.charDB then
            TA.charDB.arrow   = TA.charDB.arrow or {}
            TA.charDB.arrow.x = fr:GetLeft()
            TA.charDB.arrow.y = fr:GetTop()
        end
    end)

    -- Scroll-wheel resize, 32–64 px on the texture itself.
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(fr, delta)
        local size = U.WaypointSize((fr._arrowSize or U.WAYPOINT_SIZE_DEFAULT) + delta * 4, false)
        fr._arrowSize = size
        if TA.charDB then TA.charDB.arrow = TA.charDB.arrow or {}; TA.charDB.arrow.size = size end
    end)

    -- Right-click to toggle drag lock
    f:RegisterForClicks("RightButtonUp")
    f:SetScript("OnClick", function(fr, button)
        if button ~= "RightButton" then return end
        TA.charDB.arrow = TA.charDB.arrow or {}
        TA.charDB.arrow.locked = not TA.charDB.arrow.locked
        if TA.charDB.arrow.locked then
            fr:RegisterForDrag()
            TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[TA Arrow]|r Locked. Right-click to unlock.")
        else
            fr:RegisterForDrag("LeftButton")
            TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[TA Arrow]|r Unlocked. Drag to move.")
        end
    end)

    f:SetScript("OnEnter", function(fr)
        GameTooltip:SetOwner(fr, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Guide Arrow", 1, 0.82, 0)
        GameTooltip:AddLine("Right-click: Lock / Unlock", 1, 1, 1)
        GameTooltip:AddLine("Scroll: Resize", 1, 1, 1)
        GameTooltip:AddLine("Drag: Move", 0.7, 0.7, 0.7)
        U.AddEstimatedTip(GameTooltip, fr._estimateStep)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Restore saved state. Size is pixels (default 48), not the old frame scale.
    local saved = TA.charDB and TA.charDB.arrow
    f._arrowSize = U.WaypointSize(saved and saved.size, false)
    f:SetScale(1)
    if saved and saved.x and saved.y then
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", saved.x, saved.y)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 150)
    end
    if saved and saved.locked then f:RegisterForDrag() else f:RegisterForDrag("LeftButton") end
    f:Hide()

    -- Full-colour waypoint. SetRotation turns it around its centre.
    -- No SetVertexColor: the texture is already the colour it should be.
    local arrowTex = f:CreateTexture(nil, "ARTWORK")
    arrowTex:SetSize(U.WAYPOINT_SIZE_DEFAULT, U.WAYPOINT_SIZE_DEFAULT)
    arrowTex:SetPoint("TOP", f, "TOP", 0, -4)
    arrowTex:SetTexture(U.TEX_WAYPOINT)
    f.arrowTex = arrowTex

    local arrivedTex = f:CreateTexture(nil, "ARTWORK")
    arrivedTex:SetSize(U.WAYPOINT_SIZE_DEFAULT, U.WAYPOINT_SIZE_DEFAULT)
    arrivedTex:SetPoint("TOP", f, "TOP", 0, -4)
    arrivedTex:SetTexture(U.TEX_WAYPOINT_ARRIVED)
    arrivedTex:Hide()
    f.arrivedTex = arrivedTex

    local distF = f:CreateFontString(nil, "OVERLAY")
    distF:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
    distF:SetTextColor(1, 1, 1, 1)
    distF:SetPoint("TOP", arrowTex, "BOTTOM", 0, 0)
    distF:SetJustifyH("CENTER")
    f.distF = distF

    local etaF = f:CreateFontString(nil, "OVERLAY")
    etaF:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    etaF:SetTextColor(0.80, 0.80, 0.80, 1)
    etaF:SetPoint("TOP", distF, "BOTTOM", 0, -2)
    etaF:SetJustifyH("CENTER")
    f.etaF = etaF

    local titleF = f:CreateFontString(nil, "OVERLAY")
    titleF:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    titleF:SetTextColor(1, 0.82, 0, 1)
    titleF:SetPoint("TOP", etaF, "BOTTOM", 0, -4)
    titleF:SetWidth(180)
    titleF:SetWordWrap(false)
    titleF:SetJustifyH("CENTER")
    f.titleF = titleF

    f:SetScript("OnUpdate", function(_, elapsed)
        self.throttle = self.throttle + elapsed
        if self.throttle < UPDATE_HZ then return end
        self.throttle = 0
        self:Tick(f)
    end)

    self.frame = f
end

-- ETA speed smoothing state
local speedSamples = { 0, 0 }
local lastDist     = nil
local lastTime     = 0

-- Guide titles stay under the ETA. A typed /way label is 2px under the
-- distance line, and the ETA moves below that label so the two do not stack.
local function AnchorWayCaption(f, belowDistance)
    if belowDistance and f.distF and f.titleF and f.titleF.SetPoint then
        f.titleF:SetPoint("TOP", f.distF, "BOTTOM", 0, -2)
        if f.etaF and f.etaF.SetPoint then
            f.etaF:SetPoint("TOP", f.titleF, "BOTTOM", 0, -2)
        end
    else
        if f.etaF and f.etaF.SetPoint and f.distF then
            f.etaF:SetPoint("TOP", f.distF, "BOTTOM", 0, -2)
        end
        if f.titleF and f.titleF.SetPoint and f.etaF then
            f.titleF:SetPoint("TOP", f.etaF, "BOTTOM", 0, -4)
        end
    end
end

-- ── Per-tick update ───────────────────────────────────────────────────────

function Arrow:Tick(f)
    local stepBack = (U.DeferToZygor and U.DeferToZygor())
        or (U.DeferToOtherGuides and U.DeferToOtherGuides())
    -- Guide-step titles are gold. A /way label overrides this below.
    if f.titleF and f.titleF.SetTextColor then
        f.titleF:SetTextColor(1, 0.82, 0, 1)
    end
    AnchorWayCaption(f, false)
    if U.InInstance() then
        U.RevealWaypoint(f, false)
        return
    end

    -- ── MANUAL WAYPOINT (from /ta way) takes priority over guide step ──
    local coordMap, cx, cy, label
    local isManualWP = false
    local step
    PaintEstimate(f, nil)

    if self.manualWaypoint then
        coordMap = self.manualWaypoint.map
        cx       = self.manualWaypoint.x
        cy       = self.manualWaypoint.y
        label    = self.manualWaypoint.title or "Waypoint"
        isManualWP = true
    else
        if stepBack then
            f:Hide()
            return
        end
        step = GetTargetStep()
        PaintEstimate(f, (step and step.coord) and step or nil)

        if not step then
            U.RevealWaypoint(f, true)
            HideArrowArt(f)
            f.distF:SetText("---")
            f.etaF:SetText("")
            f.titleF:SetText("No Waypoint")
            self._arrived = false
            return
        end

        -- Narrative / no-location steps
        if step.type == "text" then
            U.RevealWaypoint(f, true)
            HideArrowArt(f)
            f.distF:SetText("")
            f.etaF:SetText("")
            f.titleF:SetText(step.text or "")
            self._arrived = false
            return
        end

        -- Objective label: quest title if available, else step text
        label = step.text or ""
        if step.questID and C_QuestLog and C_QuestLog.GetTitleForQuestID then
            local qTitle = C_QuestLog.GetTitleForQuestID(step.questID)
            if qTitle and qTitle ~= "" then label = qTitle end
        end

        -- Resolve via CoordResolver / QuestPOI even when step.coord is nil
        coordMap, cx, cy = GetEffectiveCoord(step)

        if (not coordMap or coordMap == 0) and (not cx or cx == 0) and (not cy or cy == 0) then
            U.RevealWaypoint(f, true)
            HideArrowArt(f)
            f.distF:SetText("No Loc")
            f.etaF:SetText("")
            f.titleF:SetText(label ~= "" and label or "No Waypoint")
            self._arrived = false
            return
        end
    end

    -- Truncate long labels. Guide steps stay gold. A typed /way label and a
    -- bare coordinate pair are body text (UIModern CLR_TEXT_PRIMARY).
    if #label > 35 then label = label:sub(1, 32) .. "..." end
    local manual = isManualWP and self.manualWaypoint
    if manual and (manual.labeled or manual.coordTitle) and f.titleF.SetTextColor then
        f.titleF:SetTextColor(0.92, 0.90, 0.87, 1)
    elseif f.titleF.SetTextColor then
        f.titleF:SetTextColor(1, 0.82, 0, 1)
    end
    if manual and manual.labeled then
        AnchorWayCaption(f, true)
    end
    f.titleF:SetText(label)

    local currentMap = C_Map.GetBestMapForUnit("player")
    if not currentMap then
        U.RevealWaypoint(f, false)
        return
    end

    -- Cross-zone detection
    if coordMap ~= 0 and coordMap ~= currentMap then
        -- Check parent-zone containment
        local isSameArea = false
        local checkMap = currentMap
        for _ = 1, 5 do
            local mapInfo = C_Map.GetMapInfo(checkMap)
            if not mapInfo then break end
            if mapInfo.parentMapID == coordMap then isSameArea = true; break end
            if mapInfo.parentMapID and mapInfo.parentMapID > 0 then
                checkMap = mapInfo.parentMapID
            else
                break
            end
        end
        if not isSameArea then
            checkMap = coordMap
            for _ = 1, 5 do
                local mapInfo = C_Map.GetMapInfo(checkMap)
                if not mapInfo then break end
                if mapInfo.parentMapID == currentMap then isSameArea = true; break end
                if mapInfo.parentMapID and mapInfo.parentMapID > 0 then
                    checkMap = mapInfo.parentMapID
                else
                    break
                end
            end
        end

        if not isSameArea then
            U.RevealWaypoint(f, true)
            HideArrowArt(f)
            f.distF:SetText("Diff Zone")
            f.etaF:SetText("")
            self._arrived = false
            return
        end
    end

    local pos = C_Map.GetPlayerMapPosition(currentMap, "player")
    if not pos then
        U.RevealWaypoint(f, false)
        return
    end
    local px, py = pos:GetXY()
    if not px or not py or (px == 0 and py == 0) then
        U.RevealWaypoint(f, false)
        return
    end
    U.RevealWaypoint(f, true)

    local dx, dy = cx - px, cy - py
    -- World x is north, world y is west, both in yards. Distance is the
    -- straight-line length. Bearing is counter-clockwise from north.
    -- A missing world position, or two different continents, hides the
    -- distance and keeps the map-fraction bearing.
    local targetMap = (coordMap and coordMap ~= 0) and coordMap or currentMap
    local WP = TA.Compat and TA.Compat.WorldPosFromMapPos
    local pCont, pN, pW
    local tCont, tN, tW
    if WP then
        pCont, pN, pW = WP(currentMap, px, py)
        tCont, tN, tW = WP(targetMap, cx, cy)
    end
    local yards, bearing
    -- A world north of 0 is a real position. Compare against nil, not truth.
    if pCont ~= nil and pCont == tCont and pN ~= nil and pW ~= nil and tN ~= nil and tW ~= nil then
        local dN = tN - pN
        local dW = tW - pW
        yards = math.sqrt(dN * dN + dW * dW)
        bearing = math.atan2(dW, dN)
    else
        bearing = Arrow.Bearing(dx, dy)
    end
    local facing = ResolveFacing(self, px, py, pN, pW)
    self._lastPx, self._lastPy = px, py
    if pN ~= nil and pW ~= nil then
        self._lastNorth, self._lastWest = pN, pW
    else
        self._lastNorth, self._lastWest = nil, nil
    end
    -- Full-colour art. Fades between 8 and 5 yards, then the arrived ring.
    -- A missing world position is not arrival, and it does not invent yards.
    -- No facing: hide the arrow. A guess of "north" aims the wrong way.
    local hollow = U.WaypointHollow(step)
    local arrived = false
    if yards ~= nil then
        local _
        _, arrived = U.WaypointArrowAlpha(yards)
    end
    if facing then
        self._lastFacing = facing
    end
    if facing or arrived then
        local paintYards = yards
        if paintYards == nil then paintYards = U.WAYPOINT_FADE_FAR end
        U.PaintQuestArrow(f.arrowTex, f.arrivedTex, {
            yards = paintYards,
            angle = facing and (bearing - facing) or nil,
            hollow = hollow,
            size = f._arrowSize,
        })
    else
        HideArrowArt(f)
    end

    if arrived then
        if not self._arrived then
            self._arrived = true
            self._arrivedTime = GetTime()
            self.currentAngle = nil
        end
        -- Arrived ring only. Distance and the caption go away together.
        f.distF:SetText("")
        f.etaF:SetText("")
        if f.titleF then f.titleF:SetText("") end
        if isManualWP and self._arrivedTime and (GetTime() - self._arrivedTime > 3) then
            self.manualWaypoint = nil
            self._arrived = false
            self._arrivedTime = nil
            TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[TA Arrow]|r Waypoint reached — cleared.")
        end
        return
    end

    self._arrived = false
    if yards == nil then
        f.distF:SetText("")
        f.etaF:SetText("")
        return
    end
    f.distF:SetText(U.FormatDistance(yards, hollow))

    -- ── SPEED-SMOOTHED ETA ────────────────────────────────────────────
    if not yards then return end

    local now = GetTime()
    local dt  = now - lastTime
    if dt > 0.1 and lastDist then
        local moved = lastDist - yards
        local instantSpeed = moved / dt
        speedSamples[1] = speedSamples[2]
        speedSamples[2] = instantSpeed
    end
    lastDist = yards
    lastTime = now

    local avgSpeed = (speedSamples[1] + speedSamples[2]) / 2
    if avgSpeed > 0.5 then
        local eta = yards / avgSpeed
        if eta < 3600 then
            local mins = math.floor(eta / 60)
            local secs = math.floor(eta % 60)
            f.etaF:SetText(string.format("|cFFCCCCCC%d:%02d ETA|r", mins, secs))
        else
            f.etaF:SetText("")
        end
    elseif avgSpeed < -0.5 then
        -- Body color, one weight. The red color code read as a second style.
        f.etaF:SetTextColor(0.92, 0.90, 0.87, 1)
        f.etaF:SetText("moving away")
    else
        local fallbackSpeed = GetTravelSpeed()
        if fallbackSpeed > 0 then
            f.etaF:SetText(U.FormatETA(yards, fallbackSpeed))
        else
            f.etaF:SetText("")
        end
    end
end

-- ── Public API ────────────────────────────────────────────────────────────

--- Set a manual waypoint that the arrow will point to, overriding guide navigation.
function Arrow:SetWaypoint(mapID, x, y, title)
    if not mapID or mapID == 0 then
        mapID = C_Map.GetBestMapForUnit("player") or 0
    end
    local labeled = type(title) == "string" and title ~= ""
    local coordTitle = not labeled
    self.manualWaypoint = {
        map        = mapID,
        x          = x,
        y          = y,
        title      = coordTitle and string.format("%.2f, %.2f", x * 100, y * 100) or title,
        -- A typed /way label and a bare coordinate pair are both body text.
        labeled    = labeled,
        coordTitle = coordTitle,
    }
    self._arrived = false
    self._arrivedTime = nil

    if self.frame and not self.frame:IsVisible() then
        self.frame:Show()
        if TA.charDB then TA.charDB.arrow = TA.charDB.arrow or {}; TA.charDB.arrow.visible = true end
    end
end

--- Clear the current manual waypoint
function Arrow:ClearWaypoint()
    self.manualWaypoint = nil
    self._arrived = false
    self._arrivedTime = nil
end

--- uiMap id for a zone name the player typed, such as "Stormwind City".
--- Prefers a zone map (mapType 3) and, among those, the lowest id.
function Arrow.MapIDForZone(name)
    if type(name) ~= "string" or name == "" then return nil end
    local want = name:lower()
    local bestId, bestZone = nil, false
    local function consider(id, infoName, mapType)
        if type(id) ~= "number" or type(infoName) ~= "string" then return end
        if infoName:lower() ~= want then return end
        local isZone = mapType == 3
        if bestId == nil or (isZone and not bestZone) or (isZone == bestZone and id < bestId) then
            bestId, bestZone = id, isZone
        end
    end
    if Arrow.MAP_NAMES then
        for id, n in pairs(Arrow.MAP_NAMES) do consider(id, n, 3) end
    end
    if C_Map and type(C_Map.GetMapInfo) == "function" then
        for id = 1, 2500 do
            local ok, info = pcall(C_Map.GetMapInfo, id)
            if ok and type(info) == "table" then
                consider(id, info.name, info.mapType)
            end
        end
    end
    return bestId
end

--- A display coordinate is 0-100. "45,2" is 45.2. A token outside that range
--- (a map id) is not a coordinate.
local function WayTokenNumber(token)
    if type(token) ~= "string" then return nil end
    local n = tonumber(token)
    if n then return n end
    if token:match("^%d+,%d+$") then
        return tonumber((token:gsub(",", ".", 1)))
    end
    return nil
end

local function WayTokenInRange(token)
    local n = WayTokenNumber(token)
    return n ~= nil and n >= 0 and n <= 100
end

--- Turn TomTom coordinate spellings into plain number tokens.
---   "45,67"           -> 45, 67          one token, no second coordinate
---   "45.2,67.8"       -> 45.2, 67.8
---   "45,2" "67,8"     -> 45.2, 67.8      two tokens, decimal commas
function Arrow.NormalizeWayTokens(list)
    local out = {}
    local i = 1
    while i <= #list do
        local token = list[i]
        local nxt = list[i + 1]
        local a, b = token:match("^([%d%.]+),([%d%.]+)$")
        local ax, ay = tonumber(a), tonumber(b)
        local pair = ax and ay and ax >= 0 and ax <= 100 and ay >= 0 and ay <= 100
        local nextIsCoord = WayTokenInRange(nxt)
        if pair and not nextIsCoord then
            out[#out + 1] = a
            out[#out + 1] = b
            i = i + 1
        elseif WayTokenInRange(token) and nextIsCoord then
            local n = WayTokenNumber(token)
            local thirdIsCoord = WayTokenInRange(list[i + 2])
            local asMap = n and n == math.floor(n) and (
                n > 100 or (Arrow.TokenIsMapID and Arrow.TokenIsMapID(n) and thirdIsCoord)
            )
            if asMap then
                out[#out + 1] = token
                i = i + 1
            else
                out[#out + 1] = tostring(WayTokenNumber(token))
                out[#out + 1] = tostring(WayTokenNumber(nxt))
                i = i + 2
            end
        else
            out[#out + 1] = token
            i = i + 1
        end
    end
    return out
end

--- Parse a TomTom-compatible /way string and set the arrow.
--- Players type 0-100. The arrow stores 0-1. Optional zone name or mapID, then a label.
function Arrow:ParseWayCommand(args)
    if not args or args == "" then
        TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[TA Arrow]|r Usage:")
        TA:Raw(TA.LOG.OUTPUT, "  |cFFFFD100/ta way <x> <y> [description]|r — set waypoint on current map")
        TA:Raw(TA.LOG.OUTPUT, "  |cFFFFD100/ta way <mapID> <x> <y> [description]|r — set waypoint on specific map")
        TA:Raw(TA.LOG.OUTPUT, "  |cFFFFD100/ta way clear|r — remove manual waypoint")
        if self.manualWaypoint then
            local wp = self.manualWaypoint
            TA:Raw(TA.LOG.OUTPUT, string.format("  Current: map %d — %.1f, %.1f (%s)",
                wp.map, wp.x * 100, wp.y * 100, wp.title or ""))
        end
        return
    end

    -- "45.2, 67.8" is two tokens. A comma with no space stays in the token
    -- so a lone "45,67" can be read as x,y the way TomTom does.
    args = args:gsub(",%s+", " ")

    local rawTokens = {}
    for token in args:gmatch("%S+") do
        rawTokens[#rawTokens + 1] = token
    end
    local tokens = Arrow.NormalizeWayTokens(rawTokens)

    local first = tokens[1] and tokens[1]:lower()
    if first == "clear" or first == "remove" or first == "off" then
        self:ClearWaypoint()
        TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[TA Arrow]|r Manual waypoint cleared.")
        return
    end

    local mapID = nil
    local xRaw, yRaw, descStart

    if tokens[1] and tokens[1]:match("^#(%d+)$") then
        mapID = tonumber(tokens[1]:match("^#(%d+)$"))
        xRaw = tonumber(tokens[2])
        yRaw = tonumber(tokens[3])
        descStart = 4
    else
        local n1 = tonumber(tokens[1])
        local n2 = tonumber(tokens[2])
        local n3 = tonumber(tokens[3])

        if n1 and n2 and n3 then
            if n1 == math.floor(n1) and n1 > 100 then
                mapID = n1
                xRaw  = n2
                yRaw  = n3
                descStart = 4
            else
                xRaw = n1
                yRaw = n2
                descStart = 3
            end
        elseif n1 and n2 then
            xRaw = n1
            yRaw = n2
            descStart = 3
        else
            local zx, zy, zi
            for i = 1, #tokens - 1 do
                local a = tonumber(tokens[i])
                local b = tonumber(tokens[i + 1])
                if a and b and a >= 0 and a <= 100 and b >= 0 and b <= 100 then
                    zx, zy, zi = a, b, i
                    break
                end
            end
            if zx and zi and zi > 1 then
                local zone = table.concat(tokens, " ", 1, zi - 1)
                mapID = Arrow.MapIDForZone(zone)
                if not mapID then
                    TA:Raw(TA.LOG.OUTPUT, "|cFFFF4444[TA Arrow]|r Unknown zone: " .. zone)
                    return
                end
                xRaw, yRaw = zx, zy
                descStart = zi + 2
            else
                TA:Raw(TA.LOG.OUTPUT, "|cFFFF4444[TA Arrow]|r Invalid format. Examples:")
                TA:Raw(TA.LOG.OUTPUT, "  |cFFFFD100/ta way 45.2 67.8|r")
                TA:Raw(TA.LOG.OUTPUT, "  |cFFFFD100/ta way 2393 45.2 67.8 My Spot|r")
                return
            end
        end
    end

    if not xRaw or not yRaw then
        TA:Raw(TA.LOG.OUTPUT, "|cFFFF4444[TA Arrow]|r Could not parse coordinates.")
        return
    end

    if xRaw < 0 or xRaw > 100 or yRaw < 0 or yRaw > 100 then
        TA:Raw(TA.LOG.OUTPUT, "|cFFFF4444[TA Arrow]|r Coordinates must be 0-100 (e.g. 45.2 67.8).")
        return
    end

    local x = xRaw / 100
    local y = yRaw / 100

    local desc = nil
    if descStart and tokens[descStart] then
        desc = table.concat(tokens, " ", descStart)
    end

    self:SetWaypoint(mapID, x, y, desc)

    local mapStr = ""
    if mapID and mapID > 0 then
        local mapInfo = C_Map.GetMapInfo(mapID)
        mapStr = mapInfo and mapInfo.name or ("map " .. mapID)
        mapStr = " in " .. mapStr
    end
    TA:Raw(TA.LOG.OUTPUT, string.format("|cFFFFD100[TA Arrow]|r Waypoint set: |cFF4AFF7A%.1f, %.1f|r%s%s",
        xRaw, yRaw, mapStr, desc and (" — " .. desc) or ""))
end

function Arrow:Toggle()
    if not self.frame then
        TA:Raw(TA.LOG.OUTPUT, "|cFFFF4444[TA]|r Arrow frame not initialised.")
        return
    end
    if self.frame:IsVisible() then
        self.frame:Hide()
        if TA.charDB then TA.charDB.arrow = TA.charDB.arrow or {}; TA.charDB.arrow.visible = false end
        TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[TA Arrow]|r Hidden.")
    else
        self.frame:Show()
        if TA.charDB then TA.charDB.arrow = TA.charDB.arrow or {}; TA.charDB.arrow.visible = true end
        TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[TA Arrow]|r Visible.")
    end
end

-- ── Init ──────────────────────────────────────────────────────────────────

function Arrow:Init()
    self:InitFrame()
    local saved = TA.charDB and TA.charDB.arrow
    if saved and saved.visible
        and not (U.DeferToZygor and U.DeferToZygor())
        and not (U.DeferToOtherGuides and U.DeferToOtherGuides()) then
        self.frame:Show()
    end
    -- /way is claimed on PLAYER_LOGIN, not here. Setup runs later.
end

--- True when TomTom is already loaded. Either API may be missing; a throw
--- must not become a false "not loaded", which would let us take /way.
function Arrow.TomTomLoaded()
    local function ask(fn)
        if type(fn) ~= "function" then return false end
        local ok, loaded = pcall(fn, "TomTom")
        return ok and not not loaded
    end
    if C_AddOns and ask(C_AddOns.IsAddOnLoaded) then return true end
    if ask(IsAddOnLoaded) then return true end
    return false
end

--- Another SlashCmdList entry already bound /way. Only that entry's
--- SLASH_<KEY>n globals are checked. Our own TOONAGEWAY key does not count.
function Arrow.ForeignWaySlash()
    if type(SlashCmdList) ~= "table" then return false end
    for key in pairs(SlashCmdList) do
        if type(key) == "string" and key ~= "TOONAGEWAY" then
            local i = 1
            while true do
                local cmd = _G["SLASH_" .. key .. i]
                if type(cmd) ~= "string" then break end
                if cmd:lower() == "/way" then return true end
                i = i + 1
            end
        end
    end
    return false
end

--- True once this module has bound /way. A nil SlashCmdList is not ours.
function Arrow.OwnsBareWay()
    if type(_G.SLASH_TOONAGEWAY1) == "string" and _G.SLASH_TOONAGEWAY1:lower() == "/way" then
        return true
    end
    return type(SlashCmdList) == "table" and SlashCmdList["TOONAGEWAY"] ~= nil
end

--- Drop our /way binding. The chat hash is cleared only when it exists:
--- ImportListToHash stores the uppercased tag, so the key is "/WAY".
function Arrow.ClearBareWay()
    _G.SLASH_TOONAGEWAY1 = nil
    if type(SlashCmdList) == "table" then
        SlashCmdList["TOONAGEWAY"] = nil
    end
    if hash_SlashCmdList then
        hash_SlashCmdList["/WAY"] = nil
    end
end

--- True when this arrow is part of the running client: not switched off,
--- not skipped by the profile, and allowed for this flavor. Checked at
--- PLAYER_LOGIN, which is before InitModules copies those flags, so the
--- saved toggle and ModuleAllowed are read here as well.
function Arrow:WayRunnable()
    if self._disabled or self._profileSkipped then return false end
    if TA.TocFlavorMismatch and TA:TocFlavorMismatch() then return false end
    if TA.ModuleAllowed then
        local ok, allowed = pcall(TA.ModuleAllowed, TA, "Arrow")
        if not ok or not allowed then return false end
    end
    local db = (type(TA.db) == "table" and TA.db) or (type(ToonAgeDB) == "table" and ToonAgeDB)
    if type(db) == "table" and type(db.modules) == "table" and db.modules.Arrow == false then
        return false
    end
    return true
end

--- Bare /way enters the same dispatch as /ta way, so a disabled, safe-skipped
--- or wrong-client arrow prints the not-running message and does not run.
--- The text after /way is not lowercased; Dispatch keeps it for the label.
function Arrow:RunBareWay(msg)
    local rest = type(msg) == "string" and msg:match("^%s*(.-)%s*$") or ""
    local text = (rest ~= "") and ("way " .. rest) or "way"
    if TA.SlashCommand then TA:SlashCommand(text) end
end

--- Bare /way, only when this arrow is running and nobody else owns it.
--- /ta way is unaffected: it already goes through dispatch.
function Arrow:RegisterBareWay()
    if not self:WayRunnable() then
        if Arrow.OwnsBareWay() then Arrow.ClearBareWay() end
        return
    end
    if Arrow.TomTomLoaded() or Arrow.ForeignWaySlash() then
        if Arrow.OwnsBareWay() then Arrow.ClearBareWay() end
        return
    end
    if type(SlashCmdList) ~= "table" then return end
    _G.SLASH_TOONAGEWAY1 = "/way"
    SlashCmdList["TOONAGEWAY"] = function(msg)
        self:RunBareWay(msg)
    end
end

--- A later addon claimed /way. Give the command back, including the hash.
function Arrow:GiveUpBareWay()
    if not Arrow.OwnsBareWay() then return end
    if not (Arrow.TomTomLoaded() or Arrow.ForeignWaySlash()) then return end
    Arrow.ClearBareWay()
end

function Arrow:OnWayWatch(event)
    if event == "PLAYER_LOGIN" then
        self:RegisterBareWay()
    elseif event == "ADDON_LOADED" then
        self:GiveUpBareWay()
    end
end

Arrow.SlashCommands = {
    arrow = function(self) self:Toggle() end,
    way   = function(self, args) self:ParseWayCommand(args) end,
}

-- File load is before PLAYER_LOGIN, so this runs after every login addon.
-- Arrow:Init is later (PLAYER_ENTERING_WORLD) and must not register /way.
-- The private frame keeps ADDON_LOADED: core unregisters that event on its
-- own frame once ToonAge itself has loaded.
if type(CreateFrame) == "function" then
    local wayWatch = CreateFrame("Frame")
    wayWatch:RegisterEvent("PLAYER_LOGIN")
    wayWatch:RegisterEvent("ADDON_LOADED")
    wayWatch:SetScript("OnEvent", function(_, event)
        Arrow:OnWayWatch(event)
    end)
end
