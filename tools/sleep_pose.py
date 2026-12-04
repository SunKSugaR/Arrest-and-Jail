"""Sample original WolvenKit-exported player GLBs in RED (Z-up) coordinates.

Developer-only geometry helper; it neither edits animations nor accesses a game process.
WolvenKit exports RED (x,y,z) as glTF (x,z,-y), without extracted root motion.
"""
import bisect
import json
import math
import struct
from pathlib import Path


def add(a, b): return [x+y for x,y in zip(a,b)]
def mul(a, b): return [x*y for x,y in zip(a,b)]
def qmul(a, b):
    x,y,z,w = a; i,j,k,r = b
    return [w*i+x*r+y*k-z*j, w*j-x*k+y*r+z*i, w*k+x*j-y*i+z*r, w*r-x*i-y*j-z*k]
def rotate(q, p): return qmul(qmul(q, [*p,0]), [-q[0],-q[1],-q[2],q[3]])[:3]
def yaw_quat(degrees):
    a = math.radians(degrees)/2
    return [0,0,math.sin(a),math.cos(a)]
def yaw(q): return math.degrees(math.atan2(2*(q[3]*q[2]+q[0]*q[1]),1-2*(q[1]**2+q[2]**2)))


class Pose:
    def __init__(self, path):
        raw = Path(path).read_bytes()
        size, kind = struct.unpack_from('<II', raw, 12)
        assert kind == 0x4e4f534a
        self.g = json.loads(raw[20:20+size])
        bsize, bkind = struct.unpack_from('<II', raw, 20+size)
        assert bkind == 0x004e4942
        self.binary = raw[28+size:28+size+bsize]
        self.cache = {}
        self.parents = {c:i for i,n in enumerate(self.g['nodes']) for c in n.get('children',[])}
        self.names = {n['name']:i for i,n in enumerate(self.g['nodes'])}

    def accessor(self, ident):
        if ident not in self.cache:
            a = self.g['accessors'][ident]; v = self.g['bufferViews'][a['bufferView']]
            assert a['componentType'] == 5126
            width = {'SCALAR':1,'VEC3':3,'VEC4':4}[a['type']]
            offset = v.get('byteOffset',0)+a.get('byteOffset',0)
            stride = v.get('byteStride',width*4)
            self.cache[ident] = [struct.unpack_from('<'+'f'*width,self.binary,offset+i*stride) for i in range(a['count'])]
        return self.cache[ident]

    def sample(self, clip, time):
        anim = next(a for a in self.g['animations'] if a['name']==clip)
        locals_ = {i:(list(n.get('translation',[0,0,0])),list(n.get('rotation',[0,0,0,1])),list(n.get('scale',[1,1,1])))
            for i,n in enumerate(self.g['nodes'])}
        for ch in anim['channels']:
            s = anim['samplers'][ch['sampler']]
            assert s.get('interpolation','LINEAR') in ('LINEAR','STEP')
            ts = [x[0] for x in self.accessor(s['input'])]; vs = self.accessor(s['output'])
            lo = max(0,min(len(ts)-1,bisect.bisect_right(ts,time)-1)); hi = min(lo+1,len(ts)-1)
            f = 0 if hi==lo or s.get('interpolation')=='STEP' else max(0,min(1,(time-ts[lo])/(ts[hi]-ts[lo])))
            a,b = vs[lo],vs[hi]; path = ch['target']['path']
            if path=='rotation' and sum(x*y for x,y in zip(a,b))<0: b = [-x for x in b]
            value = [x*(1-f)+y*f for x,y in zip(a,b)]
            if path=='rotation': value = [x/math.sqrt(sum(y*y for y in value)) for x in value]
            locals_[ch['target']['node']][{'translation':0,'rotation':1,'scale':2}[path]][:] = value
        world = {}
        def global_(i):
            if i not in world:
                p,q,s = locals_[i]
                if i in self.parents:
                    pp,pq,ps = global_(self.parents[i])
                    p,q,s = add(pp,rotate(pq,mul(ps,p))),qmul(pq,q),mul(ps,s)
                world[i] = p,q,s
            return world[i]
        # Convert glTF Y-up back to RED Z-up. Return bone origins, not skin surfaces.
        return {name:[p[0],-p[2],p[1]] for name,i in self.names.items() for p,_,_ in [global_(i)]}


if __name__ == '__main__':
    root = Path(__file__).resolve().parents[1]
    clips = ['q001_01_wakeup__stand__2h_on_sides__01__to__lie_bed__turn90__01',
        'q001_01_wakeup__lie_bed__01__to__stand__2h_on_sides__turn90__01']
    for p in (root/'build/sleep-alignment/raw').rglob('*.glb'):
        pose = Pose(p)
        print(p.name)
        for clip,duration in zip(clips,[9.73333359,9.60000038]):
            for t in [0,duration]:
                pts = pose.sample(clip,t)
                print(clip,t,{n:[round(v,4) for v in pts[n]] for n in ['Root','Trajectory','Hips','Head','Spine3','LeftFoot','RightFoot']})
