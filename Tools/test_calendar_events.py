#!/usr/bin/env python3
"""Unit tests for Modules/Progression/CalendarEvents.lua and Now/Weekly integration."""

from __future__ import annotations

import os
import sys

from lupa import lua51

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VERBOSE = "-v" in sys.argv
_res: list[bool] = []


def check(name: str, got, want=True) -> None:
    ok = got == want
    _res.append(ok)
    if not ok:
        print(f"[ FAIL ] {name}\n          got:  {got!r}\n          want: {want!r}")
    elif VERBOSE:
        print(f"[  ok  ] {name}")


def read(rel: str) -> str:
    return open(os.path.join(ROOT, rel), encoding="utf-8").read()


PRELUDE = r"""
ToonAge = {
    modules = {},
    Data = {},
    flavor = "retail",
    IsRetail = true,
    IsForever = false,
    IsTBC = false,
    IsVanilla = false,
    IsMists = false,
    LOG = { OUTPUT = 1 },
}
function ToonAge:RegisterModule(name, mod) self.modules[name] = mod end
function ToonAge:GetModule(name) return self.modules[name] end
function ToonAge:RegisterEvent() end
function ToonAge:Raw() end
function ToonAge:QueueUIRefresh() end
ToonAge.Utils = {
    IsSecret = function(v) return v == "__SECRET__" end,
    Glyph = function() return "*" end,
}
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
function issecretvalue(v) return v == "__SECRET__" end
local _now = 100
function GetTime() return _now end
function AdvanceTime(sec) _now = _now + sec end
function UnitLevel() return 25 end
function UnitClass() return "Mage", "MAGE" end
function UnitFactionGroup() return "Horde" end
"""


