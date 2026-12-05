"""Round-trip cooked resources and verify actual buffers and archive contents."""
import hashlib
import json
import math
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
manifest=json.loads((ROOT/'assets/prison_cell/manifest.json').read_text())
severe_manifest=json.loads((ROOT/'assets/severe_cell/manifest.json').read_text())
for part in ('cell_static','cell_door','severe_static'):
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
    handles={}
    def collect_handles(value):
        if isinstance(value,dict):
            if 'HandleId' in value and 'Data' in value:
                handles[value['HandleId']]=value['Data']
            for child in value.values(): collect_handles(child)
        elif isinstance(value,list):
            for child in value: collect_handles(child)
    collect_handles(entity)
    def dereference(value):
        return handles[value['HandleRefId']] if 'HandleRefId' in value else value.get('Data',value)
    chunks=entity['compiledData']['Data']['Chunks']
    visual=next(c for c in chunks if c['$type']=='entMeshComponent')
    collision=next(c for c in chunks if c['$type']=='entColliderComponent')
    assert visual['mesh']['DepotPath']['$value']==f'arrest_jail\\cell\\{part}.mesh'
    assert collision['simulationType']=='Kinematic'
    expected={p['name']:p for p in (severe_manifest if part=='severe_static' else manifest)['collision_proxies']
              if (part=='cell_door') == (p['moving_with'] is not None)
              and not (part=='cell_static' and p['name']=='COL_Bed')}
    assert len(collision['colliders'])==len(expected)==({'cell_static':13,'cell_door':1,'severe_static':9}[part])
    assert collision['filterData']['Data']['preset']['$value']=='World Static'
    # Validate actual cooked shapes, including the previously missing shelf,
    # in both entity representations. A correct count alone can hide duplicates.
    editable=next(dereference(c) for c in entity['components'] if dereference(c)['$type']=='entColliderComponent')
    for component in (collision,editable):
        assert component['simulationType']=='Kinematic' and component['isEnabled']==1
        assert dereference(component['filterData'])['preset']['$value']=='World Static'
        shapes={dereference(c)['tag']['$value']:dereference(c) for c in component['colliders']}
        assert shapes.keys()==expected.keys()
        assert len(component['colliders'])==len(shapes)
        for name,proxy in expected.items():
            shape=shapes[name]
            assert shape['$type']=='physicsColliderBox' and shape['isQueryShapeOnly']==0
            for i,axis in enumerate('XYZ'):
                center=proxy['center_blender_m'][i] - ((-.68,-2.67,0)[i] if part=='cell_door' else 0)
                assert math.isclose(shape['halfExtents'][axis],proxy['size_m'][i]*.5,abs_tol=1e-6),name
                assert math.isclose(shape['localToBody']['position'][axis],center,abs_tol=1e-6),name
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
assert len(paths)==21 and len(set(paths))==21
extracted=WORK/'unpack_check'
extracted.mkdir(exist_ok=True)
run('unbundle',archive,'-o',extracted)
for name in paths:
    rel=Path(name.replace('\\','/'))
    assert (COOKED/rel).read_bytes()==(extracted/rel).read_bytes(),name
report={'status':'passed','checks':'CR2W round-trip, mesh buffers, materials, entity colliders, archive extraction byte comparison',
        'sources':{p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest() for p in
            ('assets/prison_cell/manifest.json','assets/severe_cell/manifest.json','resources/fixed-world/layout.json','tools/build_prison_world.py','tools/build_severe_cell.py','tools/build_cell_game.py','tools/export_cell_game.py')},
        'resources':summary,'archive_file_count':21,'sha256':hashlib.sha256(archive.read_bytes()).hexdigest(),
        'in_game_collision_and_visuals':'not yet tested'}
(WORK/'validation.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print(json.dumps(report,indent=2))
