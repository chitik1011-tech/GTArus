"""Strip plot furniture from redistributable building GLB; retain architecture."""
import bpy
import sys
from pathlib import Path
sys.path.append('/usr/lib/python3/dist-packages')
import numpy
src,dest=map(Path,sys.argv[sys.argv.index("--")+1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(src))
remove_terms=("ground","terrain","lawn","grass","asphalt","road","paving","sidewalk","parking","car_","tree","bench","lamp","bollard","plot","kerb","curb")
def excluded(obj):
    names=[]
    node=obj
    while node:
        names.append(node.name.lower())
        node=node.parent
    return any(term in name for name in names for term in remove_terms)
for obj in list(bpy.context.scene.objects):
    if obj.type=="MESH" and excluded(obj):
        bpy.data.objects.remove(obj,do_unlink=True)
meshes=[o for o in bpy.context.scene.objects if o.type=="MESH"]
if not meshes:
    raise RuntimeError("Building meshes missing after cleaning")
# Bounds reject accidentally retained large plot planes or tiny detached parts.
points=[o.matrix_world @ __import__("mathutils").Vector(c) for o in meshes for c in o.bound_box]
height=max(p.z for p in points)-min(p.z for p in points)
if not 5.0<height<80.0:
    raise RuntimeError("Unexpected building bounds")
for obj in meshes:
    obj.data.validate(clean_customdata=False)
    obj.data.update()
bpy.ops.export_scene.gltf(filepath=str(dest),export_format="GLB",export_texcoords=True,export_normals=True,export_yup=True)
print("BLENDER_ARCHITECTURE_OK",src.name,len(meshes),height)
