"""Create a runtime-only archive to install through Vortex, without direct deployment."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[1]
source = ROOT/'dist/Arrest-and-Jail-0.6.0-preview.4.zip'
target = ROOT/'dist/Arrest-and-Jail-0.6.0-preview.4-Vortex.zip'
with ZipFile(source) as src, ZipFile(target,'w',compression=ZIP_DEFLATED) as out:
    for name in src.namelist():
        if name.startswith(('bin/','archive/','r6/scripts/ArrestAndJail/')):
            out.writestr(name,src.read(name))
with ZipFile(target) as out:
    assert out.testzip() is None
    expected = {p.relative_to(ROOT).as_posix() for p in
                (ROOT/'bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail').rglob('*.lua')}
    expected.add('archive/pc/mod/arrest_and_jail_cell.archive')
    expected.add('archive/pc/mod/arrest_and_jail_native_lab.archive')
    expected.add('archive/pc/mod/arrest_and_jail_native_lab.archive.xl')
    expected.update(p.relative_to(ROOT).as_posix() for p in (ROOT/'r6/scripts/ArrestAndJail').rglob('*.reds'))
    assert set(out.namelist()) == expected
    assert not any(name.endswith(('prison.json','locations.json','settings.json')) for name in out.namelist())
print(target)
