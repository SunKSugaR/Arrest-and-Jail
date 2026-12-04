"""Validate the exchange assets independently of the Blender authoring scene."""
import json
import math
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ASSET = ROOT / 'assets/prison_cell'


def read_glb(path):
    raw = path.read_bytes()
    magic, version, size = struct.unpack_from('<III', raw)
    assert magic == 0x46546C67 and version == 2 and size == len(raw), path
    chunks = {}
    offset = 12
    while offset < len(raw):
        length, kind = struct.unpack_from('<II', raw, offset)
        assert length % 4 == 0
        chunks[kind] = raw[offset + 8:offset + 8 + length]
        offset += 8 + length
    assert offset == len(raw)
    return json.loads(chunks[0x4E4F534A]), chunks.get(0x004E4942, b'')


def accessor(doc, binary, idx):
    acc = doc['accessors'][idx]
    view = doc['bufferViews'][acc['bufferView']]
    formats = {5126: 'f', 5125: 'I', 5123: 'H', 5121: 'B'}
    dims = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}
    fmt = '<' + formats[acc['componentType']] * dims[acc['type']]
    width = struct.calcsize(fmt)
    start = view.get('byteOffset', 0) + acc.get('byteOffset', 0)
    stride = view.get('byteStride', width)
    assert start + (acc['count']-1) * stride + width <= len(binary)
    return [struct.unpack_from(fmt, binary, start+i*stride) for i in range(acc['count'])]


results = {}
for path in sorted((ASSET / 'exports').glob('*.glb')):
    doc, binary = read_glb(path)
    assert all('uri' not in buf for buf in doc['buffers']), 'GLB must be self contained'
    for image in doc.get('images', []):
        assert 'bufferView' in image and 'uri' not in image
    tris = 0
    degenerate = 0
    for mesh in doc.get('meshes', []):
        for primitive in mesh['primitives']:
            assert primitive.get('mode', 4) == 4, 'Expected triangles'
            vertices = accessor(doc, binary, primitive['attributes']['POSITION'])
            assert all(math.isfinite(v) for row in vertices for v in row)
            indices = [i[0] for i in accessor(doc, binary, primitive['indices'])]
            assert len(indices) % 3 == 0
            assert min(indices) >= 0 and max(indices) < len(vertices)
            tris += len(indices) // 3
            for i in range(0, len(indices), 3):
                a, b, c = (vertices[idx] for idx in indices[i:i+3])
                u = [b[j]-a[j] for j in range(3)]
                v = [c[j]-a[j] for j in range(3)]
                cross = (u[1]*v[2]-u[2]*v[1], u[2]*v[0]-u[0]*v[2], u[0]*v[1]-u[1]*v[0])
                if sum(n*n for n in cross) < 1e-20:
                    degenerate += 1
    assert degenerate == 0, (path.name, degenerate, 'degenerate triangles')
    names = {node.get('name'): node for node in doc.get('nodes', [])}
    if path.name == 'holding_cell_visual.glb':
        for name in ('Wall_Left', 'Wall_Right', 'Wall_Back', 'Ceiling_Slab', 'Floor_Cell',
                     'Bed_Mattress', 'Toilet_Bowl', 'ANCHOR_cell_spawn', 'ANCHOR_bed_interact',
                     'ANCHOR_gate_inside', 'ANCHOR_release_outside', 'DOOR_HINGE'):
            assert name in names, name
        assert not any(n.startswith('COL_') or n.startswith('CAM_') for n in names)
        door = names['DOOR_HINGE']
        children = [doc['nodes'][idx]['name'] for idx in door['children']]
        assert 'Door_LowerPlate' in children and 'Door_Bar_00' in children
        assert len(doc.get('images', [])) == 3
    if path.name == 'holding_cell_collision_proxies.glb':
        assert all(n.startswith('COL_') for n in names), names.keys()
    results[path.name] = {'triangles': tris, 'meshes': len(doc.get('meshes', [])),
                          'bytes': path.stat().st_size, 'degenerate_triangles': degenerate}

manifest = json.loads((ASSET / 'manifest.json').read_text(encoding='utf-8'))
assert len(results) == 6
assert results['holding_cell_visual.glb']['triangles'] == manifest['triangles_total']
assert sum(results[f'holding_cell_{part}.glb']['triangles'] for part in ('shell', 'door', 'bed', 'sanitary')) == manifest['triangles_total']
assert len(manifest['collision_proxies']) == results['holding_cell_collision_proxies.glb']['meshes']
for role, point in manifest['anchors_blender_m'].items():
    for proxy in manifest['collision_proxies']:
        center, size = proxy['center_blender_m'], proxy['size_m']
        inside = all(abs(point[i]-center[i]) < size[i]*.5 - .001 for i in range(3))
        assert not inside, (role, proxy['name'], 'anchor inside collider')
report = {'validation': 'passed', 'scope': 'exchange geometry, hierarchy, embedded images and point clearance; not game collision cooking',
          'files': results, 'anchors_outside_collision_proxies': True}
(ASSET / 'validation.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
print(json.dumps(report, indent=2))
