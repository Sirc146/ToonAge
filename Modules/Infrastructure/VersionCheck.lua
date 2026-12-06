-- ToonAge/Modules/Infrastructure/VersionCheck.lua  (SHARED — all 5 live flavors)
--
-- Peer-to-peer update notifier + one-click "Copy Update Link" dialog.
--
-- WoW's Lua sandbox forbids HTTP requests and writing files inside AddOns/,
-- so like DBM/Details/WeakAuras, ToonAge compares version strings silently
-- over Blizzard's addon message channel (GUILD, PARTY, RAID, INSTANCE_CHAT).
--
-- When another ToonAge user in your group or guild is running a newer build:
--   * Flags TA.updateAvailable = { version = newer, from = sender }
--   * Lights up a gold "Update" button in the ToonAge title bar (hidden when
--     up to date so it adds zero clutter)
--   * Prints one non-spammy chat notice per session
--   * Clicking Update (or Settings -> Check for Updates, or /ta update) opens
--     ToonAge's copy window with direct GitHub/CurseForge/Wago links and
--     one-click Update-ToonAge.bat instructions.

local TA = ToonAge
local VC = {}
TA.VersionCheck = VC
TA:RegisterModule("VersionCheck", VC)

VC.PREFIX          = "ToonAgeVer"
VC.BROADCAST_CD    = 60    -- seconds between automatic channel broadcasts
VC.GITHUB_RELEASES = "https://github.com/Sirc146/ToonAge/releases/latest"
VC.GITHUB_REPO     = "https://github.com/Sirc146/ToonAge"
VC.CURSEFORGE_URL  = "https://www.curseforge.com/wow/addons/toonage"
VC.WAGO_URL        = "https://addons.wago.io/addons/toonage"

local lastBroadcastAt = {}
local chatNotified = false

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

-- ── Semver Comparison ───────────────────────────────────────────────────────
-- Handles "2.0.0", "v2.0.0", "2.0.0-dev.1", "2.0.0-beta.2", "2.1.0-rc.1".
-- Stable release ("2.0.0") always ranks newer than pre-release ("2.0.0-dev.9").

local PRE_RANK = {
    dev   = 1,
    alpha = 2,
    beta  = 3,
    rc    = 4,
}

function VC.ParseVersion(str)
    if type(str) ~= "string" then return nil end
    local s = str:gsub("^%s+", ""):gsub("%s+$", ""):gsub("^[vV]", "")
    local maj, min, pat, rest = s:match("^(%d+)%.(%d+)%.(%d+)(.*)$")
    if not maj then
        maj, min, rest = s:match("^(%d+)%.(%d+)(.*)$")
        pat = 0
    end
    if not maj then return nil end
    local preType, preNum
    if rest and rest ~= "" then
        local tag, num = rest:match("^%-([%a]+)%.?(%d*)")
        if tag then
            preType = PRE_RANK[tag:lower()] or 0
            preNum = tonumber(num) or 0
        else
            preType = 0
            preNum = 0
        end
    end
    return {
        major   = tonumber(maj) or 0,
        minor   = tonumber(min) or 0,
        patch   = tonumber(pat) or 0,
        isPre   = (preType ~= nil),
        preType = preType or 99,
        preNum  = preNum or 0,
        raw     = s,
    }
end

--- Returns 1 if a > b, -1 if a < b, 0 if equal (or nil if unparseable).
function VC.CompareVersions(a, b)
    local pa = (type(a) == "table") and a or VC.ParseVersion(a)
    local pb = (type(b) == "table") and b or VC.ParseVersion(b)
    if not pa or not pb then return nil end
    if pa.major ~= pb.major then return (pa.major > pb.major) and 1 or -1 end
    if pa.minor ~= pb.minor then return (pa.minor > pb.minor) and 1 or -1 end
    if pa.patch ~= pb.patch then return (pa.patch > pb.patch) and 1 or -1 end
    -- Stable beats pre-release of the same X.Y.Z
    if pa.isPre ~= pb.isPre then return pa.isPre and -1 or 1 end
    if pa.preType ~= pb.preType then return (pa.preType > pb.preType) and 1 or -1 end
    if pa.preNum ~= pb.preNum then return (pa.preNum > pb.preNum) and 1 or -1 end
    return 0
end

function VC.CurrentVersion()
    return tostring(TA.version or "0.0.0")
end

-- ── Update State & UI Sync ──────────────────────────────────────────────────

function VC:GetUpdateInfo()
    local cur = VC.CurrentVersion()
    local seen = TA.updateAvailable and TA.updateAvailable.version
        or (TA.db and TA.db.lastSeenVersion)
    if type(seen) == "string" and seen ~= "" then
        local cmp = VC.CompareVersions(seen, cur)
        if cmp == 1 then
            return {
                current = cur,
                latest  = seen,
                from    = TA.updateAvailable and TA.updateAvailable.from or nil,
            }
        else
            -- Player already upgraded past the stored version; clear stale flag.
            if TA.db and TA.db.lastSeenVersion then TA.db.lastSeenVersion = nil end
            TA.updateAvailable = nil
        end
    end
    return nil
end

