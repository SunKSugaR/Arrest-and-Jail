"""Author AAJ world nodes from our geometry; called by build_cell_game.py.

Version 68 sector buffers target the installed world format / WolvenKit 10.
No vanilla sectors, collision presets, or navigation resources are overwritten.
"""
import copy
import json
import math
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LAYOUT = ROOT / 'resources/fixed-world/layout.json'


def cname(value):
    return {'$type': 'CName', '$storage': 'string', '$value': value}


def ref(value, kind='ResourcePath'):
    return {'$type': kind, '$storage': 'string' if value else 'uint64', '$value': value or '0'}


def resource(value, flags='Soft'):
    return {'DepotPath': ref(value), 'Flags': flags}


def vector(values):
    return {'$type': 'Vector' + str(len(values)), **dict(zip('XYZW', values))}


def quaternion(yaw=0):
    return {'$type': 'Quaternion', 'i': 0, 'j': 0, 'k': math.sin(math.radians(yaw)/2), 'r': math.cos(math.radians(yaw)/2)}


def world(origin, local):
    c, s = math.cos(math.radians(origin['yaw'])), math.sin(math.radians(origin['yaw']))
    x, y, z = local
    return (origin['x'] + c*x - s*y, origin['y'] + s*x + c*y, origin['z'] + z)


def fixed_position(point):
    return {'$type': 'WorldPosition', **{a: {'$type': 'FixedPoint', 'Bits': round(v*131072)} for a, v in zip('xyz', point)}}


def box(center, extents):
    return {'$type': 'Box', 'Min': vector(tuple(c-e for c,e in zip(center, extents))+(0,)),
            'Max': vector(tuple(c+e for c,e in zip(center, extents))+(0,))}


def setup(index, point, yaw, node_ref='', extent=12):
    path=node_ref or '$/aaj/fixed_prison_v1/node_'+str(index)
    return {'$type':'worldCompiledNodeInstanceSetupInfo', 'nodeIdx':str(index),
        'transform':{'$type':'Transform','position':vector(tuple(point)+(1,)),'orientation':quaternion(yaw)},
        'scale':vector((1,1,1)), 'secondaryRefPointPosition':vector(point),
        'streamingRefPoint':vector(point),'preboostStreamingRefPoint':vector(point),
        'globalNodeId':{'$type':'worldGlobalNodeID','hash':str(fnv1a(path))},
        'proxyMeshId':{'$type':'worldGlobalNodeID','hash':'0'},'patchedNode':ref('','NodeRef'),
        'externalInplaceResourceHash':resource('','Default'), 'secondaryRefPointDistance':2.8924e38,
        'streamingDistance':2.8924e38,'nodeFlags':'FLAG_AllowForceStreamIn, FLAG_Building',
        'streamingPriority':'50','todvisMask':'0','instanceIndex':4294967295,'dataGroup':'Base'}


def fnv1a(value):
    value=value.replace('#','')
    result=0xcbf29ce484222325
    for b in value.encode('ascii'): result=((result ^ b)*0x100000001b3)&0xffffffffffffffff
    return result


def collision_node(proxies, origin, preset, buffer_id):
    actors = []
    for proxy in proxies:
        actors.append({'Position': fixed_position(world(origin, proxy['center_blender_m'])),
            'Orientation': quaternion(origin['yaw']), 'Scale': vector((1,1,1)), 'Uk1': 0, 'Uk2': '0',
            'Shapes': [{'ShapeType': 'Box', 'Size': vector(tuple(v/2 for v in proxy['size_m'])),
                'Position': vector((0,0,0)), 'Rotation': quaternion(), 'Preset': cname(preset),
                'ProxyType': 'CharacterObstacle', 'Materials': [cname('concrete.physmat')],
                'Uk1': 0, 'Uk2': 0, 'Uk3': 0}]})
    # Five categories x six physics shape types. Box is type 1.
    # Match the editor's worldCollisionNode box export; writer recomputes counts.
    categories = [[0]*6 for _ in range(5)]
    categories[1][1] = categories[4][1] = len(actors)
    return {'$type': 'worldCollisionNode', 'debugName': cname('AAJ '+preset),
        'compiledData': {'BufferId': str(buffer_id), 'Flags': 4063232,
            'Type': 'WolvenKit.RED4.Archive.Buffer.CollisionBuffer, WolvenKit.RED4', 'Data': {'Actors': actors}},
        'numActors': len(actors), 'numShapeInfos': len(actors), 'numShapePositions': 0,
        'numShapeRotations': 0, 'numScales': 0, 'numMaterials': 1, 'numPresets': 1,
        'numMaterialIndices': len(actors), 'numShapeIndices': len(actors),
        'extents': vector((12,12,8,0)), 'lod': 1, 'resourceVersion': 2,
        'staticCollisionShapeCategories': {'$type': 'worldStaticCollisionShapeCategories_CollisionNode',
            'arr': {'Elements': [{'Elements': row} for row in categories]}}}


