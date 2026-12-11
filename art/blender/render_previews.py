"""
Renders a preview PNG of every model in art/models (for docs and quick review).
    blender --background --python art/blender/render_previews.py -- --models art/models --out art/previews
"""
import math
import os
import sys

import bpy  # noqa: E402  (must be imported before mathutils in standalone bpy)
from mathutils import Vector


def args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    get = lambda k, d: a[a.index(k) + 1] if k in a else d
    return get("--models", "art/models"), get("--out", "art/previews"), int(get("--size", "360")), int(get("--samples", "24"))


def setup_scene(size, samples):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x = size
    scene.render.resolution_y = size
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "AgX"
    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.55, 0.62, 0.68, 1.0)
    bg.inputs[1].default_value = 0.8
    scene.world = world
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 3.5
    sun.data.angle = math.radians(8)
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(35))
    scene.collection.objects.link(sun)
    mesh = bpy.data.meshes.new("Ground")
    s = 400.0
    mesh.from_pydata([(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)], [], [(0, 1, 2, 3)])
    ground = bpy.data.objects.new("Ground", mesh)
    gm = bpy.data.materials.new("GroundMat")
    gm.diffuse_color = (0.32, 0.36, 0.24, 1)
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.09, 0.12, 0.05, 1)
    mesh.materials.append(gm)
    scene.collection.objects.link(ground)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.lens = 50
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene, cam


def frame(cam, objs):
    pts = []
    for o in objs:
        if o.type == "MESH" and not o.name.startswith("UCX_"):
            pts += [o.matrix_world @ Vector(c) for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    center = (lo + hi) / 2
    radius = max((hi - lo).length / 2, 0.05)
    direction = Vector((0.9, -1.3, 0.75)).normalized()   # front-right, slightly above (models face -Y)
    dist = radius / math.tan(cam.data.angle / 2) * 1.15
    cam.location = center + direction * dist
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.clip_start = dist * 0.01
    cam.data.clip_end = dist * 10


def main():
    models, out, size, samples = args()
    os.makedirs(out, exist_ok=True)
    for f in sorted(os.listdir(models)):
        if not f.endswith(".glb"):
            continue
        scene, cam = setup_scene(size, samples)
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(models, f))
        new = [o for o in bpy.data.objects if o not in before]
        for o in new:
            if o.name.startswith("UCX_"):
                o.hide_render = True
        frame(cam, new)
        scene.render.filepath = os.path.join(out, f.replace(".glb", ".png"))
        bpy.ops.render.render(write_still=True)
        print("rendered", f)


if __name__ == "__main__":
    main()
