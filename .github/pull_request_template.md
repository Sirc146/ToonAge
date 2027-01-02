**Base branch:** `test` (state explicitly if stacked on another feature branch and when to retarget).

## Summary
- 

### Scope Confirmation
- [ ] Repo root treated as addon root (no wrapper-folder prefixes in tracked files).
- [ ] Zero personal paths, secrets, WTF/SavedVariables dumps, or emojis in code.
- [ ] Zero unapproved WoW client installs (including `_retail_`) and zero `TOONAGE_OWNER_APPROVE` usage.
- [ ] Player zip exclusions updated if any new dev/maintenance root file was added (`.pkgmeta`, `.github/workflows/release.yml`, `Tools/build_release_layout.ps1`).
- [ ] Docs use generated counts (`python Tools/check_doc_counts.py --markdown`), never hand-typed numbers.

## Written Verdict
- **Rubric score (Automated Scorecard vs Fresh Read-Only Auditor):** `__/10.0` automated · `__/10.0` auditor *(self-score caps at `7.0` without named proof; same-model self-review does not lift the `7.0` cap)*
- **Read-Only Auditor sections checked (file-and-line findings before fixes):**
  - `#2` API, Secrets & Blizzard Compliance: 
  - `#5` Data Honesty & Source Verification: 
  - `#9` Security, PII & Asset Licensing: 
  - `#7` Art / UI / Accessibility *(only if diff touches UI or `Media/`)*: N/A / 
- **Suites run:** mode (`--full` merge bar / `--changed` mid-edit only -- NOT merge evidence) + count (`__/___` suites, `8/8` TOCs, `check_pii_hygiene.py`, `check_doc_counts.py --check`)
- **Mutate-red proof:** (name the failing-before / passing-after check)
- **Per-flavor `/ta test` status:**
  - Forever (`16001`): Not run / PASS (`__ pass · __ fail · __ warn · __ errors`)
  - Retail (`120107`): Not run / PASS
  - Anniversary TBC (`20506`): Not run / PASS
  - Mists Classic (`50504`): Not run / PASS
  - Classic Era/HC/SoD (`11509`): Not run / PASS
- **Performance medians (where relevant, via `Tools/diff_tatest.py`):** N/A / 
- **Silent-coexistence check:** N/A / PASS (no unloaded-addon prompts or dependency messages)
- **Community rating (PREDICTED — separate from rubric):** N/A / `__/10` *(clearly labeled pre-release estimate)*
- **Owner gate items:** Merge / tag / install / local cleanup approvals required from repository owner.
