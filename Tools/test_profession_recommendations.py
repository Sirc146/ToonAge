#!/usr/bin/env python3
"""Unit tests for ProfessionBoard.RecommendProfessions and empty-state pooled render."""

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
    db = {},
    charDB = {},
    flavor = "forever",
    IsForever = true,
    IsRetail = false,
    IsTBC = false,
    IsVanilla = false,
    IsMists = false,
    Utils = {},
}
function ToonAge:RegisterModule(n, m) self.modules[n] = m end
function ToonAge:GetModule(n) return self.modules[n] end
function ToonAge:QueueUIRefresh() end
UnitName = function() return "TestHero" end
GetRealmName = function() return "RealmA" end
UnitFactionGroup = function() return "Alliance" end
UnitClass = function() return "Druid", "DRUID" end
UnitRace = function() return "High Order Skyborne", "HighOrder" end
UnitLevel = function() return 4 end
"""


def run_tests() -> int:
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(PRELUDE)
    lua.execute(read("Modules/Character/BagTriage.lua"))
    lua.execute(read("Modules/Character/ProfessionBoard.lua"))

    r = lua.eval(r"""
    (function()
        local PB = ToonAge:GetModule("ProfessionBoard")
        ToonAge.db.altProfessions = {
            ["HordeMain-RealmA"] = { Tailoring = 88, Skinning = 176, _faction = "Horde", _realm = "RealmA", _flavor = "forever" },
        }

        local druid0 = PB.RecommendProfessions({
            classToken = "DRUID",
            raceDisplay = "High Order Skyborne",
            raceToken = "HighOrder",
            faction = "Alliance",
            learnedPrimaries = {},
            learnedSecondaries = {},
        })
        local gnomeW = PB.RecommendProfessions({
            classToken = "WARRIOR",
            raceDisplay = "Gnome",
            raceToken = "Gnome",
            faction = "Alliance",
            learnedPrimaries = {},
            learnedSecondaries = {},
        })
        local taurenD = PB.RecommendProfessions({
            classToken = "DRUID",
            raceDisplay = "Tauren",
            raceToken = "Tauren",
            faction = "Horde",
            learnedPrimaries = {},
            learnedSecondaries = {},
            sameFactionAlts = {
                { name = "HordeMain", profs = { Herbalism = 100, Alchemy = 90 } },
            },
        })
        local oneSlot = PB.RecommendProfessions({
            classToken = "HUNTER",
            raceDisplay = "Troll",
            raceToken = "Troll",
            faction = "Horde",
            learnedPrimaries = { "Skinning" },
            learnedSecondaries = { "First Aid" },
        })
        local twoSlots = PB.RecommendProfessions({
            classToken = "MAGE",
            raceDisplay = "Undead",
            raceToken = "Scourge",
            faction = "Horde",
            learnedPrimaries = { "Tailoring", "Enchanting" },
            learnedSecondaries = { "First Aid", "Cooking", "Fishing" },
        })

        -- Pooled render check at 0 learned professions
        local ops = {}
        local fakeL = {
            C_DIM = { 0.6, 0.6, 0.6 },
            SectionHeader = function(_, _, y, t) ops[#ops + 1] = "H:" .. tostring(t); return y - 20 end,
            Paragraph = function(_, _, y, t) ops[#ops + 1] = "P:" .. tostring(t); return y - 16 end,
            DataRow = function(_, _, y, d) ops[#ops + 1] = "R:" .. tostring(d.label) .. "=" .. tostring(d.value); return y - 18 end,
            ButtonRow = function(_, _, y, btns) ops[#ops + 1] = "B:" .. tostring(#btns); return y - 24 end,
            Divider = function(_, _, y) return y - 6 end,
            Finish = function(_, _, y) return y end,
            CharacterSidebar = function() end,
        }
        ToonAge.Layout = fakeL
        ToonAge.ProfessionSkills = {
            Collect = function() return { reader = "skillinfo", unverified = true, cards = {} } end,
        }
        ToonAge.modules.ForeverPins = {
            NextProfessionPin = function(nm)
                return { npc = nm .. " Trainer", zone = "Zephras Isle", x = 40.0, y = 50.0 }, "all"
            end,
            IsPinned = function() return false end,
            ToggleProfessionPin = function() end,
        }
        PB:Render({}, {})

        return {
            d0Show = druid0.show,
            d0Main = druid0.mainRec.pair[1] .. "+" .. druid0.mainRec.pair[2],
            d0Alt  = druid0.altRec.pair[1] .. "+" .. druid0.altRec.pair[2],
            d0Race = druid0.raceNote,
            d0Roster = druid0.rosterNote,
            d0SecCount = #druid0.missingSecondaries,
            d0PinCount = #druid0.pinProfessions,
            gRace = gnomeW.raceNote,
            tRace = taurenD.raceNote,
            tRoster = taurenD.rosterNote,
            oneShow = oneSlot.show,
            oneComp = oneSlot.pairComplement and oneSlot.pairComplement.name or nil,
            oneSecCount = #oneSlot.missingSecondaries,
            twoShow = twoSlots.show,
            rendered = table.concat(ops, "\n"),
        }
    end)()
    """)

    check("Lv 4 Druid 0/2 shows recommendations", r["d0Show"], True)
    check("Druid Main/Solo = Herbalism+Alchemy", r["d0Main"], "Herbalism+Alchemy")
    check("Druid Alt/Supply = Herbalism+Mining", r["d0Alt"], "Herbalism+Mining")
    check("Skyborne racial explicitly marked UNVERIFIED", "UNVERIFIED" in r["d0Race"], True)
    check("Alliance Druid ignores Horde alt in rosterNote", "No other same-faction characters" in r["d0Roster"], True)
    check("All 3 free secondaries listed when missing", r["d0SecCount"], 3)
    check("Starter pin professions capped cleanly (1..4)", 1 <= r["d0PinCount"] <= 4, True)
    check("Gnome gets +15 Engineering racial", r["gRace"], "+15 Engineering racial")
    check("Tauren gets +15 Herbalism racial", r["tRace"], "+15 Herbalism racial")
    check("Same-faction roster covering main pair suggests Alt/Supply", "Alt/Supply" in r["tRoster"], True)
    check("1/2 primary shows Open 2nd Slot complement", (r["oneShow"], r["oneComp"]), (True, "Leatherworking"))
    check("1/2 missing secondaries skips learned First Aid", r["oneSecCount"], 2)
    check("2/2 primary hides recommendations", r["twoShow"], False)
    check("Render draws Recommended Professions header", "H:Recommended Professions" in r["rendered"], True)
    check("Render draws Main / Solo row", "R:Main / Solo=Herbalism + Alchemy" in r["rendered"], True)
    check("Render draws Alt / Supply row", "R:Alt / Supply=Herbalism + Mining" in r["rendered"], True)
    check("Render draws starter trainer pin buttons", "B:" in r["rendered"], True)

    passed = sum(1 for x in _res if x)
    total = len(_res)
    print(f"test_profession_recommendations: {passed}/{total} passed")
    return 0 if passed == total else 1


if __name__ == "__main__":
    sys.exit(run_tests())
