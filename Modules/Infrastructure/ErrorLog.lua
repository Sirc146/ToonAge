-- ToonAge/Modules/ErrorLog.lua
-- Captures all ToonAge Lua errors into a persistent log stored in SavedVariables.
-- View in-game with /ta errors, or copy from WTF/Account/.../SavedVariables/ToonAge.lua
--
-- Features:
--   • Hooks into pcall wrappers in Init.lua (InitModules, UpdateModules)
--   • Captures addon-wide errors via a custom error handler
--   • Stores last 200 errors with timestamp, module, message, stack
--   • /ta errors — prints recent errors to chat
--   • /ta errors clear — wipes the log
--   • /ta errors copy — opens a copyable edit box with full log text
--
-- ═══════════════════════════════════════════════════════════════════════════════

local TA = ToonAge

local EL = {}
TA:RegisterModule("ErrorLog", EL)

-- ── Constants ─────────────────────────────────────────────────────────────────
local MAX_LOG_SIZE = 200
local ADDON_PREFIX = "ToonAge"

-- ── State ─────────────────────────────────────────────────────────────────────
EL.copyFrame = nil

-- ── Core logging function ─────────────────────────────────────────────────────

--- Log an error entry. Called from Init.lua pcall wrappers and the global handler.
--- @param source string — module name or "Global"
--- @param msg string — error message
--- @param stack string|nil — stack trace
function EL:Log(source, msg, stack)
    if not TA.db then return end
    TA.db.errorLog = TA.db.errorLog or {}

    local entry = {
        time   = date("%Y-%m-%d %H:%M:%S"),
        epoch  = time(),
        source = source or "Unknown",
        msg    = tostring(msg or ""),
        stack  = stack or "",
    }

    table.insert(TA.db.errorLog, entry)

    -- Trim to max size (remove oldest)
    while #TA.db.errorLog > MAX_LOG_SIZE do
        table.remove(TA.db.errorLog, 1)
    end
end

--- Get the error log table.
function EL:GetLog()
    return (TA.db and TA.db.errorLog) or {}
end

--- Get error count.
function EL:GetCount()
    return #self:GetLog()
end

--- Clear the log.
function EL:Clear()
    if TA.db then
        TA.db.errorLog = {}
    end
end

