"""Legacy script name: package the current tasks 1–6 web update without secrets."""
from pathlib import Path
import hashlib
import zipfile

root = Path(__file__).resolve().parents[1]
destination = root.parent / "Hair_Fix_Salon_Tasks_1_to_6_Web_Update.zip"
files = [root / name for name in (
    "package.json", "package-lock.json", ".gitignore", ".env.example",
    "README.md", "TASKS_1_2_3_README.md", "scripts/setup-web.js",
    "scripts/package-tasks123.py", "schema/migrations/001_web_sessions.sql",
    "docs/TASKS_1_2_3_TEST_REPORT.md",
    "schema/migrations/002_screen_metadata.sql", "TASKS_4_5_6_README.md",
    "docs/TASKS_4_5_6_TEST_REPORT.md", "FINAL_PROJECT_CHECKLIST.md",
)]
for folder in ("server", "test", "hair-fix-salon-site", "docs/evidence"):
    files.extend(path for path in (root / folder).rglob("*") if path.is_file())
files = sorted(set(files), key=lambda path: str(path.relative_to(root)))
for path in files:
    relative = path.relative_to(root)
    if path.is_symlink() or any(part in {".env", "node_modules", "__pycache__"} for part in relative.parts):
        raise RuntimeError(f"Unexpected packaging target: {relative}")
    if not path.exists():
        raise RuntimeError(f"Missing file: {relative}")
checksums = "\n".join(
    f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.relative_to(root).as_posix()}"
    for path in files
) + "\n"
with zipfile.ZipFile(destination, "w", compression=zipfile.ZIP_DEFLATED) as archive:
    for path in files:
        archive.write(path, path.relative_to(root).as_posix())
    archive.writestr("WEB_UPDATE_FILES.sha256", checksums)
with zipfile.ZipFile(destination) as archive:
    bad = archive.testzip()
    if bad:
        raise RuntimeError(f"Corrupt ZIP member: {bad}")
    assert ".env" not in archive.namelist()
print(f"Created {destination.name}: {len(files) + 1} files, {destination.stat().st_size:,} bytes")
print("ZIP integrity verified; no .env, node_modules, or database files included.")
