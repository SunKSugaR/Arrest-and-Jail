"""Cook the blindfold's opaque depth shell and its black unlit inner surface."""
import base64
import json
import struct
from pathlib import Path

SOURCE = Path(__file__).resolve().parents[1] / 'resources/handcuffs/blindfold_shell.mesh.json'
MATERIAL = SOURCE.with_name('blindfold_black.mt.json')


def build(work, run):
    relative = Path('aaj/restraints/blindfold_shell.mesh')
    target = work/'archive'/relative
    # Clean only the assets produced by the retired particle and camera builds.
    retired = target.parent/'blindfold'
    for name in ['near.dtex', 'near.inkatlas', 'lattice.xbm', 'lattice.inkatlas',
                 *(f'range_{step}.effect' for step in range(1, 21))]:
        (retired/name).unlink(missing_ok=True)
    # The retired perception-shader experiment must not linger in the archive.
    (target.parent/'blindfold_sense.mt').unlink(missing_ok=True)
    material_path = relative.with_name('blindfold_black.mt')
    run('blindfold-black-build', 'convert', 'deserialize', MATERIAL, '-o', target.parent)
    run('blindfold-black-verify', 'convert', 'serialize', work/'archive'/material_path, '-o', work/'verify')
    material = json.loads((work/'verify'/MATERIAL.name).read_text(encoding='utf-8-sig'))['Data']['RootChunk']
    assert material['name']['$value'] == 'flat_fog_masked' and 'MVF_MeshStatic' in material['vertexFactories']
    technique, = material['techniques']
    paint, = technique['passes']
    assert technique['featureFlagsEnabledMask']['flags'] == '1'
    assert paint['stagePassNameRegular']['$value'] == 'renderstage_screenspace_vfx'
    depth_state = paint['depthStencilMode']
    assert depth_state['depthTestEnable'] and depth_state['depthFunc'] == 'COMPARISON_GreaterEqual'
    assert depth_state['depthWriteEnable'] and paint['rasterizerMode']['cullMode'] == 'CULL_None'
    # On a passing fragment, RGB = 0 * shader color + 0 * scene color.
    # Preserve scene alpha for postprocessing. Closer opaque geometry fails depth.
    blend = paint['blendMode']['renderTarget']['Elements'][0]
    assert blend['blendEnable'] and blend['writeMask'] == 'MASK_RGB'
    assert blend['colorOp'] == 'OP_Add' and blend['srcFactor'] == blend['destFactor'] == 'FAC_Zero'
    run('blindfold-shell-build', 'convert', 'deserialize', SOURCE, '-o', target.parent)
    run('blindfold-shell-verify', 'convert', 'serialize', target, '-o', work/'verify')
    source = json.loads(SOURCE.read_text(encoding='utf-8'))['Data']['RootChunk']
    mesh = json.loads((work/'verify'/SOURCE.name).read_text(encoding='utf-8-sig'))['Data']['RootChunk']
    blob = mesh['renderResourceBlob']['Data']
    assert blob['renderBuffer']['Bytes'] == source['renderResourceBlob']['Data']['renderBuffer']['Bytes']
    assert mesh['appearances'][0]['Data']['chunkMaterials'] == [e['name'] for e in mesh['materialEntries']]
    depth, black = [m['Data'] for m in mesh['preloadLocalMaterialInstances']]
    assert not depth['enableMask'] and depth['baseMaterial']['DepotPath']['$value'] == r'engine\materials\metal_base.remt'
    assert black['baseMaterial']['DepotPath']['$value'].replace('\\', '/') == material_path.as_posix()
    assert black['values'] == source['preloadLocalMaterialInstances'][1]['Data']['values']
    header = blob['header']
    data = base64.b64decode(blob['renderBuffer']['Bytes'])
    outer, inner = header['renderChunkInfos']
    assert len(data) == header['indexBufferOffset'] + header['indexBufferSize']
    for chunk, radius in [(outer, 1.0), (inner, 0.995)]:
        offset = chunk['chunkVertices']['byteOffsets']['Elements'][0]
        for i in range(chunk['numVertices']):
            xyz = struct.unpack_from('<3h', data, offset + 8*i)
            assert abs(sum((v/32767)**2 for v in xyz) - radius**2) < 0.0002
        start = header['indexBufferOffset'] + chunk['chunkIndices']['teOffset']
        faces = struct.unpack_from(f"<{chunk['numIndices']}H", data, start)
        # Every oriented edge has an opposite, including across both poles.
        edges = set()
        for a, b, c in zip(faces[::3], faces[1::3], faces[2::3]):
            edges.update(((a, b), (b, c), (c, a)))
        assert max(faces) < chunk['numVertices'] and len(edges) == len(faces)
        assert all((b, a) in edges for a, b in edges)
    return [relative, material_path]