--- Format the log as a copyable string.
function EL:FormatLog()
    local log = self:GetLog()
    if #log == 0 then return "No errors recorded." end

    local lines = { "=== ToonAge Error Log (" .. #log .. " entries) ===" }
    for i, entry in ipairs(log) do
        lines[#lines + 1] = string.format("\n[%d] %s | %s", i, entry.time, entry.source)
        lines[#lines + 1] = "  " .. entry.msg
        if entry.stack and entry.stack ~= "" then
            lines[#lines + 1] = "  Stack: " .. entry.stack
        end
    end
    return table.concat(lines, "\n")
end

-- ── Copy frame (scrollable edit box for copying log text) ─────────────────────

function EL:ShowCopyFrame()
    -- Route to unified Modern Azeroth Copy Window BEFORE creating the legacy
    -- fallback frame (CreateFrame starts visible in WoW, which caused TWO
    -- differently-styled Error Log boxes to open at once on every version).
    local text = self:FormatLog()
    if TA.ShowCopyWindow then
        if self.copyFrame and self.copyFrame.Hide then
            self.copyFrame:Hide()
        end
        TA:ShowCopyWindow("ToonAge Error Log", text)
        return
    end
    if not self.copyFrame then
        local f = CreateFrame("Frame", "TAErrorLogCopyFrame", UIParent, "BackdropTemplate")
        f:SetSize(600, 400)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 2,
        })
        f:SetBackdropColor(0.05, 0.05, 0.05, 0.98)
        f:SetBackdropBorderColor(0.55, 0.40, 0.08, 1)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
        title:SetText("|cFFFFD100ToonAge Error Log|r  (Ctrl+A to select, Ctrl+C to copy)")
        title:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -8)

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local scroll = CreateFrame("ScrollFrame", "TAErrorLogScroll", f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -30)
        scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -30, 40)

        local editBox = CreateFrame("EditBox", "TAErrorLogEditBox", scroll)
        editBox:SetMultiLine(true)
        editBox:SetFontObject(GameFontHighlightSmall)
        editBox:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
        editBox:SetWidth(math.max((scroll:GetWidth() or 0) - 10, 540))
        editBox:SetAutoFocus(false)
        editBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        scroll:SetScrollChild(editBox)
        if type(UISpecialFrames) == "table" then
            tinsert(UISpecialFrames, "TAErrorLogCopyFrame")
        end

        -- Select All button.
        --
        -- WoW gives addons no way to write the system clipboard, so this cannot
        -- literally copy. What it can do is put the caret in the box and select
        -- everything, which turns "click into the box, Ctrl+A, Ctrl+C" into one
        -- click plus Ctrl+C. The frame already selects all when it opens, but
        -- the selection is lost the moment you click anywhere, and until now
        -- there was no way to get it back without closing and reopening.
        local selectBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        selectBtn:SetSize(90, 22)
        selectBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 10)
        selectBtn:SetText("Select All")
        selectBtn:SetScript("OnClick", function()
            editBox:SetFocus()
            editBox:HighlightText()
            TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r Log selected — press Ctrl+C to copy.")
        end)

        -- Clear button
        local clearBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        clearBtn:SetSize(80, 22)
        clearBtn:SetPoint("LEFT", selectBtn, "RIGHT", 6, 0)
        clearBtn:SetText("Clear Log")
        clearBtn:SetScript("OnClick", function()
            EL:Clear()
            editBox:SetText("Log cleared.")
            f.countLbl:SetText("0 errors")
        end)

        -- Count label
        local countLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        countLbl:SetFont(STANDARD_TEXT_FONT, 10, "")
        countLbl:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -35, 14)
        f.countLbl = countLbl

        f.editBox = editBox
        self.copyFrame = f
    end

    self.copyFrame.editBox:SetText(text)
    self.copyFrame.countLbl:SetText(self:GetCount() .. " errors")
    self.copyFrame:Show()
    self.copyFrame.editBox:HighlightText()
    self.copyFrame.editBox:SetFocus()
end

-- ── Global error handler ──────────────────────────────────────────────────────
-- Hooks into WoW's error handler to capture ToonAge-related errors specifically.

local function IsOurError(msg)
    if type(msg) ~= "string" then return false end
    return msg:find("ToonAge") or msg:find("/ToonAge/") or msg:find("\\ToonAge\\") or msg:find("%[TA%]")
end

local originalHandler = nil

-- Fix (2026-09-13): this handler runs on EVERY Lua error in the client, not
-- just ToonAge's own -- seterrorhandler() below replaces the game's handler
-- entirely, so an error from any other addon still reaches IsOurError/the
-- stack-trace check first. debugstack() is not free, and if some OTHER
-- addon starts throwing on every event in a tight loop (a bug that has
-- nothing to do with ToonAge), this handler doing that work just as many
-- times in one frame is exactly what can itself trip Blizzard's "insecure
-- scripts exceeded execution limit" watchdog -- which then blames ToonAge,
-- since ToonAge's code was executing when the clock ran out. Reported as a
-- 73-count ToonAge script-timeout that coincided with a different addon
-- (TomTomTargetArrow) erroring on every PLAYER_TARGET_CHANGED. The circuit
-- breaker below caps how much extra work this handler will do during any
-- short burst -- the original handler is still always chained below, so
-- other addons' own error reporting (BugSack etc.) keeps working normally;
-- only ToonAge's own debugstack/logging work gets throttled once a burst is
-- clearly underway, so a runaway error anywhere else in the client can no
-- longer cascade into a ToonAge script timeout.
local ERROR_BURST_WINDOW = 1.0  -- seconds
local ERROR_BURST_LIMIT  = 15   -- max handled per window before throttling
local burstWindowStart = 0
local burstCount = 0
local lastMsg, lastMsgCount = nil, 0