def world_roots(layout):
    nodes, data = [], []
    def add(node, point, yaw=0, node_ref=''):
        index=len(nodes)
        nodes.append({'HandleId': str(1000+index), 'Data': node})
        data.append(setup(index,point,yaw,node_ref))
    for facility in layout['facilities']:
        origin=facility['origin']; point=tuple(origin[a] for a in 'xyz')
        manifest=json.loads((ROOT/facility['manifest']).read_text())
        proxies=[p for p in manifest['collision_proxies'] if p['moving_with'] is None and p['name']!='COL_Bed']
        add({'$type':'worldStaticMeshNode', 'debugName':cname('AAJ '+facility['key']+' shell'),
            'mesh':resource('arrest_jail\\cell\\'+facility['mesh']+'.mesh'), 'meshAppearance':cname('default'),
            'castShadows':'Always', 'castLocalShadows':'Always', 'forceAutoHideDistance':250,
            'isVisibleInGame':1, 'renderSceneLayerMask':'Default'}, point,origin['yaw'])
        # Shape actor positions are already world-space. The node's own origin
        # affects streaming only, so never apply the room transform twice.
        for preset in ('Simple Environment Collision','Complex Environment Collision'):
            add(collision_node(proxies,origin,preset,100+len(nodes)),point)
        add({'$type':'worldEntityNode','debugName':cname('AAJ '+facility['key']+' anchor'),
            'entityTemplate':resource('arrest_jail\\cell\\world_anchor.ent'), 'appearanceName':cname('default'),
            'ioPriority':'Immediate', 'isVisibleInGame':1}, point,origin['yaw'],facility['nodeRef'])
    # Keep the existing node IDs stable. The simple preset exposes blocker
    # queries but its simulation mask omits AI. Add reciprocal NPC contacts
    # only on the five walls, leaving the native door responsible for its gap.
    for facility in layout['facilities']:
        origin = facility['origin']
        proxies = json.loads((ROOT/facility['manifest']).read_text())['collision_proxies']
        walls = [p for p in proxies if p['name'].startswith('COL_Wall_') and p['size_m'][2] > 3]
        add(collision_node(walls, origin, 'World Static', 100+len(nodes)), tuple(origin[a] for a in 'xyz'))
    sector={'$type':'worldStreamingSector','category':'AlwaysLoaded','cookingPlatform':'PLATFORM_PC',
        'level':1,'version':68, 'externInplaceResource':resource(''), 'localInplaceResource':[],
        'nodeData':{'BufferId':'0','Flags':0,'Type':'WolvenKit.RED4.Archive.Buffer.worldNodeDataBuffer, WolvenKit.RED4', 'Data':data},
        'nodes':nodes, 'nodeRefs':[ref(f['nodeRef'],'NodeRef') for f in layout['facilities']],
        'persistentNodeIndex':0,'persistentNodes':[], 'variantIndices':[0], 'variantNodes':[]}
    # Register both rooms globally. AlwaysLoaded does NOT keep their physics
    # regions queryable across the city: admission checks walls after reaching
    # the exterior approach, before entering either room or charging the player.
    index={'$type':'worldStreamingBlockIndex','oup':'Base','rldGridCell':0}
    block={'$type':'worldStreamingBlock','cookingPlatform':'PLATFORM_PC','index':index,
        'descriptors':[{'$type':'worldStreamingSectorDescriptor','blockIndex':copy.deepcopy(index),
            'category':'AlwaysLoaded','data':resource('arrest_jail\\cell\\prison_world.streamingsector'),
            'level':1,'numNodeRanges':1,'questPrefabNodeRef':ref('','NodeRef'),
            'streamingBox':box((0,0,0),(10000,10000,10000)), 'variants':[]}]}
    return sector,block


