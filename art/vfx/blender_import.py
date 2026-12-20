# UNTESTED: written without Blender available; nobody has run it yet. Status: Provisional.
#
# Paste into Blender's Python console (or run from the Text Editor) to import the generated VFX
# OBJ meshes, name them by the asset naming rule (docs/ASSET_PIPELINE.md) and export one FBX per
# mesh next to its OBJ. Written against the Blender 4.x operator names (wm.obj_import,
# export_scene.fbx).
#
# Set MESH_DIR to the art/vfx/meshes folder of your checkout before running.

import os

import bpy

MESH_DIR = "/path/to/elemental-arena/art/vfx/meshes"
PREFIX = "Common"  # style prefix: Common for style-agnostic meshes, else e.g. Inferno
VERSION = 1

for file in sorted(os.listdir(MESH_DIR)):
    if not file.endswith(".obj"):
        continue
    stem = file[:-4]
    name = f"{PREFIX}_{''.join(part.title() for part in stem.split('_'))}_v{VERSION}"
    bpy.ops.object.select_all(action="DESELECT")
    # The OBJ files are in studs with +Y up and -Z forward (Roblox axes).
    bpy.ops.wm.obj_import(
        filepath=os.path.join(MESH_DIR, file), forward_axis="NEGATIVE_Z", up_axis="Y"
    )
    obj = bpy.context.selected_objects[0]
    obj.name = name
    obj.data.name = name
    obj.scale = (1.0, 1.0, 1.0)  # 1 Blender unit = 1 stud; fix size in Studio's importer, not here
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(MESH_DIR, name + ".fbx"),
        use_selection=True,
        axis_forward="-Z",
        axis_up="Y",
        apply_unit_scale=True,
        object_types={"MESH"},
    )
    print("exported", name)
