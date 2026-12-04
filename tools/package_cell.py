"""Package the reviewable original cell asset and its reproducible authoring tools."""
import json
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

ROOT = Path(__file__).resolve().parents[1]
ASSET = ROOT / 'assets/prison_cell'
report = json.loads((ASSET / 'validation.json').read_text(encoding='utf-8'))
assert report['validation'] == 'passed'
files = [p for p in ASSET.rglob('*') if p.is_file() and p.suffix in ('.blend', '.glb', '.png', '.md', '.json')]
files += [ROOT / 'tools' / name for name in ('build_cell.py', 'validate_cell.py', 'package_cell.py')]
target = ROOT / 'dist/Arrest-and-Jail-Holding-Cell-Model-0.1.zip'
target.parent.mkdir(exist_ok=True)
with ZipFile(target, 'w', compression=ZIP_DEFLATED) as archive:
    for file in sorted(files):
        archive.write(file, file.relative_to(ROOT).as_posix())
with ZipFile(target) as archive:
    assert archive.testzip() is None
    assert len(archive.namelist()) == len(files)
print(target)
print(f'{len(files)} files; {target.stat().st_size:,} bytes')
