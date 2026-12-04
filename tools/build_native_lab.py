"""Build an isolated vanilla-door / apartment-sleep probe. Never deploys to the game."""
import copy
import hashlib
import json
import math
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT/'build/native-lab'
JSON = WORK/'json'
ARCHIVE = WORK/'archive'
COOKED = ARCHIVE/'arrest_jail/native_lab'
for p in (JSON, COOKED, WORK/'packed', WORK/'roundtrip', WORK/'logs'):
    p.mkdir(parents=True, exist_ok=True)
(WORK/'validation.json').unlink(missing_ok=True)
CLI = [str(ROOT/'.tools/dotnet/dotnet.exe'), str(ROOT/'.tools/wolvenkit/WolvenKit.CLI.dll')]
TAG = 'aaj_lab_bed_anchor_v1'
PREFIX = 'aaj_lab_sleep_'
ALIGNMENT_PATH = ROOT/'resources/native-lab/sleep_alignment.json'
ALIGNMENT = json.loads(ALIGNMENT_PATH.read_text())
alignment_report = json.loads((ROOT/'build/sleep-alignment/validation.json').read_text())
assert alignment_report['status']=='passed' and alignment_report['profile']==ALIGNMENT
for source,digest in ALIGNMENT['sources'].items():
    assert hashlib.sha256((ROOT/source).read_bytes()).hexdigest()==digest, 'Re-run tools/align_native_sleep.py'
LAUNCHER = 'launcher_v2.questphase'
# Retain the exact shipped v1 resource for saved references, but only inject v2.
# Keeping a depot path available does not activate a second phase.
COMPAT = ROOT/'resources/native-lab/compat/launcher.questphase'
COMPAT_SHA = hashlib.sha256(COMPAT.read_bytes()).hexdigest()
shutil.copyfile(COMPAT, COOKED/'launcher.questphase')
for stale in (JSON/'launcher.questphase.json', WORK/'roundtrip/launcher.questphase.json'):
    stale.unlink(missing_ok=True)
serial = 10000


def handle(data):
    global serial
    serial += 1
    return {'HandleId': str(serial), 'Data': data}


def cname(value): return {'$type': 'CName', '$storage': 'string', '$value': value}
def resource(path): return {'DepotPath': {'$type': 'ResourcePath', '$storage': 'string', '$value': path}, 'Flags': 'Soft'}
def nodeid(value): return {'$type': 'scnNodeId', 'id': value}
def ref(h): return {'HandleRefId': h['HandleId']}


def run(name, *args):
    result = subprocess.run(CLI+[str(a) for a in args], capture_output=True, text=True, encoding='utf-8', errors='replace')
    (WORK/'logs'/f'{name}.log').write_text(result.stdout+result.stderr, encoding='utf-8')
    assert result.returncode == 0 and '[ 0: Error' not in result.stdout, result.stdout+result.stderr
    return result.stdout


def write(name, root):
    if name.endswith('.questphase'):
        # WKit's JSON reader resolves handles as it reads; inline a target socket
        # at its first reference, as vanilla quest graphs do, rather than forward-ref it.
        definitions, seen = {}, set()
        def collect(v):
            if isinstance(v,dict):
                if 'HandleId' in v: definitions[v['HandleId']] = v
                for x in v.values(): collect(x)
            elif isinstance(v,list):
                for x in v: collect(x)
        collect(root)
        def resolve(v):
            if isinstance(v,list): return [resolve(x) for x in v]
            if not isinstance(v,dict): return v
            ident = v.get('HandleId',v.get('HandleRefId'))
            if ident is not None:
                if ident in seen: return {'HandleRefId':ident}
                seen.add(ident)
                return {'HandleId':ident,'Data':resolve(definitions[ident]['Data'])}
            return {k:resolve(x) for k,x in v.items()}
        root = resolve(root)
    path = JSON/(name+'.json')
    path.write_text(json.dumps({'Header': {'WolvenKitVersion': '9.1.1', 'WKitJsonVersion': '0.0.9',
        'GameVersion': 2310, 'DataType': 'CR2W', 'ArchiveFileName': name},
        'Data': {'Version': 195, 'BuildVersion': 0, 'RootChunk': root, 'EmbeddedFiles': []}}, indent=2), encoding='utf-8')
    run('deserialize_'+name, 'convert', 'deserialize', path, '-o', COOKED)
    assert (COOKED/name).is_file()


def fact_condition(name, value=1):
    return handle({'$type': 'questFactsDBCondition', 'type': handle({'$type': 'questVarComparison_ConditionType',
        'comparisonType': 'Equal', 'factName': PREFIX+name, 'value': value})})


def quest_socket(name, kind):
    return handle({'$type': 'questSocketDefinition', 'connections': [], 'name': cname(name), 'type': kind})


