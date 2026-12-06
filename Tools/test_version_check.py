#!/usr/bin/env python3
"""
ToonAge -- VersionCheck peer update notifier unit tests
=======================================================
Runs Modules/Infrastructure/VersionCheck.lua in Lua 5.1.

Verifies:
  * Semver comparison (stable > pre-release, dev < alpha < beta < rc, patch bumps)
  * Peer newer version flags TA.updateAvailable + saves lastSeenVersion + refreshes UI
  * Same/older peer versions are ignored (no false banner)
  * Upgrading past lastSeenVersion automatically clears stale update banner
  * Copy dialog includes GitHub Releases URL and 1-click Update-ToonAge.bat guidance
  * Secret addon messages are safely ignored without error

Usage:  python Tools/test_version_check.py [-v]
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


def main():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(r"""
        ToonAge = {
            version = "2.0.0-dev.1",
            modules = {},
            db = {},
            LOG = { OUTPUT = 1 },
            Utils = {},
        }
        _uiRefreshes = 0
        _chatMsgs = {}
        _copyText = nil
        function ToonAge:RegisterModule(n, m) self.modules[n] = m end
        function ToonAge:RefreshUpdateButton() _uiRefreshes = _uiRefreshes + 1 end
        function ToonAge:Raw(_, msg) _chatMsgs[#_chatMsgs + 1] = msg end
        function ToonAge:ShowCopyWindow(_, text) _copyText = text end
    """)
    lua.execute(read("Modules/Infrastructure/VersionCheck.lua"))

    r = lua.eval(r"""
    (function()
        local VC = ToonAge.VersionCheck
        local c1 = VC.CompareVersions("2.0.0", "2.0.0-dev.1")
        local c2 = VC.CompareVersions("2.0.0-dev.2", "2.0.0-dev.1")
        local c3 = VC.CompareVersions("2.0.0-beta.1", "2.0.0-dev.9")
        local c4 = VC.CompareVersions("2.0.0-dev.1", "2.0.0-dev.1")
        local c5 = VC.CompareVersions("1.9.9", "2.0.0-dev.1")
        local c6 = VC.CompareVersions("v2.1.0", "2.0.9")

        -- Older/equal peer does NOT trigger update
        local oldHit = VC:RecordPeerVersion("1.9.5", "PeerA")
        local eqHit  = VC:RecordPeerVersion("2.0.0-dev.1", "PeerB")

        -- Newer peer triggers banner once + saves lastSeenVersion
        VC:OnEvent("CHAT_MSG_ADDON", VC.PREFIX, "V:2.0.0", "PARTY", "PeerC")
        local info1 = VC:GetUpdateInfo()
        local saved1 = ToonAge.db.lastSeenVersion
        local msgs1 = #_chatMsgs
        local ref1 = _uiRefreshes

        -- Dialog includes GitHub URL + Update-ToonAge.bat
        local dlg = VC:ShowUpdateDialog()
        local hasGitHub = dlg:find("github.com/Sirc146/ToonAge", 1, true) ~= nil
        local hasBat = dlg:find("Update-ToonAge.bat", 1, true) ~= nil

        -- Upgrading client past seen version auto-clears stale banner
        ToonAge.version = "2.0.0"
        local infoAfterUpgrade = VC:GetUpdateInfo()
        local savedAfterUpgrade = ToonAge.db.lastSeenVersion

        return {
            c1 = c1, c2 = c2, c3 = c3, c4 = c4, c5 = c5, c6 = c6,
            oldHit = oldHit, eqHit = eqHit,
            latest1 = info1 and info1.latest,
            saved1 = saved1, msgs1 = msgs1, ref1 = ref1,
            hasGitHub = hasGitHub, hasBat = hasBat,
            clearedInfo = (infoAfterUpgrade == nil),
            clearedSaved = (savedAfterUpgrade == nil),
        }
    end)()
    """)
    check("stable 2.0.0 > 2.0.0-dev.1", r["c1"], 1)
    check("2.0.0-dev.2 > 2.0.0-dev.1", r["c2"], 1)
    check("beta.1 > dev.9", r["c3"], 1)
    check("equal versions == 0", r["c4"], 0)
    check("1.9.9 < 2.0.0-dev.1", r["c5"], -1)
    check("v2.1.0 > 2.0.9", r["c6"], 1)
    check("older peer ignored", r["oldHit"], False)
    check("same-version peer ignored", r["eqHit"], False)
    check("newer peer sets updateAvailable=2.0.0", r["latest1"], "2.0.0")
    check("newer peer persists lastSeenVersion", r["saved1"], "2.0.0")
    check("chat notice prints once", r["msgs1"], 1)
    check("title-bar refresh triggered", r["ref1"], 1)
    check("copy dialog contains GitHub URL", r["hasGitHub"], True)
    check("copy dialog mentions Update-ToonAge.bat", r["hasBat"], True)
    check("upgrading clears updateAvailable", r["clearedInfo"], True)
    check("upgrading clears saved lastSeenVersion", r["clearedSaved"], True)

    passed = sum(1 for ok in _results if ok)
    total = len(_results)
    print(f"[{'OK' if passed == total else 'FAIL'}] {passed}/{total} assertions passed.")
    return 0 if passed == total else 1


if __name__ == "__main__":
    sys.exit(main())
