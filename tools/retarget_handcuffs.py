"""Build a player-indexed copy of the NPC clip; never load NPC indices on V.

Compressed-key layout follows WolvenKit's animAnimationBufferCompressed reader.
Keep native key values/timing, remap by rig bone name, drop the NPC extra joint
and float tracks, and fill player-only bones from the player's reference pose.
"""
import base64
import copy
import json
import math
import struct
from pathlib import Path

from handcuff_pose import Pose, corrected_locals

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / '.reference/restraints/json/q003_militech_agent_male_average_custom_anims.anims.json'
NATIVE_GLB = next((ROOT / 'build/restraint-correction/raw').rglob('q003*.anims.glb'))
PLAYER_GLBS = {gender: next((ROOT / 'build/sleep-alignment/raw').rglob(f'*player_{gender}.anims.glb'))
               for gender in ('female', 'male')}
CLIP = 'aaj_stand_cuffed_back'


def key_blocks(buffer, data):
    offset = 0
    for field, stride, header in [('numAnimKeys', 10, 2), ('numAnimKeysRaw', 16, 2),
                                  ('numConstAnimKeys', 16, 0)]:
        keys = []
        for _ in range(buffer[field]):
            raw = bytearray(data[offset:offset + stride])
            assert len(raw) == stride
            bits = struct.unpack_from('<H', raw, header)[0]
            keys.append((bits & 0x1fff, (bits >> 13) & 3, raw, header))
            offset += stride
        yield field, keys
    assert offset + 8 * (buffer['numTrackKeys'] + buffer['numConstTrackKeys']) == len(data)


def const_key(index, component, values):
    bits = index | (component << 13)
    if component == 1:
        x, y, z, w = values
        if w < 0:
            bits |= 0x8000
        divisor = math.sqrt(1 + abs(w))
        values = (x / divisor, y / divisor, z / divisor)
    return struct.pack('<HH3f', bits, 0, *values)


def cuff_rig(gender):
    player = Pose(PLAYER_GLBS[gender])
    if gender != 'female':
        return player, None
    # The player animation rig uses 17.42 cm clavicles for both bodies.
    # A full-weight branch override also overrides the rendered body's offsets.
    # Fit only the cuff branches to the female body's own relaxed A-pose.
    rig = json.loads(PAPERDOLL_RIGS[gender].read_text(encoding='utf-8-sig'))['Data']['RootChunk']
    body = dict(zip((n['$value'] for n in rig['boneNames']), rig['aPoseLS'], strict=True))
    clavicles = {}
    for side in ('Left', 'Right'):
        name = side + 'Shoulder'
        rotation = body[name]['Rotation']
        clavicles[side] = [rotation['i'], rotation['k'], -rotation['j'], rotation['r']]
        pending = [player.names[name]]
        while pending:
            node = player.g['nodes'][pending.pop()]
            if node['name'] in body:
                offset = body[node['name']]['Translation']
                node['translation'] = [offset['X'], offset['Z'], -offset['Y']]
            pending.extend(node.get('children', []))
    return player, clavicles