def run_tests() -> int:
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(PRELUDE)
    lua.execute(read("Modules/Progression/CalendarEvents.lua"))

    # 1 & 2. Flavor-specific matching (Darkmoon Faire & Hallow's End; zero Retail leak)
    lua.execute("""
    CE = ToonAge:GetModule("CalendarEvents")
    dmf_retail  = CE:GetCatalogMatch("Darkmoon Faire", "retail")
    dmf_mists   = CE:GetCatalogMatch("Darkmoon Faire", "mists")
    dmf_forever = CE:GetCatalogMatch("Darkmoon Faire", "forever")
    dmf_tbc     = CE:GetCatalogMatch("Darkmoon Faire", "tbc")
    dmf_vanilla = CE:GetCatalogMatch("Darkmoon Faire", "vanilla")

    hal_retail  = CE:GetCatalogMatch("Hallow's End", "retail")
    hal_forever = CE:GetCatalogMatch("Hallow's End", "forever")
    turb_forever = CE:GetCatalogMatch("Turbulent Timeways", "forever")
    """)
    g = lua.globals()
    check("Darkmoon Faire Retail grants +10% XP", g.dmf_retail.xpBonus, 10)
    check("Darkmoon Faire Retail mentions WHEE!/Top Hat", "WHEE!" in g.dmf_retail.focus)
    check("Darkmoon Faire Mists grants +10% XP", g.dmf_mists.xpBonus, 10)
    check("Darkmoon Faire Forever has 0% XP and Sayge +10% Damage", (g.dmf_forever.xpBonus, "Sayge +10% Damage" in g.dmf_forever.focus), (0, True))
    check("Darkmoon Faire Forever does not mention WHEE! or Top Hat", "WHEE!" not in g.dmf_forever.focus and "Top Hat" not in g.dmf_forever.focus)
    check("Darkmoon Faire TBC uses Sayge focus", "Sayge +10% Damage" in g.dmf_tbc.focus)
    check("Darkmoon Faire Vanilla uses Sayge focus", "Sayge +10% Damage" in g.dmf_vanilla.focus)
    check("Hallow's End Retail grants +10% XP & Rep", (g.hal_retail.xpBonus, g.hal_retail.repBonus), (10, 10))
    check("Hallow's End Forever uses Wickerman's Ember (0% XP)", (g.hal_forever.xpBonus, "Wickerman's Ember" in g.hal_forever.focus), (0, True))
    check("Retail-only Turbulent Timeways returns nil on Forever", g.turb_forever, None)

    # 3, 4 & 5. Live C_Calendar mock across month boundary, multi-day dedup, stack overlap & secrets
    lua.execute("""
    C_DateAndTime = {
        GetCurrentCalendarTime = function()
            return { year = 2026, month = 12, monthDay = 29 }
        end
    }
    -- Month 0 (31 days): days 29..31; Month 1 (31 days): days 1..10
    local m0 = {
        [29] = {
            { title = "Darkmoon Faire", calendarType = "HOLIDAY", eventID = 479 },
            { title = "Turbulent Timeways", calendarType = "HOLIDAY", eventID = 901 },
            { title = "__SECRET__", calendarType = "HOLIDAY", eventID = 999 },
        },
        [30] = {
            { title = "Darkmoon Faire", calendarType = "HOLIDAY", eventID = 479 },
            { title = "Turbulent Timeways", calendarType = "HOLIDAY", eventID = 901 },
        },
        [31] = {
            { title = "Darkmoon Faire", calendarType = "HOLIDAY", eventID = 479 },
        },
    }
    local m1 = {
        [1] = {
            { title = "Darkmoon Faire", calendarType = "HOLIDAY", eventID = 479 },
        },
        [4] = {
            { title = "WoW Anniversary", calendarType = "HOLIDAY", eventID = 500 },
        },
        [5] = {
            { title = "WoW Anniversary", calendarType = "HOLIDAY", eventID = 500 },
        },
    }
    C_Calendar = {
        OpenCalendar = function() end,
        GetMonthInfo = function(offset) return { numDays = 31 } end,
        GetNumDayEvents = function(offset, day)
            local tbl = (offset == 0) and m0 or m1
            return (tbl[day] and #tbl[day]) or 0
        end,
        GetDayEvent = function(offset, day, idx)
            local tbl = (offset == 0) and m0 or m1
            return tbl[day] and tbl[day][idx] or nil
        end,
    }
    scan = CE:ScanEvents(30, true)
    reportText = CE:BuildReport(30)
    """)
    g = lua.globals()
    check("Calendar scan reports available=true", g.scan.available, True)
    check("Active deduplicates multi-day spans into 2 events", len(g.scan.active), 2)
    check("Darkmoon Faire spans Dec 29..Jan 1 (3 daysLeft from Dec 29)",
          next(ev.daysLeft for ev in g.scan.active.values() if ev.title == "Darkmoon Faire"), 3)
    check("Upcoming detects WoW Anniversary across month boundary", len(g.scan.upcoming), 1)
    check("Upcoming WoW Anniversary starts in 6d (Dec 29->Jan 4) for 2d span",
          (g.scan.upcoming[1].daysUntil, g.scan.upcoming[1].durationDays), (6, 2))
    check("Overlap detector finds Darkmoon Faire + Turbulent Timeways stack", len(g.scan.overlaps), 1)
    check("Overlap totalXP is 40% (+10% + +30%)", g.scan.overlaps[1].totalXP, 40)
    check("Overlap is active", g.scan.overlaps[1].isActive, True)
    check("Secret calendar title skipped cleanly without crashing", "__SECRET__" not in g.reportText)
    check("BuildReport includes Bonus Stack Windows and Active Now",
          "== Bonus Stack Windows ==" in g.reportText and "+40% event XP" in g.reportText)

    # 6. Missing C_Calendar API degrades honestly with zero invented dates
    lua.execute("""
    AdvanceTime(30)
    C_Calendar = nil
    missingScan = CE:ScanEvents(30, true)
    missingReport = CE:BuildReport(30)
    """)
    g = lua.globals()
    check("Missing C_Calendar reports available=false", g.missingScan.available, False)
    check("Missing C_Calendar report states API unavailable", "unavailable" in g.missingReport.lower())
    check("Missing C_Calendar returns 0 active and 0 upcoming",
          (len(g.missingScan.active), len(g.missingScan.upcoming)), (0, 0))

    # 7. ForeverNow:BuildItems() & Weekly:BuildRecommendations() integration
    lua.execute(read("Modules/Forever/Now.lua"))
    lua.execute(read("Modules/Progression/Weekly.lua"))
    lua.execute("""
    -- Re-restore calendar mock with Darkmoon Faire + Turbulent Timeways active
    C_Calendar = {
        OpenCalendar = function() end,
        GetMonthInfo = function() return { numDays = 31 } end,
        GetNumDayEvents = function(offset, day)
            if offset == 0 and day == 29 then return 2 end
            return 0
        end,
        GetDayEvent = function(offset, day, idx)
            if offset == 0 and day == 29 then
                if idx == 1 then return { title = "Darkmoon Faire", calendarType = "HOLIDAY", eventID = 479 } end
                if idx == 2 then return { title = "Turbulent Timeways", calendarType = "HOLIDAY", eventID = 901 } end
            end
        end,
    }
    -- Test Retail Weekly:BuildRecommendations()
    ToonAge.IsRetail, ToonAge.IsForever, ToonAge.flavor = true, false, "retail"
    C_WeeklyRewards = nil
    C_TaskQuest = nil
    WeeklyMod = ToonAge:GetModule("Weekly")
    weeklyRecs = WeeklyMod:BuildRecommendations()

    -- Test ForeverNow:BuildItems()
    ToonAge.IsRetail, ToonAge.IsForever, ToonAge.flavor = false, true, "forever"
    NowMod = ToonAge:GetModule("ForeverNow")
    nowItems = NowMod:BuildItems()
    """)
    g = lua.globals()
    has_weekly_stack = any(r.reason == "Stack XP" for r in g.weeklyRecs.values())
    has_weekly_event = any("Darkmoon Faire" in r.text or "Turbulent Timeways" in r.text for r in g.weeklyRecs.values())
    has_now_event = any(it.category == "Events" and "Darkmoon Faire" in it.title for it in g.nowItems.values())
    check("Weekly:BuildRecommendations surfaces active XP stack recommendation", has_weekly_stack, True)
    check("Weekly:BuildRecommendations surfaces active event focus recommendation", has_weekly_event, True)
    check("ForeverNow:BuildItems surfaces active Darkmoon Faire event card", has_now_event, True)

    passed = sum(1 for ok in _res if ok)
    total = len(_res)
    print(f"{passed}/{total} passed")
    return 0 if passed == total else 1


if __name__ == "__main__":
    sys.exit(run_tests())
