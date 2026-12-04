"""Build an optional, local Vortex test patch. Never write game or staging files.

Hypothesis: the socks follow the weapon rendering plane when the player draws.
This changes only renderingPlaneAnimationParam on the female socks component.
It does not prove the hypothesis; in-game A/B testing is still needed.
"""
import copy
import hashlib
import json
import shutil
import subprocess
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT/'build/turn-cuff-fpp-test'
DEPOT = Path('busyvampire/turn_cuff_socks/socks_core/xl/bv_socks_sub.ent')
ORIGINAL = ROOT/'.reference/turn-cuff'/DEPOT
CLI = [str(ROOT/'.tools/dotnet/dotnet.exe'),str(ROOT/'.tools/wolvenkit/WolvenKit.CLI.dll')]
for name in ('json','archive','packed','verify','extract'):
    (WORK/name).mkdir(parents=True,exist_ok=True)


def run(name, *args):
    p = subprocess.run(CLI+[str(a) for a in args],cwd=ROOT,capture_output=True,
                       text=True,encoding='utf-8',errors='replace')
    (WORK/(name+'.log')).write_text(p.stdout+p.stderr,encoding='utf-8')
    assert p.returncode == 0, p.stdout+p.stderr


assert ORIGINAL.is_file(), 'Extract the female socks sub-entity from the installed original mod first'
run('baseline','convert','serialize',ORIGINAL,'-o',WORK/'json')
baseline_path=WORK/'json/bv_socks_sub.ent.json'
baseline=json.loads(baseline_path.read_text(encoding='utf-8-sig'))
patched=copy.deepcopy(baseline)
changed=[]


def patch(value, path='Data'):
    if isinstance(value,dict):
        if value.get('$type')=='entGarmentSkinnedMeshComponent':
            assert value['name']['$value']=='turn_cuff_socks'
            assert value['renderingPlaneAnimationParam']['$value']=='renderPlane'
            assert value['visibilityAnimationParam']['$value']=='None'
            value['renderingPlaneAnimationParam']['$value']='None'
            changed.append(path+'.renderingPlaneAnimationParam.$value')
        for key, child in value.items():patch(child,path+'.'+key)
    elif isinstance(value,list):
        for idx, child in enumerate(value):patch(child,path+f'[{idx}]')


patch(patched['Data'])
assert len(changed)==2, changed  # compiled runtime buffer + editable template copy
patch_path=WORK/'json/patched/bv_socks_sub.ent.json'
patch_path.parent.mkdir(exist_ok=True)
patch_path.write_text(json.dumps(patched,indent=2),encoding='utf-8')
targetdir=WORK/'archive'/DEPOT.parent
targetdir.mkdir(parents=True,exist_ok=True)
run('deserialize','convert','deserialize',patch_path,'-o',targetdir)
binary=WORK/'archive'/DEPOT
assert binary.read_bytes().startswith(b'CR2W')
run('roundtrip','convert','serialize',binary,'-o',WORK/'verify')
readback=json.loads((WORK/'verify/bv_socks_sub.ent.json').read_text(encoding='utf-8-sig'))


def diffs(a,b,path='Data'):
    if type(a) is not type(b):return [(path,a,b)]
    if isinstance(a,dict):
        out=[]
        for key in sorted(a.keys()|b.keys()):
            if key not in a or key not in b:out.append((path+'.'+key,a.get(key),b.get(key)))
            else:out+=diffs(a[key],b[key],path+'.'+key)
        return out
    if isinstance(a,list):
        if len(a)!=len(b):return [(path,a,b)]
        return [d for idx,(x,y) in enumerate(zip(a,b)) for d in diffs(x,y,path+f'[{idx}]')]
    return [] if a==b else [(path,a,b)]


actual=diffs(baseline['Data'],readback['Data'])
assert len(actual)==2 and all(x[0] in changed and x[1:] == ('renderPlane','None') for x in actual),actual
run('pack','pack',WORK/'archive','-o',WORK/'packed')
archive=WORK/'packed/archive.archive'
listing=WORK/'listing.txt'
run('listing','archive',archive,'--list')
listed=(WORK/'listing.log').read_text().strip().splitlines()
assert listed==[str(DEPOT).replace('/','\\')],listed
run('extract','unbundle',archive,'-o',WORK/'extract')
assert (WORK/'extract'/DEPOT).read_bytes()==binary.read_bytes()
target=ROOT/'dist/Turn-Cuff-Socks-FPP-Experiment-0.1-Vortex.zip'
with ZipFile(target,'w',compression=ZIP_DEFLATED) as out:
    out.write(archive,'archive/pc/mod/000_aaj_turn_cuff_socks_fpp_test.archive')
with ZipFile(target) as out:assert out.testzip() is None and len(out.namelist())==1
report={'status':'built and validated; in-game effect untested','source':str(ORIGINAL),
        'original_entity_sha256':hashlib.sha256(ORIGINAL.read_bytes()).hexdigest(),
        'changes':actual,'resource_count':1,'package':str(target),
        'game_or_vortex_files_modified':False}
(WORK/'validation.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print(json.dumps(report,indent=2))