def quest_set(name, value, ident):
    return {'$type': 'questFactsDBManagerNodeDefinition', 'id': ident, 'sockets': [],
        'type': handle({'$type': 'questSetVar_NodeType', 'factName': PREFIX+name,
                        'setExactValue': 1, 'value': value})}


def output(dest, ordinal=0, input_ordinal=0):
    return {'$type': 'scnOutputSocket', 'stamp': {'$type': 'scnOutputSocketStamp', 'name': 0, 'ordinal': ordinal},
        'destinations': [{'$type': 'scnInputSocketId', 'nodeId': nodeid(dest),
            'isockStamp': {'$type': 'scnInputSocketStamp', 'name': 0, 'ordinal': input_ordinal}}]}


def scene_fact(ident, name, value, dest):
    q = quest_set(name, value, ident)
    q['sockets'] = [quest_socket('CutDestination', 'CutDestination'), quest_socket('In', 'Input'), quest_socket('Out', 'Output')]
    return {'$type': 'scnQuestNode', 'ffStrategy': 'automatic', 'nodeId': nodeid(ident),
        'isockMappings': [cname('CutDestination'), cname('In')], 'osockMappings': [cname('Out')],
        'questNode': handle(q), 'outputSockets': [output(dest)]}


# Keep original visuals and rig, but the vanilla entity only has a 10cm query
# sphere (Interaction Object, simulation masks zero), not a physical bed body.
bed = json.loads((ROOT/'.reference/native-json/int_furniture_002__neomilitary_single_bed_a.ent.json').read_text())['Data']['RootChunk']
bed['entity']['Data'] = {'$type':'gameObject',
    **{k:v for k,v in bed['entity']['Data'].items() if k!='$type'}}
bed['entity']['Data']['tags'] = {'$type': 'redTagList', 'tags': [cname(TAG)]}
# The vanilla targeting query is a tiny sphere bound to the prop rig. Give the
# native look-at interaction a body-sized query in root space as well.
for collection in (bed['components'], bed['compiledData']['Data']['Chunks']):
    query = next(c for c in collection if c.get('$type')=='entColliderComponent')
    query['parentTransform'] = None
    query['colliders'][0]['Data'] = {'$type':'physicsColliderBox',
        'halfExtents':{'$type':'Vector3','X':.675,'Y':1.22,'Z':.3125},
        'localToBody':{'$type':'Transform','orientation':{'$type':'Quaternion','i':0,'j':0,'k':0,'r':1},
            'position':{'$type':'Vector4','X':-.0038,'Y':-.02,'Z':.3125,'W':0}},
        'isQueryShapeOnly':1,'isImported':0,'material':cname('None'),'filterData':None,
        'tag':cname('aaj_bed_query'),'volumeModifier':1}
def transform(x=0,y=0,z=0):
    return {'$type':'WorldTransform','Orientation':{'$type':'Quaternion','i':0,'j':0,'k':0,'r':1},
        'Position':{'$type':'WorldPosition',**{k:{'$type':'FixedPoint','Bits':round(v*131072)} for k,v in zip('xyz',(x,y,z))}}}
solid = {'$type':'entColliderComponent','name':cname('aaj_bed_solid'),'id':'71000001',
    'localTransform':transform(),'parentTransform':None,'simulationType':'Kinematic',
    'isEnabled':1,'startInactive':0,'massOverride':-1,'useCCD':0,
    'filterData':handle({'$type':'physicsFilterData','preset':cname('World Static'),
        'queryFilter':{'$type':'physicsQueryFilter','mask1':'0','mask2':'143769604'},
        'simulationFilter':{'$type':'physicsSimulationFilter','mask1':'376836','mask2':'5070'},'customFilterData':None}),
    'colliders':[handle({'$type':'physicsColliderBox','halfExtents':{'$type':'Vector3','X':.675,'Y':1.22,'Z':.3125},
        'localToBody':{'$type':'Transform','orientation':{'$type':'Quaternion','i':0,'j':0,'k':0,'r':1},
            'position':{'$type':'Vector4','X':-.0038,'Y':-.02,'Z':.3125,'W':0}},
        'isQueryShapeOnly':0,'isImported':0,'material':cname('concrete.physmat'),
        'filterData':None,'tag':cname('aaj_bed_solid'),'volumeModifier':1})]}
