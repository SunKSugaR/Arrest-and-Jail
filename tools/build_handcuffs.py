"""Split the vanilla rigid prop into independent wrist rings without re-exporting materials.

Input is a local WolvenKit JSON extraction. No game directory is modified.
All LODs retain their native vertex formats/materials; only triangle selection,
mesh origin and bounds change. This validates resources, not in-game attachment.
"""
import base64
import copy
import hashlib
import json
import re
import struct
import subprocess
from pathlib import Path
import retarget_handcuffs
import handcuff_pose
import sleep_pose
import handcuff_icons
import blindfold_fx
import build_cache
from release import ITEM_TWEAK
import localization as ui_localization

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / 'build/handcuffs'
SOURCE = ROOT / '.reference/restraints/json/handcuffs_a_closed.mesh.json'
GRAPH_SOURCE = ROOT / '.reference/restraints/json/player_base.animgraph.json'
PAPERDOLL_GRAPH_SOURCE = ROOT / '.reference/restraints/json/player_paperdoll.animgraph.json'
CLI = [str(ROOT / '.tools/dotnet/dotnet.exe'), str(ROOT / '.tools/wolvenkit10/WolvenKit.CLI.dll')]
ITEM_SOURCE = ROOT / '.reference/restraints/json/handcuffs_a_closed.ent.json'
TEXT_SOURCE = ROOT / 'resources/handcuffs/text.json'
ITEM_RECORDS = ROOT / ITEM_TWEAK
XL_CONFIG = ROOT / 'archive/pc/mod/arrest_and_jail_native_lab.archive.xl'
UPDATE_JOURNAL = ROOT / 'resources/journal/updates.json'


def build_update_journal(header):
    relative = Path('aaj/journal/updates.journal')
    source = json.loads(UPDATE_JOURNAL.read_text(encoding='utf-8'))
    document = {'Header': header, 'Data': {'Version': 195, 'BuildVersion': 0, 'EmbeddedFiles': [],
                'RootChunk': {'$type': 'gameJournalResource', 'entry': {'HandleId': '0', 'Data': source}}}}
    path = WORK/'json/updates.journal.json'
    path.write_text(json.dumps(document), encoding='utf-8')
    binary = WORK/'archive'/relative
    binary.parent.mkdir(parents=True, exist_ok=True)
    run('journal-build', 'convert', 'deserialize', path, '-o', binary.parent)
    run('journal-verify', 'convert', 'serialize', binary, '-o', WORK/'verify')
    checked = json.loads((WORK/'verify'/path.name).read_text(encoding='utf-8-sig'))
    entry = checked['Data']['RootChunk']['entry']['Data']
    for ident, kind in [('contacts', 'FolderEntry'), ('aaj_updates', 'Contact'),
                        ('releases', 'PhoneConversation'), ('bulletin', 'PhoneMessage')]:
        entry = entry['entries'][0]['Data']
        assert (entry['id'], entry['$type']) == (ident, 'gameJournal' + kind)
    assert entry['sender'] == 'NPC' and entry['text']['value'] == 'AAJ-UI-327'
    assert relative.as_posix().replace('/', chr(92)) in XL_CONFIG.read_text(encoding='utf-8')
    return relative


