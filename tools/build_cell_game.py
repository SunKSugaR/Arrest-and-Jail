"""Build real CR2W resources and an archive with WolvenKit. Requires local game templates.

All final geometry/materials are original. Vanilla files are used only as binary format
templates; old render/collision data is removed/replaced before packaging.
"""
import copy
import json
import math
import shutil
import struct
import subprocess
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / 'build/game'
RAW = WORK / 'raw/arrest_jail/cell'
ARCHIVE = WORK / 'archive'
COOKED = ARCHIVE / 'arrest_jail/cell'
JSON = WORK / 'json'
REFERENCE = ROOT / '.reference/wkit/templates'
for p in (COOKED, JSON, WORK / 'packed', WORK / 'logs'):
    p.mkdir(parents=True, exist_ok=True)
CLI = [str(ROOT / '.tools/dotnet/dotnet.exe'), str(ROOT / '.tools/wolvenkit/WolvenKit.CLI.dll')]


def wkit(name, *args):
    process = subprocess.run(CLI + [str(a) for a in args], cwd=ROOT, capture_output=True, text=True, encoding='utf-8', errors='replace')
    (WORK / 'logs' / (name + '.log')).write_text(process.stdout + process.stderr, encoding='utf-8')
    print(name, process.returncode, flush=True)
    assert process.returncode == 0 and 'Error' not in process.stdout, process.stdout + process.stderr


def cname(value):
    return {'$type': 'CName', '$storage': 'string', '$value': value}


def resource(path, flags='Default'):
    return {'DepotPath': {'$type': 'ResourcePath', '$storage': 'string', '$value': path}, 'Flags': flags}


def vector(values, kind='Vector4'):
    return {'$type': kind, **dict(zip(('X','Y','Z','W') if kind == 'Vector4' else ('X','Y','Z'), values))}


def orientation():
    return {'$type': 'Quaternion', 'i': 0, 'j': 0, 'k': 0, 'r': 1}


def transform(point=(0,0,0)):
    return {'$type': 'WorldTransform', 'Orientation': orientation(),
        'Position': {'$type': 'WorldPosition', **{k: {'$type': 'FixedPoint', 'Bits': round(v*131072)} for k,v in zip('xyz',point)}}}


def header(filename):
    return {'WolvenKitVersion': '9.1.1', 'WKitJsonVersion': '0.0.9', 'GameVersion': 2310,
            'DataType': 'CR2W', 'ArchiveFileName': filename}


def write_resource(filename, root, build=0):
    path = JSON / (filename + '.json')
    path.write_text(json.dumps({'Header': header(filename), 'Data': {'Version': 195,
        'BuildVersion': build, 'RootChunk': root, 'EmbeddedFiles': []}}, indent=2), encoding='utf-8')
    wkit('deserialize_' + filename, 'convert', 'deserialize', path, '-o', COOKED)
    assert (COOKED / filename).is_file(), filename


def solid_png(path, linear):
    def srgb(v):
        return round(255 * (12.92*v if v <= .0031308 else 1.055*v**(1/2.4)-.055))
    rgb = bytes([max(0,min(255,srgb(v))) for v in linear[:3]])
    def chunk(kind, data):
        return struct.pack('>I',len(data)) + kind + data + struct.pack('>I',zlib.crc32(kind+data)&0xffffffff)
    path.write_bytes(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR',struct.pack('>2I5B',16,16,8,2,0,0,0)) +
                     chunk(b'IDAT',zlib.compress((b'\0'+rgb*16)*16)) + chunk(b'IEND',b''))


materials = json.loads((RAW / 'materials.json').read_text())
all_mats = {m['name']: m for part in materials.values() for m in part['materials']}
for name, mat in all_mats.items():
    path = RAW / (name.lower() + '.png')
    if mat['texture']:
        shutil.copy2(ROOT / 'assets/prison_cell/textures' / mat['texture'], path)
    else:
        solid_png(path, mat['color_linear'])
    wkit('texture_' + name, 'import', path, '-o', COOKED)

