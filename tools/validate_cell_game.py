"""Round-trip cooked resources and verify actual buffers and archive contents."""
import hashlib
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / 'build/game'
COOKED = WORK / 'archive'
OUT = WORK / 'roundtrip'
OUT.mkdir(exist_ok=True)
CLI = [str(ROOT / '.tools/dotnet/dotnet.exe'),str(ROOT / '.tools/wolvenkit/WolvenKit.CLI.dll')]


def run(*args):
    p = subprocess.run(CLI + [str(a) for a in args],cwd=ROOT,capture_output=True,text=True,encoding='utf-8',errors='replace')
    assert p.returncode == 0, p.stdout+p.stderr
    return p.stdout


run('convert','serialize',COOKED,'-o',OUT,'--regex','(mesh|ent)$')
summary = {}
materials=json.loads((WORK/'raw/arrest_jail/cell/materials.json').read_text())
for part in ('cell_static','cell_door'):
    count=len(materials[part]['materials'])
    root=json.loads((OUT/(part+'.mesh.json')).read_text(encoding='utf-8-sig'))['Data']['RootChunk']
    header=root['renderResourceBlob']['Data']['header']
    assert len(header['renderChunkInfos']) == count
    assert len(root['materialEntries']) == count
    assert len(root['appearances'][0]['Data']['chunkMaterials']) == count
    assert len(root['preloadLocalMaterialInstances']) == count
    assert not root['parameters'], 'No stale original collision/mesh parameters allowed'
    assert len(root['renderResourceBlob']['Data']['renderBuffer']['Bytes']) > 1000
    entity=json.loads((OUT/(part+'.ent.json')).read_text(encoding='utf-8-sig'))['Data']['RootChunk']
    chunks=entity['compiledData']['Data']['Chunks']
    visual=next(c for c in chunks if c['$type']=='entMeshComponent')
    collision=next(c for c in chunks if c['$type']=='entColliderComponent')
    assert visual['mesh']['DepotPath']['$value']==f'arrest_jail\\cell\\{part}.mesh'
    assert collision['simulationType']=='Kinematic'
    assert len(collision['colliders'])==(12 if part=='cell_static' else 1)
    assert collision['filterData']['Data']['preset']['$value']=='World Static'
    summary[part]={'submeshes':count,'colliders':len(collision['colliders']),'bounds':root['boundingBox']}
vault=json.loads((OUT/'custody_vault.ent.json').read_text(encoding='utf-8-sig'))['Data']['RootChunk']
chunks=vault['compiledData']['Data']['Chunks']
assert len(chunks)==2 and chunks[0]['$type']=='gameObject'
assert chunks[1]['$type']=='gameInventory' and chunks[1]['saveInventory']==1
assert chunks[1]['noInitialization']==1
assert chunks[1]['inventoryTag']=='None', 'Custody must never share the player stash'
assert not vault['includes'] and not vault['appearances']
summary['custody_vault']={'saveInventory':True,'interactive':False,'runtime_persistence_verified':False}
archive=WORK/'packed/archive.archive'
listing=run('archive',archive,'--list')
paths=[p for p in listing.splitlines() if p.startswith('arrest_jail\\')]
assert len(paths)==16 and len(set(paths))==16
extracted=WORK/'unpack_check'
extracted.mkdir(exist_ok=True)
run('unbundle',archive,'-o',extracted)
for name in paths:
    rel=Path(name.replace('\\','/'))
    assert (COOKED/rel).read_bytes()==(extracted/rel).read_bytes(),name
report={'status':'passed','checks':'CR2W round-trip, mesh buffers, materials, entity colliders, archive extraction byte comparison',
        'resources':summary,'archive_file_count':16,'sha256':hashlib.sha256(archive.read_bytes()).hexdigest(),
        'in_game_collision_and_visuals':'not yet tested'}
(WORK/'validation.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print(json.dumps(report,indent=2))
