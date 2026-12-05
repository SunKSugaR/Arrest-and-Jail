"""Check the native arm overlay on both player skeletons, without claiming live acceptance."""
import hashlib
import json
import math
import re
import struct
import subprocess
from pathlib import Path
from retarget_handcuffs import CLIP
from build_handcuffs import decode
from handcuff_pose import (Pose, corrected_locals, arm_twist, native_clavicles, RING_CENTER, RING_SCALE,
                           MAX_ARM_TWIST)
from sleep_pose import add, rotate
from release import DEFAULT_GAME

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / 'build/restraint-correction'


def angle(a, b, c):
    u = [x-y for x,y in zip(a,b)]
    v = [x-y for x,y in zip(c,b)]
    return math.degrees(math.acos(max(-1, min(1, sum(x*y for x,y in zip(u,v)) /
                           math.sqrt(sum(x*x for x in u)*sum(x*x for x in v))))))


def main():
    binary_dir = ROOT / 'build/handcuffs/archive/aaj/restraints'
    raw_dir = ROOT / 'build/handcuffs/raw'
    raw_dir.mkdir(parents=True, exist_ok=True)
    for gender in ('female', 'male'):
        for stale in raw_dir.rglob(f'back_cuffs_{gender}.anims.glb'):
            stale.unlink()
    subprocess.run([str(ROOT / '.tools/dotnet/dotnet.exe'),
                    str(ROOT / '.tools/wolvenkit10/WolvenKit.CLI.dll'), 'export',
                    *[str(binary_dir / f'back_cuffs_{g}.anims') for g in ('female', 'male')],
                    '-o', str(raw_dir), '-gp', str(DEFAULT_GAME)], check=True, capture_output=True)
    source_path = next((WORK / 'raw').rglob('q003*.anims.glb'))
    native = Pose(source_path)
    clip = next(a for a in native.g['animations'] if a['name'] == 'stand__2h_cuffed_back__01')
    duration = max(native.accessor(s['input'])[-1][0] for s in clip['samplers'])
    branches = set()

    def branch(i):
        branches.add(native.g['nodes'][i]['name'])
        for child in native.g['nodes'][i].get('children', []):
            branch(child)
    graph = json.loads((ROOT / 'build/handcuffs/verify/back_cuffs.animgraph.json').read_text(encoding='utf-8-sig'))
    graph = graph['Data']['RootChunk']
    root = next(n['Data'] for n in graph['nodesToInit'] if n.get('HandleId') == graph['rootNode']['HandleRefId'])
    overlay = root['nodes'][0]['Data']['node']['node']['Data']
    roots = [bone['transformIndex']['name']['$value'] for bone in overlay['blendMethod']['Data']['bones']]
    assert roots == ['LeftShoulder', 'RightShoulder']
    for name in roots:
        branch(native.names[name])
    report = {'status': 'passed', 'runtime_verified': False, 'duration': duration, 'genders': {},
              'limitations': ['Bone origins only, not skin or clothing clearance.',
                              'Does not prove graph loading, bone-slot binding, locomotion or third-person mod compatibility.']}
    paths = [source_path, Path(__file__), ROOT/'tools/handcuff_pose.py', ROOT/'tools/sleep_pose.py']
    binding = ROOT / 'r6/scripts/ArrestAndJail/HandcuffAnimation.reds'
    paths.append(binding)
    script = binding.read_text(encoding='utf-8')
    rotation = [float(x) for x in re.search(r'mesh\.SetLocalOrientation\(new Quaternion\(([^)]+)\)', script)[1].split(',')]
    mounts = {}
    for side, sign in [('Left', 1), ('Right', -1)]:
        offset = float(re.search(rf'this\.Ring\(n"{side}Hand", ([-.0-9]+)\)', script)[1])
        hinge = add([offset, 0, 0], rotate(rotation, [sign*RING_CENTER*RING_SCALE, 0, 0]))
        mounts[side] = [hinge[0], hinge[2], -hinge[1]]  # RED to glTF
    hinge_mesh = json.loads((ROOT / 'build/handcuffs/verify/cuff_hinge.mesh.json').read_text(encoding='utf-8-sig'))
    root = hinge_mesh['Data']['RootChunk']
    assert [b['$value'] for b in root['boneNames']] == ['LeftHand', 'RightHand']
    for side, matrix in zip(mounts, root['boneRigMatrices']):
        t = matrix['W']
        assert math.dist([t['X'], t['Z'], -t['Y']], mounts[side]) < 1e-6
        for i, axis in enumerate('XYZ'):
            basis = [float(k == i) for k in range(3)]
            assert math.dist(rotate(rotation, basis), [matrix[axis][k] for k in 'XYZ']) < 1e-6
    _, header, buf = decode(hinge_mesh)
    for chunk in header['renderChunkInfos']:
        assert chunk['vertexFactory'] == 3
        start = header['indexBufferOffset'] + chunk['chunkIndices']['teOffset']
        indices = struct.unpack_from('<'+'H'*chunk['numIndices'], buf, start)
        stream = chunk['chunkVertices']['byteOffsets']['Elements'][0]
        weights = [struct.unpack_from('4B', buf, stream+i*16+12) for i in indices]
        assert all(sum(w) == 255 for w in weights)
        if chunk['lodMask'] == 1 and len(indices) > 100:
            assert (255,0,0,0) in weights and (0,255,0,0) in weights
    for gender in ('female', 'male'):
        path = next((ROOT / 'build/sleep-alignment/raw').rglob(f'*player_{gender}.anims.glb'))
        paths.append(path)
        player = Pose(path)
        # Test the emitted CR2W after WolvenKit decodes its actual joint indices.
        # Never rename/remap these channels: that hid the original runtime bug.
        actual_path = next(raw_dir.rglob(f'back_cuffs_{gender}.anims.glb'))
        actual = Pose(actual_path)
        assert actual.g['skins'][0]['extras']['boneNames'] == player.g['skins'][0]['extras']['boneNames']
        actual_clip = next(a for a in actual.g['animations'] if a['name'] == CLIP)
        actual_clip['channels'] = [c for c in actual_clip['channels']
                                   if actual.g['nodes'][c['target']['node']]['name'] in branches]
        times = [duration*round(i*65535/502)/65535 for i in range(503)]
        samples = [actual.sample(CLIP, t) for t in times]
        expected = []
        for t in times:
            local, _ = corrected_locals(native, player, t)
            world = player.world_transforms(local)
            expected.append({n:[p[0],-p[2],p[1]] for n,i in player.names.items()
                             for p,_,_ in [world[i]]})
        max_error = max(math.dist(a[n], b[n]) for a,b in zip(samples,expected) for n in branches)
        assert max_error < .0002, (gender, 'decoded animation differs from authored rotations', max_error)
        # Verify proportions directly against the player's rig, not the NPC.
        max_hinge_span = 0
        max_arm_twist = 0
        max_wrist_pronation = 0
        clavicles = native_clavicles(native)
        for t in times:
            source = native.local_transforms(clip['name'], t)
            local = actual.local_transforms(CLIP, t)
            for name in branches:
                ref = player.g['nodes'][player.names[name]]
                position, rotation, scale = local[actual.names[name]]
                assert math.dist(position, ref.get('translation', [0,0,0])) < 1e-6, (gender, name, 'bone translated')
                assert math.dist(scale, ref.get('scale', [1,1,1])) < 1e-6, (gender, name, 'bone scaled')
                if name.endswith('Hand') or name.endswith('Shoulder'):
                    src = (source[native.names[name]][1] if name.endswith('Hand')
                           else clavicles[name[:-len('Shoulder')]])
                    cosine = abs(sum(a*b for a,b in zip(rotation, src))) / math.sqrt(
                        sum(a*a for a in rotation)*sum(b*b for b in src))
                    delta = math.degrees(2 * math.acos(min(1, cosine)))
                    # Wrists take back part of the unwound upper-arm roll.
                    limit = 25 if name.endswith('Hand') else .05
                    assert delta < limit, (gender, name, 'native local rotation changed', delta)
                    max_wrist_pronation = max(max_wrist_pronation, delta if name.endswith('Hand') else 0)
            for side in ('Left', 'Right'):
                twist, _ = arm_twist(actual, local, side)
                max_arm_twist = max(max_arm_twist, abs(twist))
            world = actual.world_transforms(local)
            pivots = []
            for side, offset in mounts.items():
                pos, rot, _ = world[actual.names[side+'Hand']]
                pivots.append(add(pos, rotate(rot, offset)))
            assert pivots[0][0] < pivots[1][0], (gender, 'cuff locks cross', t)
            max_hinge_span = max(max_hinge_span, math.dist(*pivots))
        # Excess humeral roll tore garments at the rear shoulder in 0.9.13.
        assert max_arm_twist < MAX_ARM_TWIST + .5, (gender, 'upper arm roll', max_arm_twist)
        assert max_hinge_span < .40, (gender, 'hinge extension', max_hinge_span)
        # Conservative reference-pose clearance: finger origins must be behind
        # a 14 cm rear torso plane relative to Spine3. This is not clothing mesh
        # collision and cannot certify custom body shapes, coats or crouching.
        hand_bones = [n for n in branches if 'Hand' in n]
        clearance = min(p['Spine3'][1] - p[n][1] - .14 for p in samples for n in hand_bones)
        assert clearance > .005, (gender, 'hand penetrates rear torso envelope', clearance)
        finger_distances = [math.dist(p[name], p[side+'Hand']) for p in samples
                            for side in ('Left','Right') for name in branches
                            if name.startswith(side+'Hand') and name not in (side+'Hand', side+'HandEnd')]
        assert max(finger_distances) < .22, (gender, 'stretched fingers', max(finger_distances))
        paths.append(binary_dir / f'back_cuffs_{gender}.anims')
        hinges = [angle(p[side+'Arm'], p[side+'ForeArm'], p[side+'Hand'])
                  for p in samples for side in ('Left', 'Right')]
        distances = [math.dist(p['LeftHand'], p['RightHand']) for p in samples]
        pitches = []
        for p in samples:
            for side, inward in [('Left', 1), ('Right', -1)]:
                shoulder, elbow, wrist = [p[side+n] for n in ('Arm', 'ForeArm', 'Hand')]
                pitches.append(math.degrees(math.atan2(shoulder[1]-elbow[1], shoulder[2]-elbow[2])))
                assert .05 < inward*(elbow[0]-shoulder[0]) < .065, (gender, side, 'upper arm adduction')
                assert .01 < inward*(wrist[0]-elbow[0]) < .025, (gender, side, 'forearm taper')
        assert 15 < min(pitches) and max(pitches) < 28, (gender, 'upper arm rearward pitch', min(pitches), max(pitches))
        # Unwinding the upper-arm roll leaves about 2 degrees more elbow bend.
        assert min(hinges) > 165 and max(hinges) < 175, (min(hinges), max(hinges))
        lengths = {}
        for side in ('Left', 'Right'):
            for a,b in [('Arm', 'ForeArm'), ('ForeArm', 'Hand')]:
                ds = [math.dist(p[side+a],p[side+b]) for p in samples]
                assert max(ds)-min(ds) < .001
                lengths[side+a] = [min(ds), max(ds)]
        for bone in ('Hips', 'LeftFoot', 'RightFoot', 'Head'):
            assert all(math.dist(samples[0][bone], p[bone]) < 1e-7 for p in samples)
        report['genders'][gender] = {'samples': len(samples), 'elbow_interior_degrees': [min(hinges), max(hinges)],
                                    'decoded_bone_error_metres': max_error,
                                    'max_hinge_span_metres': max_hinge_span,
                                    'max_upper_arm_roll_degrees': max_arm_twist,
                                    'max_wrist_pronation_degrees': max_wrist_pronation,
                                    'upper_arm_rearward_degrees': [min(pitches), max(pitches)],
                                    'rear_torso_envelope_clearance_metres': clearance,
                                    'max_finger_distance_from_wrist_metres': max(finger_distances),
                                    'wrist_distance_metres': [min(distances), max(distances)],
                                    'bone_lengths_metres': lengths,
                                    'loop_wrist_delta_metres': {s: math.dist(samples[0][s+'Hand'], samples[-1][s+'Hand']) for s in ('Left','Right')}}
    report['sources'] = {p.relative_to(ROOT).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest() for p in paths}
    (WORK / 'pose-validation.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
    print(json.dumps({k:v for k,v in report.items() if k != 'sources'}, indent=2))


if __name__ == '__main__':
    main()