mesh_template = json.loads((REFERENCE / 'concrete_debris_piece_h.mesh.json').read_text())
for part, data in materials.items():
    root = copy.deepcopy(mesh_template['Data']['RootChunk'])
    root['parameters'] = []
    root['lodLevelInfo'] = [0]
    root['preloadExternalMaterials'] = root['externalMaterials'] = []
    root['localMaterialBuffer'] = {'$type': 'meshMeshMaterialBuffer', 'materials': [], 'rawData': None, 'rawDataHeaders': []}
    root['localMaterialInstances'] = []
    root['materialEntries'] = []
    root['preloadLocalMaterialInstances'] = []
    root['renderResourceBlob']['HandleId'] = '9000'
    slots = []
    for idx, mat in enumerate(data['materials']):
        name = mat['name']
        slots.append(cname(name))
        root['materialEntries'].append({'$type': 'CMeshMaterialEntry', 'index': idx, 'isLocalInstance': 1, 'name': cname(name)})
        values = [
            {'$type': 'rRef:CBitmapTexture', 'BaseColor': resource('arrest_jail\\cell\\'+name.lower()+'.xbm')},
            {'$type': 'Vector4', 'BaseColorScale': vector((1,1,1,1))},
            {'$type': 'Float', 'MetalnessScale': 0}, {'$type': 'Float', 'MetalnessBias': mat['metalness']},
            {'$type': 'Float', 'RoughnessScale': 0}, {'$type': 'Float', 'RoughnessBias': mat['roughness']},
            {'$type': 'Float', 'NormalStrength': 0},
        ]
        if mat['emission']:
            rgb = mat['color_linear']
            values += [{'$type': 'rRef:CBitmapTexture', 'Emissive': resource('engine\\textures\\editor\\white.xbm')},
                       {'$type': 'Color', 'EmissiveColor': {'$type': 'Color','Red':round(rgb[0]*255),'Green':round(rgb[1]*255),'Blue':round(rgb[2]*255),'Alpha':255}},
                       {'$type': 'Float', 'EmissiveEV': 2}]
        root['preloadLocalMaterialInstances'].append({'HandleId':str(100+idx),'Data':{'$type':'CMaterialInstance',
            'baseMaterial':resource('engine\\materials\\metal_base.remt'), 'resourceVersion':4,
            'enableMask':0,'cookingPlatform':'PLATFORM_PC','values':values}})
    root['appearances'] = [{'HandleId':'50','Data':{'$type':'meshMeshAppearance','name':cname('default'),'chunkMaterials':slots,'tags':[]}}]
    write_resource(part + '.mesh', root, 16408)
    wkit('import_' + part, 'import', RAW / (part+'.glb'), '-o', COOKED, '--keep')

manifest = json.loads((ROOT / 'assets/prison_cell/manifest.json').read_text())
severe_manifest = json.loads((ROOT / 'assets/severe_cell/manifest.json').read_text())
template = json.loads((REFERENCE / 'int_containers_002__toolbox_c.ent.json').read_text())['Data']['RootChunk']
filter_data = {'$type':'physicsFilterData','preset':cname('World Static'),
    'queryFilter':{'$type':'physicsQueryFilter','mask1':'0','mask2':'143769604'},
    'simulationFilter':{'$type':'physicsSimulationFilter','mask1':'376836','mask2':'5070'},'customFilterData':None}


