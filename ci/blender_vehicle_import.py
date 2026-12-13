"""Run a batch of Vinish.dev vehicle imports in one headless Blender process."""
import math
from pathlib import Path
import sys

import bpy

# Ubuntu packages install numpy outside Blender's default module path.
sys.path.append('/usr/lib/python3/dist-packages')


def traffic_materials(meshes):
    # Collapse dozens of PBR surfaces into an opaque palette for distant cars.
    palette = {
        'Trim': ((.033, .037, .043, 1), .07, .66),
        'Glass': ((.045, .085, .12, 1), .35, .16),
        'Alloy': ((.43, .46, .49, 1), .75, .3),
        'Headlamp': ((.85, .88, .91, 1), .24, .2),
        'Taillamp': ((.56, .016, .008, 1), .18, .2),
    }
    materials = {}
    for mesh in meshes:
        for index, mat in enumerate(mesh.materials):
            name = mat.name
            if name.startswith('Paint'):
                key = name
                color = mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value
                palette[key] = (tuple(color), .6, .26)
            elif name in ('Glass', 'Mirror'):
                key = 'Glass'
            elif name in ('LED_Red', 'Lens_Red', 'Lamp_RedDark'):
                key = 'Taillamp'
            elif name in ('LED', 'Projector', 'Reflector', 'Lens', 'Plate'):
                key = 'Headlamp'
            elif name in ('Alloy', 'Chrome', 'Steel', 'Disc', 'Exhaust'):
                key = 'Alloy'
            else:
                key = 'Trim'
            if key not in materials:
                color, metallic, roughness = palette[key]
                simple = bpy.data.materials.new('Traffic_' + key)
                simple.diffuse_color = color
                simple.metallic = metallic
                simple.roughness = roughness
                materials[key] = simple
            mesh.materials[index] = materials[key]


def export(path, textured):
    result = bpy.ops.export_scene.gltf(
        filepath=str(path), export_format='GLB', export_texcoords=textured,
        export_normals=True, export_yup=True, export_animations=False,
    )
    if 'FINISHED' not in result or not path.is_file():
        raise RuntimeError(f'Export failed: {path}')


def convert(src, dest, traffic):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if 'FINISHED' not in bpy.ops.import_scene.gltf(filepath=str(src)):
        raise RuntimeError(f'Import failed: {src}')
    objects = [obj for obj in bpy.context.scene.objects if obj.type == 'MESH']
    wheels = {obj.name for obj in objects if obj.name.startswith('Wheel_')}
    if wheels != {'Wheel_FL', 'Wheel_FR', 'Wheel_RL', 'Wheel_RR'}:
        raise ValueError(f'Unexpected wheels: {wheels}')
    meshes = {obj.data for obj in objects}
    for mesh in meshes:
        mesh.validate(clean_customdata=False)
        mesh.update()
        if not mesh.polygons or any(not math.isfinite(v) for vertex in mesh.vertices for v in vertex.co):
            raise ValueError(f'Invalid geometry: {mesh.name}')
    for mat in bpy.data.materials:
        if mat.name.startswith('Paint') and mat.use_nodes:
            shader = mat.node_tree.nodes.get('Principled BSDF')
            shader.inputs['Metallic'].default_value = .60
            shader.inputs['Roughness'].default_value = .26
            coat = shader.inputs.get('Coat Weight') or shader.inputs.get('Clearcoat')
            if coat is not None:
                coat.default_value = .38
    export(dest, True)
    if traffic:
        traffic_materials(meshes)
        export(traffic, False)
    print('BLENDER_VEHICLE_OK', src.name, len(meshes), flush=True)


args = sys.argv[sys.argv.index('--') + 1:]
if args[0] == '--batch':
    root = Path(args[1])
    for name in args[2:]:
        convert(root / f'{name}.glb', root / f'{name}.hero.glb', root / f'{name}.traffic.glb')
else:
    convert(Path(args[0]), Path(args[1]), None)
