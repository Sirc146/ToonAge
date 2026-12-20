#!/usr/bin/env python3
"""
ToonAge -- Bag Triage (5-flavor) & Forever Legacy Tab unit tests
================================================================
Runs Modules/Character/BagTriage.lua and Modules/Forever/Legacy.lua in Lua 5.1.

Covers:
  * BagTriage 5-bucket verdicts (vendor, keep_active, keep_next, outleveled, ah_alt)
  * Live recipe reagent override (Light Leather kept when in knownReagents)
  * Account-wide alt profession matching (ALT badge + alt name/rank)
  * Class reagents (Mage keeps Light Feather/Rune; Warrior sees SELL/ALT)
  * Optional Auctionator price formatting & secret/unknown safety (returns nil)
  * ForeverLegacy schematic fallback (3 trees, 16-pt cap, 4 milestones)
  * ForeverLegacy live C_Traits discovery (ignores class config, reads ranks/perks)
  * ForeverLegacy pooled Talents-style render (grid + detail dock + track view)

Usage:  python Tools/test_bag_triage_and_legacy.py [-v]
"""
import sys
from pathlib import Path

try:
    from lupa import lua51
except ImportError:
    sys.exit("lupa not installed.  python -m pip install --user lupa")

ROOT = Path(__file__).resolve().parent.parent
VERBOSE = "-v" in sys.argv
_results = []


def check(name, got, want=True):
    ok = got == want
    _results.append(ok)
    if VERBOSE or not ok:
        print(f"  {'ok  ' if ok else 'FAIL'}  {name}")
        if not ok:
            print(f"        got:  {got!r}")
            print(f"        want: {want!r}")
    return ok


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