door_template = json.loads((ROOT/'.reference/native-json/single_door_1.ent.json').read_text())['Data']['RootChunk']
interaction = copy.deepcopy(next(c for c in door_template['compiledData']['Data']['Chunks'] if c['$type']=='gameinteractionsComponent'))
interaction['id'] = '71000002'
interaction['localTransform'] = transform(0,0,.6)
interaction['definitionResource'] = resource('arrest_jail\\native_lab\\bed.interaction')
interaction['definitionResource']['Flags'] = 'Obligatory'
bed['components'] += [solid, interaction]
chunks = bed['compiledData']['Data']['Chunks']
chunks[0] = copy.deepcopy(bed['entity']['Data'])
chunks += copy.deepcopy([solid, interaction])
# Editor and compiled handles must be distinct, just like the cell builder.
for c in chunks[-2:]:
    def rehandle(v):
        if isinstance(v,dict):
            if 'HandleId' in v: v['HandleId'] = str(int(v['HandleId'])+100000)
            for x in v.values(): rehandle(x)
        elif isinstance(v,list):
            for x in v: rehandle(x)
    rehandle(c)
bed['compiledData']['Data']['CruidDict'] = {str(i):('0' if i==0 else c['id']) for i,c in enumerate(chunks)}

# A DeviceVisualizer requires a real device/controller action pipeline. The
# 0.4.1 GameObject + raw InteractionChoice did not have that context. Preserve
# the full vanilla GenericDevice skeleton, replacing its quest operation with
# AAJ-private facts and adding our existing bed visuals / verified colliders.
def offset_handles(v, amount):
    if isinstance(v,dict):
        for key in ('HandleId','HandleRefId'):
            if key in v: v[key] = str(int(v[key])+amount)
        for value in v.values(): offset_handles(value,amount)
    elif isinstance(v,list):
        for value in v: offset_handles(value,amount)
offset_handles(bed,50000)
generic = json.loads((ROOT/'.reference/native-json/mq001_generic_device_interaction.ent.json').read_text())['Data']['RootChunk']
for root in (generic['entity']['Data'], generic['compiledData']['Data']['Chunks'][0]):
    root['deviceState'] = 'ON'
    root['displayName'] = {'unk1':'0','value':'LocKey#46418'}
    root['tags'] = {'$type':'redTagList','tags':[cname(TAG)]}
for parts in (generic['components'],generic['compiledData']['Data']['Chunks']):
    parts[:] = [c for c in parts if c.get('name',{}).get('$value')!='Collider2703']
    native_interaction = next(c for c in parts if c.get('$type')=='gameinteractionsComponent')
    native_interaction['localTransform'] = transform(0,0,.6)
    native_interaction['definitionResource'] = resource('arrest_jail\\native_lab\\bed.interaction')
    native_interaction['definitionResource']['Flags'] = 'Obligatory'
ps = next(c for c in generic['compiledData']['Data']['Chunks'] if c['$type']=='GenericDeviceController')['persistentState']['Data']
ps['deviceState'] = 'ON'
ps['deviceName'] = 'LocKey#46418'
ps['hasAuthorizationModule'] = 0
ps['authorizationProperties']['isAuthorizationModuleOn'] = 0
ps['disableQuickHacks'] = 1
ps['isRecognizableBySenses'] = 0
action = ps['genericDeviceActionsSetup']['customActions']['actions'][0]
action.update(actionID=cname('aaj_sleep'),isEnabled=0,disableOnUse=1,hasInteraction=1,hasUI=0,
    customClearance=3,RestrictInCombat=1,RestrictIfWanted=1,RestrictDuringPhonecall=1,
    factToEnableName=cname(PREFIX+'enabled'),displayName='Use')
action['displayNameRecord'] = {'$type':'TweakDBID','$storage':'string','$value':'Interactions.Use'}
# Keep a container so GenericDevice initializes its native fact callbacks, but
# no generic operations. They restore their Set facts on attach and also carry
# a default teleport path; AAJ's scoped OnCustomAction handler owns the request.
ps['deviceOperationsSetup']['Data']['operations'] = []
ps['deviceOperationsSetup']['Data']['triggers'] = []
for target,source in ((generic['components'],bed['components']),
    (generic['compiledData']['Data']['Chunks'],bed['compiledData']['Data']['Chunks'][1:])):
    target += [c for c in source if c.get('$type') not in ('gameinteractionsComponent','gameTargetingComponent')]
chunks = generic['compiledData']['Data']['Chunks']
generic['compiledData']['Data']['CruidDict'] = {str(i):('0' if i==0 else c['id']) for i,c in enumerate(chunks)}
generic['resolvedDependencies'] += bed.get('resolvedDependencies',[])
bed = generic
write('bed.ent', bed)

# Keep the FULL vanilla descriptor: native device filter, default mapping and
# LogicArea activation all remain, now backed by a real GenericDevice.
descriptor = json.loads((ROOT/'.reference/native-json/default_device_interaction.interaction.json').read_text())['Data']['RootChunk']
write('bed.interaction', descriptor)