def build(write_resource, template, light):
    layout=json.loads(LAYOUT.read_text())
    marker=copy.deepcopy(template)
    for key in ('includes','appearances','resolvedDependencies','inplaceResources','backendDataOverrides','bindingOverrides','componentResolveSettings'):
        marker[key]=[]
    marker['localData']=marker['includeInstanceBuffer']=None
    entity={'$type':'entEntity','renderSceneLayerMask':'Default'}
    marker['entity']={'HandleId':'10000','Data':entity}
    marker['components']=[copy.deepcopy(light)]
    marker['compiledData']={'BufferId':'0','Flags':7471104,
        'Type':'WolvenKit.RED4.Archive.Buffer.RedPackage, WolvenKit.RED4',
        'Data':{'Version':4,'Sections':7,'CruidIndex':0,'CruidDict':{'0':'0','1':light['id']},'Chunks':[copy.deepcopy(entity),copy.deepcopy(light)]}}
    write_resource('world_anchor.ent',marker)
    sector,block=world_roots(layout)
    for name,root in [('prison_world.streamingsector',sector),('prison_world.streamingblock',block)]:
        source=ROOT/'build/game/json'/(name+'.json')
        source.write_text(json.dumps({'Header':{'WolvenKitVersion':'10.0.0','WKitJsonVersion':'0.0.9',
            'GameVersion':2500,'DataType':'CR2W','ArchiveFileName':name},'Data':{'Version':195,
            'BuildVersion':0,'RootChunk':root,'EmbeddedFiles':[]}},indent=2),encoding='utf-8')
        result=subprocess.run([str(ROOT/'.tools/dotnet/dotnet.exe'),str(ROOT/'.tools/wolvenkit10/WolvenKit.CLI.dll'),
            'convert','deserialize',str(source),'-o',str(ROOT/'build/game/archive/arrest_jail/cell')],
            capture_output=True,text=True,encoding='utf-8',errors='replace')
        (ROOT/'build/game/logs'/(name+'.log')).write_text(result.stdout+result.stderr,encoding='utf-8')
        assert result.returncode==0 and 'Error' not in result.stdout,result.stdout+result.stderr
        print('WORLD_RESOURCE',name,flush=True)


if __name__=='__main__':
    # Rebuild only the world addition after a layout change. Existing cell
    # geometry is still independently checked by validate_cell_game.py.
    work=ROOT/'build/game'
    cli=[str(ROOT/'.tools/dotnet/dotnet.exe'),str(ROOT/'.tools/wolvenkit/WolvenKit.CLI.dll')]
    def run(*args):
        p=subprocess.run(cli+[str(a) for a in args],capture_output=True,text=True,encoding='utf-8',errors='replace')
        assert p.returncode==0 and 'Error' not in p.stdout,p.stdout+p.stderr
    def write(name,root):
        source=work/'json'/(name+'.json')
        source.write_text(json.dumps({'Header':{'WolvenKitVersion':'9.1.1','WKitJsonVersion':'0.0.9',
            'GameVersion':2310,'DataType':'CR2W','ArchiveFileName':name},'Data':{'Version':195,
            'BuildVersion':0,'RootChunk':root,'EmbeddedFiles':[]}},indent=2),encoding='utf-8')
        run('convert','deserialize',source,'-o',work/'archive/arrest_jail/cell')
    template=json.loads((ROOT/'.reference/wkit/templates/int_containers_002__toolbox_c.ent.json').read_text())['Data']['RootChunk']
    cell=json.loads((work/'json/cell_static.ent.json').read_text())['Data']['RootChunk']
    light=next(c for c in cell['compiledData']['Data']['Chunks'] if c['$type']=='entLightComponent')
    build(write,template,light)
    run('pack',work/'archive','-o',work/'packed')
    print('WORLD_REBUILT_AND_PACKED')
