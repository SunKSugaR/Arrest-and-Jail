"""Check the native arm overlay on both player skeletons, without claiming live acceptance."""
import hashlib
import json
import math
import re
import subprocess
from pathlib import Path
from retarget_handcuffs import CLIP, PAPERDOLL_RIGS, cuff_rig
from build_handcuffs import SOURCE, decode
from handcuff_pose import (Pose, corrected_locals, arm_twist, native_clavicles, RING_CENTER, RING_SCALE,
                           MAX_ARM_TWIST, unit, dot)
from sleep_pose import add, rotate
from release import DEFAULT_GAME
import build_cache

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / 'build/restraint-correction'


def angle(a, b, c):
    u = [x-y for x,y in zip(a,b)]
    v = [x-y for x,y in zip(c,b)]
    return math.degrees(math.acos(max(-1, min(1, sum(x*y for x,y in zip(u,v)) /
                           math.sqrt(sum(x*x for x in u)*sum(x*x for x in v))))))


def validate_hinge(script, variants, ticks, raw_dir, branches, binary_dir, paths):
    # Reconstruct the physical pin from the vanilla rig and the mounts used
    # by the game, independently of the author's hand constraint.
    rig_path = ROOT / '.reference/restraints/json/int_misc_002__handcuffs_a.rig.json'
    paths.extend([rig_path, SOURCE])
    rig = json.loads(rig_path.read_text(encoding='utf-8-sig'))['Data']['RootChunk']
    pin = rig['boneTransforms'][[b['$value'] for b in rig['boneNames']].index('left_jnt')]['Translation']
    mount_code = script.split('private final func RingMount(')[1].split('private final func Hinge(')[0]
    quats = [[float(v) for v in match.split(',')] for match in re.findall(r'return new Quaternion\(([^)]+)\)', mount_code)]
    assert len(quats) == 4
    assert 'mesh.SetLocalOrientation(this.RingMount(hand, female))' in script
    assert 'let mesh = this.Ring(n"LeftHand", 0.008, female, slots)' in script
    mounts = {'female': (quats[0], quats[2]), 'male': (quats[1], quats[3])}
    _, source_header, _ = decode(json.loads(SOURCE.read_text(encoding='utf-8-sig')))
    for part, sign in [('left', 1), ('hinge', 1), ('right', -1)]:
        path = ROOT / f'build/handcuffs/verify/cuff_{part}.mesh.json'
        mesh = json.loads(path.read_text(encoding='utf-8-sig'))
        assert not mesh['Data']['RootChunk']['boneNames'], (part, 'expected rigid mesh')
        _, header, _ = decode(mesh)
        for axis in 'XYZ':
            shift = sign * RING_CENTER if axis == 'X' else 0
            assert abs(header['quantizationOffset'][axis] -
                       (source_header['quantizationOffset'][axis] + shift) * RING_SCALE) < 1e-6
            assert abs(header['quantizationScale'][axis] - source_header['quantizationScale'][axis] * RING_SCALE) < 1e-6
    hinge_times = sorted(ticks + [(a+b)/2 for a,b in zip(ticks, ticks[1:])])
    results = {}
    for variant in variants:
        actual = Pose(next(raw_dir.rglob(f'back_cuffs_{variant}.anims.glb')))
        anim = next(a for a in actual.g['animations'] if a['name'] == CLIP)
        anim['channels'] = [ch for ch in anim['channels'] if actual.g['nodes'][ch['target']['node']]['name'] in branches]
        gender = variant.split('_')[-1]
        pin_offsets, axes, normals = [], [], []
        for side, sign, mount in zip(('Left', 'Right'), (1, -1), mounts[gender]):
            offsets = {float(value) for value in re.findall(rf'this\.Ring\(n"{side}Hand", ([-.0-9]+),', script)}
            wrist_offset, = offsets
            point = [(pin['X'] + sign*RING_CENTER)*RING_SCALE, pin['Y']*RING_SCALE, pin['Z']*RING_SCALE]
            local = add([wrist_offset, 0, 0], rotate(mount, point))
            pin_offsets.append([local[0], local[2], -local[1]])
            axis = rotate(mount, [0, 1, 0])
            axes.append([axis[0], axis[2], -axis[1]])
            normal = rotate(mount, [0, 0, 1])
            normals.append([normal[0], normal[2], -normal[1]])
        gaps, skews, folds = [], [], []
        for t in hinge_times:
            world = actual.world_transforms(actual.local_transforms(CLIP, t))
            points, directions, ring_normals = [], [], []
            for side, offset, axis, normal in zip(('Left', 'Right'), pin_offsets, axes, normals):
                pos, rot, _ = world[actual.names[side+'Hand']]
                points.append(add(pos, rotate(rot, offset)))
                directions.append(unit(rotate(rot, axis)))
                ring_normals.append(unit(rotate(rot, normal)))
            gaps.append(math.dist(*points))
            skews.append(math.degrees(math.acos(max(-1, min(1, dot(*directions))))))
            # The sign distinguishes folding toward the body from folding away.
            a, b = ring_normals
            cross = [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]]
            folds.append(math.degrees(math.atan2(dot(cross, directions[0]), dot(a,b))))
        assert max(gaps) < .0005 and max(skews) < .2, (variant, 'pin alignment', max(gaps), max(skews))
        assert max(folds)-min(folds) > 1 and max(map(abs, folds)) < 30, (variant, 'hinge travel', min(folds), max(folds))
        results[variant] = {'samples': len(hinge_times), 'max_pin_gap_metres': max(gaps),
                                    'max_axis_error_degrees': max(skews), 'fold_degrees': [min(folds), max(folds)]}
        paths.append(binary_dir / f'back_cuffs_{variant}.anims')
    return results