scene = json.loads((ROOT/'.reference/native-json/mq000_01_apartment.scene.json').read_text())['Data']['RootChunk']
original = {n['Data']['nodeId']['id']: n['Data'] for n in scene['sceneGraph']['Data']['graph']}
# The native bed component owns the sleep choice. Scene starts only after the
# player presses that actual world interaction, so choices never depend on a scene anchor.
nodes = [copy.deepcopy(original[1]), copy.deepcopy(original[2])]
nodes[0]['outputSockets'] = [output(100, input_ordinal=1)]
nodes += [scene_fact(100, 'busy', 1, 12)]
nodes[2]['questNode']['Data']['type']['Data']['factName'] = PREFIX+'entered'
nodes += [scene_fact(103, 'busy', 1, 12)]
nodes[2]['outputSockets'] = [output(103, input_ordinal=1)]
nodes[-1]['outputSockets'] = [output(12)]
for ident, dest in [(12, 104), (22, 102)]:
    section = copy.deepcopy(original[ident])
    section['actorBehaviors'] = [b for b in section['actorBehaviors'] if b['actorId']['id'] == 3]
    event = section['events'][0]['Data']
    motion = event['rootMotionData']
    # Bind motion to the actual bed entity. Local markers rely on the scene
    # placement basis, which still varied with player approach in 0.4.10.
    motion['originMarker'] = copy.deepcopy(original[8]['events'][0]['Data']['rootMotionData']['originMarker'])
    marker = motion['originMarker']
    marker.update(type='Entity',localMarkerId=cname('None'),isMounted=0)
    marker['entityRef'].update(type='Tag',names=[cname(ALIGNMENT['anchor']['tag'])])
    motion.update(placementMode='TeleportToStart',snapToGround=0,snapToGroundStart=0,snapToGroundEnd=0)
    event['playerData']['useZSnapping'] = 0
    event['stayInScene'] = 1 if ident==12 else 0
    # These are bed-local transforms fitted to actual exported bone poses and
    # mesh triangles. Apartment offsets/differences are not valid in this basis.
    placement = ALIGNMENT['down' if ident==12 else 'up']
    motion['originOffset']['position'].update(zip(('X','Y','Z'),placement['position']))
    a = math.radians(placement['yaw'])/2
    motion['originOffset']['orientation'].update(i=0,j=0,k=math.sin(a),r=math.cos(a))
    section['outputSockets'] = [output(dest, input_ordinal=(1 if dest==102 else 0))]
    nodes.append(section)
# Hold the actual native lying idle under Tier4. A quest timer with no body
# event dropped to Tier1 between clips and let the player walk/fall off the bed.
idle = copy.deepcopy(next(n for n in nodes if n['nodeId']['id']==12))
idle['nodeId'] = nodeid(104); idle['sectionDuration']['stu'] = 3000
idle['events'] = [idle['events'][0]]
event = idle['events'][0]['Data']; event['duration'] = 3000
event['id']['id'] = '4000000000000000104'
event['animName']['Data']['unk1'] = [cname(ALIGNMENT['idle_clip'])]
event['rootMotionData']['trajectoryLOD'] = [{'$type':'scnAnimationMotionSample','time':0,
    'transform':{'$type':'Transform','position':{'$type':'Vector4','X':0,'Y':0,'Z':0,'W':0},
        'orientation':{'$type':'Quaternion','i':0,'j':0,'k':0,'r':1}}}]
event['playerData']['tierData']['Data']['userDebugInfo'] = 'AAJ native lying idle'
event['scalingData']['Data']['groupRfrncNdspaceEndtime']['stu'] = 3000
placement = ALIGNMENT['idle']; a = math.radians(placement['yaw'])/2
event['rootMotionData']['originOffset']['position'].update(zip(('X','Y','Z'),placement['position']))
event['rootMotionData']['originOffset']['orientation'].update(i=0,j=0,k=math.sin(a),r=math.cos(a))
idle['outputSockets'] = [output(22)]
# The idle is a distinct event; don't reuse handles from the copied lie-down.
offset_handles(idle,200000)
nodes += [idle, scene_fact(102, 'done', 1, 2)]
nodes[-1]['outputSockets'] = [output(2)]
scene['sceneGraph']['Data']['graph'] = [handle(n) for n in nodes]
scene['sceneGraph']['Data']['startNodes'] = [nodeid(1)]
scene['sceneGraph']['Data']['endNodes'] = [nodeid(2)]
scene['entryPoints'] = [{'$type': 'scnEntryPoint', 'name': cname('in'), 'nodeId': nodeid(1)}]
scene['exitPoints'] = [{'$type': 'scnExitPoint', 'name': cname('out'), 'nodeId': nodeid(2)}]
scene['notablePoints'] = []
scene['localMarkers'] = []
scene['actors'] = scene['props'] = scene['workspots'] = scene['workspotInstances'] = []
scene['interruptionScenarios'] = []
scene['debugSymbols']['performersDebugSymbols'] = [x for x in scene['debugSymbols']['performersDebugSymbols'] if x['performerId']['id'] == 769]
scene['debugSymbols']['workspotsDebugSymbols'] = []
scene['screenplayStore']['lines'] = []
scene['screenplayStore']['options'] = [x for x in scene['screenplayStore']['options'] if x['itemId']['id'] == 258]
# No apartment props, facts, old scene markers or unrelated NPC animation sets.
scene['playerActors'][0]['bodyCinematicAnimSets'] = [x for x in scene['playerActors'][0]['bodyCinematicAnimSets'] if x['id'] in (4, 9)]
for ident in (4,9):
    names = scene['resouresReferences']['cinematicAnimNames'][ident]['animationNames']
    if not any(n['$value']==ALIGNMENT['idle_clip'] for n in names): names.append(cname(ALIGNMENT['idle_clip']))
