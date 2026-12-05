"""Check actual native bed triangles and sampled sleep bones against severe walls.

Uses existing local exports; never rewrites the validated sleep resources.
"""
import hashlib
import json
import math
from pathlib import Path
from sleep_pose import Pose, add, rotate, yaw_quat

ROOT=Path(__file__).resolve().parents[1]
manifest=json.loads((ROOT/'assets/severe_cell/manifest.json').read_text())
alignment=json.loads((ROOT/'resources/native-lab/sleep_alignment.json').read_text())
for name,digest in alignment['sources'].items():
    assert hashlib.sha256((ROOT/name).read_bytes()).hexdigest()==digest,name
scene=json.loads((ROOT/'.reference/native-json/mq000_01_apartment.scene.json').read_text())['Data']['RootChunk']
nodes={n['Data']['nodeId']['id']:n['Data'] for n in scene['sceneGraph']['Data']['graph']}
anchor=manifest['native_bed_anchor']

def placed(point,transform):
    return add(transform['position'],rotate(yaw_quat(transform['yaw']),point))

def in_room(point,margin):
    assert -2+margin<point[0]<2-margin and -1.8+margin<point[1]<1.8-margin,point
    assert point[2]<3.1-margin,point

def motion(event,t):
    samples=event['rootMotionData']['trajectoryLOD']
    hi=next((i for i,s in enumerate(samples) if s['time']>=t),len(samples)-1)
    lo=max(0,hi-1);a,b=samples[lo],samples[hi]
    f=0 if lo==hi else min(1,max(0,(t-a['time'])/(b['time']-a['time'])))
    pos=[[s['transform']['position'][k] for k in 'XYZ'] for s in (a,b)]
    qa,qb=([s['transform']['orientation'][k] for k in ('i','j','k','r')] for s in (a,b))
    if sum(x*y for x,y in zip(qa,qb))<0:qb=[-x for x in qb]
    q=[x*(1-f)+y*f for x,y in zip(qa,qb)];norm=math.sqrt(sum(x*x for x in q))
    return [x*(1-f)+y*f for x,y in zip(*pos)],[x/norm for x in q]

bed_transform={'position':anchor[:3],'yaw':anchor[3]}
preview=json.loads((ROOT/'build/sleep-alignment/preview.json').read_text())
for tri in preview['triangles']:
    for vertex in tri:in_room(placed(vertex,bed_transform),.02)
bones=['Hips','Spine3','Head','LeftHand','RightHand','LeftFoot','RightFoot','LeftToeBase','RightToeBase']
samples_checked=0;minimum=100
for gender in ('female','male'):
    pose=Pose(next((ROOT/'build/sleep-alignment/raw').rglob(f'*player_{gender}.anims.glb')))
    for ident,key,duration in ((12,'down',9.73333359),(22,'up',9.60000038),(None,'idle',3)):
        event=nodes[ident]['events'][0]['Data'] if ident else None
        clip=event['animName']['Data']['unk1'][0]['$value'] if event else alignment['idle_clip']
        for i in range(121):
            t=duration*i/120;points=pose.sample(clip,t)
            if event:
                p,q=motion(event,t);points={n:add(p,rotate(q,v)) for n,v in points.items()}
            for bone in bones:
                world=placed(placed(points[bone],alignment[key]),bed_transform)
                in_room(world,.10)
                minimum=min(minimum,2-abs(world[0]),1.8-abs(world[1]),3.1-world[2])
                samples_checked+=1
report=dict(status='passed',bone_samples=samples_checked,minimum_wall_or_ceiling_clearance_m=minimum,
            scope='Original bed triangles and 121 samples per clip/gender of key bone origins, with 0.10m margin; not runtime collision or skin verification',
            sources={n:hashlib.sha256((ROOT/n).read_bytes()).hexdigest() for n in ('assets/severe_cell/manifest.json','resources/native-lab/sleep_alignment.json')})
(ROOT/'build/severe-sleep-validation.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print(json.dumps(report,indent=2))