function VC:RecordPeerVersion(versionStr, sender)
    if Secret(versionStr) or type(versionStr) ~= "string" then return false end
    local parsed = VC.ParseVersion(versionStr)
    if not parsed then return false end
    local cur = VC.CurrentVersion()
    if VC.CompareVersions(parsed.raw, cur) ~= 1 then return false end

    local existing = self:GetUpdateInfo()
    if existing and VC.CompareVersions(parsed.raw, existing.latest) ~= 1 then
        return false
    end

    TA.updateAvailable = {
        version = parsed.raw,
        from    = (not Secret(sender) and type(sender) == "string") and sender or nil,
    }
    if type(TA.db) == "table" then
        TA.db.lastSeenVersion = parsed.raw
    end
    if TA.RefreshUpdateButton then
        pcall(TA.RefreshUpdateButton, TA)
    end
    if not chatNotified then
        chatNotified = true
        local msg = string.format(
            "|cFFFFD100[ToonAge]|r Update available: |cFF4AFF7Av%s|r (you have v%s). Click the gold Update button or type |cFFFFD100/ta update|r.",
            parsed.raw, cur)
        if TA.Raw and TA.LOG then
            pcall(TA.Raw, TA, TA.LOG.OUTPUT, msg)
        elseif type(print) == "function" then
            print(msg)
        end
    end
    return true
end

-- ── Copyable Update Dialog ──────────────────────────────────────────────────

function VC:BuildUpdateText()
    local info = self:GetUpdateInfo()
    local cur = VC.CurrentVersion()
    local header
    if info then
        header = string.format("ToonAge Update Available: v%s  (installed: v%s)", info.latest, cur)
    else
        header = string.format("ToonAge v%s — Up to date (no newer peer version seen)", cur)
    end
    return table.concat({
        header,
        "",
        "Option 1 — 1-Click Desktop Updater (recommended for WoW Forever & all flavors):",
        "  Run Update-ToonAge.bat from your Desktop (or grab it from Tools/ in GitHub below).",
        "  It downloads the latest build, updates every installed WoW flavor automatically,",
        "  and leaves your SavedVariables untouched. Then type /reload in-game.",
        "",
        "Option 2 — Direct Download Links (press Ctrl+C to copy):",
        "  GitHub Releases (also works in WoWUp -> Install from URL):",
        "  " .. VC.GITHUB_RELEASES,
        "",
        "  GitHub Repository:",
        "  " .. VC.GITHUB_REPO,
        "",
        "  CurseForge:",
        "  " .. VC.CURSEFORGE_URL,
        "",
        "  Wago Addons:",
        "  " .. VC.WAGO_URL,
    }, "\n")
end

function VC:ShowUpdateDialog()
    local text = self:BuildUpdateText()
    if type(TA.ShowCopyWindow) == "function" then
        pcall(TA.ShowCopyWindow, TA, "ToonAge Update", text)
    elseif TA.Raw and TA.LOG then
        pcall(TA.Raw, TA, TA.LOG.OUTPUT, "|cFFFFD100[ToonAge]|r " .. VC.GITHUB_RELEASES)
    end
    return text
end

-- ── Addon Message Transport (Rate-Limited, Safe) ────────────────────────────

local function SendVersion(channel)
    if not (C_ChatInfo and type(C_ChatInfo.SendAddonMessage) == "function") then return false end
    local now = (type(GetTime) == "function" and tonumber(Try(GetTime))) or 0
    if lastBroadcastAt[channel] and (now - lastBroadcastAt[channel]) < VC.BROADCAST_CD then
        return false
    end
    lastBroadcastAt[channel] = now
    local payload = "V:" .. VC.CurrentVersion()
    local ok = pcall(C_ChatInfo.SendAddonMessage, VC.PREFIX, payload, channel)
    return ok and true or false
end

function VC:Broadcast(force)
    if force then
        lastBroadcastAt = {}
    end
    if type(IsInGuild) == "function" and Try(IsInGuild) == true then
        SendVersion("GUILD")
    end
    local inInst = (type(IsInGroup) == "function" and _G.LE_PARTY_CATEGORY_INSTANCE)
        and (Try(IsInGroup, _G.LE_PARTY_CATEGORY_INSTANCE) == true)
    if inInst then
        SendVersion("INSTANCE_CHAT")
    elseif type(IsInRaid) == "function" and Try(IsInRaid) == true then
        SendVersion("RAID")
    elseif type(IsInGroup) == "function" and Try(IsInGroup) == true then
        SendVersion("PARTY")
    end
end

-- ── Events, Init & Slash Commands ───────────────────────────────────────────

VC.Events = {
    "PLAYER_ENTERING_WORLD",
    "GROUP_ROSTER_UPDATE",
    "CHAT_MSG_ADDON",
}

function VC:OnEvent(event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
        self:GetUpdateInfo()
        if TA.RefreshUpdateButton then pcall(TA.RefreshUpdateButton, TA) end
        if C_Timer and type(C_Timer.After) == "function" then
            C_Timer.After(4, function() pcall(self.Broadcast, self, false) end)
        end
    elseif event == "GROUP_ROSTER_UPDATE" then
        self:Broadcast(false)
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, message, _, sender = ...
        if Secret(prefix) or prefix ~= VC.PREFIX then return end
        if Secret(message) or type(message) ~= "string" then return end
        local ver = message:match("^V:(.+)$")
        if ver then
            self:RecordPeerVersion(ver, sender)
        end
    end
end

function VC:Init()
    if C_ChatInfo and type(C_ChatInfo.RegisterAddonMessagePrefix) == "function" then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, VC.PREFIX)
    end
    self:GetUpdateInfo()
end

VC.SlashCommands = {
    update = function()
        VC:Broadcast(true)
        VC:ShowUpdateDialog()
    end,
}

return VC