for key in list(scene['debugSymbols']):
    if key != '$type' and key != 'performersDebugSymbols': scene['debugSymbols'][key] = []
# Actor IDs index the combined NPC/player definition arrays. Removing the three
# apartment NPCs moves the sole player from 3 to 0; performer = 1 + actor*256.
# Leaving actor 3 / performer 769 makes the engine acquire a nonexistent fourth
# player definition (confirmed in the 0.4.4 crash dump).
def reindex_player(v):
    if isinstance(v,dict):
        if v.get('$type') == 'scnActorId':
            assert v['id'] == 3, 'Unexpected surviving apartment actor'
            v['id'] = 0
        elif v.get('$type') == 'scnPerformerId':
            assert v['id'] == 769, 'Unexpected surviving apartment performer'
            v['id'] = 1
        for x in v.values(): reindex_player(x)
    elif isinstance(v,list):
        for x in v: reindex_player(x)
reindex_player(scene)
write('sleep.scene', scene)

# ArchiveXL starts this small independent phase; its only progress variables are
# our own lab facts. The scene is anchored to the spawned bed's engine tag.
qnodes, sockets = [], {}
def qnode(ident, kind, specs, **fields):
    n = {'$type': kind, 'id': ident, **fields, 'sockets': []}
    if not any(name == 'CutDestination' for name, _ in specs):
        specs = [('CutDestination', 'CutDestination')] + specs
    for name, typ in specs:
        s = quest_socket(name, typ); n['sockets'].append(s); sockets[(ident, name)] = s
    qnodes.append(handle(n))
    return n

def edge(a, out, b, into):
    source, target = sockets[a, out], sockets[b, into]
    c = handle({'$type': 'graphGraphConnectionDefinition', 'source': ref(source), 'destination': ref(target)})
    source['Data']['connections'].append(c)
    target['Data']['connections'].append(ref(c))

qnode(0, 'questInputNodeDefinition', [('Out', 'Output')], socketName=cname('In1'))
qnode(1, 'questPauseConditionNodeDefinition', [('In','Input'),('Out','Output')], condition=fact_condition('request'))
qnode(2, 'questSceneNodeDefinition', [('in','Input'),('CutDestination','CutDestination'),('out','Output'),('Default INT','Output'),('Default RET','Output')],
    sceneFile=resource('arrest_jail\\native_lab\\sleep.scene'),
    sceneLocation={'$type': 'scnWorldMarker', 'type': 'Tag', 'tag': cname(TAG),
        'nodeRef': {'$type': 'NodeRef', '$storage': 'uint64', '$value': '0'}},
    interruptionOperations=[], syncToMusic=0, notAllowedToBeFrozen=0, reapplyInterruptionOperationsAfterGameLoad=0)
for ident, name in [(3,'request'), (4,'busy'), (6,'abort')]:
    qnode(ident, 'questFactsDBManagerNodeDefinition', [('In','Input'),('Out','Output')], type=quest_set(name, 0, ident)['type'])
qnode(5, 'questPauseConditionNodeDefinition', [('In','Input'),('Out','Output')], condition=fact_condition('abort'))
qnode(7, 'questFactsDBManagerNodeDefinition', [('In','Input'),('Out','Output')], type=quest_set('phaseAck', 1, 7)['type'])
qnode(8, 'questFactsDBManagerNodeDefinition', [('In','Input'),('Out','Output')], type=quest_set('launcherVersion', 2, 8)['type'])
# The first injection starts with a clean idle request. Saved v1 request/abort
# facts must not start/cut a scene during world restoration before the bed exists.
startup = list(enumerate(('enabled','request','abort','busy','retry','entered','done','phaseAck'),9))
for ident, name in startup:
    qnode(ident, 'questFactsDBManagerNodeDefinition', [('In','Input'),('Out','Output')], type=quest_set(name, 0, ident)['type'])
