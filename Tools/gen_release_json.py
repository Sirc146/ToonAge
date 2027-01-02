#!/usr/bin/env python3
"""Generate WowUp release.json dynamically from repository TOC interfaces.

Reads the highest numeric value from each TOC's ``## Interface:`` header so
release metadata cannot drift from the shipping TOC files.

Usage:
    python3 Tools/gen_release_json.py <version> <zip_filename> <output_path>
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

FLAVOR_TOCS = [
    ("mainline", "ToonAge_Mainline.toc"),
    ("bcc", "ToonAge_TBC.toc"),
    ("mists", "ToonAge_Mists.toc"),
    ("classic", "ToonAge_Vanilla.toc"),
    ("cata", "ToonAge_Cata.toc"),
    ("wrath", "ToonAge_Wrath.toc"),
    ("forever", "ToonAge_Camelot.toc"),
]

INTERFACE_RE = re.compile(r"^##\s*Interface:\s*(.+?)\s*$", re.MULTILINE)


def read_highest_interface(toc_path):
    """Return the highest integer interface version from a TOC file."""
    path = Path(toc_path)
    text = path.read_text(encoding="utf-8-sig")
    m = INTERFACE_RE.search(text)
    if not m:
        raise ValueError(f"No '## Interface:' header found in {path}")
    values = []
    for token in m.group(1).split(","):
        token = token.strip()
        if not token:
            continue
        if not token.isdigit():
            raise ValueError(f"Non-numeric interface token '{token}' in {path}")
        values.append(int(token))
    if not values:
        raise ValueError(f"Empty '## Interface:' header in {path}")
    return max(values)


def build_release_manifest(version, filename, root=ROOT):
    """Build the WowUp release.json dictionary from TOC headers under root."""
    base = Path(root)
    metadata = []
    for flavor, toc_name in FLAVOR_TOCS:
        metadata.append({
            "flavor": flavor,
            "interface": read_highest_interface(base / toc_name),
        })
    return {
        "releases": [
            {
                "name": f"ToonAge {version}",
                "version": version,
                "filename": filename,
                "nolib": False,
                "metadata": metadata,
            }
        ]
    }


def validate_mainline_interface(manifest, root=ROOT):
    """Check that manifest mainline interface equals highest in ToonAge_Mainline.toc."""
    expected = read_highest_interface(Path(root) / "ToonAge_Mainline.toc")
    releases = manifest.get("releases") or []
    if not releases:
        return False, "manifest has no releases entries"
    metadata = releases[0].get("metadata") or []
    for entry in metadata:
        if entry.get("flavor") == "mainline":
            actual = entry.get("interface")
            if actual == expected:
                return True, f"mainline interface {actual} matches ToonAge_Mainline.toc"
            return (
                False,
                f"mainline interface {actual} != highest in ToonAge_Mainline.toc ({expected})",
            )
    return False, "manifest missing mainline metadata entry"


def main(argv=None):
    args = sys.argv[1:] if argv is None else list(argv)
    if len(args) != 3:
        print("Usage: python3 Tools/gen_release_json.py <version> <zip_filename> <output_path>", file=sys.stderr)
        return 2
    version, zip_filename, output_path = args
    manifest = build_release_manifest(version, zip_filename, root=ROOT)
    ok, msg = validate_mainline_interface(manifest, root=ROOT)
    if not ok:
        print(f"[FAIL] {msg}", file=sys.stderr)
        return 1
    out = Path(output_path)
    out.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8", newline="\n")
    print(f"[OK] Wrote {out} ({msg})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
