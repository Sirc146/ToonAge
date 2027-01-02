#!/usr/bin/env python3
"""Regression tests and mutate-red proofs for ToonAge Step 1 guardrails.

Covers:
  1. Dynamic WowUp release.json generation from TOC headers (fails on 120105,
     passes on 120107, picks highest numeric interface dynamically).
  2. release.yml calls Tools/gen_release_json.py with zero hardcoded 120105.
  3. Tracked pre-commit hook passes clean Lua and blocks bad-syntax Lua.
  4. Tracked pre-push hook blocks main, test, v* tags, and force-pushes
     without TOONAGE_OWNER_APPROVE=1, and allows clean feature-branch pushes.
  5. Tools/install_hooks.ps1 refuses to overwrite existing hooks or a
     different core.hooksPath.
"""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOOLS = ROOT / "Tools"
sys.path.insert(0, str(TOOLS))

import gen_release_json as grj  # noqa: E402

PRE_COMMIT = TOOLS / "hooks" / "pre_commit.py"
PRE_PUSH = TOOLS / "hooks" / "pre_push.py"
INSTALLER = TOOLS / "install_hooks.ps1"
ZERO_SHA = "0" * 40


def _git(cwd, *args):
    return subprocess.run(
        ["git"] + list(args),
        cwd=str(cwd),
        capture_output=True,
        text=True,
        check=True,
    )


def _init_temp_repo(tmp_dir):
    _git(tmp_dir, "init", "-b", "feature/test")
    _git(tmp_dir, "config", "user.email", "test@example.com")
    _git(tmp_dir, "config", "user.name", "Test User")


def _clean_env():
    env = dict(os.environ)
    env.pop("TOONAGE_OWNER_APPROVE", None)
    return env


def _pwsh_exe():
    for candidate in ("pwsh", "powershell"):
        if shutil.which(candidate):
            return candidate
    return None


class TestReleaseManifestGuardrail(unittest.TestCase):
    def test_mainline_interface_matches_highest_toc_value(self):
        expected = grj.read_highest_interface(ROOT / "ToonAge_Mainline.toc")
        self.assertEqual(expected, 120107)
        manifest = grj.build_release_manifest("v2.0.0-test", "ToonAge-v2.0.0-test.zip", root=ROOT)
        ok, msg = grj.validate_mainline_interface(manifest, root=ROOT)
        self.assertTrue(ok, msg)

    def test_mutate_red_old_interface_120105_fails(self):
        manifest = grj.build_release_manifest("v2.0.0-test", "ToonAge-v2.0.0-test.zip", root=ROOT)
        for entry in manifest["releases"][0]["metadata"]:
            if entry["flavor"] == "mainline":
                entry["interface"] = 120105
        ok, msg = grj.validate_mainline_interface(manifest, root=ROOT)
        self.assertFalse(ok, "Old stale interface 120105 must fail validation")
        self.assertIn("120105", msg)
        self.assertIn("120107", msg)

    def test_dynamic_highest_interface_on_temp_toc(self):
        with tempfile.TemporaryDirectory() as tmp:
            toc = Path(tmp) / "ToonAge_Mainline.toc"
            toc.write_text("## Interface: 120001, 120999, 120107\n", encoding="utf-8")
            self.assertEqual(grj.read_highest_interface(toc), 120999)

    def test_all_release_flavors_match_their_tocs(self):
        manifest = grj.build_release_manifest("v2.0.0-test", "ToonAge-v2.0.0-test.zip", root=ROOT)
        meta_map = {e["flavor"]: e["interface"] for e in manifest["releases"][0]["metadata"]}
        for flavor, toc_name in grj.FLAVOR_TOCS:
            self.assertEqual(meta_map[flavor], grj.read_highest_interface(ROOT / toc_name), toc_name)

    def test_release_yml_uses_generator_and_has_no_120105(self):
        wf = (ROOT / ".github" / "workflows" / "release.yml").read_text(encoding="utf-8")
        self.assertIn("Tools/gen_release_json.py", wf)
        self.assertNotIn("120105", wf)
        self.assertTrue(wf.endswith("\n"))
        self.assertFalse(wf.endswith("\n\n"))


class TestPreCommitHook(unittest.TestCase):
    def test_pre_commit_passes_on_clean_lua(self):
        with tempfile.TemporaryDirectory() as tmp:
            _init_temp_repo(tmp)
            lua = Path(tmp) / "ok.lua"
            lua.write_text("local x = 1 + 2\nreturn x\n", encoding="utf-8")
            _git(tmp, "add", "ok.lua")
            res = subprocess.run(
                [sys.executable, str(PRE_COMMIT)],
                cwd=tmp,
                capture_output=True,
                text=True,
            )
            self.assertEqual(res.returncode, 0, res.stdout + res.stderr)

    def test_pre_commit_mutate_red_blocks_bad_lua(self):
        with tempfile.TemporaryDirectory() as tmp:
            _init_temp_repo(tmp)
            lua = Path(tmp) / "broken.lua"
            lua.write_text("local function broken(\n  return 1\n", encoding="utf-8")
            _git(tmp, "add", "broken.lua")
            res = subprocess.run(
                [sys.executable, str(PRE_COMMIT)],
                cwd=tmp,
                capture_output=True,
                text=True,
            )
            self.assertEqual(res.returncode, 1, res.stdout + res.stderr)
            self.assertIn("[BLOCKED]", res.stdout + res.stderr)


