# Rebuilds art/district_kit.glb from tools/blender_kit.py without opening Blender:
#   python3 -m venv .bpy && .bpy/bin/pip install bpy==5.2.5
#   .bpy/bin/python tools/export_kit.py tools/blender_kit.py art/district_kit.glb
# The same blender_kit.py runs unchanged in Higgsfield's hosted Blender (3D Jutsu).
import sys, runpy, bpy
bpy.ops.wm.read_factory_settings(use_empty=True)
ns = runpy.run_path(sys.argv[1])
print("kit:", ns["result"])
bpy.ops.export_scene.gltf(filepath=sys.argv[2], export_format='GLB', export_apply=True, export_extras=True)