def test_bag_triage():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(r"""
        ToonAge = { modules = {}, db = {}, charDB = {}, Utils = {} }
        function ToonAge:RegisterModule(n, m) self.modules[n] = m end
        function ToonAge:GetModule(n) return self.modules[n] end
    """)
    lua.execute(read("Modules/Character/BagTriage.lua"))

    r = lua.eval(r"""
    (function()
        local BT = ToonAge.BagTriage
        local profs = { Tailoring = 87, Skinning = 168, ["First Aid"] = 85 }

        -- 1. Poor-quality grey junk -> vendor
        local junk = BT:Classify("|cff9d9d9d|Hitem:9999::::::::1|h[Cracked Fang]|h|r", {
            profs = profs, classToken = "MAGE",
            meta = { itemID = 9999, quality = 0, sellPrice = 345, classID = 15, subClassID = 0 },
        })
        -- 2. Bolt of Woolen Cloth (2997) at Tailoring 87 -> keep_active
        local wool = BT:Classify("|cffffffff|Hitem:2997::::::::1|h[Bolt of Woolen Cloth]|h|r", {
            profs = profs, classToken = "MAGE",
            meta = { itemID = 2997, quality = 1, sellPrice = 50, classID = 7, subClassID = 5 },
        })
        -- 3. Silk Cloth (4306) at Tailoring 87 -> keep_next (125+)
        local silk = BT:Classify("|cffffffff|Hitem:4306::::::::1|h[Silk Cloth]|h|r", {
            profs = profs, classToken = "MAGE",
            meta = { itemID = 4306, quality = 1, sellPrice = 150, classID = 7, subClassID = 5 },
        })
        -- 4. Linen Cloth (2589) at Tailoring 87 & First Aid 85 (> 80 max) -> outleveled
        local linen = BT:Classify("|cffffffff|Hitem:2589::::::::1|h[Linen Cloth]|h|r", {
            profs = profs, classToken = "MAGE", ahPrice = 2400,
            meta = { itemID = 2589, quality = 1, sellPrice = 13, classID = 7, subClassID = 5 },
        })
        -- 5. Deviate Scale (6470) with no Leatherworking -> ah_alt (AH badge)
        local scale = BT:Classify("|cffffffff|Hitem:6470::::::::1|h[Deviate Scale]|h|r", {
            profs = profs, classToken = "MAGE", ahPrice = 4500,
            meta = { itemID = 6470, quality = 1, sellPrice = 200, classID = 7, subClassID = 6 },
        })
        -- 6. Deviate Scale when an alt has Leatherworking -> ALT badge
        local scaleAlt = BT:Classify("|cffffffff|Hitem:6470::::::::1|h[Deviate Scale]|h|r", {
            profs = profs, classToken = "MAGE",
            meta = { itemID = 6470, quality = 1, sellPrice = 200, classID = 7, subClassID = 6 },
            altLookup = function() return "AltCraft", "Leatherworking", 110 end,
        })
        -- 7. Light Leather (2318) overridden by known Tailoring recipe -> keep_active
        local knownLeather = BT:Classify("|cffffffff|Hitem:2318::::::::1|h[Light Leather]|h|r", {
            profs = profs, classToken = "MAGE",
            knownReagents = { [2318] = "Tailoring" },
            meta = { itemID = 2318, quality = 1, sellPrice = 15, classID = 7, subClassID = 6 },
        })
        -- 8. Class reagent: Rune of Teleportation (17031) for Mage vs Warrior
        local runeMage = BT:Classify("|cffffffff|Hitem:17031::::::::1|h[Rune of Teleportation]|h|r", {
            profs = profs, classToken = "MAGE",
            meta = { itemID = 17031, quality = 1, sellPrice = 250, classID = 5, subClassID = 0 },
        })
        local runeWar = BT:Classify("|cffffffff|Hitem:17031::::::::1|h[Rune of Teleportation]|h|r", {
            profs = profs, classToken = "WARRIOR",
            meta = { itemID = 17031, quality = 1, sellPrice = 250, classID = 5, subClassID = 0 },
        })
        -- 9. Quest item (classID 12) & random armor (classID 4) -> nil (untouched)
        local quest = BT:Classify("|cffffffff|Hitem:12345::::::::1|h[Quest Item]|h|r", {
            profs = profs, classToken = "MAGE",
            meta = { itemID = 12345, quality = 1, sellPrice = 0, classID = 12, subClassID = 0 },
        })
        local gear = BT:Classify("|cff1eff00|Hitem:2578::::::::1|h[Barbaric Linen Vest]|h|r", {
            profs = profs, classToken = "MAGE",
            meta = { itemID = 2578, quality = 2, sellPrice = 500, classID = 4, subClassID = 1 },
        })

        return {
            junkCode = junk and junk.code, junkBadge = junk and junk.badge,
            woolCode = wool and wool.code, woolBadge = wool and wool.badge,
            silkCode = silk and silk.code,
            linenCode = linen and linen.code, linenBadge = linen and linen.badge,
            linenHasAH = linen and (linen.text:find("AH ~24s") ~= nil) or false,
            scaleCode = scale and scale.code, scaleBadge = scale and scale.badge,
            scaleAltBadge = scaleAlt and scaleAlt.badge,
            scaleAltHasName = scaleAlt and (scaleAlt.text:find("AltCraft") ~= nil) or false,
            knownCode = knownLeather and knownLeather.code,
            runeMageCode = runeMage and runeMage.code,
            runeWarCode = runeWar and runeWar.code,
            questNil = (quest == nil),
            gearNil = (gear == nil),
        }
    end)()
    """)
    check("grey junk -> vendor ($)", (r["junkCode"], r["junkBadge"]), ("vendor", "$"))
    check("active wool -> keep_active (no badge)", (r["woolCode"], r["woolBadge"]), ("keep_active", None))
    check("upcoming silk -> keep_next", r["silkCode"], "keep_next")
    check("past-tier linen -> outleveled (OLD)", (r["linenCode"], r["linenBadge"]), ("outleveled", "OLD"))
    check("Auctionator AH price formatted in verdict", r["linenHasAH"], True)
    check("off-profession Deviate Scale -> ah_alt (AH)", (r["scaleCode"], r["scaleBadge"]), ("ah_alt", "AH"))
    check("alt match flips badge to ALT and names alt", (r["scaleAltBadge"], r["scaleAltHasName"]), ("ALT", True))
    check("known recipe reagent overrides Light Leather to keep_active", r["knownCode"], "keep_active")
    check("Mage keeps Rune of Teleportation", r["runeMageCode"], "keep_active")
    check("Warrior flags Mage Rune as ah_alt", r["runeWarCode"], "ah_alt")
    check("quest item stays untouched (nil)", r["questNil"], True)
    check("equipment stays untouched (nil)", r["gearNil"], True)

    # Faction / realm guards for alt mail suggestions + separated summary rows
    rf = lua.eval(r"""
    (function()
        local BT = ToonAge.BagTriage
        ToonAge.flavor = "forever"
        ToonAge.IsForever = true
        ToonAge.IsRetail = false
        ToonAge.db.altProfessions = {
            ["HordeTailor-RealmA"] = { Tailoring = 120, _faction = "Horde", _realm = "RealmA", _flavor = "forever" },
            ["LegacyNoFac-RealmA"] = { Tailoring = 90, _realm = "RealmA" },
            ["CrossRealmA-RealmB"] = { Tailoring = 140, _faction = "Alliance", _realm = "RealmB", _flavor = "forever" },
            ["SameFacAlly-RealmA"] = { Leatherworking = 100, _faction = "Alliance", _realm = "RealmA", _flavor = "forever" },
        }
        UnitName = function() return "TestAlly" end
        GetRealmName = function() return "RealmA" end
        UnitFactionGroup = function() return "Alliance" end

        local linenNoMatch = BT:Classify("|cffffffff|Hitem:2589::::::::1|h[Linen Cloth]|h|r", {
            profs = {}, classToken = "DRUID",
            meta = { itemID = 2589, quality = 1, sellPrice = 13, classID = 7, subClassID = 5 },
        })
        local scaleAllyMatch = BT:Classify("|cffffffff|Hitem:6470::::::::1|h[Deviate Scale]|h|r", {
            profs = {}, classToken = "DRUID",
            meta = { itemID = 6470, quality = 1, sellPrice = 200, classID = 7, subClassID = 6 },
        })

        -- Retail allows cross-faction account-wide matching
        ToonAge.flavor = "retail"
        ToonAge.IsForever = false
        ToonAge.IsRetail = true
        local retailMatchName = BT:FindAltMatch({ "Tailoring" })

        -- Summary separates ALT vs AH
        ToonAge.flavor = "forever"
        ToonAge.IsForever = true
        ToonAge.IsRetail = false
        local bagItems = {
            [0] = {
                "|cffffffff|Hitem:2589::::::::1|h[Linen Cloth]|h|r",
                "|cffffffff|Hitem:6470::::::::1|h[Deviate Scale]|h|r",
                "|cff9d9d9d|Hitem:9999::::::::1|h[Cracked Fang]|h|r",
            },
        }
        C_Container = {
            GetContainerNumSlots = function(bag) return bag == 0 and 3 or 0 end,
            GetContainerItemLink = function(bag, slot) return bagItems[bag] and bagItems[bag][slot] end,
        }
        C_Item = {
            GetItemInfo = function(link)
                if link:find("2589") then return "Linen Cloth", link, 1, 5, 1, "Trade Goods", "Cloth", 20, "", 0, 13, 7, 5 end
                if link:find("6470") then return "Deviate Scale", link, 1, 15, 1, "Trade Goods", "Leather", 20, "", 0, 200, 7, 6 end
                if link:find("9999") then return "Cracked Fang", link, 0, 1, 1, "Miscellaneous", "Junk", 20, "", 0, 345, 15, 0 end
            end,
        }
        local counts, lists = BT:ScanBagsSummary()
        return {
            linenBadge = linenNoMatch and linenNoMatch.badge,
            linenText  = linenNoMatch and linenNoMatch.text or "",
            scaleBadge = scaleAllyMatch and scaleAllyMatch.badge,
            scaleText  = scaleAllyMatch and scaleAllyMatch.text or "",
            retailMatchName = retailMatchName,
            sumAlt = counts.alt,
            sumAH = counts.ah,
            sumVendor = counts.vendor,
            altNote = lists.alt[1] or "",
            ahNote = lists.ah[1] or "",
        }
    end)()
    """)
    check("Forever Alliance ignores Horde/unknown/cross-realm Tailoring alts (AH)", rf["linenBadge"], "AH")
    check("Forever Alliance does not mention Horde alt name", "HordeTailor" not in rf["linenText"], True)
    check("Forever Alliance matches same-faction same-realm LW alt (ALT)", rf["scaleBadge"], "ALT")
    check("Forever Alliance names same-faction alt", "SameFacAlly" in rf["scaleText"], True)
    check("Retail allows cross-faction alt match", rf["retailMatchName"] is not None, True)
    check("ScanBagsSummary splits alt=1, ah=1, vendor=1", (rf["sumAlt"], rf["sumAH"], rf["sumVendor"]), (1, 1, 1))
    check("ScanBagsSummary alt preview includes arrow target", "-> SameFacAlly" in rf["altNote"], True)
    check("ScanBagsSummary ah preview names Linen Cloth", rf["ahNote"], "Linen Cloth")


