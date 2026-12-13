"""Headless Blender validation/normalization for CC-BY vehicle meshes."""
import bpy
import sys
from pathlib import Path
# Ubuntu distro Blender uses the system Python ABI.
sys.path.append('/usr/lib/python3/dist-packages')
import numpy
src,dest=map(Path,sys.argv[sys.argv.index("--")+1:])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(src))
meshes=[o for o in bpy.context.scene.objects if o.type=="MESH"]
if not meshes:
    raise RuntimeError("Vehicle has no mesh")
wheels=[o for o in bpy.context.scene.objects if o.name.startswith("Wheel_")]
if len(wheels)<4:
    raise RuntimeError("Independent wheels missing")
for obj in meshes:
    obj.data.validate(clean_customdata=False)
    obj.data.update()
for mat in bpy.data.materials:
    if mat.use_nodes:
        for node in mat.node_tree.nodes:
            if node.type=="BSDF_PRINCIPLED" and "paint" in mat.name.lower():
                node.inputs["Metallic"].default_value=.60
                node.inputs["Roughness"].default_value=.26
                if "Coat Weight" in node.inputs:
                    node.inputs["Coat Weight"].default_value=.38
bpy.ops.export_scene.gltf(filepath=str(dest),export_format="GLB",export_texcoords=True,export_normals=True,export_yup=True)
print("BLENDER_VEHICLE_OK",src.name,len(meshes),len(wheels))