edge(0,'Out',9,'In')
for a,b in zip([i for i,_ in startup],[i for i,_ in startup][1:]+[8]): edge(a,'Out',b,'In')
edge(8,'Out',1,'In'); edge(8,'Out',5,'In'); edge(1,'Out',7,'In'); edge(7,'Out',2,'in')
for out in ('out','Default INT','Default RET'): edge(2,out,3,'In')
edge(3,'Out',4,'In'); edge(4,'Out',1,'In')
edge(5,'Out',2,'CutDestination'); edge(5,'Out',3,'In'); edge(5,'Out',6,'In'); edge(6,'Out',5,'In')
phase = {'$type': 'questQuestPhaseResource', 'cookingPlatform': 'PLATFORM_PC',
    'graph': handle({'$type': 'questGraphDefinition', 'nodes': qnodes}), 'inplacePhases': [], 'phasePrefabs': []}
write(LAUNCHER, phase)

run('roundtrip', 'convert', 'serialize', ARCHIVE, '-o', WORK/'roundtrip')
# Inspect the cooked/serialized resources, not only the input JSON.
actual = json.loads((WORK/'roundtrip/sleep.scene.json').read_text())['Data']['RootChunk']
actual_nodes = actual['sceneGraph']['Data']['graph']
ids = {n['Data']['nodeId']['id'] for n in actual_nodes}
assert ids == {1, 2, 12, 22, 100, 102, 103, 104}
assert len(actual_nodes) == len(ids), 'Duplicate scene node IDs'
assert actual['sceneGraph']['Data']['startNodes'] == [nodeid(1)]
assert actual['sceneGraph']['Data']['endNodes'] == [nodeid(2)]
assert {n['nodeId']['id'] for n in actual['entryPoints']} == {1}
assert {n['nodeId']['id'] for n in actual['exitPoints']} == {2}
def validate_node_ids(v, path='scene'):
    if isinstance(v,dict):
        if v.get('$type') == 'scnNodeId': assert v['id'] in ids, f'{path}: missing node {v["id"]}'
        for k,x in v.items(): validate_node_ids(x,path+'.'+k)
    elif isinstance(v,list):
        for i,x in enumerate(v): validate_node_ids(x,f'{path}[{i}]')
validate_node_ids(actual)
# Runtime acquisition indexes actors, then playerActors, using actorId; these
# IDs are array positions, unlike arbitrary scene node IDs. Validate every typed
# actor/performer reference against that layout and the event behavior owner.
assert not actual['actors'] and len(actual['playerActors']) == 1
assert actual['playerActors'][0]['actorId']['id'] == 0
def validate_performers(v):
    if isinstance(v,dict):
        if v.get('$type') == 'scnActorId': assert v['id'] == 0, 'Player actor index outside singleton array'
        if v.get('$type') == 'scnPerformerId': assert v['id'] == 1, 'Performer must encode player actor 0'
        for x in v.values(): validate_performers(x)
    elif isinstance(v,list):
        for x in v: validate_performers(x)
validate_performers(actual)
# Verify the selected clips exist in BOTH original player animation sets, not
# merely that an arbitrary .anims resource reference could be serialized.
clip_evidence = {}
sections = [n['Data'] for n in actual_nodes if n['Data']['$type']=='scnSectionNode']
for gender in ('female','male'):
    anim_path = ROOT/'.reference/native-animation-json'/f'q001_01_wakeup__player_{gender}.anims.json'
    anim = json.loads(anim_path.read_text())['Data']['RootChunk']
    clips = {}
    def collect_clips(v):
        if isinstance(v,dict):
            if v.get('$type') == 'animAnimation': clips[v['name']['$value']] = v['duration']
            for x in v.values(): collect_clips(x)
        elif isinstance(v,list):
            for x in v: collect_clips(x)
    collect_clips(anim)
    selected = {}
    for section in sections:
        event = section['events'][0]['Data']
        name = event['animName']['Data']['unk1'][0]['$value']
        assert name in clips, f'{gender}: missing animation {name}'
        if section['nodeId']['id']==104: assert clips[name]*1000>=event['duration'] and event['duration']==3000
        else: assert abs(clips[name]*1000-event['duration']) < 2
        assert event['playerData']['tierData']['Data']['tier'] == 'Tier4_FPPCinematic'
        marker = event['rootMotionData']['originMarker']
        assert marker['type'] == 'Entity' and marker['localMarkerId']['$value']=='None' and marker['isMounted']==0
        assert marker['entityRef']['type'] == 'Tag' and marker['entityRef']['names']==[cname(TAG)]
        assert marker['nodeRef']['$value']=='0' and marker['entityRef']['reference']['$value']=='0'
        assert event['rootMotionData']['placementMode']=='TeleportToStart'
        assert event['playerData']['useZSnapping']==0 and event['rootMotionData']['snapToGround']==0
        assert event['stayInScene']==(0 if section['nodeId']['id']==22 else 1)
        placement = ALIGNMENT[{12:'down',22:'up',104:'idle'}[section['nodeId']['id']]]
        offset = event['rootMotionData']['originOffset']
        assert max(abs(offset['position'][k]-v) for k,v in zip(('X','Y','Z'),placement['position'])) < 1e-6
        a = math.radians(placement['yaw'])/2
        assert abs(offset['orientation']['k']-math.sin(a))<1e-6 and abs(offset['orientation']['r']-math.cos(a))<1e-6
        selected[name] = clips[name]
    clip_evidence[gender] = selected
