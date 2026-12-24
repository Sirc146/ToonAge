#!/usr/bin/env python3
"""
ToonAge -- Silent Coexistence Cleanup Regression Suite (Step 1)
===============================================================
Verifies the locked rule: Main Addon First, Silent Coexistence Only.
  1. AddonBridge:DrawReport in player mode shows ONLY loaded non-Blizzard
     addons (or "Running standalone" when none). Never shows "Not loaded"
     or unloaded rival addon names.
  2. AddonBridge:DrawReport in Dev Mode still shows the full diagnostic catalog.
  3. Settings:Render hides deferral toggles for unloaded guide addons (and
     hides the GUIDE ADDONS header when none are loaded) while preserving
     previously-saved false flags silently in SavedVariables.
  4. Settings:Render shows ONLY the deferral toggle for the addon(s) that
     are actually loaded.
  5. Gear.lua RenderWeightProfile uses native "Custom Stat Weights" and
     "Import Weights" branding (zero "Pawn" in Gear.lua section), while
     HonestGearEngine.lua keeps "Pawn:v1:" strictly as small format help text
     inside OpenImportDialog.

Usage:  python Tools/test_silent_coexistence.py [-v]
"""
import sys
from pathlib import Path

try:
    from lupa import lua51
except ImportError:
    sys.exit("lupa not installed.  python3 -m pip install --user lupa")

ROOT = Path(__file__).resolve().parent.parent
VERBOSE = "-v" in sys.argv
_results = []


def check(name, got, want=True):
    ok = got == want
    _results.append((ok, name, got, want))
    if VERBOSE or not ok:
        print(f"[{'  ok  ' if ok else ' FAIL '}] {name}")
        if not ok:
            print(f"          got:  {got!r}")
            print(f"          want: {want!r}")
    return ok


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


def make_host_lua():
    return r"""
        local function makeFS(texts)
            local fs = { _txt = "" }
            function fs:SetFont() end
            function fs:SetPoint() end
            function fs:SetAllPoints() end
            function fs:SetWidth() end
            function fs:SetHeight() end
            function fs:SetJustifyH() end
            function fs:SetJustifyV() end
            function fs:SetWordWrap() end
            function fs:SetNonSpaceWrap() end
            function fs:SetTextColor() end
            function fs:ClearAllPoints() end
            function fs:Show() end
            function fs:Hide() end
            function fs:SetText(t) self._txt = tostring(t or ""); texts[#texts + 1] = self._txt end
            function fs:GetText() return self._txt end
            function fs:GetStringHeight() return 14 end
            function fs:GetStringWidth() return 40 end
            return fs
        end
        local function makeTex()
            return {
                SetHeight = function() end, SetWidth = function() end,
                SetSize = function() end, SetPoint = function() end,
                SetColorTexture = function() end, SetTexture = function() end,
                SetVertexColor = function() end, ClearAllPoints = function() end,
                Show = function() end, Hide = function() end,
            }
        end
        function makeFrame(texts)
            local f = { _texts = texts, _children = {} }
            function f:GetWidth() return 280 end
            function f:GetHeight() return 400 end
            function f:SetWidth() end
            function f:SetHeight() end
            function f:SetSize() end
            function f:SetPoint() end
            function f:SetParent() end
            function f:SetBackdrop() end
            function f:SetBackdropColor() end
            function f:SetBackdropBorderColor() end
            function f:SetScript() end
            function f:ClearAllPoints() end
            function f:Show() end
            function f:Hide() end
            function f:CreateTexture() return makeTex() end
            function f:CreateFontString() return makeFS(texts) end
            return f
        end
    """


def test_addon_bridge_player_vs_dev():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(make_host_lua())
    lua.execute(r"""
        ToonAge = { modules = {}, db = {}, debug = false }
        function ToonAge:RegisterModule(n, m) self.modules[n] = m end
        function ToonAge:GetModule(n) return self.modules[n] end
        function ToonAge:IsDevMode() return self.db.devMode == true end
        STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
    """)
    lua.execute(read("Modules/Infrastructure/AddonBridge.lua"))
    lua.execute(r"""
        local B = ToonAge.AddonBridge
        -- 1. Standalone player mode (zero non-Blizzard addons loaded)
        local t1 = {}
        B:DrawReport(makeFrame(t1), 0, 260, {})
        STANDALONE_BLOB = table.concat(t1, "\n")

        -- 2. Player mode with TomTom loaded only
        TomTom = {}
        local t2 = {}
        B:DrawReport(makeFrame(t2), 0, 260, {})
        LOADED_BLOB = table.concat(t2, "\n")

        -- 3. Dev Mode shows full diagnostic catalog
        ToonAge.db.devMode = true
        local t3 = {}
        B:DrawReport(makeFrame(t3), 0, 260, {})
        DEV_BLOB = table.concat(t3, "\n")
    """)
    check("1a: Standalone player view shows 'Running standalone'",
          lua.eval('STANDALONE_BLOB:find("Running standalone", 1, true) ~= nil'), True)
    check("1b: Standalone player view hides 'Not loaded' and unloaded rival names",
          lua.eval("""
              (function()
                  for _, bad in ipairs({ "Not loaded", "Pawn", "Zygor", "Polestar", "PawnDynamic", "GlassGear", "GearSetImprover" }) do
                      if STANDALONE_BLOB:find(bad, 1, true) then return false end
                  end
                  return true
              end)()
          """), True)
    check("2a: Player view with TomTom loaded lists TomTom as Loaded",
          lua.eval('LOADED_BLOB:find("TomTom", 1, true) ~= nil and LOADED_BLOB:find("Loaded", 1, true) ~= nil'), True)
    check("2b: Player view with TomTom loaded still hides unloaded rivals and 'Not loaded'",
          lua.eval("""
              (function()
                  for _, bad in ipairs({ "Not loaded", "Pawn", "Zygor", "Polestar", "MittenQuest" }) do
                      if LOADED_BLOB:find(bad, 1, true) then return false end
                  end
                  return true
              end)()
          """), True)
    check("3: Dev Mode preserves full diagnostic catalog",
          lua.eval('DEV_BLOB:find("OTHER ADDONS (DEV)", 1, true) ~= nil and DEV_BLOB:find("Pawn:", 1, true) ~= nil'), True)


