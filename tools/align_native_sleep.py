"""Fit original sleep motion to the actual lab bed, then verify both genders.

Inputs are read-only WolvenKit GLB exports under build/sleep-alignment/raw.
Output contains only small derived transforms; no original animations are shipped.
Bone origins and approximate skin clearance are an offline calibration, not a
claim that custom bodies/cameras have passed in-game visual acceptance.
"""
import hashlib
import json
import math
import statistics
import struct
from pathlib import Path
from sleep_pose import Pose, add, rotate, yaw_quat, yaw

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT/'build/sleep-alignment'
VANILLA = ROOT/'.reference/native-json/mq000_01_apartment.scene.json'
root = json.loads(VANILLA.read_text())['Data']['RootChunk']
nodes = {n['Data']['nodeId']['id']:n['Data'] for n in root['sceneGraph']['Data']['graph']}


def glb_mesh(path):
    raw = path.read_bytes(); size,_ = struct.unpack_from('<II',raw,12)
    g = json.loads(raw[20:20+size]); binary = raw[28+size:]
    def acc(i):
        a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]
        w = {'SCALAR':1,'VEC3':3}[a['type']]; fmt = {5126:'f',5123:'H',5125:'I'}[a['componentType']]
        stride = v.get('byteStride',struct.calcsize(fmt)*w)
        offset = v.get('byteOffset',0)+a.get('byteOffset',0)
        return [struct.unpack_from('<'+fmt*w,binary,offset+j*stride) for j in range(a['count'])]
    triangles = []
    for n in g['nodes']:
        assert not any(k in n for k in ('matrix','translation','rotation','scale'))
    for mesh in g['meshes']:
        for p in mesh['primitives']:
            verts = [(v[0],-v[2],v[1]) for v in acc(p['attributes']['POSITION'])]
            indices = [x[0] for x in acc(p['indices'])]
            triangles += [[verts[indices[i+k]] for k in range(3)] for i in range(0,len(indices),3)]
    return triangles


def surface(triangles,x,y):
    heights = []
    for (ax,ay,az),(bx,by,bz),(cx,cy,cz) in triangles:
        den = (by-cy)*(ax-cx)+(cx-bx)*(ay-cy)
        if abs(den)<1e-10: continue
        u = ((by-cy)*(x-cx)+(cx-bx)*(y-cy))/den
        v = ((cy-ay)*(x-cx)+(ax-cx)*(y-cy))/den; w = 1-u-v
        if min(u,v,w)>=-1e-6: heights.append(u*az+v*bz+w*cz)
    assert heights, (x,y)
    return max(heights)


def pose_with_motion(pose,ident,t):
    event = nodes[ident]['events'][0]['Data']
    points = pose.sample(event['animName']['Data']['unk1'][0]['$value'],t)
    samples = event['rootMotionData']['trajectoryLOD']
    hi = next((i for i,s in enumerate(samples) if s['time']>=t),len(samples)-1)
    lo = max(0,hi-1); a,b = samples[lo],samples[hi]
    f = 0 if lo==hi else min(1,max(0,(t-a['time'])/(b['time']-a['time'])))
    def p(s): return [s['transform']['position'][k] for k in ('X','Y','Z')]
    def q(s): return [s['transform']['orientation'][k] for k in ('i','j','k','r')]
    pos = [x*(1-f)+y*f for x,y in zip(p(a),p(b))]
    qa,qb = q(a),q(b)
    if sum(x*y for x,y in zip(qa,qb))<0: qb = [-x for x in qb]
    quat = [x*(1-f)+y*f for x,y in zip(qa,qb)]
    norm = math.sqrt(sum(x*x for x in quat)); quat = [x/norm for x in quat]
    return {n:add(pos,rotate(quat,v)) for n,v in points.items()}


def apply(points,transform):
    q = yaw_quat(transform['yaw'])
    return {n:add(transform['position'],rotate(q,p)) for n,p in points.items()}


