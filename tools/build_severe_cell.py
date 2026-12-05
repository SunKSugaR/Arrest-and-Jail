"""Author the compact bed-only cell. Run in Blender; native bed/door spawn separately."""
import json
from pathlib import Path
import bpy
from mathutils import Vector

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/severe_cell'
(OUT/'source').mkdir(parents=True,exist_ok=True)
(OUT/'previews').mkdir(exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=str(ROOT/'assets/prison_cell/source/holding_cell.blend'))
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
for collection in list(bpy.data.collections): bpy.data.collections.remove(collection)
collection=bpy.data.collections.new('SEVERE_SHELL')
bpy.context.scene.collection.children.link(collection)
proxies=[]

def box(name,center,size,material='M_Concrete_Ash',solid=True):
    bpy.ops.mesh.primitive_cube_add(size=1,location=center)
    obj=bpy.context.object;obj.name=name;obj.dimensions=size
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    for coll in list(obj.users_collection):coll.objects.unlink(obj)
    collection.objects.link(obj)
    obj.data.materials.append(bpy.data.materials[material])
    if solid:proxies.append(dict(name='COL_'+name,shape='box',center_blender_m=list(center),size_m=list(size),moving_with=None))
    return obj

box('Floor_Cell',(0,0,-.12),(4.56,4.16,.24),'M_Floor_Resin')
box('Floor_Corridor',(0,-2.99,-.12),(4.56,2.1,.24),'M_Floor_Resin')
box('Wall_Left',(-2.14,0,1.55),(.28,4.16,3.1))
box('Wall_Right',(2.14,0,1.55),(.28,4.16,3.1))
box('Wall_Back',(0,1.94,1.55),(4,.28,3.1))
box('Wall_FrontLeft',(-1.375,-1.94,1.55),(1.25,.28,3.1))
box('Wall_FrontRight',(1.375,-1.94,1.55),(1.25,.28,3.1))
box('Wall_DoorLintel',(0,-1.94,2.8),(1.5,.28,.6))
box('Ceiling',(0,0,3.22),(4.56,4.16,.24))
box('Ceiling_Light',(0,0,3.02),(.3,1.8,.10),'M_Light_Cyan',False)
for x in (-1.98,1.98):box('Wall_Rail_'+str(x),(x,0,1.08),(.035,3.6,.06),'M_Steel_Graphite',False)
manifest=dict(asset='AAJ Severe Confinement Cell',interior_size_xyz_m=[4,3.6,3.1],
              collision_proxies=proxies,door_clear_width_m=1.5,
              native_bed_anchor=[-1,.45,.04,180],native_door_anchor=[.75,-1.97,.04,0],
              furniture='One native bed; no table, shelf, bench or sanitary fixtures')
(OUT/'manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'source/severe_cell.blend'))
# A cutaway review image; presentation objects are never exported to the game.
scene=bpy.context.scene
for name in ('Ceiling','Wall_Right','Wall_FrontLeft','Wall_FrontRight','Wall_DoorLintel'):
    bpy.data.objects[name].hide_render=True
box('Preview_NativeBed',(-1,.45,.45),(1.18,2.27,.55),'M_Mattress_Olive',False)
light=bpy.data.lights.new('ReviewLight','AREA');light.energy=1600;light.shape='DISK';light.size=5
obj=bpy.data.objects.new('ReviewLight',light);scene.collection.objects.link(obj);obj.location=(1,-3,7)
cam=bpy.data.cameras.new('ReviewCamera');obj=bpy.data.objects.new('ReviewCamera',cam);scene.collection.objects.link(obj)
obj.location=(7,-9,7);obj.rotation_euler=(Vector((0,-.5,1))-obj.location).to_track_quat('-Z','Y').to_euler()
cam.type='ORTHO';cam.ortho_scale=8;scene.camera=obj
scene.render.resolution_x=960;scene.render.resolution_y=800;scene.cycles.samples=24
scene.render.filepath=str(OUT/'previews/cutaway.png');bpy.ops.render.render(write_still=True)
print('SEVERE_CELL_AUTHORED',OUT)