def localization():
    entries = json.loads(TEXT_SOURCE.read_text(encoding='utf-8'))
    ids = [entry['id'] for entry in entries]
    assert ids and len(set(ids)) == len(ids)
    assert all(0 < ident < 2**64 for ident in ids), 'Expected numeric localization keys'
    used = set(map(int, re.findall(r'LocKey#(\d+)', ITEM_RECORDS.read_text(encoding='utf-8'))))
    assert used == set(ids), 'Item localization keys must have matching text resources'
    ui_localization.validate_runtime()
    header = json.loads(ITEM_SOURCE.read_text(encoding='utf-8-sig'))['Header']
    report = {}
    for language in ('en-us', 'zh-cn'):
        rows = ui_localization.onscreen_rows(language)
        assert all(row['femaleVariant'] for row in rows)
        document = {'Header': header, 'Data': {'Version': 195, 'BuildVersion': 0,
            'RootChunk': {'$type': 'JsonResource', 'cookingPlatform': 'PLATFORM_PC', 'root': {
                'HandleId': '0', 'Data': {'$type': 'localizationPersistenceOnScreenEntries', 'entries': rows}}},
            'EmbeddedFiles': []}}
        name = language+'.json'
        path = WORK/'json'/(name+'.json')
        path.write_text(json.dumps(document, ensure_ascii=False, indent=2), encoding='utf-8')
        run(language+'-build', 'convert', 'deserialize', path, '-o', WORK/'archive/aaj/restraints')
        binary = WORK/'archive/aaj/restraints'/name
        assert binary.read_bytes().startswith(b'CR2W')
        run(language+'-verify', 'convert', 'serialize', binary, '-o', WORK/'verify')
        checked = json.loads((WORK/'verify'/(name+'.json')).read_text(encoding='utf-8-sig'))
        assert checked['Data']['RootChunk']['root']['Data']['entries'] == rows
        assert f'aaj\\restraints\\{name}' in XL_CONFIG.read_text(encoding='utf-8')
        report[name] = hashlib.sha256(binary.read_bytes()).hexdigest()
    return report


def item_entity():
    """Keep the inventory item separate from the two player wrist meshes."""
    document = json.loads(ITEM_SOURCE.read_text(encoding='utf-8-sig'))
    root = document['Data']['RootChunk']
    root['components'] = []
    root['resolvedDependencies'] = []
    compiled = root['compiledData']['Data']
    compiled['Chunks'] = [copy.deepcopy(root['entity']['Data'])]
    compiled['CruidDict'] = {'0': '0'}
    factory = {'Header': copy.deepcopy(document['Header']), 'Data': {
        'Version': 195, 'BuildVersion': 0, 'RootChunk': {'$type': 'C2dArray',
        'compiledHeaders': ['name', 'path', 'preload'],
        'compiledData': [['aaj_handcuffs', 'aaj\\restraints\\handcuffs.ent', 'true']],
        'headers': [], 'data': [], 'cookingPlatform': 'PLATFORM_PC'}, 'EmbeddedFiles': []}}
    records = {}
    for filename, resource in [('handcuffs.ent', document), ('items.csv', factory)]:
        path = WORK / 'json' / (filename+'.json')
        path.write_text(json.dumps(resource, indent=2), encoding='utf-8')
        run(filename+'-build', 'convert', 'deserialize', path, '-o', WORK/'archive/aaj/restraints')
        binary = WORK/'archive/aaj/restraints'/filename
        assert binary.read_bytes().startswith(b'CR2W')
        run(filename+'-verify', 'convert', 'serialize', binary, '-o', WORK/'verify')
        checked = json.loads((WORK/'verify'/(filename+'.json')).read_text(encoding='utf-8-sig'))['Data']['RootChunk']
        if filename.endswith('.ent'):
            assert checked['entity']['Data']['$type'] == 'gameItemObject'
            chunks = checked['compiledData']['Data']['Chunks']
            assert len(chunks) == 1 and not checked['components']
        else:
            assert checked['compiledData'] == factory['Data']['RootChunk']['compiledData']
        records[filename] = hashlib.sha256(binary.read_bytes()).hexdigest()
    return records


def run(label, *args):
    result = subprocess.run(CLI + list(map(str, args)), capture_output=True, encoding='utf-8', errors='replace')
    (WORK / (label + '.log')).write_text(result.stdout + result.stderr, encoding='utf-8')
    # WolvenKit can log a conversion error and still exit zero. Never validate
    # a stale output from an earlier build as if this conversion succeeded.
    if result.returncode or re.search(r'\[\s*\d+:\s*Error\b', result.stdout + result.stderr):
        raise RuntimeError(result.stdout + result.stderr)


def decode(document):
    blob = document['Data']['RootChunk']['renderResourceBlob']['Data']
    return blob, blob['header'], bytearray(base64.b64decode(blob['renderBuffer']['Bytes']))


