"""Author an original, modular detention cell in Blender. Run with --background --python.

This produces exchange assets, not REDengine cooked meshes or a game-ready archive.
"""
import argparse
import json
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/prison_cell'
for name in ('source', 'exports', 'textures', 'previews'):
    (OUT / name).mkdir(parents=True, exist_ok=True)

args = argparse.ArgumentParser()
args.add_argument('--no-render', action='store_true')
options = args.parse_args(sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else [])

bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
for collection in list(bpy.data.collections):
    if collection.name != 'Collection':
        bpy.data.collections.remove(collection)
base_collection = bpy.data.collections.get('Collection')
if base_collection:
    bpy.data.collections.remove(base_collection)

scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
scene.unit_settings.scale_length = 1
scene.render.engine = 'CYCLES'
scene.cycles.samples = 48
scene.cycles.use_denoising = True
scene.render.resolution_x = 1600
scene.render.resolution_y = 1200
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = 'PNG'
scene.world.color = (0.12, 0.12, 0.12)
scene.view_settings.view_transform = 'AgX'
scene.render.film_transparent = False

collections = {}
for name in ('01_SHELL', '02_CEILING', '03_DOOR', '04_BED', '05_SANITARY',
             '06_FIXTURES', '07_DETAILS', '08_ANCHORS', '09_COLLISION', '10_PRESENTATION'):
    coll = bpy.data.collections.new(name)
    scene.collection.children.link(coll)
    collections[name] = coll


def move_to(obj, group):
    for coll in list(obj.users_collection):
        coll.objects.unlink(obj)
    collections[group].objects.link(obj)
    return obj


def texture(name, base, grain, seed):
    rng = np.random.default_rng(seed)
    size = 512
    noise = rng.normal(0, 1, (size, size))
    broad = np.repeat(np.repeat(rng.normal(0, 1, (32, 32)), 16, axis=0), 16, axis=1)
    fine = grain * (0.6 * noise + 0.4 * broad)
    # Light, deterministic pitting; no game textures are used.
    pits = rng.random((size, size)) > 0.994
    fine[pits] -= 0.08
    pixels = np.ones((size, size, 4), dtype=np.float32)
    for channel, value in enumerate(base):
        pixels[:, :, channel] = np.clip(value + fine, 0, 1)
    image = bpy.data.images.new(name, width=size, height=size, alpha=True)
    image.pixels.foreach_set(pixels.ravel())
    image.filepath_raw = str(OUT / 'textures' / (name + '.png'))
    image.file_format = 'PNG'
    image.save()
    image.pack()
    return image