def test_settings_deferral_toggles():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(make_host_lua())
    lua.execute(r"""
        ALL_TEXTS = {}
        function CreateFrame() return makeFrame(ALL_TEXTS) end
        function wipe(t) for k in pairs(t) do t[k] = nil end end
        STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
        StaticPopupDialogs = {}
        function ReloadUI() end
        ToonAge = {
            version = "test",
            modules = {},
            db = { themeSkin = "modern_azeroth" },
            charDB = { tracker = { deferToZygor = false } },
            Utils = {
                ZygorLoaded = function() return false end,
                TableLength = function() return 0 end,
                Glyph = function() return "*" end,
            },
        }
        function ToonAge:RegisterModule(n, m) self.modules[n] = m end
        function ToonAge:GetModule(n) return self.modules[n] end
        function ToonAge:GetRegisteredModule(n) return self.modules[n] end
        function ToonAge:IsDevMode() return false end
        -- Simulate Forever build (has Arrow, no AutoQuest/VendorAssist -> uses GUIDE ADDONS section)
        ToonAge.modules.Arrow = {}
    """)
    lua.execute(read("Modules/Infrastructure/AddonBridge.lua"))
    lua.execute(read("Modules/Infrastructure/Settings.lua"))
    lua.execute(r"""
        local S = ToonAge.modules.Settings
        -- 4. Standalone: no guide addon loaded -> no GUIDE ADDONS header, no toggles, saved false preserved
        ALL_TEXTS = {}
        S:Render(makeFrame(ALL_TEXTS), makeFrame(ALL_TEXTS))
        SET_STANDALONE = table.concat(ALL_TEXTS, "\n")
        PRESERVED_OFF = (ToonAge.charDB.tracker.deferToZygor == false)

        -- 5. Zygor loaded -> ONLY Zygor toggle shown (MittenQuest & MelloUI Quest List stay hidden)
        ZygorGuidesViewer = {}
        ToonAge.Utils.ZygorLoaded = function() return true end
        ALL_TEXTS = {}
        S:Render(makeFrame(ALL_TEXTS), makeFrame(ALL_TEXTS))
        SET_ZYGOR = table.concat(ALL_TEXTS, "\n")
    """)
    check("4a: Settings hides GUIDE ADDONS & all deferral toggles when standalone",
          lua.eval("""
              SET_STANDALONE:find("GUIDE ADDONS", 1, true) == nil
              and SET_STANDALONE:find("Let Zygor", 1, true) == nil
              and SET_STANDALONE:find("Let MittenQuest", 1, true) == nil
              and SET_STANDALONE:find("Let MelloUI Quest List", 1, true) == nil
          """), True)
    check("4b: Previously-saved deferToZygor = false is preserved silently",
          lua.eval("PRESERVED_OFF"), True)
    check("5: Settings shows ONLY Zygor toggle when only Zygor is loaded",
          lua.eval("""
              SET_ZYGOR:find("Let Zygor", 1, true) ~= nil
              and SET_ZYGOR:find("Let MittenQuest", 1, true) == nil
              and SET_ZYGOR:find("Let MelloUI Quest List", 1, true) == nil
          """), True)


def test_gear_native_branding():
    gear_src = read("Modules/Forever/Gear.lua")
    sec = gear_src.split("local function RenderWeightProfile(", 1)[1].split("local function RenderFooter(", 1)[0]
    check("6a: Gear RenderWeightProfile uses native 'Custom Stat Weights' & 'Import Weights' with zero 'Pawn'",
          '"Custom Stat Weights"' in sec and '"Import Weights"' in sec and "Pawn" not in sec, True)
    hg_src = read("Modules/Gear/HonestGearEngine.lua")
    check("6b: HonestGearEngine dialog title is 'Import Custom Stat Weights'",
          'title:SetText("Import Custom Stat Weights")' in hg_src, True)
    check("6c: HonestGearEngine keeps 'Pawn:v1:' as small format help text in import dialog",
          'status:SetText("Paste a standard Pawn:v1: weight string below and click Import.")' in hg_src, True)


def main():
    test_addon_bridge_player_vs_dev()
    test_settings_deferral_toggles()
    test_gear_native_branding()
    passed = sum(1 for ok, *_ in _results if ok)
    total = len(_results)
    if passed == total:
        print(f"OK: {passed}/{total} assertions passed")
        return 0
    print(f"FAIL: {passed}/{total} passed; {total - passed} failed")
    return 1


if __name__ == "__main__":
    sys.exit(main())
