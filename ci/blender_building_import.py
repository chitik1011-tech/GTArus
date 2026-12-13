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
    # A parent named Ground Floor or Street Facade is architecture, not terrain.
    return any(term in name.replace('ground_floor','').replace('ground floor','').replace('groundfloor','').replace('street','') for name in names for term in remove_terms)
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
maps=Path("godot/assets/materials").resolve()
for mat in bpy.data.materials:
    name=mat.name.lower()
    material_type="brick" if "brick" in name else "concrete" if "concrete" in name or "render" in name else None
    if not material_type or not mat.use_nodes or any(x in name for x in ("glass","frame","metal","roof","trim")):
        continue
    nodes=mat.node_tree.nodes
    shader=next((n for n in nodes if n.type=="BSDF_PRINCIPLED"),None)
    if shader is None or shader.inputs["Base Color"].is_linked:
        continue
    def image_node(suffix,noncolor=False):
        f=maps/(material_type+suffix+".jpg")
        if not f.is_file():
            return None
        n=nodes.new("ShaderNodeTexImage")
        n.image=bpy.data.images.load(str(f),check_existing=True)
        if noncolor:
            n.image.colorspace_settings.name="Non-Color"
        return n
    # Retain existing geometry/UVs, add photographic maps to architectural materials.
    tex=image_node("")
    if tex is not None:
        mat.node_tree.links.new(tex.outputs["Color"],shader.inputs["Base Color"])
    rough=image_node("_rough",True)
    if rough is not None:
        mat.node_tree.links.new(rough.outputs["Color"],shader.inputs["Roughness"])
    normal=image_node("_normal",True)
    if normal is not None:
        norm=nodes.new("ShaderNodeNormalMap")
        norm.inputs["Strength"].default_value=.65
        mat.node_tree.links.new(normal.outputs["Color"],norm.inputs["Color"])
        mat.node_tree.links.new(norm.outputs["Normal"],shader.inputs["Normal"])
for obj in meshes:
    obj.data.validate(clean_customdata=False)
    obj.data.update()
bpy.ops.export_scene.gltf(filepath=str(dest),export_format="GLB",export_texcoords=True,export_normals=True,export_yup=True)
print("BLENDER_ARCHITECTURE_OK",src.name,len(meshes),height)
