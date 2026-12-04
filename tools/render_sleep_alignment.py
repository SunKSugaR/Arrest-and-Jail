"""Blender preview of actual bed triangles and fitted bone origins (not game footage)."""
import bpy
import json
import math
from pathlib import Path
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
data = json.loads((ROOT/'build/sleep-alignment/preview.json').read_text())
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
def material(name,color):
    m = bpy.data.materials.new(name); m.diffuse_color=(*color,1);m.use_nodes=True
    m.node_tree.nodes.clear();shader=m.node_tree.nodes.new('ShaderNodeBsdfPrincipled');output=m.node_tree.nodes.new('ShaderNodeOutputMaterial')
    m.node_tree.links.new(shader.outputs['BSDF'],output.inputs['Surface'])
    shader.inputs['Base Color'].default_value=(*color,1);shader.inputs['Roughness'].default_value=.7
    return m
bedmat = material('Original bed geometry',(0.23,.29,.32))
blue = material('Lie down endpoint',(.05,.55,.95))
orange = material('Get up start',(1,.45,.08))
floor = material('Ground',(.07,.09,.12))
def bed(dx):
    vertices = [(x+dx,y,z) for tri in data['triangles'] for x,y,z in tri]
    mesh = bpy.data.meshes.new('Original bed'); mesh.from_pydata(vertices,[],[(i,i+1,i+2) for i in range(0,len(vertices),3)])
    obj = bpy.data.objects.new('Original bed',mesh);bpy.context.collection.objects.link(obj);obj.data.materials.append(bedmat)
def bone(a,b,mat,radius=.018):
    a,b = Vector(a),Vector(b); delta=b-a
    bpy.ops.mesh.primitive_cylinder_add(vertices=10,radius=radius,depth=delta.length,location=(a+b)/2)
    obj=bpy.context.object;obj.rotation_euler=delta.to_track_quat('Z','Y').to_euler();obj.data.materials.append(mat)
links = [('Hips','Spine3'),('Spine3','Neck'),('Neck','Head'),('Spine3','LeftArm'),('LeftArm','LeftForeArm'),('LeftForeArm','LeftHand'),
    ('Spine3','RightArm'),('RightArm','RightForeArm'),('RightForeArm','RightHand'),('Hips','LeftUpLeg'),('LeftUpLeg','LeftLeg'),
    ('LeftLeg','LeftFoot'),('LeftFoot','LeftToeBase'),('Hips','RightUpLeg'),('RightUpLeg','RightLeg'),('RightLeg','RightFoot'),('RightFoot','RightToeBase')]
def skeleton(points,dx,mat):
    pts={n:[p[0]+dx,p[1],p[2]] for n,p in points.items()}
    for a,b in links:bone(pts[a],pts[b],mat)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16,ring_count=8,radius=.09,location=pts['Head']);bpy.context.object.data.materials.append(mat)
def label(text,point):
    curve=bpy.data.curves.new('Label','FONT');curve.body=text;curve.size=.15;curve.align_x='CENTER'
    obj=bpy.data.objects.new(text,curve);bpy.context.collection.objects.link(obj);obj.location=point;obj.rotation_euler=(math.pi/2,0,0)
for gender,dx in [('female',-1.6),('male',1.6)]:
    bed(dx);skeleton(data['genders'][gender]['lying'],dx,blue);skeleton(data['genders'][gender]['getup_start'],dx,orange)
    label(gender.upper(),(dx,-1.6,.1))
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.01));bpy.context.object.data.materials.append(floor)
scene=bpy.context.scene;scene.render.engine='BLENDER_EEVEE';scene.render.resolution_x=1400;scene.render.resolution_y=900;scene.render.resolution_percentage=100
scene.world.color=(.35,.35,.35)
scene.world.use_nodes=True;scene.world.node_tree.nodes.clear();bg=scene.world.node_tree.nodes.new('ShaderNodeBackground');out=scene.world.node_tree.nodes.new('ShaderNodeOutputWorld');scene.world.node_tree.links.new(bg.outputs[0],out.inputs['Surface']);bg.inputs[0].default_value=(.06,.07,.09,1)
for loc,energy,size in [((0,-4,6),2200,7),((3,3,5),1500,5)]:
    bpy.ops.object.light_add(type='AREA',location=loc);bpy.context.object.data.energy=energy;bpy.context.object.data.shape='DISK';bpy.context.object.data.size=size
bpy.ops.object.camera_add(location=(-.1,-5.7,5.8));cam=bpy.context.object;cam.rotation_euler=(Vector((0,0,.35))-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='ORTHO';cam.data.ortho_scale=6.5;scene.camera=cam
scene.render.image_settings.file_format='PNG';scene.render.filepath=str(ROOT/'build/sleep-alignment/alignment-preview.png')
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'build/sleep-alignment/alignment-preview.blend'))
bpy.ops.render.render(write_still=True)
