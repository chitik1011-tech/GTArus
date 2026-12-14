"""Blender --background --python ci/garage_blender.py -- raw converted slug ..."""
import sys
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector
sys.path.append('/usr/lib/python3/dist-packages')
import numpy as np
if 'bool' not in vars(np):
    np.bool = bool  # Blender 3.4 glTF importer on Debian


def separate(body, name, test, origin):
    mesh = body.data
    for face in mesh.polygons:
        face.select = test(*face.center, mesh.materials[face.material_index].name)
    if not any(f.select for f in mesh.polygons):
        return
    before = set(bpy.context.scene.objects)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_mode(type='FACE')
    bpy.ops.mesh.separate(type='SELECTED')
    bpy.ops.object.mode_set(mode='OBJECT')
    part, = set(bpy.context.scene.objects) - before
    part.name = name
    part.data.transform(__import__('mathutils').Matrix.Translation(-origin))
    part.location = origin
    return part


def convert(path, target):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    objects = bpy.context.scene.objects
    body = max((o for o in objects if o.type == "MESH"), key=lambda o:len(o.data.polygons))
    body.name = 'Shell'
    for obj in objects:
        obj.select_set(False)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.context.tool_settings.mesh_select_mode = (False, False, True)
    mesh = body.data
    for v in mesh.vertices:
        v.select = False
    for e in mesh.edges:
        e.select = False
    # Imported coordinates are Blender Z-up, front along -Y.
    steer = objects.get('Steering_Wheel')
    if not steer:
        points = [p.center for p in mesh.polygons if mesh.materials[p.material_index].name=='Wheel_Rim' and p.center.x>0.06]
        origin = sum(points, Vector())/len(points) if points else Vector((.36,-.29,.89))
        steer = separate(body,'Steering_Wheel',lambda x,y,z,m:m=='Wheel_Rim' and x>.05,origin)
    wheel = steer.location if steer else Vector((.36,-.29,.89))
    half = body.dimensions.x*.5
    if not objects.get('Door_L'):
        front = wheel.y-.36
        rear = wheel.y+.79
        top = max(v.co.z for v in mesh.vertices)-.075
        # Cut long side quads at both jambs before moving the hinge.
        bm = bmesh.new()
        bm.from_mesh(mesh)
        for y in (front,rear):
            edges = [e for e in bm.edges if (e.verts[0].co.y-y)*(e.verts[1].co.y-y)<0 and abs(e.verts[0].co.x)>half*.42]
            faces = set(f for e in edges for f in e.link_faces)
            bmesh.ops.bisect_plane(bm,geom=edges+list(faces),dist=.00001,plane_co=(0,y,0),plane_no=(0,1,0))
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        for side, label in [(1,'Door_L'),(-1,'Door_R')]:
            def panel(x,y,z,m):
                return x*side>half*.56 and front<y<rear and .29<z<top and not m.startswith(('Seat','Belt','Leather','Carpet','Chassis','Under','Arch','Headliner'))
            separate(body,label,panel,Vector((side*half*.83,front,wheel.z)))
    for sign, end in ((-1,'Front'),(1,'Rear')):
        edge = max(v.co.y*sign for v in mesh.vertices if v.co.z<.70)
        separate(body,'Bumper_'+end,lambda x,y,z,m: y*sign>edge-.21 and z<.58 and not m.startswith(('Lamp','LED','Lens')),Vector((0,sign*(edge-.1),.37)))
    for obj in objects:
        if obj.type=='MESH':
            obj.data.validate(clean_customdata=False)
    print('GARAGE',path.stem,tuple(wheel),[(o.name,len(o.data.polygons)) for o in objects if o.type=='MESH'],flush=True)
    bpy.ops.export_scene.gltf(filepath=str(target), export_format='GLB', export_animations=False, export_yup=True)


source, dest, *names = sys.argv[sys.argv.index('--')+1:]
for name in names:
    convert(Path(source)/(name+'.glb'),Path(dest)/(name+'.glb'))