assert actual['localMarkers']==scene['localMarkers']
for ident in (4,9):
    assert ALIGNMENT['idle_clip'] in {n['$value'] for n in actual['resouresReferences']['cinematicAnimNames'][ident]['animationNames']}
assert not any(n['Data']['$type']=='scnChoiceNode' for n in actual_nodes)
assert all(d['nodeId']['id'] in ids for n in actual_nodes for s in n['Data']['outputSockets'] for d in s['destinations'])
scene_types = {n['Data']['nodeId']['id']:n['Data']['$type'] for n in actual_nodes}
for n in actual_nodes:
    for s in n['Data']['outputSockets']:
        for d in s['destinations']:
            assert d['isockStamp']['ordinal'] == (1 if scene_types[d['nodeId']['id']]=='scnQuestNode' else 0)
# Check the cooked quest's actual entry/output names and connected endpoints.
# CR2W can serialize a graph whose input emits from a nonexistent native socket.
phase_out = json.loads((WORK/'roundtrip'/(LAUNCHER+'.json')).read_text())['Data']['RootChunk']
definitions = {}
def collect_handles(v):
    if isinstance(v, dict):
        if 'HandleId' in v: definitions[v['HandleId']] = v['Data']
        for x in v.values(): collect_handles(x)
    elif isinstance(v, list):
        for x in v: collect_handles(x)
collect_handles(phase_out)
def deref(v): return definitions[v.get('HandleId',v.get('HandleRefId'))]
phase_nodes = {deref(n)['id']:deref(n) for n in deref(phase_out['graph'])['nodes']}
socket_owners = {}
for ident, n in phase_nodes.items():
    for s in n['sockets']:
        socket_owners[s.get('HandleId',s.get('HandleRefId'))] = (ident,deref(s)['name']['$value'],deref(s)['type'])
entry = phase_nodes[0]
assert entry['socketName']['$value'] == 'In1'
assert [(deref(s)['name']['$value'],deref(s)['type']) for s in entry['sockets']] == [('CutDestination','CutDestination'),('Out','Output')]
connections = set()
for data in definitions.values():
    if data.get('$type') == 'graphGraphConnectionDefinition':
        src = socket_owners[data['source'].get('HandleId',data['source'].get('HandleRefId'))]
        dst = socket_owners[data['destination'].get('HandleId',data['destination'].get('HandleRefId'))]
        assert src[2] == 'Output' and dst[2] in ('Input','CutDestination')
        connections.add((src[0],src[1],dst[0],dst[1]))
expected_edges = {(0,'Out',9,'In'),(8,'Out',1,'In'),(8,'Out',5,'In'),(1,'Out',7,'In'),(7,'Out',2,'in'),
    (3,'Out',4,'In'),(4,'Out',1,'In'),(5,'Out',2,'CutDestination'),(5,'Out',3,'In'),(5,'Out',6,'In'),(6,'Out',5,'In')}
expected_edges |= {(2,s,3,'In') for s in ('out','Default INT','Default RET')}
expected_edges |= {(a,'Out',b,'In') for a,b in zip([i for i,_ in startup],[i for i,_ in startup][1:]+[8])}
assert connections == expected_edges, connections
for ident,name in startup:
    manager = deref(phase_nodes[ident]['type'])
    assert manager['factName'] == PREFIX+name and manager['value'] == 0 and manager['setExactValue'] == 1
assert deref(phase_nodes[8]['type'])['factName'] == PREFIX+'launcherVersion'
assert deref(phase_nodes[8]['type'])['value'] == 2
assert phase_nodes[2]['sceneLocation']['type']=='Tag' and phase_nodes[2]['sceneLocation']['tag']['$value']==TAG
xl = (ROOT/'archive/pc/mod/arrest_and_jail_native_lab.archive.xl').read_text()
assert xl.count('path: arrest_jail\\native_lab\\'+LAUNCHER) == 2
assert 'launcher.questphase' not in xl
def strings(obj, key=''):
    if isinstance(obj, dict):
        for k,v in obj.items(): yield from strings(v,k)
    elif isinstance(obj, list):
        for v in obj: yield from strings(v,key)
    elif isinstance(obj, str): yield key,obj
for key, value in strings(actual):
    if key == 'factName': assert value.startswith(PREFIX), value
    if value.startswith('#'): assert value == '#player', value
