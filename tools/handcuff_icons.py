"""Deterministic, original inventory glyphs and their REDengine atlas.

Two transparent 256px tiles, with the same mapping at every UI resolution.
No borrowed icon artwork or runtime dependency on another mod.
"""
import copy
import base64
import hashlib
import json
from PIL import Image, ImageDraw


def draw_icons(path):
    scale = 4
    canvas = Image.new('RGBA', (512 * scale, 256 * scale))

    def tile(key=False):
        image = Image.new('RGBA', (256 * scale, 256 * scale))
        d = ImageDraw.Draw(image)
        def ellipse(box, fill, width=0):
            box = tuple(int(v * scale) for v in box)
            if width:
                d.ellipse(box, outline=fill, width=int(width * scale))
            else:
                d.ellipse(box, fill=fill)
        def rect(box, fill, radius=0):
            d.rounded_rectangle(tuple(int(v * scale) for v in box), radius * scale, fill=fill)
        if not key:
            # Two lock bodies and full steel wrist rings, linked at the centre.
            ellipse((98, 112, 158, 144), '#526575', 12)
            ellipse((100, 113, 156, 141), '#c7d8df', 4)
            for x in (10, 142):
                ellipse((x, 64, x + 104, 186), '#243640', 18)
                ellipse((x + 2, 64, x + 102, 182), '#a6bac7', 12)
                ellipse((x + 4, 65, x + 100, 179), '#e0e8eb', 4)
                rect((x + 73, 112, x + 108, 156), '#243640', 5)
                rect((x + 74, 110, x + 106, 150), '#8fa6b5', 4)
                rect((x + 77, 112, x + 103, 118), '#e0e8eb', 2)
                ellipse((x + 87, 125, x + 94, 132), '#172a35')
                rect((x + 89, 130, x + 92, 138), '#172a35')
            image = image.rotate(-23, Image.Resampling.BICUBIC)
        else:
            # Hollow bow, narrow shaft and two distinct teeth.
            rect((119, 102, 140, 220), '#293e4a', 3)
            rect((120, 102, 136, 216), '#afc3ce', 2)
            rect((122, 107, 126, 210), '#eff3f5', 1)
            rect((136, 185, 159, 198), '#adbfca', 2)
            rect((136, 208, 153, 219), '#adbfca', 2)
            ellipse((85, 28, 170, 113), '#293e4a', 18)
            ellipse((87, 28, 166, 109), '#c0d0d8', 12)
            ellipse((90, 29, 163, 105), '#f0f4f5', 3)
            image = image.rotate(-38, Image.Resampling.BICUBIC)
        return image

    canvas.alpha_composite(tile(), (0, 0))
    canvas.alpha_composite(tile(True), (256 * scale, 0))
    canvas = canvas.resize((512, 256), Image.Resampling.LANCZOS)
    canvas.save(path)
    for box in ((0, 0, 256, 256), (256, 0, 512, 256)):
        alpha = canvas.crop(box).getchannel('A')
        assert alpha.getextrema() == (0, 255)
        assert alpha.getbbox() is not None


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
