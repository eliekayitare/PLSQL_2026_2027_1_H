"""Create the student submission archive without Git or scratch files."""
from __future__ import annotations

from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "outputs" / "cyber_incident_tracker_project.zip"
ARCHIVE_ROOT = "27839_christian_karuranga_project"
SKIP_DIRS = {".git", "work", "__pycache__", ".ipynb_checkpoints"}


def main() -> None:
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(OUTPUT, "w", compression=ZIP_DEFLATED, compresslevel=6, allowZip64=True) as archive:
        for path in sorted(ROOT.rglob("*")):
            relative = path.relative_to(ROOT)
            if any(part in SKIP_DIRS for part in relative.parts):
                continue
            if path == OUTPUT or not path.is_file():
                continue
            archive.write(path, Path(ARCHIVE_ROOT) / relative)
    print(f"Created {OUTPUT} ({OUTPUT.stat().st_size / 1_000_000:.2f} MB)")


if __name__ == "__main__":
    main()