bed_out = json.loads((WORK/'roundtrip/bed.ent.json').read_text())['Data']['RootChunk']
bed_root = bed_out['compiledData']['Data']['Chunks'][0]
assert bed_root['$type'] == 'GenericDevice'
bed_ps = next(c for c in bed_out['compiledData']['Data']['Chunks'] if c['$type']=='GenericDeviceController')['persistentState']['Data']
bed_action = bed_ps['genericDeviceActionsSetup']['customActions']['actions'][0]
assert bed_action['hasInteraction']==1 and bed_action['factToEnableName']['$value']==PREFIX+'enabled'
assert bed_action['actionID']['$value']=='aaj_sleep' and bed_action['disableOnUse']==1
assert bed_ps['deviceState']=='ON' and bed_ps['hasAuthorizationModule']==0
assert len(bed_ps['genericDeviceActionsSetup']['customActions']['actions'])==1
for key,value in strings(bed_out):
    if key in ('factName','factToEnableName') and value.startswith('mq001'):
        raise AssertionError('Vanilla quest fact must not ship in bed: '+value)
assert not bed_ps['deviceOperationsSetup']['Data']['operations']
assert not bed_ps['deviceOperationsSetup']['Data']['triggers']
assert not any(c['$type']=='DoorController' for c in bed_out['compiledData']['Data']['Chunks'])
body = next(c for c in bed_out['compiledData']['Data']['Chunks'] if c.get('name',{}).get('$value')=='aaj_bed_solid')
assert body['parentTransform'] is None and body['filterData']['Data']['preset']['$value']=='World Static'
assert body['filterData']['Data']['simulationFilter']['mask1'] != '0'
assert body['colliders'][0]['Data']['$type']=='physicsColliderBox'
half = body['colliders'][0]['Data']['halfExtents']
assert half['X'] >= .65 and half['Y'] >= 1.2 and half['Z'] >= .3
assert body['colliders'][0]['Data']['isQueryShapeOnly'] == 0
query = next(c for c in bed_out['compiledData']['Data']['Chunks'] if c.get('name',{}).get('$value')=='HitPhysicalQueryMesh')
assert query['colliders'][0]['Data']['$type']=='physicsColliderBox'
assert query['colliders'][0]['Data']['isQueryShapeOnly']==1
assert query['colliders'][0]['Data']['halfExtents']['Y'] >= 1.2
descriptor_out = json.loads((WORK/'roundtrip/bed.interaction.json').read_text())['Data']['RootChunk']
assert len(descriptor_out['definition']['layersDefinition']) == 2
native_layer = descriptor_out['definition']['layersDefinition'][0]['Data']
assert native_layer['visualizerDefinition']['Data']['$type']=='gameinteractionsvisDeviceVisualizerDefinition'
assert native_layer['layersDefinitions'][0]['Data']['gameLogicFilterDefinition']['Data']['scriptedConditionClass']['Data']['$type']=='DeviceDirectInteractionCondition'
run('pack', 'pack', ARCHIVE, '-o', WORK/'packed')
packed = WORK/'packed/archive.archive'
listing = run('listing', 'archive', packed, '-l')
paths = [p for p in listing.splitlines() if p.startswith('arrest_jail\\')]
assert set(paths) == {'arrest_jail\\native_lab\\'+name for name in ('bed.ent','bed.interaction','sleep.scene',LAUNCHER,'launcher.questphase')}
assert (COOKED/'launcher.questphase').read_bytes() == COMPAT.read_bytes()
unpacked = WORK/'unpack_check'
unpacked.mkdir(exist_ok=True)
run('unpack', 'unbundle', packed, '-o', unpacked)
for name in paths:
    relative = Path(name.replace('\\','/'))
    assert (ARCHIVE/relative).read_bytes() == (unpacked/relative).read_bytes(), name
report = {'status': 'passed', 'checks': 'CR2W roundtrip; solid/query colliders; native interaction; ALL scene references; actor/performer indices; male/female three-clip presence/durations/name tables; direct Entity/Tag marker and fixed placement; disabled Z snapping; continuous Tier4 lying idle; quest sockets and request/abort loops; v1 compatibility; archive unpack byte comparison',
    'original_clips': clip_evidence,
    'sha256': hashlib.sha256(packed.read_bytes()).hexdigest(), 'runtime_verified': False,
    'sources': {'tools/build_native_lab.py': hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
        'resources/native-lab/compat/launcher.questphase': COMPAT_SHA,
        'resources/native-lab/sleep_alignment.json': hashlib.sha256(ALIGNMENT_PATH.read_bytes()).hexdigest()},
    'sleep_alignment': ALIGNMENT,
    'known_limits': 'Sleep alignment, engine tag resolution, phase launch and interruption require in-game testing.'}
(WORK/'validation.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
print(json.dumps(report, indent=2))
