# GitHub Repo Maintenance — ToonAge (Sirc146/ToonAge)

Goal: stay inside GitHub Free limits, prevent repo/package bloat, lose nothing, $0 spend. Status: Approved (Phase 0 retention-days: 7 approved 2027-01-01; Phases 3 and 4 still require explicit approval).

## Isolation rule

Refer only to ToonAge (`Sirc146/ToonAge`) in this folder. Do not reference, rename, or compare other projects. If another project seems relevant, stop and ask Christopher first.

## The limits that matter (GitHub Free)

- Actions artifacts + Packages: **500 MB total, whole account** — the only real charge risk. Overage $0.25/GB-month if a payment method is on file; blocked instead if none.
- Actions cache: 10 GB per repo, auto-evicts oldest, separate bucket.
- Git LFS: 10 GiB storage + 10 GiB bandwidth/month. LFS keeps every version forever.
- Repositories: no total limit; keep this repo under 1 GB ideally, 10 GB max recommended.
- One file 100 MB hard block; one push 2 GB max.
- Actions minutes: 2,000/month private; public repos free.

## Phase 0 — Cap the bleed (reversible, do first)

1. Every workflow in this repo that uploads artifacts: `retention-days: 7` or less (Christopher approves the value once).
2. Artifact uploads on release/tag builds only — not every push/PR.
3. Concurrency cancel on PR/push workflows.
4. Confirm no paid overage is enabled. $0 budget is a wall.

ToonAge current workflow state (keep aligned as workflows evolve):
- `.github/workflows/ci.yml` already sets `concurrency` (`group: tests-${{ github.ref }}`, `cancel-in-progress: true`) and has zero `upload-artifact` steps.
- `.github/workflows/release.yml` triggers on `v*` tags only and attaches zip/`release.json` directly to GitHub Releases (zero `upload-artifact` steps).
- `.github/workflows/wago.yml` is a manual (`workflow_dispatch`) stub with zero uploads.
- Set repo **Settings -> Actions -> General -> Artifact and log retention** to `7` days.
- Keep `REPO-MAINTENANCE.md` excluded from player release packages in `.pkgmeta`, `.github/workflows/release.yml`, and `Tools/build_release_layout.ps1` so CurseForge/Wago/WowUp zips never carry internal maintenance docs.

## Phase 1 — Assess this repo (read-only)

Report, delete nothing:
- Actions artifacts: count, total size, age, retention setting
- Actions caches: count, total size, last accessed
- Releases: assets, sizes, duplicate/superseded versions (especially `-test.*` and `-dev.*` prerelease assets vs shipped `v*` releases)
- Git LFS: tracked files, storage/bandwidth, whether LFS is needed at all
- Repo size/history: large files (including `Media/` textures and `Data/` guides), committed build output (`bin`/`obj`/`node_modules`/`dist`/`*.zip`), duplicate assets (e.g., `Tools/ci-tests.yml` vs `.github/workflows/ci.yml`), backup copies, and confirming `Releases/` and `deepseek-tui/` remain untracked
- Workflow triggers: artifact upload on every push, missing retention, missing concurrency cancel
- Stale remote branches: count, last commit date, merged/unmerged status
- Table: each redundant item, size, age, proposed action, MB saved, risk if deleted. Label unverified as unverified; do not invent sizes.

## Phase 2 — Local backup (before any irreversible step)

1. Mirror-clone ToonAge to Christopher's machine (`git clone --mirror`).
2. Verify branches, tags, HEAD matches GitHub.
3. Rule: GitHub is never the only copy of ToonAge. Workspace lives on Christopher's machine (verify the local backup mirror sits outside cloud-sync locking where practical); any portable/removable drive is a build output he chooses later, never a dependency.

## Phase 3 — Delete waste in safe order (Christopher approves item by item)

1. Old Actions artifacts and caches — rebuildable, pure waste.
2. Duplicate/superseded `-test.*`/`-dev.*` release assets — shipped `v*` releases, tags, and CurseForge/Wago builds untouched.
3. Committed build output — remove + `.gitignore` (covering `*.zip`, `release/`, `Releases/`, `deepseek-tui/`, `__pycache__/`, `*.pyc`, and SavedVariables/WTF dumps) so it never returns.
4. Duplicate files in-repo (such as `Tools/ci-tests.yml` vs `.github/workflows/ci.yml`) — keep one canonical copy.
5. Stale remote branches — only after confirming merged or backed up in the mirror.

## Phase 4 — History rewrite (only if truly needed)

`filter-repo`/BFG only if huge files in history bloat ToonAge past usefulness. Hashes change, clones break. Only after Phase 2 backup, only on Christopher's explicit word for this repo. Default answer is no.

## Phase 5 — Guardrails so it never refills

- `retention-days: 7` + release-only artifacts permanent in every workflow.
- `.gitignore` + `Tools/check_pii_hygiene.py` + tracked `Tools/hooks/pre_push.py` preventing zip, build output, and SavedVariables/WTF commits from the first commit onward.
- `.pkgmeta`, `.github/workflows/release.yml`, and `Tools/build_release_layout.ps1` kept in sync via `Tools/test_release_zip.py` so dev and maintenance files never bloat player zips.
- No LFS unless a file truly exceeds 100 MB and Christopher approves.
- Flag storage at 70% of any limit; act before 100%.

## Approval gates

- Phase 0 retention value: Christopher approves once.
- Phase 3 deletions: item by item, sizes shown.
- Phase 4: separate explicit word.
- Nothing here spends money, enables a paid plan, deletes ToonAge, or touches merge/release gates (PRs target `test`, `main` holds soaked releases, `v*` tags only on Christopher's direct word, no `_retail_` edits).
- Static limits are walls; creative carte blanche inside them. Recommendations stay Proposed until Christopher approves one by one. Pepper reviews at gates.
