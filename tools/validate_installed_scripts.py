"""Compile AAJ with installed scripts in an isolated workspace, never deploy."""
import hashlib
import json
import shutil
import subprocess
import argparse
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GAME = Path('D:/SteamLibrary/steamapps/common/Cyberpunk 2077')
WORK = ROOT/'build/installed-compat'
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--game', type=Path, default=GAME)
parser.add_argument('--all',action='store_true',help='Also attempt unrelated installed scripts; may require the in-game SCC compiler.')
args=parser.parse_args()
GAME=args.game
# A new staging directory per run avoids accidentally retaining retired scripts.
import tempfile
WORK.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(prefix='sources-', dir=WORK) as temporary:
    stage=Path(temporary)
    inventory={}
    staging_adjustments=[]
    for base in (GAME/'r6/scripts', GAME/'red4ext/plugins'):
        for source in base.rglob('*.reds'):
            relative=source.relative_to(GAME)
            if base==GAME/'r6/scripts' and relative.parts[2].lower()=='arrestandjail':
                continue
            if not args.all:
                if base==GAME/'r6/scripts' and relative.parts[2] not in ('MaxTacRAM','VehicleTurretCore','EquipmentEx','immersive_third_person','RedFileSystem','RedData','RedHttpClient'):
                    continue
                if base==GAME/'red4ext/plugins' and relative.parts[2] not in ('Codeware','mod_settings','TweakXL','ArchiveXL'):
                    continue
            target=stage/relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source,target)
            inventory[relative.as_posix()]=hashlib.sha256(source.read_bytes()).hexdigest()
            # SCC accepts this temporary array as a script_ref; CLI 0.5.31
            # requires a named local. Normalize only the disposable copy.
            # Never edit the installed third-party mod or hide this limitation.
            if relative.as_posix()=='r6/scripts/EquipmentEx/EquipmentEx.reds':
                old='this.m_filtersRadioGroup.SetData(this.m_filterManager.GetIntFiltersList());'
                original=target.read_text(encoding='utf-8')
                if old in original:
                    target.write_text(original.replace(old,
                        'let aajCompatFilters = this.m_filterManager.GetIntFiltersList();\nthis.m_filtersRadioGroup.SetData(aajCompatFilters);'),encoding='utf-8')
                    staging_adjustments.append({'file':relative.as_posix(), 'reason':'CLI requires local for temporary script_ref argument',
                        'staged_sha256':hashlib.sha256(target.read_bytes()).hexdigest()})
    current=ROOT/'r6/scripts/ArrestAndJail'
    shutil.copytree(current,stage/'r6/scripts/ArrestAndJail')
    output=WORK/'validation.redscripts'
    output.unlink(missing_ok=True)
    baseline=ROOT/'build/native-devices/vanilla-uncompressed.redscripts'
    result=subprocess.run([str(ROOT/'.tools/redscript-cli-0.5.31.exe'),'compile','-s',str(stage),
        '-b',str(baseline),'-o',str(output)],capture_output=True,text=True,encoding='utf-8',errors='replace')
    log=result.stdout+result.stderr
    (WORK/'compile.log').write_text(log,encoding='utf-8')
    passed=result.returncode==0 and output.is_file() and output.stat().st_size>0
    (WORK/'validation.json').write_text(json.dumps({'status':'passed' if passed else 'failed',
        'installed_sources':inventory,'aaj_sources':{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in current.glob('*.reds')},
        'scope':'all installed' if args.all else 'Codeware, TweakXL, ArchiveXL, Mod Settings, RedFileSystem, RedData, RedHttpClient, MaxTacRAM, VehicleTurretCore, EquipmentEx and immersive_third_person',
        'compiler':'0.5.31','staging_adjustments':staging_adjustments,'runtime_verified':False},indent=2),encoding='utf-8')
    print(f'Installed scripts: {len(inventory)}, compile: {"passed" if passed else "failed"}; {WORK / "compile.log"}')
    if not passed:
        print('\n'.join(line for line in log.splitlines() if 'ERROR' in line)[:6000])
        raise SystemExit(1)
