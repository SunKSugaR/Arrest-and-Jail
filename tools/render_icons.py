"""Offline studio renders of the AAJ inventory icons.

The handcuff icon is rasterized from the game's own closed-handcuff mesh
geometry (positions and indices only; no textures are copied). The key has no
game model, so it is built from simple extruded primitives and rendered with
the same camera, lights and steel shading so both icons read as one set.
Output tiles are transparent, centred and padded like native item icons.
"""
import json
import math
import struct

import numpy as np
from PIL import Image

SUPERSAMPLE = 4
FILL = .74  # longest projected side / tile side, leaves native-style margins


def cuff_triangles(document):
    import base64
    blob = document['Data']['RootChunk']['renderResourceBlob']['Data']
    header = blob['header']
    data = base64.b64decode(blob['renderBuffer']['Bytes'])
    scale = [header['quantizationScale'][a] for a in 'XYZ']
    offset = [header['quantizationOffset'][a] for a in 'XYZ']
    triangles = []
    for chunk in header['renderChunkInfos']:
        if chunk['lodMask'] != 1:
            continue
        start = chunk['chunkVertices']['byteOffsets']['Elements'][0]
        stride = chunk['chunkVertices']['vertexLayout']['slotStrides']['Elements'][0]
        vertices = np.array([[struct.unpack_from('<4h', data, start + i*stride)[k] / 32767 * scale[k] + offset[k]
                              for k in range(3)] for i in range(chunk['numVertices'])])
        first = header['indexBufferOffset'] + chunk['chunkIndices']['teOffset']
        indices = np.array(struct.unpack_from('<' + 'H'*chunk['numIndices'], data, first)).reshape(-1, 3)
        triangles.append(vertices[indices])
    return np.concatenate(triangles)


def extrude(outline, depth):
    """Closed polygon (counter-clockwise, XY) to a prism centred on Z=0."""
    outline = np.asarray(outline, float)
    top, bottom = depth / 2, -depth / 2
    centre = outline.mean(axis=0)
    faces = []
    for a, b in zip(outline, np.roll(outline, -1, axis=0)):
        faces.append([[*centre, top], [*a, top], [*b, top]])
        faces.append([[*centre, bottom], [*b, bottom], [*a, bottom]])
        faces.append([[*a, bottom], [*b, bottom], [*b, top]])
        faces.append([[*a, bottom], [*b, top], [*a, top]])
    return faces


def ring(cx, cy, outer, inner, depth, segments=48):
    faces = []
    for i in range(segments):
        a0, a1 = 2*math.pi*i/segments, 2*math.pi*(i+1)/segments
        o0, o1 = [cx+outer*math.cos(a0), cy+outer*math.sin(a0)], [cx+outer*math.cos(a1), cy+outer*math.sin(a1)]
        i0, i1 = [cx+inner*math.cos(a0), cy+inner*math.sin(a0)], [cx+inner*math.cos(a1), cy+inner*math.sin(a1)]
        for z, flip in ((depth/2, False), (-depth/2, True)):
            quad = [[*o0, z], [*o1, z], [*i1, z], [*i0, z]]
            if flip:
                quad.reverse()
            faces += [[quad[0], quad[1], quad[2]], [quad[0], quad[2], quad[3]]]
        for p, q, outward in ((o0, o1, True), (i1, i0, False)):
            faces += [[[*p, -depth/2], [*q, -depth/2], [*q, depth/2]], [[*p, -depth/2], [*q, depth/2], [*p, depth/2]]]
    return faces


def key_triangles():
    # A small cuff key: round bow, narrow shaft and a single bit, in metres.
    faces = ring(0, .034, .016, .008, .004)
    faces += extrude([[-.0028, -.040], [.0028, -.040], [.0028, .019], [-.0028, .019]], .004)
    faces += extrude([[.0028, -.040], [.0115, -.040], [.0115, -.031], [.0070, -.031], [.0070, -.027], [.0028, -.027]], .004)
    return np.array(faces)