def positions(header, data, chunk):
    offset = chunk['chunkVertices']['byteOffsets']['Elements'][0]
    stride = chunk['chunkVertices']['vertexLayout']['slotStrides']['Elements'][0]
    return [tuple(struct.unpack_from('<4h', data, offset + i * stride)[k] / 32767 *
                  header['quantizationScale'][axis] + header['quantizationOffset'][axis]
                  for k, axis in enumerate('XYZ')) for i in range(chunk['numVertices'])]


def triangle_sides(vertices, indices):
    # Weld coincident positions across UV seams to classify whole islands.
    # Islands straddling X=0 form the separate two-hand hinge.
    parent = {}
    def root(v):
        while v != parent.setdefault(v, v):
            v = parent[v]
        return v
    triangles = [indices[i:i+3] for i in range(0, len(indices), 3)]
    for a, b, c in triangles:
        first = root(vertices[a])
        for v in (vertices[b], vertices[c]):
            parent[root(v)] = first
    bounds = {}
    for v in parent:
        island = root(v)
        lo, hi = bounds.get(island, (v[0], v[0]))
        bounds[island] = min(lo, v[0]), max(hi, v[0])
    sides = {island: -1 if hi < 0 else 1 if lo > 0 else 0
             for island, (lo, hi) in bounds.items()}
    return [(triangle, sides[root(vertices[triangle[0]])]) for triangle in triangles]


