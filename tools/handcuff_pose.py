"""Fit the native cuffed arm branches to the player by rotating at the shoulders."""
import bisect
import math
from sleep_pose import Pose as BasePose, qmul, rotate, mul, add


def sub(a, b): return [x-y for x, y in zip(a, b)]
def scale(a, s): return [x*s for x in a]
def dot(a, b): return sum(x*y for x, y in zip(a, b))
def unit(a): return scale(a, 1 / math.sqrt(dot(a, a)))
def inverse(q): return [-q[0], -q[1], -q[2], q[3]]


def between(a, b):
    a, b = unit(a), unit(b)
    cross = [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]]
    assert dot(a, b) > -.9999, 'ambiguous 180-degree arm correction'
    return unit([*cross, 1+dot(a, b)])


RING_CENTER = .084  # native prop, metres from hinge to wrist opening
RING_SCALE = 1.12
WRIST_OFFSET = .008  # towards the fingers from the hand bone


def hinge_from_hand(world, player, side, sign):
    position, rotation, _ = world[player.names[side+'Hand']]
    # In RED the ring's +X (toward the left ring's lock) maps to wrist -Y.
    # Convert the wrist-local offset to glTF before composing the transforms.
    offset = [sign * WRIST_OFFSET, 0, sign * RING_CENTER * RING_SCALE]
    return add(position, rotate(rotation, offset))


# Upper-arm roll about the humerus, from the player's bind pose. The player
# animation rig has no upper-arm roll helpers, so excess roll collapses the
# rear shoulder skin and tears garments. The native cuffed NPC clip uses ~65.
MAX_ARM_TWIST = 62
# Share of the removed upper-arm roll returned at the wrist as pronation.
WRIST_TWIST_SHARE = .4


def axis_angle(axis, degrees):
    half = math.radians(degrees) / 2
    return [*scale(unit(axis), math.sin(half)), math.cos(half)]


def arm_twist(player, pose, side):
    """Signed roll of the upper arm about its own axis, relative to bind pose."""
    arm = player.names[side+'Arm']
    axis = unit(player.g['nodes'][player.names[side+'ForeArm']]['translation'])
    delta = qmul(inverse(player.g['nodes'][arm].get('rotation', [0, 0, 0, 1])), pose[arm][1])
    return math.degrees(2 * math.atan2(dot(delta[:3], axis), delta[3])), axis


def taper_forearms(player, pose):
    # Let the forearms taper gently from the wider elbows toward the cuffs.
    world = player.world_transforms(pose)
    for side, inward in [('Left', 1), ('Right', -1)]:
        forearm = player.names[side+'ForeArm']
        lower = sub(world[player.names[side+'Hand']][0], world[forearm][0])
        sagittal = unit([0, lower[1], lower[2]])
        tilt = math.radians(3.5 * inward)
        direction = [math.sin(tilt), sagittal[1]*math.cos(tilt), sagittal[2]*math.cos(tilt)]
        swing = between(lower, direction)
        parent_rotation = world[player.parents[forearm]][1]
        pose[forearm][1][:] = qmul(inverse(parent_rotation), qmul(swing, world[forearm][1]))


def native_clavicles(native):
    """Static clavicle retraction from the first native frame."""
    source = native.local_transforms('stand__2h_cuffed_back__01', 0)
    return {side: list(source[native.names[side+'Shoulder']][1]) for side in ('Left', 'Right')}


