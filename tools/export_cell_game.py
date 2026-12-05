"""Bake transforms and group by material for WolvenKit's single-primitive mesh importer."""
import json
from pathlib import Path
import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/game/raw/arrest_jail/cell'
OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=str(ROOT / 'assets/prison_cell/source/holding_cell.blend'))
scene = bpy.context.scene
depsgraph = bpy.context.evaluated_depsgraph_get()
report = {}


def export_part(name, groups, origin):
    temporary = []
    by_material = {}
    for group in groups:
        for source in list(bpy.data.collections[group].objects):
            if source.name.startswith(('Door_Frame_', 'Door_Header', 'Door_Threshold', 'Door_Warning_')): continue
            if source.type != 'MESH':
                continue
            mesh = bpy.data.meshes.new_from_object(source.evaluated_get(depsgraph))
            mesh.transform(Matrix.Translation(-Vector(origin)) @ source.matrix_world)
            if not mesh.uv_layers:
                uv = mesh.uv_layers.new(name='UVMap')
                for poly in mesh.polygons:
                    axis = max(range(3), key=lambda i: abs(poly.normal[i]))
                    axes = [i for i in range(3) if i != axis]
                    for loop in poly.loop_indices:
                        point = mesh.vertices[mesh.loops[loop].vertex_index].co
                        uv.data[loop].uv = (point[axes[0]], point[axes[1]])
            obj = bpy.data.objects.new('baked_' + source.name, mesh)
            scene.collection.objects.link(obj)
            temporary.append(obj)
            assert len(mesh.materials) == 1, source.name
            by_material.setdefault(mesh.materials[0].name, []).append(obj)
    materials = []
    exported = []
    for idx, (material_name, objects) in enumerate(sorted(by_material.items())):
        bpy.ops.object.select_all(action='DESELECT')
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        bpy.ops.object.join()
        obj = bpy.context.object
        obj.name = obj.data.name = f'submesh_{idx:02d}_LOD_1'
        obj.modifiers.new('Game triangles', 'TRIANGULATE')
        mat = bpy.data.materials[material_name]
        bsdf = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
        images = [n.image for n in mat.node_tree.nodes if n.type == 'TEX_IMAGE' and n.image]
        materials.append({'slot': idx, 'name': material_name,
            'color_linear': list(bsdf.inputs['Base Color'].default_value),
            'metalness': bsdf.inputs['Metallic'].default_value,
            'roughness': bsdf.inputs['Roughness'].default_value,
            'emission': bsdf.inputs['Emission Strength'].default_value,
            'texture': Path(images[0].filepath).name if images else None})
        exported.append(obj)
    bpy.ops.object.select_all(action='DESELECT')
    for obj in exported:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(OUT / (name + '.glb')), export_format='GLB',
        use_selection=True, export_apply=True, export_yup=True, export_tangents=True,
        export_cameras=False, export_lights=False, export_animations=False)
    report[name] = {'materials': materials, 'pivot_blender_m': list(origin)}
    for obj in exported:
        mesh = obj.data
        bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.meshes.remove(mesh)


export_part('cell_static', ['01_SHELL', '02_CEILING', '05_SANITARY', '06_FIXTURES', '07_DETAILS'], (0,0,0))
export_part('cell_door', ['03_DOOR'], (-.68,-2.67,0))
bpy.ops.wm.open_mainfile(filepath=str(ROOT/'assets/severe_cell/source/severe_cell.blend'))
scene=bpy.context.scene
depsgraph=bpy.context.evaluated_depsgraph_get()
export_part('severe_static',['SEVERE_SHELL'],(0,0,0))
(OUT / 'materials.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
print('GAME_GLBS_READY', str(OUT))