def material(name, color, metallic=0, roughness=0.6, image=None, glow=0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    bsdf = next((n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
    if bsdf is None:
        bsdf = mat.node_tree.nodes.new('ShaderNodeBsdfPrincipled')
        output = next((n for n in mat.node_tree.nodes if n.type == 'OUTPUT_MATERIAL'), None)
        if output is None:
            output = mat.node_tree.nodes.new('ShaderNodeOutputMaterial')
        mat.node_tree.links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    bsdf.inputs['Base Color'].default_value = (*color, 1)
    bsdf.inputs['Metallic'].default_value = metallic
    bsdf.inputs['Roughness'].default_value = roughness
    if image:
        tex = mat.node_tree.nodes.new('ShaderNodeTexImage')
        tex.image = image
        mat.node_tree.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
    if glow:
        bsdf.inputs['Emission Color'].default_value = (*color, 1)
        bsdf.inputs['Emission Strength'].default_value = glow
    return mat


mats = {
    'concrete': material('M_Concrete_Ash', (0.44, 0.46, 0.43), roughness=.87,
                         image=texture('concrete_basecolor', (.44, .46, .43), .025, 2077)),
    'paint': material('M_Paint_Seafoam', (.16, .25, .23), metallic=.12, roughness=.63),
    'steel': material('M_Steel_Graphite', (.065, .085, .09), metallic=.8, roughness=.37),
    'silver': material('M_Steel_Brushed', (.37, .43, .44), metallic=.9, roughness=.29),
    'floor': material('M_Floor_Resin', (.18, .21, .20), metallic=.1, roughness=.74,
                      image=texture('floor_basecolor', (.18, .21, .20), .014, 1001)),
    'fabric': material('M_Mattress_Olive', (.21, .26, .19), roughness=.96,
                       image=texture('mattress_basecolor', (.21, .26, .19), .017, 54)),
    'black': material('M_Rubber_Black', (.016, .022, .024), roughness=.85),
    'amber': material('M_Safety_Amber', (.98, .44, .055), metallic=.12, roughness=.48),
    'white': material('M_Sign_Bone', (.76, .78, .69), roughness=.55),
    'cyan': material('M_Light_Cyan', (.31, .86, .84), roughness=.25, glow=3),
    'status': material('M_Light_Amber', (1, .26, .025), roughness=.3, glow=2),
}


def finish(obj, name, mat, group, bevel=0):
    obj.name = name
    move_to(obj, group)
    obj.data.materials.append(mats[mat])
    obj['asset_role'] = group
    if bevel:
        mod = obj.modifiers.new('Edge highlights', 'BEVEL')
        mod.width, mod.segments = bevel, 2
        mod.affect = 'EDGES'
        obj.modifiers.new('Weighted surface normals', 'WEIGHTED_NORMAL')
    return obj


def box(name, center, size, mat='steel', group='07_DETAILS', bevel=.015):
    bpy.ops.mesh.primitive_cube_add(size=1, location=center)
    obj = bpy.context.object
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(obj, name, mat, group, min(bevel, min(size) * .24))


def cylinder(name, center, radius, depth, mat='steel', group='07_DETAILS', direction=(0, 0, 1), vertices=20):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=center)
    obj = bpy.context.object
    obj.rotation_euler = Vector(direction).to_track_quat('Z', 'Y').to_euler()
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(obj, name, mat, group, min(.006, depth * .24, radius * .24))


def torus(name, center, major, minor, mat='silver', group='05_SANITARY', scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_torus_add(major_segments=32, minor_segments=8,
                                  major_radius=major, minor_radius=minor, location=center)
    obj = bpy.context.object
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(obj, name, mat, group)


def empty(name, position, group='08_ANCHORS', role=None):
    obj = bpy.data.objects.new(name, None)
    obj.location = position
    obj.empty_display_type = 'ARROWS'
    obj.empty_display_size = .3
    collections[group].objects.link(obj)
    if role:
        obj['interaction_role'] = role
    return obj


def label(name, text, center, size, mat='white', group='07_DETAILS'):
    bpy.ops.object.text_add(location=center, rotation=(math.pi / 2, 0, 0))
    obj = bpy.context.object
    obj.data.body, obj.data.size = text, size
    obj.data.extrude, obj.data.space_character = .0007, 1.12
    obj.data.align_x = 'CENTER'
    obj = finish(obj, name, mat, group)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target='MESH')
    return bpy.context.object


colliders = []


def collider(name, center, size, parent=None):
    obj = box('COL_' + name, center, size, 'amber', '09_COLLISION', bevel=0)
    obj.display_type = 'WIRE'
    obj.hide_render = True
    obj['collision_intent'] = 'box_proxy_only_not_cooked'
    record = {'name': obj.name, 'shape': 'box', 'center_blender_m': list(center),
              'size_m': list(size), 'moving_with': parent.name if parent else None}
    colliders.append(record)
    if parent:
        world = obj.matrix_world.copy()
        obj.parent = parent
        obj.matrix_world = world
    return obj


# Room interior: x [-3,3], y [-2.5,2.5], z [0,3.1]; front faces -Y.
box('Floor_Cell', (0, 0, -.12), (6.56, 5.56, .24), 'floor', '01_SHELL', .025)
box('Floor_Corridor', (0, -3.79, -.12), (7.6, 2.02, .24), 'floor', '01_SHELL', .025)
collider('Floor_Cell', (0, 0, -.12), (6.56, 5.56, .24))
collider('Floor_Corridor', (0, -3.79, -.12), (7.6, 2.02, .24))
walls = [
    ('Wall_Left', (-3.14, 0, 1.55), (.28, 5.56, 3.1)),
    ('Wall_Right', (3.14, 0, 1.55), (.28, 5.56, 3.1)),
    ('Wall_Back', (0, 2.64, 1.55), (6, .28, 3.1)),
    ('Wall_FrontLeft', (-1.875, -2.64, 1.55), (2.25, .28, 3.1)),
    ('Wall_FrontRight', (1.875, -2.64, 1.55), (2.25, .28, 3.1)),
    ('Wall_DoorLintel', (0, -2.64, 2.8), (1.5, .28, .6)),
]
for name, center, dims in walls:
    box(name, center, dims, 'concrete', '01_SHELL', .018)
    collider(name, center, dims)
box('Ceiling_Slab', (0, 0, 3.22), (6.56, 5.56, .24), 'concrete', '02_CEILING', .02)
collider('Ceiling', (0, 0, 3.22), (6.56, 5.56, .24))

# Low panel band and readable architectural seams.
for side in (-1, 1):
    for idx, y in enumerate((-1.85, -.6, .65, 1.9)):
        box(f'Wainscot_{side}_{idx}', (side * 2.974, y, .51), (.035, 1.22, .96), 'paint')
    box(f'Skirting_{side}', (side * 2.96, 0, .075), (.05, 5, .15))
    box(f'Wall_Rail_{side}', (side * 2.95, 0, 1.08), (.07, 5, .06), 'silver')
for idx, x in enumerate((-2.25, -.75, .75, 2.25)):
    box(f'Back_LowerPanel_{idx}', (x, 2.473, .51), (1.47, .035, .96), 'paint')
    if idx < 3:
        box(f'Back_ConcreteJoint_{idx}', (x + .75, 2.493, 2.08), (.018, .012, 2.04), 'steel', bevel=0)
box('Back_Skirting', (0, 2.46, .075), (6, .05, .15))
box('Back_Rail', (0, 2.45, 1.08), (6, .07, .06), 'silver')

# Front door opening is real, not a painted rectangular patch.
for side in (-1, 1):
    box(f'Door_Frame_{side}', (side * .725, -2.665, 1.25), (.1, .38, 2.5))
    box(f'Door_Warning_{side}', (side * .8, -2.806, 1.2), (.042, .009, 2.34), 'amber', bevel=.002)
box('Door_Header', (0, -2.665, 2.47), (1.55, .38, .1))
box('Door_Threshold', (0, -2.64, .015), (1.5, .38, .03), 'silver', bevel=.007)
hinge = empty('DOOR_HINGE', (-.68, -2.67, 0), '03_DOOR', 'door_hinge')
hinge['open_rotation_z_degrees'] = -100
door_parts = []


def door_box(name, center, size, mat='steel'):
    obj = box(name, center, size, mat, '03_DOOR', .009)
    door_parts.append(obj)
    return obj


door_box('Door_LowerPlate', (0, -2.67, .56), (1.36, .09, .99))
for side in (-1, 1):
    door_box(f'Door_Upright_{side}', (side * .655, -2.67, 1.23), (.05, .10, 2.34))
for z in (1.08, 2.38):
    door_box(f'Door_Crossbar_{z}', (0, -2.67, z), (1.36, .1, .06))
for idx, x in enumerate(np.linspace(-.52, .52, 7)):
    door_box(f'Door_Bar_{idx:02}', (float(x), -2.67, 1.73), (.035, .07, 1.25), 'silver')
door_box('Door_HandlePlate', (.46, -2.742, 1), (.14, .025, .18), 'silver')
door_box('Door_Handle', (.46, -2.79, 1), (.035, .08, .12), 'black')
for obj in door_parts:
    world = obj.matrix_world.copy()
    obj.parent = hinge
    obj.matrix_world = world
collider('Door_Moving', (0, -2.67, 1.23), (1.36, .12, 2.38), hinge)
for z in (.24, 1.22, 2.21):
    cylinder(f'Hinge_{z}', (-.71, -2.69, z), .045, .16, 'silver', '03_DOOR')

# Separate bed module; the interaction point is beside the mattress, never inside it.
box('Bed_Frame', (-2.32, 1, .41), (1.18, 2.27, .12), 'steel', '04_BED', .025)
box('Bed_Mattress', (-2.32, 1, .56), (1.1, 2.15, .22), 'fabric', '04_BED', .085)
box('Bed_Pillow', (-2.32, 1.75, .715), (.74, .44, .10), 'white', '04_BED', .06)
box('Bed_FootBlanket', (-2.32, .28, .69), (1.11, .62, .045), 'paint', '04_BED', .018)
for x in (-2.77, -1.87):
    for y in (.13, 1.87):
        box(f'Bed_Leg_{x}_{y}', (x, y, .19), (.075, .075, .38), 'silver', '04_BED', .008)
collider('Bed', (-2.32, 1, .34), (1.18, 2.27, .68))
for idx in range(6):
    box(f'Blanket_Stitch_{idx}', (-2.32, .06 + idx * .09, .716), (1.06, .007, .003), 'silver', '04_BED', .001)

# Compact prison-grade stainless toilet and basin.
cylinder('Toilet_Pedestal', (2.24, 1.65, .21), .19, .42, 'silver', '05_SANITARY', vertices=32)
torus('Toilet_Bowl', (2.24, 1.59, .45), .255, .085, scale=(1, 1.25, 1.1))
cylinder('Toilet_BowlInterior', (2.24, 1.59, .41), .205, .025, 'black', '05_SANITARY', vertices=32)
box('Toilet_BackHousing', (2.24, 2.24, .63), (.6, .36, 1.1), 'silver', '05_SANITARY', .06)
cylinder('Toilet_Flush', (2.24, 2.041, 1.04), .035, .025, 'steel', '05_SANITARY', (0, 1, 0))
box('Basin_Base', (2.57, .56, .81), (.69, .72, .18), 'silver', '05_SANITARY', .055)
box('Basin_Inside', (2.51, .56, .906), (.44, .49, .012), 'black', '05_SANITARY', .05)
cylinder('Basin_Drain', (2.51, .56, .916), .042, .008, 'silver', '05_SANITARY')
cylinder('Basin_TapStem', (2.81, .56, 1.03), .022, .25, 'silver', '05_SANITARY')
cylinder('Basin_TapOutlet', (2.70, .56, 1.145), .022, .23, 'silver', '05_SANITARY', (1, 0, 0))
cylinder('Basin_DrainPipe', (2.68, .56, .52), .037, .49, 'silver', '05_SANITARY')
collider('Toilet', (2.24, 1.72, .58), (.72, 1.28, 1.16))
collider('Basin', (2.57, .56, .79), (.69, .72, .24))

# Restrained furniture and utilitarian services.
box('Bench_Seat', (2.51, -1.12, .46), (.72, 1.25, .1), 'paint', '06_FIXTURES', .025)
for y in (-1.56, -.68):
    box(f'Bench_Bracket_{y}', (2.68, y, .30), (.4, .065, .3), 'silver', '06_FIXTURES')
collider('Bench', (2.51, -1.12, .25), (.72, 1.25, .5))
box('Rear_Shelf', (.05, 2.17, 1.12), (1.3, .55, .07), 'steel', '06_FIXTURES')
collider('Rear_Shelf', (.05, 2.17, 1.12), (1.3, .55, .07))
box('Vent_Outer', (1.4, 2.43, 2.39), (.94, .12, .43), 'steel', '06_FIXTURES')
for idx in range(7):
    box(f'Vent_Slat_{idx}', (1.4, 2.355, 2.23 + idx * .052), (.85, .04, .02), 'silver')
box('Call_Panel', (.99, -2.48, 1.36), (.19, .065, .33), 'steel', '06_FIXTURES')
cylinder('Call_Button', (.99, -2.435, 1.34), .037, .02, 'status', '06_FIXTURES', (0, 1, 0))
box('Call_Light', (.99, -2.438, 1.44), (.09, .012, .025), 'cyan')
for x in (-2.77, 2.77):
    cylinder(f'Conduit_{x}', (x, 2.42, 1.92), .028, 2.16, 'silver', '06_FIXTURES')
    for z in (1.3, 2.4):
        box(f'Pipe_Clamp_{x}_{z}', (x, 2.443, z), (.10, .065, .045), 'steel')
for x in (-1.8, 1.8):
    box(f'Ceiling_Beam_{x}', (x, 0, 3.025), (.16, 5.05, .15), 'steel', '02_CEILING')
box('Light_Fixture', (0, .1, 3.018), (.35, 2.6, .13), 'steel', '02_CEILING')
box('Light_Diffuser', (0, .1, 2.947), (.23, 2.42, .018), 'cyan', '02_CEILING', .006)
box('Rear_ServiceLight', (0, 2.39, 2.79), (1.8, .12, .09), 'steel', '06_FIXTURES')
box('Rear_ServiceLightLens', (0, 2.315, 2.79), (1.67, .026, .045), 'cyan')

# Floor grating, anti-slip ribs and signage, all original geometry.
box('Drain_Recess', (1.45, .55, .008), (.32, 1.2, .016), 'black', bevel=.004)
for idx in range(12):
    box(f'Drain_Grille_{idx}', (1.45, .01 + idx * .097, .02), (.30, .022, .012), 'silver', bevel=.003)
for x in (-.92, .92):
    box(f'Floor_Boundary_{x}', (x, -2.34, .005), (.055, .70, .01), 'amber', bevel=.002)
for idx in range(8):
    box(f'Corridor_Tread_{idx}', (0, -2.9 - idx * .1, .004), (1.38, .025, .008), 'steel', bevel=.002)
box('Front_SignPlate', (1.63, -2.792, 2.20), (1.16, .025, .70), 'steel')
label('Front_CellNumber', '01', (1.63, -2.811, 2.15), .46, 'amber')
label('Front_CellLabel', 'HOLDING', (1.63, -2.813, 1.96), .105)
box('Back_SignPlate', (-.25, 2.454, 1.98), (1.45, .025, .62), 'steel')
label('Back_NCPD', 'NCPD', (-.25, 2.434, 2.02), .23)
label('Back_HoldingLabel', 'TEMPORARY DETENTION', (-.25, 2.432, 1.84), .066, 'amber')
label('Front_Warning', 'AUTHORIZED PERSONNEL ONLY', (-1.8, -2.791, 1.52), .08, 'steel')

anchors = {
    'cell_spawn': (0, .10, .04),
    'bed_interact': (-1.30, .88, .04),
    'gate_inside': (0, -1.72, .04),
    'release_outside': (0, -3.85, .04),
}
for name, point in anchors.items():
    marker = empty('ANCHOR_' + name, point, role=name)
    marker['units'] = 'meters_blender_local_not_world_coordinates'


def area(name, position, power, color, size, target, size_y=None):
    data = bpy.data.lights.new(name, type='AREA')
    data.energy, data.color = power, color
    if size_y:
        data.shape = 'RECTANGLE'
        data.size, data.size_y = size, size_y
    else:
        data.shape, data.size = 'DISK', size
    obj = bpy.data.objects.new(name, data)
    obj.location = position
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat('-Z', 'Y').to_euler()
    collections['10_PRESENTATION'].objects.link(obj)
    return obj


area('Key_Softbox', (1, -4.8, 7), 1700, (1, .86, .70), 6, (0, 0, 0))
area('Fill_Softbox', (-4, -1, 5), 1300, (.65, .85, 1), 4, (0, 0, 1))
area('Rim_Softbox', (2, 4.5, 6), 1600, (.73, 1, .95), 4, (0, 0, 1))
area('Interior_Luminaire', (0, .1, 2.9), 170, (.7, 1, .94), .25, (0, .1, 0), 2.3)


def camera(name, point, target, lens=40, ortho=None):
    data = bpy.data.cameras.new(name)
    data.lens, data.clip_end = lens, 200
    if ortho:
        data.type, data.ortho_scale = 'ORTHO', ortho
    obj = bpy.data.objects.new(name, data)
    obj.location = point
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat('-Z', 'Y').to_euler()
    collections['10_PRESENTATION'].objects.link(obj)
    return obj


cameras = {
    'overview': camera('CAM_Cutaway', (10, -13.8, 10.5), (0, -.5, 1), ortho=11.6),
    'interior': camera('CAM_Interior', (.25, -2.12, 1.63), (-.35, 1.2, 1.37), lens=21),
    'plan': camera('CAM_Plan', (0, -.9, 15), (0, -.9, 0), ortho=11),
    'exterior': camera('CAM_Front', (6.8, -11.4, 4.5), (0, -1, 1.3), lens=42),
}
scene.camera = cameras['overview']

# Model stats and deterministic authoring metadata, independent of render cutaways.
depsgraph = bpy.context.evaluated_depsgraph_get()
triangle_counts = {}
for key, coll in collections.items():
    if key in ('09_COLLISION', '10_PRESENTATION', '08_ANCHORS'):
        continue
    triangles = 0
    for obj in coll.objects:
        if obj.type == 'MESH':
            evaluated = obj.evaluated_get(depsgraph)
            mesh = evaluated.to_mesh()
            mesh.calc_loop_triangles()
            triangles += len(mesh.loop_triangles)
            evaluated.to_mesh_clear()
    triangle_counts[key] = triangles

manifest = {
    'asset': 'Arrest and Jail - Holding Cell 01', 'version': '0.1-model',
    'generator': 'tools/build_cell.py', 'blender_version': bpy.app.version_string,
    'status': 'original_exchange_model_not_game_ready', 'units': 'meters',
    'interior_size_xyz_m': [6, 5, 3.1], 'door_clear_width_m': 1.35,
    'door_clear_height_m': 2.42, 'front_direction_blender': '-Y',
    'gltf_coordinates': 'Y-up; local point (x,y,z) in Blender becomes (x,z,-y) in glTF',
    'anchors_blender_m': {k: list(v) for k, v in anchors.items()},
    'door': {'hinge_blender_m': list(hinge.location), 'open_z_degrees': -100,
             'note': 'hinge transform is authored; no runtime animation/controller is bundled'},
    'triangles_evaluated': triangle_counts,
    'triangles_total': sum(triangle_counts.values()),
    'collision_proxies': colliders,
    'game_integration_pending': ['REDengine mesh/material conversion', 'PhysX collision cooking',
        'entity and door controller authoring', 'sector placement and streaming',
        'CET anchor world transform and interactions', 'in-game navigation and collision validation'],
}
(OUT / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding='utf-8')


def export(name, groups):
    bpy.ops.object.select_all(action='DESELECT')
    for group in groups:
        for obj in collections[group].objects:
            obj.hide_set(False)
            obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(OUT / 'exports' / name), export_format='GLB',
        use_selection=True, export_apply=True, export_yup=True, export_extras=True,
        export_cameras=False, export_lights=False, export_animations=False)


visual_groups = [key for key in collections if key not in ('09_COLLISION', '10_PRESENTATION')]
export('holding_cell_visual.glb', visual_groups)
export('holding_cell_shell.glb', ['01_SHELL', '02_CEILING', '06_FIXTURES', '07_DETAILS', '08_ANCHORS'])
export('holding_cell_door.glb', ['03_DOOR'])
export('holding_cell_bed.glb', ['04_BED'])
export('holding_cell_sanitary.glb', ['05_SANITARY'])
export('holding_cell_collision_proxies.glb', ['09_COLLISION'])
for obj in collections['09_COLLISION'].objects:
    obj.hide_set(True)
bpy.ops.object.select_all(action='DESELECT')

# The native source always contains the complete room, roof and closed door.
scene.camera = cameras['exterior']
bpy.ops.wm.save_as_mainfile(filepath=str(OUT / 'source' / 'holding_cell.blend'))

if not options.no_render:
    for name, cam in cameras.items():
        scene.camera = cam
        # Cutaways affect renders only; neither source nor exports lose walls/roof.
        hide = set()
        if name == 'overview':
            hide.update(('Wall_Right', 'Wall_FrontLeft', 'Wall_FrontRight', 'Wall_DoorLintel'))
        collections['02_CEILING'].hide_render = name in ('overview', 'plan')
        for obj in collections['01_SHELL'].objects:
            obj.hide_render = obj.name in hide
        # Details attached to a removed wall are hidden with their parent wall for clarity.
        for obj in collections['07_DETAILS'].objects:
            obj.hide_render = (name == 'overview' and (
                obj.name.startswith(('Wainscot_1_', 'Skirting_1', 'Wall_Rail_1', 'Front_', 'Door_Warning_1', 'Call_'))))
        for obj in collections['06_FIXTURES'].objects:
            obj.hide_render = name == 'overview' and obj.name.startswith('Call_')
        scene.render.filepath = str(OUT / 'previews' / (name + '.png'))
        bpy.ops.render.render(write_still=True)
    print('RENDERS_READY', str(OUT / 'previews'))

print('ASSET_READY', str(OUT), 'TRIANGLES', manifest['triangles_total'])