CACHE = WORK / 'pose-cache.json'


def main():
    binary_dir = ROOT / 'build/handcuffs/archive/aaj/restraints'
    raw_dir = ROOT / 'build/handcuffs/raw'
    if build_cache.reuse(CACHE, [raw_dir, CACHE, WORK / 'pose-validation.json']):
        report = json.loads((WORK / 'pose-validation.json').read_text(encoding='utf-8'))
        print(json.dumps({k:v for k,v in report.items() if k != 'sources'}, indent=2))
        print('CACHED: pose inputs unchanged since the last validation; set AAJ_REBUILD=1 to rerun.', flush=True)
        return
    raw_dir.mkdir(parents=True, exist_ok=True)
    variants = ('female', 'male', 'paperdoll_female', 'paperdoll_male')
    for variant in variants:
        for stale in raw_dir.rglob(f'back_cuffs_{variant}.anims.glb'):
            stale.unlink()
    subprocess.run([str(ROOT / '.tools/dotnet/dotnet.exe'),
                    str(ROOT / '.tools/wolvenkit10/WolvenKit.CLI.dll'), 'export',
                    *[str(binary_dir / f'back_cuffs_{g}.anims') for g in variants],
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
    blend_handle = root['nodes'][0]['Data']['node']['node']
    clip_handle = overlay['overrideInputNode']['node']
    damp_handle = overlay['weightNode']['node']
    input_handle = damp_handle['Data']['inputNode']['node']
    assert clip_handle['Data']['animation']['$value'] == CLIP
    assert input_handle['Data']['variableName']['$value'] == 'aaj_back_cuffs'
    layer_ids = {node['HandleId'] for node in (clip_handle, input_handle, damp_handle, blend_handle)}
    assert len(layer_ids) == 4
    assert layer_ids <= {node.get('HandleRefId') for node in graph['nodesToInit']}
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
    ticks = [duration * round(i*65535/502)/65535 for i in range(503)]
    report['hinge'] = validate_hinge(script, variants, ticks, raw_dir, branches, binary_dir, paths)
    for gender in ('female', 'male'):
        path = next((ROOT / 'build/sleep-alignment/raw').rglob(f'*player_{gender}.anims.glb'))
        paths.append(path)
        player, body_clavicles = cuff_rig(gender)
        # Test the emitted CR2W after WolvenKit decodes its actual joint indices.
        # Never rename/remap these channels: that hid the original runtime bug.
        actual_path = next(raw_dir.rglob(f'back_cuffs_{gender}.anims.glb'))
        actual = Pose(actual_path)
        assert actual.g['skins'][0]['extras']['boneNames'] == player.g['skins'][0]['extras']['boneNames']
        actual_clip = next(a for a in actual.g['animations'] if a['name'] == CLIP)
        actual_clip['channels'] = [c for c in actual_clip['channels']
                                   if actual.g['nodes'][c['target']['node']]['name'] in branches]
        times = ticks
        samples = [actual.sample(CLIP, t) for t in times]
        expected = []
        for t in times:
            local, _ = corrected_locals(native, player, t, body_clavicles)
            world = player.world_transforms(local)
            expected.append({n:[p[0],-p[2],p[1]] for n,i in player.names.items()
                             for p,_,_ in [world[i]]})
        max_error = max(math.dist(a[n], b[n]) for a,b in zip(samples,expected) for n in branches)
        assert max_error < .0002, (gender, 'decoded animation differs from authored rotations', max_error)
        # Verify proportions directly against the player's rig, not the NPC.
        max_arm_twist = 0
        max_wrist_pronation = 0
        clavicles = body_clavicles or native_clavicles(native)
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
                    limit = 33 if name.endswith('Hand') else .05
                    assert delta < limit, (gender, name, 'native local rotation changed', delta)
                    max_wrist_pronation = max(max_wrist_pronation, delta if name.endswith('Hand') else 0)
            for side in ('Left', 'Right'):
                twist, _ = arm_twist(actual, local, side)
                max_arm_twist = max(max_arm_twist, abs(twist))
        # Excess humeral roll tore garments at the rear shoulder in 0.9.13.
        assert max_arm_twist < MAX_ARM_TWIST + .5, (gender, 'upper arm roll', max_arm_twist)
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
                inward_range = (.033, .04) if body_clavicles else (.064, .071)
                assert inward_range[0] < inward*(elbow[0]-shoulder[0]) < inward_range[1], (gender, side, 'upper arm adduction')
                assert .01 < inward*(wrist[0]-elbow[0]) < .029, (gender, side, 'forearm taper')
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
                                    'max_upper_arm_roll_degrees': max_arm_twist,
                                    'max_wrist_pronation_degrees': max_wrist_pronation,
                                    'upper_arm_rearward_degrees': [min(pitches), max(pitches)],
                                    'rear_torso_envelope_clearance_metres': clearance,
                                    'max_finger_distance_from_wrist_metres': max(finger_distances),
                                    'wrist_distance_metres': [min(distances), max(distances)],
                                    'bone_lengths_metres': lengths,
                                    'loop_wrist_delta_metres': {s: math.dist(samples[0][s+'Hand'], samples[-1][s+'Hand']) for s in ('Left','Right')}}
    # Independent width target from the female body's model-space A-pose.
    # Check both shipped clips, including the reindexed inventory/wardrobe rig.
    body_path = PAPERDOLL_RIGS['female']
    body = json.loads(body_path.read_text(encoding='utf-8-sig'))['Data']['RootChunk']
    positions = {n['$value']: t['Translation'] for n, t in zip(body['boneNames'], body['aPoseMS'])}
    reference_width = positions['RightArm']['X'] - positions['LeftArm']['X']
    widths = {}
    for variant in ('female', 'paperdoll_female'):
        pose = Pose(next(raw_dir.rglob(f'back_cuffs_{variant}.anims.glb')))
        anim = next(a for a in pose.g['animations'] if a['name'] == CLIP)
        anim['channels'] = [c for c in anim['channels'] if pose.g['nodes'][c['target']['node']]['name'] in branches]
        spans = []
        for t in times:
            points = pose.sample(CLIP, t)
            spans.append(points['RightArm'][0] - points['LeftArm'][0])
        assert max(abs(w - reference_width) for w in spans) < .001, (variant, 'shoulder width', min(spans), max(spans), reference_width)
        widths[variant] = [min(spans), max(spans)]
    report['female_shoulder_width_metres'] = {'body_reference': reference_width, **widths}
    paths.append(body_path)
    report['sources'] = {p.relative_to(ROOT).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest() for p in paths}
    (WORK / 'pose-validation.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
    build_cache.save(CACHE, [WORK / 'pose-validation.json', *(p for p in raw_dir.rglob('*') if p.is_file())])
    print(json.dumps({k:v for k,v in report.items() if k != 'sources'}, indent=2))


if __name__ == '__main__':
    main()
