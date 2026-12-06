"""Rendered inventory icons and their REDengine atlas.

Two transparent 256px tiles, with the same mapping at every UI resolution.
No borrowed icon artwork or runtime dependency on another mod.
"""
import copy
import base64
import hashlib
import json
from pathlib import Path
from PIL import Image
import render_icons

CUFF_MESH = Path(__file__).resolve().parents[1] / '.reference/restraints/json/handcuffs_a_closed.mesh.json'


def draw_icons(path):
    # Studio renders: the game's closed-handcuff geometry and a primitive key.
    canvas = Image.new('RGBA', (512, 256))
    canvas.alpha_composite(render_icons.handcuff_icon(CUFF_MESH), (0, 0))
    canvas.alpha_composite(render_icons.key_icon(), (256, 0))
    canvas.save(path)
    for box in ((0, 0, 256, 256), (256, 0, 512, 256)):
        alpha = canvas.crop(box).getchannel('A')
        assert alpha.getextrema() == (0, 255)
        left, top, right, bottom = alpha.getbbox()
        # Native item icons keep clear margins; never touch the tile edge.
        assert left >= 8 and top >= 8 and right <= 248 and bottom <= 248, (box, alpha.getbbox())


def build(work, header, run):
    raw = work / 'icons-raw'
    raw.mkdir(exist_ok=True)
    png = raw / 'inventory_icons.png'
    draw_icons(png)
    out = work / 'archive/aaj/restraints'
    run('icons-import', 'import', png, '-o', out)
    texture = out / 'inventory_icons.xbm'
    run('icons-texture-json', 'convert', 'serialize', texture, '-o', work / 'verify')
    texture_json = work / 'verify/inventory_icons.xbm.json'
    document = json.loads(texture_json.read_text(encoding='utf-8-sig'))
    root = document['Data']['RootChunk']
    assert root['width'] == 512 and root['height'] == 256
    # CLI imports generic textures by default. UI textures must stay resident.
    root['setup']['group'] = 'TEXG_Generic_UI'
    root['setup']['isStreamable'] = 0
    root['setup']['isGamma'] = 1
    texture_json.write_text(json.dumps(document, indent=2), encoding='utf-8')
    run('icons-texture-build', 'convert', 'deserialize', texture_json, '-o', out)
    name = lambda s: {'$type': 'CName', '$storage': 'string', '$value': s}
    parts = [{'$type': 'inkTextureAtlasMapper', 'partName': name(part),
              'clippingRectInPixels': {'$type': 'Rect', 'left': i*256, 'top': 0,
                                       'right': (i+1)*256, 'bottom': 256},
              'clippingRectInUVCoords': {'$type': 'RectF', 'Left': i/2, 'Top': 0,
                                         'Right': (i+1)/2, 'Bottom': 1}}
             for i, part in enumerate(('handcuffs', 'handcuff_key'))]
    ref = {'DepotPath': {'$type': 'ResourcePath', '$storage': 'string',
                        '$value': 'aaj\\restraints\\inventory_icons.xbm'}, 'Flags': 'Soft'}
    atlas = {'Header': header, 'Data': {'Version': 195, 'BuildVersion': 0,
        'RootChunk': {'$type': 'inkTextureAtlas', 'cookingPlatform': 'PLATFORM_PC',
            'activeTexture': 'StaticTexture', 'textureResolution': 'UltraHD_3840_2160',
            'isSingleTextureMode': 1, 'texture': ref, 'parts': parts, 'slices': [],
            'slots': {'Elements': [copy.deepcopy({'$type': 'inkTextureSlot',
                'texture': ref, 'parts': parts, 'slices': []}) for _ in range(3)]}},
        'EmbeddedFiles': []}}
    path = work / 'json/inventory_icons.inkatlas.json'
    path.write_text(json.dumps(atlas, indent=2), encoding='utf-8')
    run('icons-atlas-build', 'convert', 'deserialize', path, '-o', out)
    for filename in ('inventory_icons.xbm', 'inventory_icons.inkatlas'):
        run(filename+'-verify', 'convert', 'serialize', out/filename, '-o', work/'verify')
    checked = json.loads((work/'verify/inventory_icons.inkatlas.json').read_text(encoding='utf-8-sig'))['Data']['RootChunk']
    for slot in checked['slots']['Elements']:
        assert slot['texture'] == ref and slot['parts'] == parts
    checked = json.loads(texture_json.read_text(encoding='utf-8-sig'))['Data']['RootChunk']
    assert checked['setup']['group'] == 'TEXG_Generic_UI' and not checked['setup']['isStreamable']
    assert checked['setup']['isGamma']
    # WolvenKit imports PNGs with the texture origin at the bottom left. Verify
    # all RGBA bytes after roundtrip, including transparent holes and outlines.
    blob = checked['renderTextureResource']['renderResourceBlobPC']['Data']
    pixels = base64.b64decode(blob['textureData']['Bytes'])[:512*256*4]
    restored = Image.frombytes('RGBA', (512, 256), pixels).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    assert restored.tobytes() == Image.open(png).convert('RGBA').tobytes()
    return {name: hashlib.sha256((out/name).read_bytes()).hexdigest()
            for name in ('inventory_icons.xbm', 'inventory_icons.inkatlas')}