def split(document, sign):
    result = copy.deepcopy(document)
    blob, header, data = decode(result)
    # The separate rigid bridge shares the left ring's origin and wrist slot.
    center = (sign if sign else -1) * handcuff_pose.RING_CENTER
    scale = handcuff_pose.RING_SCALE
    selected = []
    counts = []
    for chunk in header['renderChunkInfos']:
        verts = positions(header, data, chunk)
        start = header['indexBufferOffset'] + chunk['chunkIndices']['teOffset']
        original = struct.unpack_from('<' + 'H' * chunk['numIndices'], data, start)
        kept = []
        for triangle, side in triangle_sides(verts, original):
            if side == sign:
                kept.extend(triangle)
                selected.extend(((verts[v][0] - center)*scale, verts[v][1]*scale, verts[v][2]*scale)
                                for v in triangle)
        assert kept and len(kept) < len(original)
        struct.pack_into('<' + 'H' * len(original), data, start, *(kept + [0] * (len(original) - len(kept))))
        chunk['numIndices'] = len(kept)
        counts.append(len(kept) // 3)
    header['quantizationOffset']['X'] -= center
    for axis in 'XYZ':
        header['quantizationScale'][axis] *= scale
        header['quantizationOffset'][axis] *= scale
    mesh = result['Data']['RootChunk']
    for k, axis in enumerate('XYZ'):
        mesh['boundingBox']['Min'][axis] = min(p[k] for p in selected)
        mesh['boundingBox']['Max'][axis] = max(p[k] for p in selected)
    blob['renderBuffer']['Bytes'] = base64.b64encode(data).decode()
    return result, counts


def graph_overlay(source=GRAPH_SOURCE, output_name='back_cuffs', on=0):
    # on=1 starts the overlay fully applied. Both graphs start off: preview
    # puppets are spawned once at load and reused, so script drives the value.
    document = json.loads(source.read_text(encoding='utf-8-sig'))
    graph = document['Data']['RootChunk']
    nodes = {}

    def walk(value):
        if isinstance(value, dict):
            if 'HandleId' in value and 'Data' in value:
                nodes[value['HandleId']] = value['Data']
            for child in value.values():
                walk(child)
        elif isinstance(value, list):
            for child in value:
                walk(child)
    if source != GRAPH_SOURCE:
        # Node templates missing from this graph come from the player graph.
        walk(json.loads(GRAPH_SOURCE.read_text(encoding='utf-8-sig'))['Data']['RootChunk'])
        templates = list(nodes.values())
        nodes.clear()
    walk(graph)
    next_id = max(map(int, nodes)) + 1
    if source == GRAPH_SOURCE:
        templates = list(nodes.values())

    def name(value):
        return {'$type': 'CName', '$storage': 'string', '$value': value}

    def node(kind, **changes):
        nonlocal next_id
        own = [n for n in nodes.values() if n.get('$type') == kind]
        value = copy.deepcopy((own or [n for n in templates if n.get('$type') == kind])[0])
        value.update(changes)
        value['poseInfoLogger'] = None
        value['id'] = 4294967295  # uninitialized engine node index, not zero
        value['debugName'] = name('AAJ_BackCuffs')
        result = {'HandleId': str(next_id), 'Data': value}
        next_id += 1
        return result

    empty_float = {'$type': 'animFloatLink', 'node': None}
    clip = node('animAnimNode_SkAnim', animation=name(retarget_handcuffs.CLIP),
                isLooped=1, applyMotion=0, collectEvents=0, convertToAdditive=0)
    input_node = node('animAnimNode_FloatVariable', variableName=name('aaj_back_cuffs'))
    # SetInputFloat writes graph variables. FloatInput reads an AnimFeature
    # group/member instead, so it cannot read this standalone control value.
    variable = {'HandleId': str(next_id), 'Data': {
        '$type': 'animAnimVariableFloat', 'name': name('aaj_back_cuffs'),
        'default': on, 'value': on, 'min': 0, 'max': 1, 'enableDebug': 0}}
    next_id += 1
    graph['variables']['Data']['floatVariables'].append(variable)
    damp = node('animAnimNode_DampFloat', defaultIncreaseSpeed=2.5, defaultDecreaseSpeed=1000,
                defaultInitialValue=on, startFromDefaultValue=1, rangeMin=0, rangeMax=1, wrapAroundRange=0,
                inputNode={'$type': 'animFloatLink', 'node': input_node},
                increaseSpeedNode=copy.deepcopy(empty_float), decreaseSpeedNode=copy.deepcopy(empty_float))
    mask = {'HandleId': str(next_id), 'Data': {'$type': 'animPoseBlendMethod_BoneBranch', 'bones': [
        {'$type': 'animOverrideBlendBoneInfo', 'transformIndex': {'$type': 'animTransformIndex', 'name': name(bone)}, 'weight': 1}
        for bone in ('LeftShoulder', 'RightShoulder')]}}
    next_id += 1
    root = nodes[graph['rootNode']['HandleRefId']]
    output = root['nodes'][0]['Data']
    assert output['$type'] == 'animAnimNode_Output'
    blend = node('animAnimNode_BlendOverride', inputNode=output['node'],
                 overrideInputNode={'$type': 'animPoseLink', 'node': clip},
                 weightNode={'$type': 'animFloatLink', 'node': damp}, blendMethod=mask,
                 bones=[], tracks=[], blendAllTracks=0, getDeltaMotionFromOverride=0,
                 timeWarpingEnabled=0, syncMethod=None, postProcess=None)
    output['node'] = {'$type': 'animPoseLink', 'node': blend}
    for added in (clip, input_node, damp, blend):
        graph['nodesToInit'].append({'HandleRefId': added['HandleId']})
    path = WORK / f'json/{output_name}.animgraph.json'
    path.write_text(json.dumps(document, indent=2), encoding='utf-8')
    run(output_name + '-graph-build', 'convert', 'deserialize', path, '-o', WORK / 'archive/aaj/restraints')
    binary = WORK / f'archive/aaj/restraints/{output_name}.animgraph'
    assert binary.read_bytes().startswith(b'CR2W')
    run(output_name + '-graph-roundtrip', 'convert', 'serialize', binary, '-o', WORK / 'verify')
    checked = json.loads((WORK / f'verify/{output_name}.animgraph.json').read_text(encoding='utf-8-sig'))
    nodes.clear()
    walk(checked['Data']['RootChunk'])
    layers = [n for n in nodes.values() if n.get('$type') == 'animAnimNode_FloatVariable' and n['variableName']['$value'] == 'aaj_back_cuffs']
    assert len(layers) == 1
    variables = checked['Data']['RootChunk']['variables']['Data']['floatVariables']
    declared = [v['Data'] for v in variables if v['Data']['name']['$value'] == 'aaj_back_cuffs']
    assert len(declared) == 1 and declared[0]['default'] == on and declared[0]['value'] == on
    return {'sha256': hashlib.sha256(binary.read_bytes()).hexdigest(), 'nodes_added': 4}


CACHE = WORK / 'build-cache.json'


def outputs():
    # validate_handcuff_pose.py exports into raw/ after this step; that is its own output.
    return [p for p in WORK.rglob('*') if p.is_file() and p != CACHE and WORK/'raw' not in p.parents]


def main():
    if build_cache.reuse(CACHE, WORK):
        print((WORK / 'validation.json').read_text(encoding='utf-8'))
        print('CACHED: handcuff assets unchanged since the last validated build; set AAJ_REBUILD=1 to rebuild.', flush=True)
        return
    for name in ('json', 'archive/aaj/restraints', 'packed', 'verify', 'extract'):
        (WORK / name).mkdir(parents=True, exist_ok=True)
    source = json.loads(SOURCE.read_text(encoding='utf-8-sig'))
    records = {}
    for side, sign in [('left', -1), ('right', 1), ('hinge', 0)]:
        document, counts = split(source, sign)
        name = f'cuff_{side}.mesh'
        json_path = WORK / 'json' / (name + '.json')
        json_path.write_text(json.dumps(document, indent=2), encoding='utf-8')
        target = WORK / 'archive/aaj/restraints' / name
        run(side + '-build', 'convert', 'deserialize', json_path, '-o', target.parent)
        assert target.read_bytes().startswith(b'CR2W')
        run(side + '-roundtrip', 'convert', 'serialize', target, '-o', WORK / 'verify')
        roundtrip = json.loads((WORK / 'verify' / (name + '.json')).read_text(encoding='utf-8-sig'))
        blob, header, data = decode(roundtrip)
        assert data == decode(document)[2]
        assert [c['numIndices'] // 3 for c in header['renderChunkInfos']] == counts
        for chunk in header['renderChunkInfos']:
            verts = positions(header, data, chunk)
            offset = header['indexBufferOffset'] + chunk['chunkIndices']['teOffset']
            indices = struct.unpack_from('<' + 'H' * chunk['numIndices'], data, offset)
            assert all(i < len(verts) for i in indices)
            assert all(mesh_min <= verts[i][k] <= mesh_max for k, axis in enumerate('XYZ')
                       for mesh_min, mesh_max in [(roundtrip['Data']['RootChunk']['boundingBox']['Min'][axis]-1e-6,
                                                   roundtrip['Data']['RootChunk']['boundingBox']['Max'][axis]+1e-6)]
                       for i in indices)
        records[side] = {'triangles_per_chunk': counts, 'sha256': hashlib.sha256(target.read_bytes()).hexdigest()}
    for i, chunk in enumerate(decode(source)[1]['renderChunkInfos']):
        assert sum(r['triangles_per_chunk'][i] for r in records.values()) * 3 == chunk['numIndices']
    animations = {}
    for gender in ('female', 'male'):
        document, animations[gender] = retarget_handcuffs.build(gender)
        path = WORK / f'json/back_cuffs_{gender}.anims.json'
        path.write_text(json.dumps(document, indent=2), encoding='utf-8')
        run(gender + '-anim-build', 'convert', 'deserialize', path, '-o', WORK / 'archive/aaj/restraints')
        binary = WORK / f'archive/aaj/restraints/back_cuffs_{gender}.anims'
        run(gender + '-anim-roundtrip', 'convert', 'serialize', binary, '-o', WORK / 'verify')
        checked = json.loads((WORK / f'verify/back_cuffs_{gender}.anims.json').read_text(encoding='utf-8-sig'))
        root = checked['Data']['RootChunk']
        assert root['rig'] == document['Data']['RootChunk']['rig']
        assert root['animationDataChunks'][0]['buffer']['Bytes'] == document['Data']['RootChunk']['animationDataChunks'][0]['buffer']['Bytes']
        animations[gender]['sha256'] = hashlib.sha256(binary.read_bytes()).hexdigest()
        # Inventory and wardrobe preview puppet (base body rig).
        preview, report = retarget_handcuffs.paperdoll(document, gender)
        name = f'back_cuffs_paperdoll_{gender}'
        path = WORK / f'json/{name}.anims.json'
        path.write_text(json.dumps(preview, indent=2), encoding='utf-8')
        run(name + '-build', 'convert', 'deserialize', path, '-o', WORK / 'archive/aaj/restraints')
        binary = WORK / f'archive/aaj/restraints/{name}.anims'
        run(name + '-roundtrip', 'convert', 'serialize', binary, '-o', WORK / 'verify')
        checked = json.loads((WORK / f'verify/{name}.anims.json').read_text(encoding='utf-8-sig'))['Data']['RootChunk']
        assert checked['rig'] == preview['Data']['RootChunk']['rig']
        assert checked['animationDataChunks'][0]['buffer']['Bytes'] == preview['Data']['RootChunk']['animationDataChunks'][0]['buffer']['Bytes']
        report['sha256'] = hashlib.sha256(binary.read_bytes()).hexdigest()
        animations['paperdoll_' + gender] = report
    graph_report = graph_overlay()
    graph_report['paperdoll'] = graph_overlay(PAPERDOLL_GRAPH_SOURCE, 'back_cuffs_paperdoll')
    item_report = item_entity()
    blindfold_paths = blindfold_fx.build(WORK, run)
    text_report = localization()
    journal_path = build_update_journal(source['Header'])
    icon_report = handcuff_icons.build(WORK, source['Header'], run)
    run('pack', 'pack', WORK / 'archive', '-o', WORK / 'packed')
    archive = WORK / 'packed/archive.archive'
    run('extract', 'unbundle', archive, '-o', WORK / 'extract')
    assert (WORK/'extract'/journal_path).read_bytes() == (WORK/'archive'/journal_path).read_bytes()
    for relative in blindfold_paths:
        assert (WORK/'extract'/relative).read_bytes() == (WORK/'archive'/relative).read_bytes()
    for side in records:
        relative = Path(f'aaj/restraints/cuff_{side}.mesh')
        assert (WORK / 'extract' / relative).read_bytes() == (WORK / 'archive' / relative).read_bytes()
    for graph_name in ('back_cuffs', 'back_cuffs_paperdoll'):
        relative = Path(f'aaj/restraints/{graph_name}.animgraph')
        assert (WORK / 'extract' / relative).read_bytes() == (WORK / 'archive' / relative).read_bytes()
    for gender in animations:
        relative = Path(f'aaj/restraints/back_cuffs_{gender}.anims')
        assert (WORK / 'extract' / relative).read_bytes() == (WORK / 'archive' / relative).read_bytes()
    for filename in (*item_report, *text_report, *icon_report):
        relative = Path('aaj/restraints')/filename
        assert (WORK / 'extract' / relative).read_bytes() == (WORK / 'archive' / relative).read_bytes()
    report = {'status': 'passed', 'runtime_verified': False, 'rings': records,
              'graph': graph_report, 'animations': animations, 'equipment': item_report, 'localization': text_report, 'icons': icon_report,
              'sha256': hashlib.sha256(archive.read_bytes()).hexdigest(),
              'sources': {p.relative_to(ROOT).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
                          for p in (SOURCE, GRAPH_SOURCE, PAPERDOLL_GRAPH_SOURCE, *retarget_handcuffs.PAPERDOLL_RIGS.values(), ITEM_SOURCE, TEXT_SOURCE, ITEM_RECORDS, XL_CONFIG, ui_localization.UI_SOURCE, ui_localization.LUA_SOURCE, Path(ui_localization.__file__), Path(__file__), Path(retarget_handcuffs.__file__),
                                    Path(handcuff_pose.__file__), Path(sleep_pose.__file__), Path(handcuff_icons.__file__), Path(handcuff_icons.render_icons.__file__),
                                    Path(blindfold_fx.__file__), blindfold_fx.SOURCE, blindfold_fx.MATERIAL, UPDATE_JOURNAL, retarget_handcuffs.SOURCE, retarget_handcuffs.NATIVE_GLB,
                                    *retarget_handcuffs.PLAYER_GLBS.values())}}
    (WORK / 'validation.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
    build_cache.save(CACHE, outputs())
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
