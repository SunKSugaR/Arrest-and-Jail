"""Check cooked world buffers, real collision filters, and runtime/source contracts."""
import hashlib
import json
import math
from pathlib import Path
import re
import subprocess

from build_prison_world import fnv1a, world

ROOT=Path(__file__).resolve().parents[1]
WORK=ROOT/'build/game'
OUT=WORK/'world-roundtrip'
OUT.mkdir(exist_ok=True)
CLI=[str(ROOT/'.tools/dotnet/dotnet.exe'),str(ROOT/'.tools/wolvenkit10/WolvenKit.CLI.dll')]


def digest(path): return hashlib.sha256(path.read_bytes()).hexdigest()


def run(*args):
    result=subprocess.run(CLI+[str(a) for a in args],capture_output=True,text=True,encoding='utf-8',errors='replace')
    assert result.returncode==0 and 'Error' not in result.stdout,result.stdout+result.stderr


def root(name): return json.loads((OUT/(name+'.json')).read_text(encoding='utf-8-sig'))['Data']['RootChunk']


run('convert','serialize',WORK/'archive/arrest_jail/cell','-o',OUT,'--regex',r'(prison_world\.streaming(sector|block)|world_anchor\.ent)$')
sector=root('prison_world.streamingsector');block=root('prison_world.streamingblock');anchor=root('world_anchor.ent')
layout=json.loads((ROOT/'resources/fixed-world/layout.json').read_text())
assert sector['version']==68 and sector['category']==block['descriptors'][0]['category']=='AlwaysLoaded'
assert block['descriptors'][0]['data']['DepotPath']['$value']=='arrest_jail\\cell\\prison_world.streamingsector'
assert block['descriptors'][0]['numNodeRanges']==1 and not block['descriptors'][0]['variants']
assert sector['variantIndices']==[0] and not sector['variantNodes'] and sector['persistentNodeIndex']==0
nodes=[n['Data'] for n in sector['nodes']];setups=sector['nodeData']['Data']
assert len(nodes)==len(setups)==10
assert len(sector['persistentNodes'])==10
assert [int(s['nodeIdx']) for s in setups]==list(range(10))
assert len({s['globalNodeId']['hash'] for s in setups})==10
assert [n['$type'] for n in nodes]==['worldStaticMeshNode','worldCollisionNode','worldCollisionNode','worldEntityNode']*2+['worldCollisionNode']*2
# The streamed anchor owns only its ceiling light. All solid geometry belongs
# to world collision nodes, so neither CET nor the marker duplicates the wall.
chunks=anchor['compiledData']['Data']['Chunks']
assert [c['$type'] for c in chunks]==['entEntity','entLightComponent']

bridge=(ROOT/'r6/scripts/ArrestAndJail/PrisonWorld.reds').read_text()
lua=(ROOT/'bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail/modules/world_layout.lua').read_text()
native=(ROOT/'r6/scripts/ArrestAndJail/FacilityRuntime.reds').read_text()
origin_method=native.split('func Origin(',1)[1].split('\n  }',1)[0]
native_origins=re.findall(r'AAJCellLayout.Point\(([-.\d, ]+)\)',origin_method)
assert len(native_origins)==2
filters=json.loads((ROOT/'resources/fixed-world/collision-channels.json').read_text())['presets']
assert 'NPCBlocker' not in filters['World Static']['QueryDetect']
assert {'NPCBlocker','PlayerBlocker'}<=set(filters['Simple Environment Collision']['QueryDetect'])
assert {'Visibility','Shooting'}<=set(filters['Complex Environment Collision']['QueryDetect'])
assert filters['NPC Collision']['CollisionType']==['AI']
assert not filters['Complex Environment Collision']['CollisionMask']
counts={}
for index,facility in enumerate(layout['facilities']):
    origin=facility['origin'];offset=index*4
    # Compare against runtime coordinates, rather than assuming the generator
    # and adapter interpret a frame/rotation in the same way.
    match=re.search(r'\['+str(facility['id'])+r'\]=\{x=([^,]+),y=([^,]+),z=([^,]+),yaw=([^}]+)\}',lua)
    assert match and [float(v) for v in match.groups()]==[origin[a] for a in ('x','y','z','yaw')]
    assert [float(v) for v in native_origins[2-facility['id']].split(',')]==[origin[a] for a in ('x','y','z','yaw')]
    assert str(fnv1a(facility['nodeRef']))+'ul' in bridge
    assert setups[offset+3]['globalNodeId']['hash']==str(fnv1a(facility['nodeRef']))
    assert nodes[offset]['mesh']['DepotPath']['$value']=='arrest_jail\\cell\\'+facility['mesh']+'.mesh'
    for s in setups[offset:offset+4]:
        for a in 'XYZ': assert math.isclose(s['transform']['position'][a],origin[a.lower()],abs_tol=.0001)
        assert s['streamingDistance']>1e30 and s['secondaryRefPointDistance']>1e30
    for s in (setups[offset],setups[offset+3]):
        q=s['transform']['orientation']
        assert math.isclose(math.degrees(2*math.atan2(q['k'],q['r'])),origin['yaw'],abs_tol=.0001)
    manifest=json.loads((ROOT/facility['manifest']).read_text())
    proxies=[p for p in manifest['collision_proxies'] if p['moving_with'] is None and p['name']!='COL_Bed']
    assert len(proxies)==(13 if facility['id']==1 else 9)
    walls=[p for p in proxies if p['name'].startswith('COL_Wall_') and p['size_m'][2]>3]
    assert len(walls)==5 and 'AI' in filters['World Static']['CollisionMask']
    assert 'Static' in filters['NPC Collision']['CollisionMask'] and 'Static' in filters['World Static']['CollisionType']
    for idx,preset,shapes in ((offset+1,'Simple Environment Collision',proxies),
            (offset+2,'Complex Environment Collision',proxies),(8+index,'World Static',walls)):
        node=nodes[idx];actors=node['compiledData']['Data']['Actors']
        assert len(actors)==node['numActors']==node['numShapeInfos']==len(shapes)
        for actor,proxy in zip(actors,shapes):
            position=world(origin,proxy['center_blender_m'])
            for a,expected in zip('xyz',position): assert abs(actor['Position'][a]['Bits']/131072-expected)<.00002
            q=actor['Orientation']
            assert math.isclose(math.degrees(2*math.atan2(q['k'],q['r'])),origin['yaw'],abs_tol=.0001)
            assert len(actor['Shapes'])==1
            shape=actor['Shapes'][0]
            # CNames in collision buffers may round-trip as hashes.
            assert shape['Preset']['$value'] in (preset,str(fnv1a(preset)))
            assert shape['ShapeType']=='Box' and shape['ProxyType']=='CharacterObstacle'
            for a,expected in zip('XYZ',proxy['size_m']):assert math.isclose(shape['Size'][a],expected/2,abs_tol=.00001)
        counts[facility['key']+'_'+preset]=len(actors)

