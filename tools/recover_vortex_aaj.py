"""Repair only the known AAJ direct deployment; preserve Vortex hardlinks and metadata.

Default is a read-only plan. --apply requires both the game and Vortex to be closed.
Unknown file contents stop recovery before any changes are made.
"""
import argparse
import datetime
import hashlib
import json
import os
import shutil
import subprocess
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
GAME = Path('D:/SteamLibrary/steamapps/common/Cyberpunk 2077')
STAGE = Path('D:/Vortex Mods/cyberpunk2077/Arrest-and-Jail-0.1.0')
ORIGINAL = Path('C:/Users/stewstation/AppData/Roaming/Vortex/downloads/cyberpunk2077/Arrest-and-Jail-0.1.0.zip')
MOD = Path('bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail')
parser = argparse.ArgumentParser()
parser.add_argument('--apply', action='store_true')
args = parser.parse_args()

manifest_path = GAME/'vortex.deployment.json'
manifest_bytes = manifest_path.read_bytes()
manifest = json.loads(manifest_bytes.decode('utf-8-sig'))
tracked = {entry['relPath'].replace('\\','/'):entry for entry in manifest['files']}
restores = []
quarantine = []
with ZipFile(ORIGINAL) as old, ZipFile(ROOT/'dist/Arrest-and-Jail-0.2.1.zip') as new:
    for name in ('init.lua','modules/core.lua','modules/game.lua'):
        rel = MOD/name
        gamefile, stagefile = GAME/rel, STAGE/rel
        assert tracked[rel.as_posix()]['source'] == STAGE.name
        assert os.path.samefile(gamefile,stagefile), f'Expected Vortex hardlink: {rel}'
        current, original = gamefile.read_bytes(), old.read(rel.as_posix())
        assert original == (ROOT/'backups/20261203-125806/arrest_and_jail'/name).read_bytes()
        assert current in (original,new.read(rel.as_posix())), f'Unexpected edits: {rel}'
        if current != original:
            restores.append((rel, original, tracked[rel.as_posix()]['time']/1000))
    for name in ('modules/layout.lua','modules/prison.lua'):
        rel = MOD/name
        assert rel.as_posix() not in tracked
        if (GAME/rel).exists():
            assert (GAME/rel).read_bytes() == new.read(rel.as_posix()), f'Unexpected edits: {rel}'
            assert not (STAGE/rel).exists(), f'Unexpected Vortex staged file: {rel}'
            quarantine.append(rel)
    archive = Path('archive/pc/mod/arrest_and_jail_cell.archive')
    assert archive.as_posix() not in tracked
    if (GAME/archive).exists():
        assert (GAME/archive).read_bytes() == new.read(archive.as_posix())
        quarantine.append(archive)
    for name in ('prison.json','prison.json.bak'):
        rel = MOD/name
        assert rel.as_posix() not in tracked
        if (GAME/rel).exists():
            assert not (STAGE/rel).exists()
            json.loads((GAME/rel).read_text(encoding='utf-8'))
            quarantine.append(rel)

report = {'restore':[p.as_posix() for p,_,_ in restores],
          'quarantine':[p.as_posix() for p in quarantine],
          'preserve':['Vortex database','vortex.deployment.json','AAJ hardlinks','locations.json',
                      'config.lua','game saves','all other mods'], 'applied':False}
if args.apply:
    processes = subprocess.run(['tasklist','/FO','CSV','/NH'],capture_output=True,text=True,check=True).stdout.lower()
    assert '"cyberpunk2077.exe"' not in processes and '"vortex.exe"' not in processes, 'Close game and Vortex first'
    stamp = datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).strftime('%Y%m%d-%H%M%S')
    backup = ROOT/'backups'/('vortex-recovery-'+stamp)
    backup.mkdir(parents=True,exist_ok=False)
    shutil.copytree(GAME/MOD,backup/'game-mod-before')
    shutil.copytree(STAGE,backup/'vortex-stage-before')
    shutil.copy2(manifest_path,backup/'vortex.deployment.json')
    for rel in quarantine:
        target=backup/'quarantined'/rel
        target.parent.mkdir(parents=True,exist_ok=True)
        # Move only these explicit checked files; no directory moves or recursive deletes.
        (GAME/rel).replace(target)
    for rel, original, recorded_time in restores:
        (GAME/rel).write_bytes(original)
        os.utime(GAME/rel,(recorded_time,recorded_time))
        assert os.path.samefile(GAME/rel,STAGE/rel)
        assert (GAME/rel).read_bytes() == (STAGE/rel).read_bytes() == original
    assert manifest_path.read_bytes() == manifest_bytes
    for name in ('locations.json','config.lua'):
        assert (GAME/MOD/name).read_bytes() == (backup/'game-mod-before'/name).read_bytes()
    report.update(applied=True,backup=str(backup))
    (backup/'recovery-report.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print(json.dumps(report,indent=2))