local function ToonAgeErrorHandler(msg)
    local now = GetTime()
    if now - burstWindowStart > ERROR_BURST_WINDOW then
        burstWindowStart = now
        burstCount = 0
    end
    burstCount = burstCount + 1

    if msg == lastMsg then
        lastMsgCount = lastMsgCount + 1
    else
        lastMsg, lastMsgCount = msg, 1
    end

    -- Do our own (non-trivial) work only while this isn't a burst/repeat --
    -- once it clearly is, skip straight to chaining the original handler.
    if burstCount <= ERROR_BURST_LIMIT and lastMsgCount <= 3 then
        -- Capture ALL ToonAge errors
        if IsOurError(msg) then
            local stack = debugstack(2, 6, 0) or ""
            EL:Log("Global", msg, stack)
        else
            -- Also check the stack trace for ToonAge references
            local stack = debugstack(2, 6, 0) or ""
            if stack:find("ToonAge") or stack:find("/ToonAge/") then
                EL:Log("Global (stack)", msg, stack)
            end
        end
    end
    -- Always call the original handler too
    if originalHandler then
        return originalHandler(msg)
    end
end

-- ── Init ──────────────────────────────────────────────────────────────────────

function EL:Init()
    -- Ensure the log table exists
    if TA.db then
        TA.db.errorLog = TA.db.errorLog or {}
    end

    -- Capture current error handler at Init (after all addons loaded) so
    -- BugGrabber/BugSack handlers installed after ToonAge are preserved.
    if type(geterrorhandler) == "function" then
        local cur = geterrorhandler()
        if cur ~= ToonAgeErrorHandler then
            originalHandler = cur
        end
    end
    -- Install our error handler
    seterrorhandler(ToonAgeErrorHandler)
end

-- ── Slash commands ────────────────────────────────────────────────────────────

-- Init.lua:335 splits input as msg:match("^(%S+)%s*(.*)$"), so "/ta errors copy"
-- arrives as cmd="errors", args="copy", and Init.lua:409 looks up
-- SlashCommands[cmd] -- it never builds a two-word lookup key. Subcommands
-- therefore have to be dispatched from `args` here.
--
-- This table previously held ["errors clear"] and ["errors copy"] entries.
-- Nothing could ever reach them: every "/ta errors <anything>" matched the
-- plain `errors` handler, which did not declare `args` at all and so discarded
-- the subcommand and reprinted the list. Both documented in the listing footer,
-- neither functional.
EL.SlashCommands = {
    errors = function(self, args)
        local sub = ((args or ""):match("^(%S*)") or ""):lower()

        if sub == "clear" then
            self:Clear()
            TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r Error log cleared.")
            return
        elseif sub == "copy" then
            self:ShowCopyFrame()
            return
        elseif sub ~= "" then
            TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r Unknown subcommand '" .. sub .. "'. Try: copy, clear")
            return
        end

        local log = self:GetLog()
        if #log == 0 then
            TA:Raw(TA.LOG.OUTPUT, ("|cFFFFD100[ToonAge]|r " .. ToonAge.Utils.Glyph("check") .. " No errors recorded. Everything is working!"))
            return
        end

        TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100--- ToonAge Error Log (" .. #log .. " total) ---|r")
        for i, e in ipairs(log) do
            local shortMsg = e.msg:sub(1, 150)
            TA:Raw(TA.LOG.OUTPUT, string.format("  |cFF888780%s|r |cFFFF8800%s|r |cFFFF4444%s|r",
                e.time, e.source, shortMsg))
        end
        TA:Raw(TA.LOG.OUTPUT, "|cFFFFD100--------------------------------------|r")
        TA:Raw(TA.LOG.OUTPUT, "|cFF888780/ta errors clear = wipe log|r")

        -- No auto-open here any more. TA:SlashCommand captures everything this
        -- handler prints and, past two lines, puts it in the selectable copy
        -- window itself -- so opening ShowCopyFrame as well produced two
        -- stacked windows holding the same log. The footer no longer advertises
        -- `copy` for the same reason: the plain command already lands there.
    end,

}

-- ── Public API for other modules ──────────────────────────────────────────────
-- Init.lua can call TA.ErrorLog:Log() directly from pcall wrappers.

-- Make accessible globally on the TA table for cross-module access
TA.ErrorLog = EL