def make_components(part, handle_offset):
    ids = iter(range(handle_offset,handle_offset+1000))
    def handle(data): return {'HandleId':str(next(ids)),'Data':data}
    mesh = {'$type':'entMeshComponent','name':cname('cell_visual'),'id':'70000001',
        'localTransform':transform(),'mesh':resource('arrest_jail\\cell\\'+part+'.mesh'),
        'meshAppearance':cname('default'),'visualScale':vector((1,1,1),'Vector3'),
        'chunkMask':'18446744073709551615','isEnabled':1,'objectTypeID':'ROT_Static',
        'autoHideDistance':500,'castShadows':'Always','castLocalShadows':'Always',
        'renderSceneLayerMask':'Default','forceLODLevel':-1,'parentTransform':None}
    components = [mesh]
    colliders = []
    for proxy in (severe_manifest if part=='severe_static' else manifest)['collision_proxies']:
        if part == 'cell_static' and proxy['name'] == 'COL_Bed': continue
        if (part == 'cell_door') != (proxy['moving_with'] is not None): continue
        point = list(proxy['center_blender_m'])
        if part == 'cell_door':
            point = [v-o for v,o in zip(point,(-.68,-2.67,0))]
        shape = {'$type':'physicsColliderBox','halfExtents':vector([n*.5 for n in proxy['size_m']],'Vector3'),
            'localToBody':{'$type':'Transform','orientation':orientation(),'position':vector((*point,0))},
            'material':cname('concrete.physmat'),'isQueryShapeOnly':0,'isImported':0,
            'volumeModifier':1,'filterData':None,'tag':cname(proxy['name'])}
        colliders.append(handle(shape))
    components.append({'$type':'entColliderComponent','name':cname('cell_collision'),'id':'70000002',
        'localTransform':transform(),'parentTransform':None,'colliders':colliders,
        'simulationType':'Kinematic','filterData':handle(copy.deepcopy(filter_data)),
        'isEnabled':1,'startInactive':0,'useCCD':0,'massOverride':-1})
    if part in ('cell_static','severe_static'):
        components.append({'$type':'entLightComponent','name':cname('cell_ceiling_light'),'id':'70000003',
            'localTransform':transform((0,.1,2.75)),'type':'LT_Point','unit':'LU_Lumen',
            'color':{'$type':'Color','Red':190,'Green':240,'Blue':230,'Alpha':255},
            'radius':6,'intensity':1200,'autoHideDistance':150,'isEnabled':1,'enableLocalShadows':1})
    return components


for part in ('cell_static','cell_door','severe_static'):
    root = copy.deepcopy(template)
    for key in ('includes','appearances','resolvedDependencies','inplaceResources','backendDataOverrides','bindingOverrides','componentResolveSettings'):
        root[key] = []
    root['localData'] = root['includeInstanceBuffer'] = None
    entity = {'$type':'entEntity','renderSceneLayerMask':'Default'}
    root['entity'] = {'HandleId':'10000','Data':copy.deepcopy(entity)}
    root['components'] = make_components(part,20000)
    components = make_components(part,30000)
    chunks = [entity] + components
    root['compiledData'] = {'BufferId':'0','Flags':7471104,
        'Type':'WolvenKit.RED4.Archive.Buffer.RedPackage, WolvenKit.RED4, Version=9.1.1.0, Culture=neutral, PublicKeyToken=null',
        'Data':{'Version':4,'Sections':7,'CruidIndex':0,
                'CruidDict':{str(i): ('0' if i==0 else c['id']) for i,c in enumerate(chunks)}, 'Chunks':chunks}}
    write_resource(part+'.ent',root)

# Invisible, non-interactive, independent inventory. No shared stash tag or loot UI.
root = copy.deepcopy(template)
for key in ('includes','appearances','resolvedDependencies','inplaceResources','backendDataOverrides','bindingOverrides','componentResolveSettings'):
    root[key] = []
root['localData'] = root['includeInstanceBuffer'] = None
entity = {'$type':'gameObject'}
inventory = {'$type':'gameInventory','name':cname('inventory'),'id':'70000100',
    'saveInventory':1,'noInitialization':1}
root['entity'] = {'HandleId':'10000','Data':copy.deepcopy(entity)}
root['components'] = [copy.deepcopy(inventory)]
root['compiledData'] = {'BufferId':'0','Flags':7471104,
    'Type':'WolvenKit.RED4.Archive.Buffer.RedPackage, WolvenKit.RED4, Version=9.1.1.0, Culture=neutral, PublicKeyToken=null',
    'Data':{'Version':4,'Sections':7,'CruidIndex':0,'CruidDict':{'0':'0','1':'70000100'},'Chunks':[entity,inventory]}}
write_resource('custody_vault.ent',root)

from build_prison_world import build as build_world
build_world(write_resource, template, make_components('cell_static', 40000)[-1])

wkit('pack','pack',ARCHIVE,'-o',WORK/'packed')
print('GAME_RESOURCES_BUILT', str(WORK/'packed'))