# ArchiveXL indexes INSTANCE setups, not entries in the nodes definition array.
# Check exact original type and location for each narrowly scoped parking edit.
parking=json.loads((ROOT/'resources/fixed-world/site-parking.json').read_text())
xl=(ROOT/'archive/pc/mod/arrest_and_jail_native_lab.archive.xl').read_text()
assert xl.count('arrest_jail\\cell\\prison_world.streamingblock')==1
assert len(parking['evidence'])==7
for patch in parking['sectors']:
    assert patch['path'] in xl and 'expectedNodes: '+str(patch['expectedNodes']) in xl
    source=ROOT/'.reference/fixed-world/site-json'/(patch['path'].split('\\')[-1]+'.json')
    original=json.loads(source.read_text())['Data']['RootChunk']
    assert len(original['nodeData']['Data'])==patch['expectedNodes']
    for deletion in patch['nodeDeletions']:
        assert deletion['type']=='worldCrowdParkingSpaceNode'
        setup=original['nodeData']['Data'][deletion['index']]
        assert original['nodes'][int(setup['nodeIdx'])]['Data']['$type']==deletion['type']
        assert 'index: '+str(deletion['index'])+'\n' in xl

# Verify packed bytes, rather than validating an unbundled source alone.
unpack=WORK/'world-unpack-check';unpack.mkdir(exist_ok=True)
run('unbundle',WORK/'packed/archive.archive','-o',unpack,'--regex',r'(prison_world\.streaming(sector|block)|world_anchor\.ent)$')
for name in ('prison_world.streamingsector','prison_world.streamingblock','world_anchor.ent'):
    assert (unpack/'arrest_jail/cell'/name).read_bytes()==(WORK/'archive/arrest_jail/cell'/name).read_bytes()
sources=['tools/build_prison_world.py','tools/validate_prison_world.py','resources/fixed-world/layout.json',
    'resources/fixed-world/site-parking.json','resources/fixed-world/collision-channels.json',
    'bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail/modules/world_layout.lua',
    'r6/scripts/ArrestAndJail/PrisonWorld.reds','r6/scripts/ArrestAndJail/FacilityRuntime.reds',
    'archive/pc/mod/arrest_and_jail_native_lab.archive.xl']
report={'status':'passed','sector_version':68,'nodes':len(nodes),'collision_shapes':counts,
    'parking_nodes_retired':7,'archive_sha256':digest(WORK/'packed/archive.archive'),
    'sources':{p:digest(ROOT/p) for p in sources},'in_game_collision_and_streaming':'not yet verified'}
(WORK/'world-validation.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
print('Fixed world: cooked nodes/transforms, collision channels, runtime IDs, scoped parking edits and archive bytes verified')