def corrected_locals(native, player, time):
    source = native.local_transforms('stand__2h_cuffed_back__01', time)
    pose = {i: (list(n.get('translation', [0, 0, 0])), list(n.get('rotation', [0, 0, 0, 1])),
                list(n.get('scale', [1, 1, 1]))) for i, n in enumerate(player.g['nodes'])}
    # Retain finger motion, but never transplant NPC translations or scale.
    branches = set()
    def visit(i):
        branches.add(i)
        for child in player.g['nodes'][i].get('children', []): visit(child)
    for side in ('Left', 'Right'): visit(player.names[side+'Arm'])
    for i in branches:
        name = player.g['nodes'][i]['name']
        if name in native.names:
            pose[i][1][:] = source[native.names[name]][1]
    # Pull the shoulder blades back and down as in the native clip. This is a
    # constant, so running still cannot swing the wrists apart.
    for side, rotation in native_clavicles(native).items():
        pose[player.names[side+'Shoulder']][1][:] = rotation
    # In this rig Shoulder is the clavicle. Arm pivots at the humeral head.
    # Each half of the hinge can swing on a sphere around its shoulder.
    # Select the point on their common circle nearest the rear waist. This
    # lets the two locks meet with their original forearm and wrist rotations.
    world = player.world_transforms(pose)
    sides = ('Left', 'Right')
    starts = [world[player.names[s+'Arm']][0] for s in sides]
    hinges = [hinge_from_hand(world, player, s, sign) for s, sign in zip(sides, (1, -1))]
    left_radius, right_radius = [math.dist(a, b) for a, b in zip(starts, hinges)]
    span = math.dist(*starts)
    assert abs(left_radius-right_radius) < span < left_radius+right_radius
    axis = unit(sub(starts[1], starts[0]))
    along = (left_radius**2 - right_radius**2 + span**2) / (2 * span)
    center = add(starts[0], scale(axis, along))
    waist = add(world[player.names['Spine3']][0], [0, -.24, .24])
    toward = sub(waist, center)
    radial = unit(sub(toward, scale(axis, dot(toward, axis))))
    target = add(center, scale(radial, math.sqrt(left_radius**2 - along**2)))
    for side, start, hinge in zip(sides, starts, hinges):
        arm = player.names[side+'Arm']
        shoulder = player.parents[arm]
        swing = between(sub(hinge, start), sub(target, start))
        pose[arm][1][:] = qmul(inverse(world[shoulder][1]), qmul(swing, world[arm][1]))
    # In rear view the upper arms form the two branches of the Y.
    world = player.world_transforms(pose)
    for side in sides:
        arm = player.names[side+'Arm']
        forearm = player.names[side+'ForeArm']
        upper = sub(world[forearm][0], world[arm][0])
        pitch = math.atan2(upper[2], -upper[1]) - math.radians(20)
        side_sign = 1 if side == 'Left' else -1
        lateral = math.radians(11.5 * side_sign)
        direction = [math.sin(lateral), -math.cos(lateral)*math.cos(pitch),
                     math.cos(lateral)*math.sin(pitch)]
        # Retain the rearward roll that clears the fingers past the lower back.
        half_roll = math.radians(20 * side_sign) / 2
        roll = [*scale(direction, math.sin(half_roll)), math.cos(half_roll)]
        swing = qmul(roll, between(upper, direction))
        pose[arm][1][:] = qmul(inverse(world[player.parents[arm]][1]), qmul(swing, world[arm][1]))
        elbow = pose[forearm][1]
        if elbow[3] < 0:
            elbow[:] = scale(elbow, -1)
        half_angle = math.acos(max(-1, min(1, elbow[3]))) * .35
        elbow[:] = [*scale(unit(elbow[:3]), math.sin(half_angle)), math.cos(half_angle)]
    taper_forearms(player, pose)
    # Unwind the excess upper-arm roll. Return part of it at the wrist so the
    # palms keep facing the cuffs, then restore the forearm line.
    for side in sides:
        twist, axis = arm_twist(player, pose, side)
        excess = twist - max(-MAX_ARM_TWIST, min(MAX_ARM_TWIST, twist))
        arm, hand = player.names[side+'Arm'], player.names[side+'Hand']
        pose[arm][1][:] = qmul(pose[arm][1], axis_angle(axis, -excess))
        forearm_axis = player.g['nodes'][hand]['translation']
        pose[hand][1][:] = qmul(axis_angle(forearm_axis, -excess * WRIST_TWIST_SHARE), pose[hand][1])
    taper_forearms(player, pose)
    return pose, branches


class Pose(BasePose):
    def local_transforms(self, clip, time):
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
        return locals_

    def world_transforms(self, locals_):
        world = {}
        def global_(i):
            if i not in world:
                p,q,s = locals_[i]
                if i in self.parents:
                    pp,pq,ps = global_(self.parents[i])
                    p,q,s = add(pp,rotate(pq,mul(ps,p))),qmul(pq,q),mul(ps,s)
                world[i] = p,q,s
            return world[i]
        for i in locals_:
            global_(i)
        return world

    def sample(self, clip, time):
        world = self.world_transforms(self.local_transforms(clip, time))
        # Convert glTF Y-up back to RED Z-up. Return bone origins, not skin surfaces.
        return {name:[p[0],-p[2],p[1]] for name,i in self.names.items() for p,_,_ in [world[i]]}