class TestPrePushHook(unittest.TestCase):
    def _run_hook(self, stdin_text, cwd=ROOT):
        return subprocess.run(
            [sys.executable, str(PRE_PUSH), "--no-checks"],
            cwd=str(cwd),
            input=stdin_text,
            capture_output=True,
            text=True,
            env=_clean_env(),
        )

    def test_blocks_direct_push_to_main(self):
        res = self._run_hook(f"refs/heads/main {'a'*40} refs/heads/main {ZERO_SHA}\n")
        self.assertEqual(res.returncode, 1)
        self.assertIn("[BLOCKED]", res.stderr)
        self.assertIn("TOONAGE_OWNER_APPROVE", res.stderr)

    def test_blocks_direct_push_to_test(self):
        res = self._run_hook(f"refs/heads/test {'a'*40} refs/heads/test {ZERO_SHA}\n")
        self.assertEqual(res.returncode, 1)
        self.assertIn("[BLOCKED]", res.stderr)
        self.assertIn("TOONAGE_OWNER_APPROVE", res.stderr)

    def test_blocks_v_tag_push(self):
        res = self._run_hook(f"refs/tags/v2.0.0 {'a'*40} refs/tags/v2.0.0 {ZERO_SHA}\n")
        self.assertEqual(res.returncode, 1)
        self.assertIn("[BLOCKED]", res.stderr)
        self.assertIn("TOONAGE_OWNER_APPROVE", res.stderr)

    def test_blocks_force_push_non_fast_forward(self):
        with tempfile.TemporaryDirectory() as tmp:
            _init_temp_repo(tmp)
            f = Path(tmp) / "a.txt"
            f.write_text("base\n", encoding="utf-8")
            _git(tmp, "add", "a.txt")
            _git(tmp, "commit", "-m", "base")
            _git(tmp, "checkout", "-b", "branch-old")
            f.write_text("old\n", encoding="utf-8")
            _git(tmp, "commit", "-am", "old")
            old_sha = _git(tmp, "rev-parse", "HEAD").stdout.strip()
            _git(tmp, "checkout", "feature/test")
            f.write_text("new\n", encoding="utf-8")
            _git(tmp, "commit", "-am", "new")
            new_sha = _git(tmp, "rev-parse", "HEAD").stdout.strip()

            res = self._run_hook(
                f"refs/heads/feature/test {new_sha} refs/heads/feature/test {old_sha}\n",
                cwd=tmp,
            )
            self.assertEqual(res.returncode, 1, res.stdout + res.stderr)
            self.assertIn("[BLOCKED]", res.stderr)
            self.assertIn("Force-push", res.stderr)

    def test_allows_clean_feature_branch_push(self):
        res = self._run_hook(f"refs/heads/antigravity/sample {'a'*40} refs/heads/antigravity/sample {ZERO_SHA}\n")
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)


class TestInstallHooks(unittest.TestCase):
    def _stage_temp_installer(self, tmp):
        _init_temp_repo(tmp)
        tdir = Path(tmp) / "Tools"
        hdir = tdir / "hooks"
        hdir.mkdir(parents=True)
        shutil.copy2(INSTALLER, tdir / "install_hooks.ps1")
        for name in ("pre-commit", "pre_commit.py", "pre-push", "pre_push.py"):
            (hdir / name).write_text("# stub\n", encoding="utf-8")
        return tdir / "install_hooks.ps1"

    def test_refuses_to_overwrite_existing_hook(self):
        pwsh = _pwsh_exe()
        if not pwsh:
            self.skipTest("PowerShell not available")
        with tempfile.TemporaryDirectory() as tmp:
            inst = self._stage_temp_installer(tmp)
            existing = Path(tmp) / ".git" / "hooks" / "pre-commit"
            existing.parent.mkdir(parents=True, exist_ok=True)
            sentinel = "#!/bin/sh\necho user-hook\n"
            existing.write_text(sentinel, encoding="utf-8")

            res = subprocess.run(
                [pwsh, "-NoProfile", "-File", str(inst)],
                cwd=tmp,
                capture_output=True,
                text=True,
            )
            self.assertNotEqual(res.returncode, 0, "Installer must refuse when existing hook exists")
            self.assertEqual(existing.read_text(encoding="utf-8"), sentinel)

    def test_refuses_to_overwrite_different_hooks_path(self):
        pwsh = _pwsh_exe()
        if not pwsh:
            self.skipTest("PowerShell not available")
        with tempfile.TemporaryDirectory() as tmp:
            inst = self._stage_temp_installer(tmp)
            _git(tmp, "config", "--local", "core.hooksPath", "custom/hooks")

            res = subprocess.run(
                [pwsh, "-NoProfile", "-File", str(inst)],
                cwd=tmp,
                capture_output=True,
                text=True,
            )
            self.assertNotEqual(res.returncode, 0, "Installer must refuse when core.hooksPath differs")
            got = _git(tmp, "config", "--local", "--get", "core.hooksPath").stdout.strip()
            self.assertEqual(got, "custom/hooks")


if __name__ == "__main__":
    unittest.main()
