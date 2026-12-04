"""Deploy only this mod's files, preserving local settings and a complete rollback copy."""
import argparse
import datetime
import json
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument('--game', type=Path, required=True)
args = parser.parse_args()
game = args.game.resolve()
assert (game/'bin/x64/Cyberpunk2077.exe').is_file(), 'Not a Cyberpunk game directory'
if (game/'vortex.deployment.json').exists():
    raise SystemExit('Vortex-managed installation: direct deployment is disabled. Build with tools/package_vortex.py and install through Vortex.')
running = subprocess.run(['tasklist','/FI','IMAGENAME eq Cyberpunk2077.exe','/FO','CSV'],capture_output=True,text=True).stdout
assert '"Cyberpunk2077.exe"' not in running, 'Exit the game before installing resources'
from zipfile import ZipFile
package = ROOT/'dist/Arrest-and-Jail-0.2.1.zip'
stamp = datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).strftime('%Y%m%d-%H%M%S')
backup = ROOT/'backups'/stamp
backup.mkdir(parents=True,exist_ok=False)
modrel = Path('bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail')
if (game/modrel).exists():
    shutil.copytree(game/modrel,backup/'arrest_and_jail')
archive = Path('archive/pc/mod/arrest_and_jail_cell.archive')
if (game/archive).exists():
    shutil.copy2(game/archive,backup/'arrest_and_jail_cell.archive')
installed=[]
with ZipFile(package) as z:
    for name in z.namelist():
        rel=Path(name)
        if not (name.startswith(modrel.as_posix()+'/') or name==archive.as_posix()):continue
        target=(game/rel).resolve()
        assert target.is_relative_to(game)
        if rel.name=='config.lua' and target.exists():continue
        target.parent.mkdir(parents=True,exist_ok=True)
        target.write_bytes(z.read(name))
        installed.append(name)
report={'game':str(game),'package':str(package),'backup':str(backup),'installed':installed,
        'preserved':['config.lua','locations.json','prison.json','CET key bindings']}
(backup/'deployment.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print(json.dumps(report,indent=2))