def rotation(yaw, pitch, roll):
    def axis(i, angle):
        c, s = math.cos(math.radians(angle)), math.sin(math.radians(angle))
        m = np.eye(3)
        j, k = [(1, 2), (0, 2), (0, 1)][i]
        m[j, j], m[j, k], m[k, j], m[k, k] = c, -s, s, c
        return m
    return axis(1, yaw) @ axis(0, pitch) @ axis(2, roll)


def render(triangles, view, size, fill=FILL):
    """Orthographic z-buffered raster with two-light studio steel shading."""
    full = size * SUPERSAMPLE
    tri = triangles @ view.T
    xy = tri[..., :2]
    lo, hi = xy.reshape(-1, 2).min(axis=0), xy.reshape(-1, 2).max(axis=0)
    scale = fill * full / max(hi - lo)
    centre = (lo + hi) / 2
    screen = (xy - centre) * scale * [1, -1] + full / 2
    depth = tri[..., 2]
    normals = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    lengths = np.linalg.norm(normals, axis=1)
    keep = lengths > 1e-12
    screen, depth, normals = screen[keep], depth[keep], normals[keep] / lengths[keep, None]
    # Light the side facing the camera regardless of source winding.
    normals *= np.where(normals[:, 2:3] < 0, -1, 1)
    key = np.array([-.45, .55, .70]); key /= np.linalg.norm(key)
    rim = np.array([.65, -.25, .45]); rim /= np.linalg.norm(rim)
    half = key + [0, 0, 1]; half /= np.linalg.norm(half)
    diffuse = np.clip(normals @ key, 0, 1) * .62 + np.clip(normals @ rim, 0, 1) * .22
    specular = np.clip(normals @ half, 0, 1) ** 40 * .55
    shade = np.clip(.16 + diffuse + specular, 0, 1)
    zbuf = np.full((full, full), np.inf)
    colour = np.zeros((full, full))
    for (a, b, c), (za, zb, zc), value in zip(screen, depth, shade):
        x0, y0 = np.floor(np.minimum(np.minimum(a, b), c)).astype(int)
        x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int)
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, full-1), min(y1, full-1)
        if x1 < x0 or y1 < y0:
            continue
        px, py = np.meshgrid(np.arange(x0, x1+1) + .5, np.arange(y0, y1+1) + .5)
        area = (b[0]-a[0])*(c[1]-a[1]) - (b[1]-a[1])*(c[0]-a[0])
        if abs(area) < 1e-9:
            continue
        w0 = ((b[0]-px)*(c[1]-py) - (b[1]-py)*(c[0]-px)) / area
        w1 = ((c[0]-px)*(a[1]-py) - (c[1]-py)*(a[0]-px)) / area
        w2 = 1 - w0 - w1
        inside = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
        z = w0*za + w1*zb + w2*zc
        region = zbuf[y0:y1+1, x0:x1+1]
        nearer = inside & (z < region)
        region[nearer] = z[nearer]
        colour[y0:y1+1, x0:x1+1][nearer] = value
    covered = np.isfinite(zbuf)
    # Soft top-to-bottom studio falloff so flat faces do not read as decals.
    colour *= np.linspace(1.08, .78, full)[:, None]
    # Cool gunmetal tint, matching the desaturated look of native item renders.
    tint = np.array([.86, .92, 1.0])
    rgb = (np.clip(colour[..., None] * tint, 0, 1) * 255).astype(np.uint8)
    alpha = (covered * 255).astype(np.uint8)
    image = Image.fromarray(np.dstack([rgb, alpha]), 'RGBA')
    return image.resize((size, size), Image.Resampling.LANCZOS)


def handcuff_icon(mesh_json, size=256):
    document = json.loads(open(mesh_json, encoding='utf-8-sig').read())
    # RED Z-up mesh lying flat; tip it toward the camera like a product shot.
    return render(cuff_triangles(document), rotation(0, -32, -24), size)


def key_icon(size=256):
    return render(key_triangles(), rotation(38, -30, -40), size, fill=.66)