def fit(source,target,bones):
    # Least-squares rigid alignment constrained to bed yaw; retain world-up.
    s = [sum(source[n][k] for n in bones)/len(bones) for k in range(3)]
    t = [sum(target[n][k] for n in bones)/len(bones) for k in range(3)]
    dot = sum((source[n][0]-s[0])*(target[n][0]-t[0])+(source[n][1]-s[1])*(target[n][1]-t[1]) for n in bones)
    cross = sum((source[n][0]-s[0])*(target[n][1]-t[1])-(source[n][1]-s[1])*(target[n][0]-t[0]) for n in bones)
    angle = math.degrees(math.atan2(cross,dot))
    rs = rotate(yaw_quat(angle),s)
    return {'position':[t[k]-rs[k] for k in range(3)],'yaw':angle}


mesh_path = WORK/'raw/neomilitary_single_bed_a.glb'
triangles = glb_mesh(mesh_path)
poses = {g:Pose(next((WORK/'raw').rglob(f'*player_{g}.anims.glb'))) for g in ('female','male')}
down = {g:pose_with_motion(p,12,9.73333359) for g,p in poses.items()}
up = {g:pose_with_motion(p,22,0) for g,p in poses.items()}
average = lambda samples: {n:[statistics.mean(p[n][k] for p in samples.values()) for k in range(3)] for n in next(iter(samples.values()))}
mean_down,mean_up = average(down),average(up)
feet = [statistics.mean(mean_down[n][k] for n in ('LeftToeBase','RightToeBase')) for k in range(3)]
axis = math.atan2(mean_down['Head'][1]-feet[1],mean_down['Head'][0]-feet[0])
down_yaw = -90-math.degrees(axis)  # head points toward the pillow at bed -Y
head = rotate(yaw_quat(down_yaw),mean_down['Head'])
placement = {'position':[-head[0],-.93-head[1],0],'yaw':down_yaw}
flat = apply(mean_down,placement)
# The lower shoulder is a stable contact in this side-sleep clip. 45mm is an
# explicit skin-clearance estimate, not the mesh's 625mm overall bounding height.
shoulder = flat['LeftArm']
placement['position'][2] = surface(triangles,shoulder[0],shoulder[1])+.045-shoulder[2]
target = apply(mean_down,placement)
getup = fit(mean_up,target,['Hips','Spine3','Head'])
# A direct tagged-entity marker supplies the bed reference frame. The old
# empirical yaw/translation compensated for actor-relative playback, so they
# must not be carried into the newly absolute bed frame.
idle_name = 'q001_01_wakeup__lie_bed__turn90__01'
idle_poses = {g:p.sample(idle_name,0) for g,p in poses.items()}
idle_transform = fit(average(idle_poses),target,['Hips','Spine3','Head'])
profile = {'schema':4,'basis':'direct bed entity tag; pillow -Y; Z-up; independent of player approach',
    'down':placement,'idle':idle_transform,'up':getup,'head_target':[0,-.93],
    'idle_clip':idle_name,'exit':{'position':[-1.15,.1,0],'yaw':-90},
    'anchor':{'tag':'aaj_lab_bed_anchor_v1','type':'Entity','isMounted':False},
    'skin_clearance_estimate':.045,'mesh_surface_at_lower_shoulder':surface(triangles,shoulder[0],shoulder[1]),
    'sources':{p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in [mesh_path,VANILLA,
        ROOT/'tools/align_native_sleep.py',ROOT/'tools/sleep_pose.py',*sorted((WORK/'raw').rglob('*.anims.glb'))]}}
