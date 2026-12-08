"""Build a clean, deterministic archive; no local locations, runtime or test dependencies."""
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[1]
MOD = ROOT / 'bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail'
from release import IMPORT_TOOL, ITEM_TWEAK, SOURCE_PACKAGE, VERSION
if (MOD/'modules/version.lua').read_text(encoding='utf-8').strip() != f"return '{VERSION}'":
    raise SystemExit(f'Update AAJ modules/version.lua to match release version {VERSION}.')
target = SOURCE_PACKAGE
if f'InstalledVersion() -> String {{ return "{VERSION}"; }}' not in (ROOT/'r6/scripts/ArrestAndJail/UpdateCheck.reds').read_text(encoding='utf-8'):
    raise SystemExit(f'Update AAJUpdateCheck.InstalledVersion to match release version {VERSION}.')
target.parent.mkdir(exist_ok=True)
scripts = sorted((ROOT/'r6/scripts/ArrestAndJail').rglob('*.reds'))
documents = [ROOT/'LICENSE', ROOT/'README.md', *sorted((ROOT/'docs').glob('*.md')), *sorted((ROOT/'docs').glob('*.txt'))]
files = list(MOD.rglob('*.lua')) + scripts + documents + [ROOT/IMPORT_TOOL, ROOT/ITEM_TWEAK, ROOT/'archive/pc/mod/arrest_and_jail_native_lab.archive.xl']
resource = ROOT / 'build/game/packed/archive.archive'
if not resource.is_file():
    raise SystemExit('Build and validate the game assets first: python tools/build_cell_game.py')
import json
import hashlib
report = json.loads((ROOT / 'build/game/validation.json').read_text())
assert report['status'] == 'passed' and report['sha256'] == hashlib.sha256(resource.read_bytes()).hexdigest()
for name in ('assets/prison_cell/manifest.json','assets/severe_cell/manifest.json','resources/fixed-world/layout.json','tools/build_prison_world.py','tools/build_severe_cell.py','tools/build_cell_game.py','tools/export_cell_game.py'):
    assert report['sources'][name] == hashlib.sha256((ROOT/name).read_bytes()).hexdigest(), name
world_report=json.loads((ROOT/'build/game/world-validation.json').read_text())
assert world_report['status']=='passed' and world_report['archive_sha256']==report['sha256']
for name,digest in world_report['sources'].items():
    assert hashlib.sha256((ROOT/name).read_bytes()).hexdigest()==digest,name
lab_resource = ROOT/'build/native-lab/packed/archive.archive'
lab_report = json.loads((ROOT/'build/native-lab/validation.json').read_text())
assert lab_report['status'] == 'passed' and lab_report['sha256'] == hashlib.sha256(lab_resource.read_bytes()).hexdigest()
assert lab_report['sources']['tools/build_native_lab.py'] == hashlib.sha256((ROOT/'tools/build_native_lab.py').read_bytes()).hexdigest()
assert lab_report['sources']['resources/native-lab/compat/launcher.questphase'] == hashlib.sha256((ROOT/'resources/native-lab/compat/launcher.questphase').read_bytes()).hexdigest()
assert lab_report['sources']['resources/native-lab/compat/launcher.questphase'] == '86cd06b406e80d3fb4a2c9071ffbbd36f0113104b158a39ee7ec9c657f7b5e26'
assert lab_report['sources']['resources/native-lab/sleep_alignment.json'] == hashlib.sha256((ROOT/'resources/native-lab/sleep_alignment.json').read_bytes()).hexdigest()
script_report = json.loads((ROOT/'build/native-devices/validation.json').read_text())
assert script_report['status'] == 'passed'
assert script_report['sources'] == {p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in scripts}
cuff_resource = ROOT/'build/handcuffs/packed/archive.archive'
cuff_report = json.loads((ROOT/'build/handcuffs/validation.json').read_text())
assert cuff_report['status'] == 'passed' and cuff_report['sha256'] == hashlib.sha256(cuff_resource.read_bytes()).hexdigest()
for name, digest in cuff_report['sources'].items():
    assert hashlib.sha256((ROOT/name).read_bytes()).hexdigest() == digest, name
record_report = json.loads((ROOT/'build/handcuffs/record-validation.json').read_text())
assert record_report['status'] == 'passed'
for name, digest in record_report['sources'].items():
    assert hashlib.sha256((ROOT/name).read_bytes()).hexdigest() == digest, name
with ZipFile(target, 'w', compression=ZIP_DEFLATED) as archive:
    for file in sorted(files):
        entry = ZipInfo(file.relative_to(ROOT).as_posix(), (2026, 12, 3, 0, 0, 0))
        entry.compress_type = ZIP_DEFLATED
        archive.writestr(entry, file.read_bytes())
    entry = ZipInfo('archive/pc/mod/arrest_and_jail_cell.archive', (2026, 12, 3, 0, 0, 0))
    entry.compress_type = ZIP_DEFLATED
    archive.writestr(entry, resource.read_bytes())
    entry = ZipInfo('archive/pc/mod/arrest_and_jail_native_lab.archive', (2026, 12, 3, 0, 0, 0))
    entry.compress_type = ZIP_DEFLATED
    archive.writestr(entry, lab_resource.read_bytes())
    entry = ZipInfo('archive/pc/mod/arrest_and_jail_handcuffs.archive', (2026, 12, 3, 0, 0, 0))
    entry.compress_type = ZIP_DEFLATED
    archive.writestr(entry, cuff_resource.read_bytes())
print(target)
