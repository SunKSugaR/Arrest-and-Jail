"""Create a runtime-only archive to install through Vortex, without direct deployment."""
from pathlib import Path
from copy import copy
from zipfile import ZipFile, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[1]
from release import CODE_LICENSE, IMPORT_TOOL, ITEM_TWEAK, SOURCE_PACKAGE, RUNTIME_PACKAGE
source = SOURCE_PACKAGE
target = RUNTIME_PACKAGE
with ZipFile(source) as src, ZipFile(target,'w',compression=ZIP_DEFLATED) as out:
    for entry in src.infolist():
        name = entry.filename
        if name == 'LICENSE':
            notice = copy(entry)
            notice.filename = CODE_LICENSE
            out.writestr(notice, src.read(entry))
        if name in (IMPORT_TOOL, ITEM_TWEAK) or name.startswith(('bin/','archive/','r6/scripts/ArrestAndJail/')):
            out.writestr(entry,src.read(entry))
with ZipFile(target) as out:
    assert out.testzip() is None
    expected = {p.relative_to(ROOT).as_posix() for p in
                (ROOT/'bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail').rglob('*.lua')}
    expected.add(ITEM_TWEAK)
    expected.add(IMPORT_TOOL)
    expected.add(CODE_LICENSE)
    expected.add('archive/pc/mod/arrest_and_jail_cell.archive')
    expected.add('archive/pc/mod/arrest_and_jail_native_lab.archive')
    expected.add('archive/pc/mod/arrest_and_jail_native_lab.archive.xl')
    expected.add('archive/pc/mod/arrest_and_jail_handcuffs.archive')
    expected.update(p.relative_to(ROOT).as_posix() for p in (ROOT/'r6/scripts/ArrestAndJail').rglob('*.reds'))
    assert set(out.namelist()) == expected
    assert not any(name.endswith(('prison.json','locations.json','settings.json')) for name in out.namelist())
print(target)