evidence = {'status':'passed','runtime_verified':False,'profile':profile,'genders':{}}
rig_path = next((ROOT/'.reference/sleep-alignment-rig-json').glob('*.json'))
rig = json.loads(rig_path.read_text())['Data']['RootChunk']
base_bone = rig['boneTransforms'][1]
assert all(abs(base_bone['Translation'][k])<1e-7 for k in ('X','Y','Z'))
# Rig base rotation and the entity Base slot each rotate 180 about the same
# axis, cancelling; the extracted mesh's local basis equals the entity basis.
from sleep_pose import qmul
qbase = [base_bone['Rotation'][k] for k in ('i','j','k','r')]
entity = json.loads((ROOT/'.reference/native-json/int_furniture_002__neomilitary_single_bed_a.ent.json').read_text())['Data']['RootChunk']
slot = next(c for c in entity['compiledData']['Data']['Chunks'] if c['$type']=='entSlotComponent')['slots'][0]
combined = qmul(qbase,[slot['relativeRotation'][k] for k in ('i','j','k','r')])
assert max(abs(x) for x in combined[:3])<1e-6 and abs(abs(combined[3])-1)<1e-6
preview = {'triangles':triangles,'genders':{}}
for gender,pose in poses.items():
    end = apply(down[gender],placement); begin = apply(up[gender],getup)
    errors = {n:math.dist(end[n],begin[n]) for n in ('Hips','Spine3','Head')}
    assert max(errors.values())<.025, (gender,errors)
    for points in (end,begin):
        for n in ('Head','Hips','Spine3','LeftFoot','RightFoot','LeftToeBase','RightToeBase','LeftHand','RightHand'):
            x,y,z = points[n]
            assert -.55<x<.55 and -1.09<y<1.05, (gender,n,points[n])
            assert z>.43, (gender,n,'bone below mattress support',z)
    stand = apply(pose_with_motion(pose,22,9.60000038),getup)
    entry = apply(pose_with_motion(pose,12,0),placement)
    assert all(abs(stand[n][0])>.85 for n in ('LeftFoot','RightFoot'))
    assert all(abs(entry[n][0])>.75 for n in ('LeftFoot','RightFoot'))
    idle_begin = apply(idle_poses[gender],idle_transform)
    idle_end = apply(pose.sample(idle_name,3),idle_transform)
    idle_seam = {n:math.dist(end[n],idle_begin[n]) for n in errors}
    assert max(idle_seam.values())<.001
    assert max(math.dist(idle_begin[n],idle_end[n]) for n in errors)<.001
    assert max(math.dist(idle_end[n],begin[n]) for n in errors)<.025
    # Same local poses must remain on the bed after arbitrary yaw/translation.
    for angle in (0,37,90,180,-90):
        world = {'position':[123,-45,17],'yaw':angle}
        for n,p in end.items():
            w = apply({n:p},world)[n]
            back = rotate(yaw_quat(-angle),[w[k]-world['position'][k] for k in range(3)])
            assert math.dist(back,p)<1e-10
        exit_world = apply({'root':profile['exit']['position']},world)['root']
        back = rotate(yaw_quat(-angle),[exit_world[k]-world['position'][k] for k in range(3)])
        assert back[0]<-.9 and abs(back[2])<1e-10
    evidence['genders'][gender] = {'torso_seam_error_m':errors,'lying_head':end['Head'],
        'idle_seam_error_m':idle_seam,'idle_end_to_getup_error_m':{n:math.dist(idle_end[n],begin[n]) for n in errors},
        'lying_hips':end['Hips'],'entry_feet':{n:entry[n] for n in ('LeftFoot','RightFoot')},
        'standing_feet':{n:stand[n] for n in ('LeftFoot','RightFoot')}}
    preview['genders'][gender] = {'entry':entry,'lying':end,'getup_start':begin,'exit':stand}
(ROOT/'resources/native-lab/sleep_alignment.json').write_text(json.dumps(profile,indent=2)+'\n',encoding='utf-8')
(WORK/'validation.json').write_text(json.dumps(evidence,indent=2),encoding='utf-8')
(WORK/'preview.json').write_text(json.dumps(preview),encoding='utf-8')
print(json.dumps(evidence,indent=2))
