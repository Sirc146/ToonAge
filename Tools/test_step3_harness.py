#!/usr/bin/env python3
"""Regression tests and mutate-red proofs for Step 3 harness & tooling.

Covers:
  1. Tools/check_doc_counts.py live counts + release parity + mutate-red 120105.
  2. Tools/diff_tatest.py parsing, deltas, and mutate-red regression detection.
  3. Tools/verify.py --changed labels output as NOT merge evidence.
  4. AGENTS.md and .gitattributes excluded from player release packages.
  5. .github/workflows/ci.yml publish-only summary (no upload-artifact).
  6. .github/pull_request_template.md contains all Written Verdict fields.
  7. Tools/build_flavors.ps1 defines append-only local install log helper.
"""
import io
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOOLS = ROOT / "Tools"
sys.path.insert(0, str(TOOLS))

import check_doc_counts as cdc  # noqa: E402
import diff_tatest as dt  # noqa: E402
import test_release_zip as trz  # noqa: E402

BEFORE_LOG = """ToonAge self-test  v2.0.0-dev.1  flavor=retail  client 12.1.7 (71586)  2026-12-27 14:30:52
86 pass · 0 fail · 22 warn · 0 skip · 0 errors
Memory: 50095 -> 49770 KB
[talents] 12.0 ms avg / 45.0 leaks
[gear] 3.2 ms avg / 0.0 leaks
"""

AFTER_OK_LOG = """ToonAge self-test  v2.0.0-dev.1  flavor=retail  client 12.1.7 (71586)  2026-12-27 15:04:03
86 pass · 0 fail · 22 warn · 0 skip · 0 errors
Memory: 49900 -> 49500 KB
[talents] 2.6 ms avg / 0.0 leaks
[gear] 3.0 ms avg / 0.0 leaks
"""

AFTER_BAD_LOG = """ToonAge self-test  v2.0.0-dev.1  flavor=retail  client 12.1.7 (71586)  2026-12-27 16:00:00
85 pass · 1 fail · 22 warn · 0 skip · 1 errors
Memory: 50095 -> 51000 KB
[talents] 2.6 ms avg / 0.0 leaks
[gear] 6.4 ms avg / 2.0 leaks
"""


class TestCheckDocCounts(unittest.TestCase):
    def test_snapshot_and_release_parity(self):
        snap = cdc.collect_snapshot(ROOT)
        self.assertGreater(snap["tracked_files"], snap["pii_scanned_files"])
        self.assertEqual(snap["test_suites"], len(list((ROOT / "Tools").glob("test_*.py"))))
        ok, msg = cdc.validate_release_parity(snap, root=ROOT)
        self.assertTrue(ok, msg)

    def test_mutate_red_mainline_mismatch_fails(self):
        snap = cdc.collect_snapshot(ROOT)
        snap["tocs"]["mainline"] = 120105
        ok, msg = cdc.validate_release_parity(snap, root=ROOT)
        self.assertFalse(ok, "Mutated mainline interface 120105 must fail parity")
        self.assertIn("120105", msg)


class TestDiffTatest(unittest.TestCase):
    def test_clean_improvement_has_no_regressions(self):
        b = dt.parse_tatest(BEFORE_LOG)
        a = dt.parse_tatest(AFTER_OK_LOG)
        diff = dt.diff_runs(b, a)
        self.assertEqual(diff["counts"]["pass"]["after"], 86)
        self.assertEqual(diff["memory"]["delta_end_kb"], -270.0)
        self.assertEqual(diff["regressions"], [])
        md = dt.format_diff_markdown(b, a, diff)
        self.assertIn("[talents]", md)
        self.assertIn("-9.4", md)

    def test_mutate_red_detects_failures_errors_latency_leaks(self):
        b = dt.parse_tatest(BEFORE_LOG)
        a = dt.parse_tatest(AFTER_BAD_LOG)
        diff = dt.diff_runs(b, a)
        joined = "\n".join(diff["regressions"])
        self.assertIn("New test failure", joined)
        self.assertIn("New Lua error", joined)
        self.assertIn("latency regression", joined)
        self.assertIn("leak regression", joined)


class TestVerifyWrapper(unittest.TestCase):
    def test_changed_mode_prints_not_merge_evidence(self):
        res = subprocess.run(
            [sys.executable, str(ROOT / "Tools" / "verify.py"), "--changed", "--no-tests"],
            cwd=str(ROOT),
            capture_output=True,
            text=True,
        )
        self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
        self.assertIn("NOT merge evidence", res.stdout)


class TestPackagingAndTemplates(unittest.TestCase):
    def test_agents_and_gitattributes_excluded_from_release_zip(self):
        patterns = trz.rsync_excludes(trz.read(".github/workflows/release.yml"))
        meta = trz.pkgmeta_ignores(trz.read(".pkgmeta"))
        layout = trz.read("Tools/build_release_layout.ps1")
        for name in ("AGENTS.md", ".gitattributes"):
            self.assertIn(name, patterns, f"{name} missing from release.yml")
            self.assertIn(name, meta, f"{name} missing from .pkgmeta")
            self.assertIn(f"'{name}'", layout, f"{name} missing from build_release_layout.ps1")
        buf = trz.build_zip(patterns)
        with zipfile.ZipFile(io.BytesIO(buf.getvalue())) as zf:
            names = set(zf.namelist())
        self.assertNotIn("ToonAge/AGENTS.md", names)
        self.assertNotIn("ToonAge/.gitattributes", names)

    def test_ci_rubric_summary_is_publish_only_with_no_artifacts(self):
        ci = (ROOT / ".github" / "workflows" / "ci.yml").read_text(encoding="utf-8")
        self.assertIn("GITHUB_STEP_SUMMARY", ci)
        self.assertIn("continue-on-error: true", ci)
        self.assertNotIn("upload-artifact", ci)

    def test_pr_template_has_written_verdict_fields(self):
        tpl = (ROOT / ".github" / "pull_request_template.md").read_text(encoding="utf-8")
        for needle in (
            "Base branch:",
            "## Written Verdict",
            "Rubric score",
            "Suites run:",
            "Mutate-red proof:",
            "Per-flavor `/ta test` status:",
            "Performance medians",
            "Silent-coexistence check:",
            "PREDICTED",
            "Owner gate items:",
        ):
            self.assertIn(needle, tpl, f"Missing PR template field: {needle}")

    def test_build_flavors_has_local_install_log(self):
        ps = (ROOT / "Tools" / "build_flavors.ps1").read_text(encoding="utf-8")
        for needle in (
            "function Write-ToonAgeInstallLog",
            "install_log.tsv",
            "timestamp_utc",
            "client_build",
            "branch",
            "commit",
            "backup_location",
            "backup_sha256",
        ):
            self.assertIn(needle, ps, f"Missing install-log item: {needle}")


if __name__ == "__main__":
    unittest.main()