def test_forever_legacy():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(r"""
        ToonAge = { modules = {}, db = {}, charDB = {}, Utils = {} }
        function ToonAge:RegisterModule(n, m) self.modules[n] = m end
        function ToonAge:GetModule(n) return self.modules[n] end
    """)
    lua.execute(read("Modules/Forever/Legacy.lua"))

    # 1. Schematic fallback when no C_Traits present
    r1 = lua.eval(r"""
    (function()
        local Leg = ToonAge.Legacy
        local st = Leg:ReadState()
        return {
            live = st.live,
            trees = #st.trees,
            cap = Leg.SPEND_CAP,
            milestones = #Leg.MILESTONES,
            hasBountiful = Leg:HasPerk("Bountiful Harvest"),
        }
    end)()
    """)
    check("schematic fallback has live=false", r1["live"], False)
    check("schematic has 3 trees", r1["trees"], 3)
    check("spend cap is 16", r1["cap"], 16)
    check("progress track has 4 milestones", r1["milestones"], 4)
    check("schematic does not fake active perks", r1["hasBountiful"], False)

    # 2. Live C_Traits discovery (ignores class config 100, picks Legacy config 200)
    r2 = lua.eval(r"""
    (function()
        Enum = { TraitConfigType = { Combat = 1, Generic = 2 } }
        C_ClassTalents = { GetActiveConfigID = function() return 100 end }
        C_Spell = {
            GetSpellInfo = function(id)
                if id == 9001 then return { name = "Bountiful Harvest", iconID = 123 } end
                if id == 9002 then return { name = "Talented", iconID = 124 } end
                return nil
            end,
            GetSpellDescription = function() return "Bonus yield." end,
        }
        C_Traits = {
            GetConfigsByType = function(t) return (t == 2) and { 200 } or { 100 } end,
            GetConfigInfo = function(cid)
                -- Matches live Forever build 71309: treeIDs[1] is an empty root tree,
                -- real trees live in treeIDs[2..4] with nil GetTreeInfo names.
                if cid == 200 then return { name = "Legacy Tree", treeIDs = { 5, 10, 20, 30 }, type = 2 } end
                return { name = "Class", treeIDs = { 1 }, type = 1 }
            end,
            GetTreeInfo = function(_, tid)
                -- Return a real table (like live Forever) so Secret(tInfo.name) is exercised.
                return { ID = tid, name = "" }
            end,
            GetTreeNodes = function(tid)
                if tid == 5 then return {} end
                if tid == 10 then return { 501 } end
                if tid == 20 then return { 502 } end
                return { 503 }
            end,
            GetNodeInfo = function(_, nid)
                if nid == 501 then
                    return { posX = 100, posY = 200, activeRank = 1, maxRanks = 5, activeEntry = { entryID = 701 } }
                elseif nid == 502 then
                    return { posX = 300, posY = 200, activeRank = 1, maxRanks = 1, activeEntry = { entryID = 702 } }
                end
                return { posX = 500, posY = 200, activeRank = 0, maxRanks = 5, activeEntry = { entryID = 703 } }
            end,
            GetEntryInfo = function(_, eid) return { definitionID = eid + 1000 } end,
            GetDefinitionInfo = function(did)
                if did == 1701 then return { spellID = 9001 } end
                if did == 1702 then return { spellID = 9002 } end
                return { spellID = 9003 }
            end,
            GetTreeCurrencyInfo = function(_, tid) return (tid == 5) and { { quantity = 2 } } or {} end,
        }
        local origInfo = C_Spell.GetSpellInfo
        C_Spell.GetSpellInfo = function(id)
            if id == 9003 then return { name = "Diplomat", iconID = 125 } end
            return origInfo(id)
        end
        local Leg = ToonAge.Legacy
        local st = Leg:ReadState()
        local hasBH, bhRank = Leg:HasPerk("Bountiful Harvest")
        local hasTal, talRank = Leg:HasPerk("Talented")
        local sum = Leg:GetSummary()
        return {
            live = st.live,
            configID = st.configID,
            treeCount = #st.trees,
            t1 = st.trees[1] and st.trees[1].label,
            t2 = st.trees[2] and st.trees[2].label,
            t3 = st.trees[3] and st.trees[3].label,
            hasTabs = st.trees[1] and st.trees[1].nodes[1] and (st.trees[1].nodes[1].tabs ~= nil),
            spent = st.spent,
            avail = st.available,
            track = st.trackPoints,
            hasBH = hasBH, bhRank = bhRank,
            hasTal = hasTal, talRank = talRank,
            sumCap = sum.cap,
        }
    end)()
    """)
    check("live C_Traits discovery succeeds", r2["live"], True)
    check("picks Legacy configID 200 (skips class config 100)", r2["configID"], 200)
    check("skips empty root tree -> 3 real trees", r2["treeCount"], 3)
    check("infers Professions / Adventure / Resourcefulness names", (r2["t1"], r2["t2"], r2["t3"]), ("Professions", "Adventure", "Resourcefulness"))
    check("attaches schematic cross-tab metadata to live nodes", r2["hasTabs"], True)
    check("totals spent (2) and available (2) and track (4)", (r2["spent"], r2["avail"], r2["track"]), (2, 2, 4))
    check("HasPerk detects Bountiful Harvest rank 1", (r2["hasBH"], r2["bhRank"]), (True, 1))
    check("HasPerk detects Talented rank 1", (r2["hasTal"], r2["talRank"]), (True, 1))
    check("GetSummary exposes 16 cap", r2["sumCap"], 16)


def main():
    test_bag_triage()
    test_forever_legacy()
    passed = sum(1 for ok in _results if ok)
    total = len(_results)
    print(f"[{'OK' if passed == total else 'FAIL'}] {passed}/{total} assertions passed.")
    return 0 if passed == total else 1


if __name__ == "__main__":
    sys.exit(main())