def build(gender):
    native = Pose(NATIVE_GLB)
    player, clavicles = cuff_rig(gender)
    source_bones = native.g['skins'][0]['extras']['boneNames']
    rig = player.g['skins'][0]['extras']
    target_bones = rig['boneNames']
    mapping = {i: target_bones.index(n) for i, n in enumerate(source_bones) if n in target_bones}
    assert len(mapping) == len(source_bones)
    document = json.loads(SOURCE.read_text(encoding='utf-8-sig'))
    root = document['Data']['RootChunk']
    entry = next(e for e in root['animations']
                 if e['Data']['animation']['Data']['name']['$value'] == 'stand__2h_cuffed_back__01')
    root['animations'] = [entry]
    animation = entry['Data']['animation']['Data']
    animation['name']['$value'] = CLIP
    buffer = animation['animBuffer']['Data']
    address = buffer['dataAddress']
    chunk = base64.b64decode(root['animationDataChunks'][address['unkIndex']]['buffer']['Bytes'])
    original = chunk[address['fsetInBytes']:address['fsetInBytes'] + address['zeInBytes']]
    assert original == base64.b64decode(buffer['tempBuffer']['Bytes'])
    blocks = {}
    present = set()
    remapped = 0
    authored_joints = ('LeftShoulder', 'RightShoulder', 'LeftArm', 'RightArm',
                       'LeftForeArm', 'RightForeArm', 'LeftHand', 'RightHand')
    for field, keys in key_blocks(buffer, original):
        blocks[field] = []
        for index, component, raw, header in keys:
            if index >= len(source_bones):
                assert index < buffer['numJoints']  # NPC syncTrajectory extra
                continue
            target = mapping[index]
            # All local translations/scales are supplied by the player rig.
            # Clavicles are authored as a constant so running cannot swing
            # the wrists apart through the upper arms' parent bones.
            if component != 1 or source_bones[index] in authored_joints:
                continue
            bits = struct.unpack_from('<H', raw, header)[0]
            struct.pack_into('<H', raw, header, (bits & 0xe000) | target)
            blocks[field].append(bytes(raw))
            present.add((target, component))
            remapped += index != target
    duration = buffer['duration']
    for frame in range(503):
        tick = round(frame * 65535 / 502)
        pose, _ = corrected_locals(native, player, duration * tick / 65535, clavicles)
        for name in authored_joints:
            index = target_bones.index(name)
            q = pose[player.names[name]][1]
            raw = const_key(index, 1, [q[0], -q[2], q[1], q[3]])
            blocks['numAnimKeysRaw'].append(struct.pack('<H', tick) + raw[:2] + raw[4:])
            present.add((index, 1))
    buffer['hasRawRotations'] = 1
    # Complete reference channels avoid undefined player-only end/weapon bones.
    for index, name in enumerate(target_bones):
        node = player.g['nodes'][player.names[name]]
        p = node.get('translation', [0, 0, 0])
        q = node.get('rotation', [0, 0, 0, 1])
        s = node.get('scale', [1, 1, 1])
        values = ([p[0], -p[2], p[1]], [q[0], -q[2], q[1], q[3]], [s[0], s[2], s[1]])
        for component in range(3):
            if (index, component) not in present:
                blocks['numConstAnimKeys'].append(const_key(index, component, values[component]))
    for field, values in blocks.items():
        header = 0 if field == 'numConstAnimKeys' else 2
        time_offset = 2 - header
        values.sort(key=lambda raw: (struct.unpack_from('<H', raw, header)[0] & 0x1fff,
                                    struct.unpack_from('<H', raw, time_offset)[0],
                                    (struct.unpack_from('<H', raw, header)[0] >> 13) & 3))
        buffer[field] = len(values)
    data = b''.join(raw for values in blocks.values() for raw in values)
    encoded = base64.b64encode(data).decode()
    root['animationDataChunks'] = [{'$type': 'animAnimDataChunk',
                                   'buffer': {'BufferId': '0', 'Flags': 0, 'Bytes': encoded}}]
    buffer['tempBuffer'] = {'BufferId': '1', 'Flags': 0, 'Bytes': encoded}
    address.update(fsetInBytes=0, unkIndex=0, zeInBytes=len(data))
    buffer.update(numJoints=len(target_bones), numExtraJoints=0, extraDataNames=[],
                  numTracks=len(rig['trackNames']), numExtraTracks=0,
                  numTrackKeys=0, numConstTrackKeys=0, fallbackFrameIndices=[])
    root['rig']['DepotPath']['$value'] = rig['rigPath']
    root['fallbackAnimDataBuffer'] = None
    for field in ('fallbackAnimDescIndexes', 'fallbackAnimFrameDescs', 'fallbackDataAddresses',
                  'fallbackDataAddressIndexes'):
        root[field] = []
    for field in ('fallbackNumFloatTrackData', 'fallbackNumPositionData', 'fallbackNumRotationData'):
        root[field] = 0
    # Audit the bytes actually written, not a hypothetical name-mapped pose.
    seen = set()
    for _, keys in key_blocks(buffer, data):
        for index, component, _, _ in keys:
            assert index < len(target_bones)
            seen.add((index, component))
    assert all((i, c) in seen for i in range(len(target_bones)) for c in range(3))
    return document, {'rig': rig['rigPath'], 'bones': len(target_bones),
                      'remapped_keys': remapped, 'clip': CLIP, 'bytes': len(data)}


# The inventory/wardrobe preview puppet uses the 71-bone base body rig, a
# strict subset of the player skeleton. Reindex the finished player clip by
# bone name and drop channels the preview rig does not have.
PAPERDOLL_RIGS = {'female': ROOT / '.reference/restraints/json/woman_base.rig.json',
                  'male': ROOT / '.reference/restraints/json/man_base.rig.json'}
PAPERDOLL_RIG_PATHS = {'female': r'base\characters\base_entities\woman_base\woman_base.rig',
                       'male': r'base\characters\base_entities\man_base\man_base.rig'}


def paperdoll(player_document, gender):
    document = copy.deepcopy(player_document)
    source = Pose(PLAYER_GLBS[gender]).g['skins'][0]['extras']['boneNames']
    rig = json.loads(PAPERDOLL_RIGS[gender].read_text(encoding='utf-8-sig'))['Data']['RootChunk']
    target = [b['$value'] for b in rig['boneNames']]
    mapping = {i: target.index(n) for i, n in enumerate(source) if n in target}
    assert len(mapping) == len(target), 'preview rig must be a subset of the player rig'
    root = document['Data']['RootChunk']
    buffer = root['animations'][0]['Data']['animation']['Data']['animBuffer']['Data']
    original = base64.b64decode(buffer['tempBuffer']['Bytes'])
    blocks = {}
    for field, keys in key_blocks(buffer, original):
        blocks[field] = []
        for index, component, raw, header in keys:
            if index not in mapping:
                continue
            bits = struct.unpack_from('<H', raw, header)[0]
            struct.pack_into('<H', raw, header, (bits & 0xe000) | mapping[index])
            blocks[field].append(bytes(raw))
    for field, values in blocks.items():
        header = 0 if field == 'numConstAnimKeys' else 2
        time_offset = 2 - header
        values.sort(key=lambda raw: (struct.unpack_from('<H', raw, header)[0] & 0x1fff,
                                    struct.unpack_from('<H', raw, time_offset)[0],
                                    (struct.unpack_from('<H', raw, header)[0] >> 13) & 3))
        buffer[field] = len(values)
    data = b''.join(raw for values in blocks.values() for raw in values)
    encoded = base64.b64encode(data).decode()
    root['animationDataChunks'][0]['buffer']['Bytes'] = encoded
    buffer['tempBuffer']['Bytes'] = encoded
    buffer['dataAddress'].update(fsetInBytes=0, unkIndex=0, zeInBytes=len(data))
    buffer.update(numJoints=len(target), numTracks=len(rig['trackNames']))
    root['rig']['DepotPath']['$value'] = PAPERDOLL_RIG_PATHS[gender]
    seen = set()
    for _, keys in key_blocks(buffer, data):
        for index, component, _, _ in keys:
            assert index < len(target)
            seen.add((index, component))
    assert all((i, c) in seen for i in range(len(target)) for c in range(3))
    return document, {'rig': PAPERDOLL_RIG_PATHS[gender], 'bones': len(target), 'bytes': len(data)}
