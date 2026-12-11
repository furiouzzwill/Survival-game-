"""
Builds every starter model for the survival game and exports them as .glb.

Run it in Blender (5.x) from the repo root:
    blender --background --python art/blender/build_assets.py -- --out art/models
It writes art/models/*.glb (Godot), art/fbx/*.fbx (Unreal) and saves
art/blender/survival_assets.blend so you can open and tweak everything by hand.

Conventions (shared by Godot and Unreal):
  * Meters, Blender Z-up, characters and vehicles face -Y.
  * Static meshes are named SM_<Thing>. glTF exports to +Y up, which Godot and
    Unreal (Interchange glTF importer) both convert on import.
  * Collision hulls are separate meshes named UCX_<Mesh>_NN. Unreal uses them
    as simple collision on import; Godot turns them into StaticBody3D shapes
    (world/asset_library.gd). Each UCX mesh must be convex (boxes here).
  * Characters are split into limb objects whose origins sit at the joints
    (Torso, Head, Arm_L, Arm_R, Leg_L, Leg_R) so the prototype can swing them
    procedurally. In Unreal, replace them with a skinned mesh on the UE5
    Mannequin skeleton and retarget animations.
"""
import math
import os
import random
import sys

import bpy  # must come first when running as the standalone bpy module
import bmesh
from mathutils import Euler, Matrix, Vector

# ---------------------------------------------------------------------------
# Setup

def parse_out_dir():
    argv = sys.argv
    out = None
    if "--" in argv:
        rest = argv[argv.index("--") + 1:]
        if "--out" in rest:
            out = rest[rest.index("--out") + 1]
    if out is None:
        base = os.path.dirname(bpy.data.filepath) if bpy.data.filepath else os.getcwd()
        out = os.path.join(base, "models")
    os.makedirs(out, exist_ok=True)
    return os.path.abspath(out)


OUT_DIR = parse_out_dir()
_MATS = {}


def reset_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for coll in list(bpy.data.collections):
        bpy.data.collections.remove(coll)
    for mesh in list(bpy.data.meshes):
        bpy.data.meshes.remove(mesh)


def mat(name, color, rough=0.85, metal=0.0, emission=None):
    """Simple Principled material (glTF-friendly). Colors are sRGB 0..1."""
    key = "M_" + name
    if key in _MATS:
        return _MATS[key]
    m = bpy.data.materials.new(key)
    try:
        m.use_nodes = True   # always on (and deprecated) in newer Blender
    except AttributeError:
        pass
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    lin = [srgb_to_linear(c) for c in color]
    bsdf.inputs["Base Color"].default_value = (*lin, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (*[srgb_to_linear(c) for c in emission], 1.0)
        bsdf.inputs["Emission Strength"].default_value = 2.0
    m.diffuse_color = (*lin, 1.0)
    _MATS[key] = m
    return m


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


# Palette
WOOD_DARK = (0.24, 0.16, 0.10)
WOOD = (0.42, 0.30, 0.19)
WOOD_PLANK = (0.50, 0.38, 0.25)
PINE = (0.12, 0.26, 0.15)
PINE_LIGHT = (0.17, 0.32, 0.18)
LEAF = (0.25, 0.39, 0.15)
LEAF_LIGHT = (0.33, 0.46, 0.18)
CHARCOAL = (0.11, 0.10, 0.09)
ASH = (0.30, 0.28, 0.26)
STONE = (0.43, 0.42, 0.40)
STONE_DARK = (0.33, 0.32, 0.31)
ROOF = (0.28, 0.22, 0.20)
TRIM = (0.18, 0.17, 0.16)
OLIVE = (0.29, 0.31, 0.19)
OLIVE_DARK = (0.21, 0.23, 0.14)
RUST = (0.45, 0.24, 0.13)
PAINT = (0.33, 0.42, 0.46)
GLASS = (0.10, 0.12, 0.13)
TIRE = (0.06, 0.06, 0.06)
METAL = (0.55, 0.56, 0.57)
SKIN = (0.80, 0.62, 0.50)
SKIN_INFECTED = (0.50, 0.55, 0.45)
JACKET = (0.26, 0.33, 0.24)
JEANS = (0.20, 0.25, 0.36)
BOOTS = (0.17, 0.12, 0.08)
SHIRT_TORN = (0.45, 0.40, 0.33)
BLOOD = (0.33, 0.05, 0.05)
HAIR = (0.14, 0.10, 0.07)


# ---------------------------------------------------------------------------
# Mesh building

class Builder:
    """Accumulates primitives into one bmesh with per-part materials."""

    def __init__(self, name, seed=0):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []
        self.rng = random.Random(seed)

    def _mi(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def _tag(self, verts, m):
        idx = self._mi(m)
        faces = {f for v in verts for f in v.link_faces}
        for f in faces:
            f.material_index = idx
        return verts

    def box(self, size, loc=(0, 0, 0), rot=(0, 0, 0), m=None):
        mtx = Matrix.Translation(loc) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Diagonal((*size, 1.0))
        ret = bmesh.ops.create_cube(self.bm, size=1.0, matrix=mtx)
        return self._tag(ret["verts"], m)

    def cone(self, r1, r2, depth, segs=8, loc=(0, 0, 0), rot=(0, 0, 0), m=None):
        """Cone/cylinder along local Z, centered on loc."""
        mtx = Matrix.Translation(loc) @ Euler(rot).to_matrix().to_4x4()
        ret = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segs,
                                    radius1=r1, radius2=r2, depth=depth, matrix=mtx)
        return self._tag(ret["verts"], m)

    def ico(self, radius, subdiv=1, loc=(0, 0, 0), scale=(1, 1, 1), jitter=0.0, m=None):
        mtx = Matrix.Translation(loc) @ Matrix.Diagonal((*scale, 1.0))
        ret = bmesh.ops.create_icosphere(self.bm, subdivisions=subdiv, radius=radius, matrix=mtx)
        verts = ret["verts"]
        if jitter > 0:
            for v in verts:
                v.co += Vector((self.rng.uniform(-jitter, jitter) for _ in range(3)))
        return self._tag(verts, m)

    def jitter(self, verts, amount):
        for v in verts:
            v.co += Vector((self.rng.uniform(-amount, amount) for _ in range(3)))

    def prism(self, pts, depth_axis_y0, depth_axis_y1, m=None):
        """Extruded polygon in the XZ plane between two Y values (gable ends)."""
        front = [self.bm.verts.new((x, depth_axis_y0, z)) for x, z in pts]
        back = [self.bm.verts.new((x, depth_axis_y1, z)) for x, z in pts]
        self.bm.faces.new(front[::-1])
        self.bm.faces.new(back)
        n = len(pts)
        for i in range(n):
            j = (i + 1) % n
            self.bm.faces.new((front[i], front[j], back[j], back[i]))
        return self._tag(front + back, m)

    def build(self, collection, origin=(0, 0, 0)):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for m in self.mats:
            mesh.materials.append(m)
        for p in mesh.polygons:
            p.use_smooth = False
        obj = bpy.data.objects.new(self.name, mesh)
        obj.location = origin
        collection.objects.link(obj)
        return obj


def new_collection(name):
    coll = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(coll)
    return coll


def ucx_box(collection, base, index, size, loc, rot=(0, 0, 0)):
    b = Builder("UCX_%s_%02d" % (base, index))
    b.box(size, loc, rot, mat("Collision", (1, 0, 1)))
    obj = b.build(collection)
    obj.display_type = "WIRE"
    return obj


def export_collection(collection, name):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in collection.all_objects:
        obj.select_set(True)
    path = os.path.join(OUT_DIR, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True, export_materials="EXPORT")
    # FBX copy for Unreal (its FBX importer turns UCX_ meshes into simple collision).
    fbx_dir = os.path.join(os.path.dirname(OUT_DIR), "fbx")
    os.makedirs(fbx_dir, exist_ok=True)
    bpy.ops.export_scene.fbx(filepath=os.path.join(fbx_dir, name + ".fbx"), use_selection=True,
                             apply_unit_scale=True, apply_scale_options="FBX_SCALE_UNITS",
                             object_types={"EMPTY", "MESH"}, use_mesh_modifiers=True,
                             mesh_smooth_type="FACE", add_leaf_bones=False)
    print("exported", path)
    return path


# ---------------------------------------------------------------------------
# Nature

def build_pine(coll):
    b = Builder("SM_Tree_Pine", seed=11)
    b.cone(0.28, 0.16, 2.4, 7, loc=(0, 0, 1.2), m=mat("Bark", WOOD_DARK))
    z = 1.6
    radius = 2.1
    for i in range(5):
        v = b.cone(radius, 0.05, 2.3, 7, loc=(0, 0, z + 1.15), rot=(0, 0, i * 0.5),
                   m=mat("Pine", PINE) if i % 2 == 0 else mat("PineLight", PINE_LIGHT))
        b.jitter(v, 0.12)
        z += 1.35
        radius *= 0.78
    return b.build(coll)


def build_oak(coll):
    b = Builder("SM_Tree_Oak", seed=23)
    bark = mat("Bark", WOOD_DARK)
    b.cone(0.36, 0.22, 3.4, 7, loc=(0, 0, 1.7), m=bark)
    b.cone(0.14, 0.07, 1.8, 6, loc=(0.6, 0, 3.4), rot=(0, 0.8, 0), m=bark)
    b.cone(0.14, 0.07, 1.8, 6, loc=(-0.5, 0.3, 3.5), rot=(0.4, -0.7, 0), m=bark)
    blobs = [((0, 0, 4.6), 2.0), ((1.3, 0.3, 4.1), 1.5), ((-1.2, -0.4, 4.2), 1.6),
             ((0.2, 1.2, 4.3), 1.4), ((-0.3, -1.1, 5.1), 1.3), ((0.4, 0.1, 5.6), 1.2)]
    for i, (loc, r) in enumerate(blobs):
        b.ico(r, 1, loc, (1, 1, 0.85), 0.15, m=mat("Leaf", LEAF) if i % 2 == 0 else mat("LeafLight", LEAF_LIGHT))
    return b.build(coll)


def build_dead_tree(coll):
    b = Builder("SM_Tree_Dead", seed=37)
    wood = mat("Charred", CHARCOAL)
    b.cone(0.30, 0.07, 6.0, 6, loc=(0, 0, 3.0), rot=(0.04, -0.03, 0), m=wood)
    specs = [(2.2, 0.9, 0.0), (3.1, -0.8, 1.8), (3.9, 0.7, 3.4), (4.6, -0.6, 4.6), (2.8, 0.6, 5.5)]
    for height, tilt, yaw in specs:
        length = 1.8 - height * 0.15
        rot = Euler((0, tilt, yaw))
        direction = rot.to_matrix() @ Vector((0, 0, 1))
        loc = Vector((0, 0, height)) + direction * (length * 0.5)
        b.cone(0.09, 0.02, length, 5, loc=loc, rot=rot, m=mat("Ash", ASH) if yaw > 3 else wood)
    return b.build(coll)


def build_bush(coll):
    b = Builder("SM_Bush", seed=41)
    for i, (loc, r) in enumerate([((0, 0, 0.45), 0.75), ((0.55, 0.2, 0.35), 0.55), ((-0.45, -0.25, 0.35), 0.6)]):
        b.ico(r, 1, loc, (1, 1, 0.7), 0.08, m=mat("Leaf", LEAF) if i else mat("LeafLight", LEAF_LIGHT))
    return b.build(coll)


def build_rock(coll, index, seed, scale):
    b = Builder("SM_Rock_%02d" % index, seed=seed)
    v = b.ico(0.75, 2, (0, 0, 0.15), scale, 0.0, m=mat("Stone", STONE) if index != 2 else mat("StoneDark", STONE_DARK))
    rng = random.Random(seed)
    for vert in v:
        n = vert.co.normalized()
        vert.co += n * rng.uniform(-0.12, 0.1)
        if vert.co.z < -0.1:
            vert.co.z = -0.1 + (vert.co.z + 0.1) * 0.3   # flatter bottom
    return b.build(coll)


# ---------------------------------------------------------------------------
# Buildings & props

def build_cabin(coll):
    name = "SM_Cabin"
    b = Builder(name, seed=5)
    stone, plank, wall, roof, trim = (mat("Stone", STONE), mat("FloorPlank", WOOD_PLANK),
                                      mat("LogWall", WOOD), mat("RoofShingle", ROOF), mat("Trim", TRIM))
    W, D, FLOOR, WALL_H, T = 6.0, 8.0, 0.5, 2.6, 0.2
    top = FLOOR + WALL_H
    b.box((W + 0.2, D + 0.2, 2.0), (0, 0, FLOOR - 1.0), m=stone)                 # foundation (sinks into slopes)
    b.box((W - 0.2, D - 0.2, 0.08), (0, 0, FLOOR + 0.0), m=plank)                # floor
    # Walls (front = -Y has the door)
    door_w, door_h = 1.2, 2.15
    side = (W - door_w) / 2
    walls = [
        ((side, T, WALL_H), (-(door_w / 2 + side / 2), -D / 2, FLOOR + WALL_H / 2)),
        ((side, T, WALL_H), ((door_w / 2 + side / 2), -D / 2, FLOOR + WALL_H / 2)),
        ((door_w, T, WALL_H - door_h), (0, -D / 2, FLOOR + door_h + (WALL_H - door_h) / 2)),
        ((W, T, WALL_H), (0, D / 2, FLOOR + WALL_H / 2)),
        ((T, D, WALL_H), (-W / 2, 0, FLOOR + WALL_H / 2)),
        ((T, D, WALL_H), (W / 2, 0, FLOOR + WALL_H / 2)),
    ]
    for size, loc in walls:
        b.box(size, loc, m=wall)
    # Log bands for a cabin look
    for z in (FLOOR + 0.6, FLOOR + 1.3, FLOOR + 2.0):
        b.box((T + 0.06, D + 0.1, 0.08), (-W / 2, 0, z), m=trim)
        b.box((T + 0.06, D + 0.1, 0.08), (W / 2, 0, z), m=trim)
    # Fake windows (dark panes with frames)
    for y in (-1.8, 1.8):
        for x in (-W / 2 - 0.02, W / 2 + 0.02):
            b.box((0.05, 1.1, 0.9), (x, y, FLOOR + 1.6), m=mat("Glass", GLASS, 0.2))
            b.box((0.08, 1.25, 0.08), (x, y, FLOOR + 2.1), m=trim)
            b.box((0.08, 1.25, 0.08), (x, y, FLOOR + 1.1), m=trim)
    # Gable roof, ridge along Y
    pitch = math.radians(32)
    half = W / 2 + 0.45                       # eave overhang past the wall
    slope_len = half / math.cos(pitch)
    rise = math.tan(pitch) * (W / 2)
    roof_z = top + rise - math.tan(pitch) * half / 2 + 0.08 / math.cos(pitch)
    for sgn in (-1, 1):
        b.box((slope_len, D + 0.9, 0.16), (sgn * half / 2, 0, roof_z), rot=(0, sgn * pitch, 0), m=roof)
    gable = [(-W / 2, top), (W / 2, top), (0, top + rise)]
    b.prism(gable, -D / 2 - T / 2, -D / 2 + T / 2, m=wall)
    b.prism(gable, D / 2 - T / 2, D / 2 + T / 2, m=wall)
    b.box((0.7, 0.7, 2.8), (1.8, 2.2, top + 1.0), m=stone)                       # chimney
    b.box((2.0, 1.0, 0.25), (0, -D / 2 - 0.55, FLOOR - 0.15), m=plank)          # porch step
    # Interior: bed, table, shelf
    b.box((1.0, 2.0, 0.45), (-W / 2 + 0.65, -2.6, FLOOR + 0.22), m=mat("Blanket", (0.45, 0.2, 0.18)))
    b.box((1.2, 0.8, 0.08), (0.3, 0.8, FLOOR + 0.78), m=plank)
    for lx in (-0.25, 0.85):
        for ly in (0.5, 1.1):
            b.box((0.07, 0.07, 0.75), (lx, ly, FLOOR + 0.38), m=trim)
    b.box((1.6, 0.35, 1.8), (1.8, D / 2 - 0.3, FLOOR + 0.9), m=trim)
    obj = b.build(coll)
    # Collision hulls
    i = 0
    ucx_box(coll, name, i, (W + 0.2, D + 0.2, 2.0), (0, 0, FLOOR - 1.0)); i += 1
    for size, loc in walls:
        ucx_box(coll, name, i, size, loc); i += 1
    for sgn in (-1, 1):
        ucx_box(coll, name, i, (slope_len, D + 0.9, 0.16), (sgn * half / 2, 0, roof_z), (0, sgn * pitch, 0)); i += 1
    ucx_box(coll, name, i, (1.0, 2.0, 0.45), (-W / 2 + 0.65, -2.6, FLOOR + 0.22)); i += 1
    ucx_box(coll, name, i, (1.2, 0.8, 0.85), (0.3, 0.8, FLOOR + 0.42)); i += 1
    ucx_box(coll, name, i, (2.0, 1.0, 0.25), (0, -D / 2 - 0.55, FLOOR - 0.15)); i += 1
    return obj


def build_tent(coll):
    name = "SM_Tent_Military"
    b = Builder(name, seed=9)
    canvas, canvas_dark = mat("Canvas", OLIVE), mat("CanvasDark", OLIVE_DARK)
    W, L, H = 4.0, 5.0, 2.4
    pitch = math.atan2(H, W / 2)
    slope = math.hypot(W / 2, H)
    for sgn in (-1, 1):
        b.box((slope, L, 0.06), (sgn * W / 4, 0, H / 2), rot=(0, sgn * pitch, 0), m=canvas)
    b.prism([(-W / 2, 0.0), (W / 2, 0.0), (0, H)], L / 2 - 0.03, L / 2 + 0.03, m=canvas_dark)  # closed back
    b.box((W - 0.2, L - 0.2, 0.03), (0, 0, 0.015), m=canvas_dark)                               # ground sheet
    b.box((0.08, 0.08, H + 0.1), (0, -L / 2, H / 2), m=mat("Pole", METAL, 0.5, 0.6))
    # Crates inside
    crate = mat("Crate", (0.36, 0.34, 0.22))
    b.box((0.8, 0.6, 0.5), (1.1, 1.7, 0.25), m=crate)
    b.box((0.6, 0.5, 0.4), (-1.1, 1.8, 0.2), m=crate)
    obj = b.build(coll)
    for sgn, i in ((-1, 0), (1, 1)):
        ucx_box(coll, name, i, (slope, L, 0.06), (sgn * W / 4, 0, H / 2), (0, sgn * pitch, 0))
    ucx_box(coll, name, 2, (0.8, 0.6, 0.5), (1.1, 1.7, 0.25))
    ucx_box(coll, name, 3, (0.6, 0.5, 0.4), (-1.1, 1.8, 0.2))
    return obj


def build_car(coll):
    name = "SM_Car_Wreck"
    b = Builder(name, seed=13)
    paint, rust, glass, tire = mat("CarPaint", PAINT, 0.6, 0.2), mat("Rust", RUST), mat("Glass", GLASS, 0.2), mat("Tire", TIRE)
    b.box((1.8, 4.4, 0.65), (0, 0, 0.62), m=paint)
    cabin = b.box((1.6, 2.3, 0.6), (0, 0.15, 1.24), m=glass)
    for v in cabin:
        if v.co.z > 1.3:
            v.co.x *= 0.82
            v.co.y = v.co.y * 0.75 + 0.05
    b.box((1.55, 1.9, 0.05), (0, 0.2, 1.555), m=paint)                    # roof
    b.box((1.82, 0.9, 0.3), (0, -1.6, 0.95), rot=(-0.05, 0, 0), m=rust)    # crumpled hood
    b.box((0.9, 0.6, 0.02), (0.3, 1.5, 0.96), m=rust)                      # rust patch on trunk
    for x in (-0.85, 0.85):
        for y in (-1.4, 1.4):
            flat = 0.1 if (x > 0 and y < 0) else 0.0
            b.cone(0.36, 0.36, 0.24, 10, loc=(x, y, 0.36 - flat), rot=(0, math.pi / 2, 0), m=tire)
    obj = b.build(coll)
    obj.rotation_euler = (0.0, math.radians(2.5), 0.0)
    ucx_box(coll, name, 0, (1.8, 4.4, 1.0), (0, 0, 0.6))
    ucx_box(coll, name, 1, (1.5, 2.0, 0.6), (0, 0.15, 1.3))
    return obj


# ---------------------------------------------------------------------------
# Items (long items lie along +Y, which becomes -Z / forward in the engines)

def build_items(make):
    b = make("SM_Item_Can")
    b.cone(0.04, 0.04, 0.11, 10, loc=(0, 0, 0.055), m=mat("TinMetal", METAL, 0.35, 0.8))
    b.cone(0.0405, 0.0405, 0.06, 10, loc=(0, 0, 0.055), m=mat("CanLabel", (0.7, 0.18, 0.12)))
    b = make("SM_Item_Apple")
    b.ico(0.045, 2, (0, 0, 0.045), (1, 1, 0.9), m=mat("Apple", (0.65, 0.1, 0.08), 0.5))
    b.cone(0.004, 0.003, 0.025, 5, loc=(0, 0, 0.095), m=mat("Bark", WOOD_DARK))
    b = make("SM_Item_WaterBottle")
    b.cone(0.035, 0.035, 0.2, 10, loc=(0, 0, 0.11), rot=(math.pi / 2, 0, 0), m=mat("BottleBlue", (0.45, 0.65, 0.8), 0.15))
    b.cone(0.015, 0.015, 0.03, 8, loc=(0, -0.115, 0.11), rot=(math.pi / 2, 0, 0), m=mat("CapBlue", (0.1, 0.25, 0.6)))
    b = make("SM_Item_Bandage")
    b.cone(0.04, 0.04, 0.07, 10, loc=(0, 0, 0.04), rot=(0, math.pi / 2, 0), m=mat("Gauze", (0.92, 0.9, 0.85)))
    b = make("SM_Item_Pills")
    b.cone(0.025, 0.025, 0.06, 8, loc=(0, 0, 0.03), m=mat("PillBottle", (0.85, 0.45, 0.1), 0.3))
    b.cone(0.027, 0.027, 0.02, 8, loc=(0, 0, 0.07), m=mat("PillCap", (0.95, 0.95, 0.95)))
    b = make("SM_Item_Bat")
    b.cone(0.022, 0.04, 0.85, 8, loc=(0, 0.33, 0.04), rot=(-math.pi / 2, 0, 0), m=mat("Wood", WOOD))
    b.cone(0.024, 0.024, 0.18, 8, loc=(0, 0.0, 0.04), rot=(-math.pi / 2, 0, 0), m=mat("Grip", TIRE))
    b = make("SM_Item_Axe")
    b.cone(0.02, 0.02, 0.8, 6, loc=(0, 0.32, 0.03), rot=(-math.pi / 2, 0, 0), m=mat("Wood", WOOD))
    b.box((0.04, 0.1, 0.22), (0, 0.68, 0.1), m=mat("AxeHead", (0.6, 0.12, 0.1), 0.4, 0.5))
    b = make("SM_Item_Pistol")
    b.box((0.03, 0.18, 0.035), (0, 0.04, 0.1), m=mat("Gunmetal", (0.12, 0.12, 0.13), 0.4, 0.7))
    b.box((0.028, 0.05, 0.1), (0, -0.03, 0.05), rot=(0.25, 0, 0), m=mat("Grip", TIRE))
    b = make("SM_Item_Rifle")
    b.box((0.04, 0.3, 0.08), (0, -0.25, 0.05), m=mat("Wood", WOOD))                      # stock
    b.box((0.045, 0.45, 0.06), (0, 0.11, 0.06), m=mat("Wood", WOOD))                     # body
    b.cone(0.012, 0.012, 0.5, 6, loc=(0, 0.57, 0.07), rot=(-math.pi / 2, 0, 0), m=mat("Gunmetal", (0.12, 0.12, 0.13), 0.4, 0.7))
    b.cone(0.018, 0.018, 0.22, 6, loc=(0, 0.17, 0.11), rot=(-math.pi / 2, 0, 0), m=mat("Gunmetal", (0.12, 0.12, 0.13), 0.4, 0.7))
    b = make("SM_Item_AmmoBox")
    b.box((0.12, 0.08, 0.06), (0, 0, 0.03), m=mat("AmmoBox", OLIVE))
    b.box((0.122, 0.082, 0.015), (0, 0, 0.04), m=mat("AmmoStripe", (0.85, 0.7, 0.15)))
    b = make("SM_Item_Jacket")
    b.box((0.45, 0.35, 0.07), (0, 0, 0.035), m=mat("Jacket", JACKET))
    b.box((0.2, 0.08, 0.05), (0, -0.17, 0.08), m=mat("JacketDark", OLIVE_DARK))
    b = make("SM_Item_Hat")
    hat = b.ico(0.1, 2, (0, 0, 0.0), (1, 1, 0.8), m=mat("Wool", (0.55, 0.15, 0.12)))
    for v in hat:
        if v.co.z < 0:
            v.co.z = 0
    b = make("SM_Item_Backpack")
    b.box((0.34, 0.2, 0.46), (0, 0, 0.23), m=mat("Pack", (0.25, 0.3, 0.38)))
    b.box((0.26, 0.08, 0.2), (0, -0.13, 0.16), m=mat("PackPocket", (0.2, 0.24, 0.3)))
    b.box((0.36, 0.22, 0.04), (0, 0, 0.47), m=mat("Grip", TIRE))


# ---------------------------------------------------------------------------
# Characters (limb objects with joint origins, parented to an empty root)

def build_character(coll, name, infected=False):
    root = bpy.data.objects.new(name, None)
    root.empty_display_type = "PLAIN_AXES"
    coll.objects.link(root)
    skin = mat("SkinInfected" if infected else "Skin", SKIN_INFECTED if infected else SKIN, 0.7)
    top = mat("ShirtTorn" if infected else "Jacket", SHIRT_TORN if infected else JACKET)
    legs = mat("Jeans", JEANS)
    boots = mat("Boots", BOOTS)
    blood = mat("Blood", BLOOD, 0.4)
    hair = mat("Hair", HAIR)

    def part(part_name, joint, build):
        b = Builder(part_name, seed=sum(map(ord, part_name)))
        build(b)
        obj = b.build(coll, origin=joint)
        obj.parent = root
        return obj

    def torso(b):
        b.box((0.44, 0.25, 0.64), (0, 0, 0.32), m=top)
        b.box((0.46, 0.27, 0.08), (0, 0, 0.02), m=mat("Belt", TRIM))
        if infected:
            b.box((0.2, 0.02, 0.18), (0.08, -0.13, 0.35), m=blood)
            b.box((0.12, 0.02, 0.1), (-0.12, -0.13, 0.15), m=blood)
        else:
            b.box((0.3, 0.06, 0.3), (0, 0.15, 0.35), m=mat("Pack", (0.25, 0.3, 0.38)))   # small backpack

    def head(b):
        b.box((0.24, 0.26, 0.27), (0, 0, 0.16), m=skin)
        if infected:
            b.box((0.25, 0.27, 0.06), (0, 0.01, 0.28), m=hair)
            b.box((0.05, 0.02, 0.04), (-0.06, -0.135, 0.18), m=blood)
            b.box((0.05, 0.02, 0.04), (0.06, -0.135, 0.18), m=blood)
        else:
            b.box((0.26, 0.28, 0.1), (0, 0.0, 0.29), m=mat("Wool", (0.55, 0.15, 0.12)))
            b.box((0.04, 0.02, 0.03), (-0.06, -0.135, 0.18), m=mat("Eye", (0.1, 0.1, 0.1)))
            b.box((0.04, 0.02, 0.03), (0.06, -0.135, 0.18), m=mat("Eye", (0.1, 0.1, 0.1)))

    def arm(b):
        b.box((0.13, 0.14, 0.5), (0, 0, -0.25), m=top if not infected else skin)
        b.box((0.11, 0.12, 0.13), (0, 0, -0.56), m=skin)
        if infected:
            b.box((0.135, 0.145, 0.12), (0, 0, -0.06), m=top)

    def leg(b):
        b.box((0.17, 0.19, 0.86), (0, 0, -0.43), m=legs)
        b.box((0.18, 0.28, 0.1), (0, -0.05, -0.88), m=boots)
        if infected:
            b.box((0.172, 0.02, 0.12), (0, -0.1, -0.5), m=blood)

    part("Torso", (0, 0, 0.95), torso)
    head_obj = part("Head", (0, 0, 1.6), head)
    part("Arm_L", (0.29, 0, 1.52), arm)
    part("Arm_R", (-0.29, 0, 1.52), arm)
    part("Leg_L", (0.11, 0, 0.95), leg)
    part("Leg_R", (-0.11, 0, 0.95), leg)
    if infected:
        head_obj.rotation_euler = (0.15, 0.2, 0.1)  # head lolls
    return root


# ---------------------------------------------------------------------------

def main():
    reset_scene()
    exported = []

    def single(name, fn, *args):
        coll = new_collection(name)
        fn(coll, *args)
        exported.append(export_collection(coll, name))
        return coll

    single("SM_Tree_Pine", build_pine)
    single("SM_Tree_Oak", build_oak)
    single("SM_Tree_Dead", build_dead_tree)
    single("SM_Bush", build_bush)
    single("SM_Rock_01", build_rock, 1, 101, (1.2, 1.0, 0.75))
    single("SM_Rock_02", build_rock, 2, 202, (1.0, 0.8, 1.1))
    single("SM_Rock_03", build_rock, 3, 303, (1.5, 1.2, 0.5))
    single("SM_Cabin", build_cabin)
    single("SM_Tent_Military", build_tent)
    single("SM_Car_Wreck", build_car)
    single("SM_Survivor", build_character, "SM_Survivor", False)
    single("SM_Infected", build_character, "SM_Infected", True)

    item_colls = []

    def make(name):
        coll = new_collection(name)
        builder = Builder(name, seed=len(item_colls))
        item_colls.append((coll, builder))
        return builder

    build_items(make)
    for coll, builder in item_colls:
        builder.build(coll)
        exported.append(export_collection(coll, coll.name))

    # Lay everything out in a row so the .blend is easy to browse.
    x = 0.0
    for coll in bpy.context.scene.collection.children:
        for obj in coll.objects:
            if obj.parent is None:
                obj.location.x += x
        x += 12.0 if coll.name.startswith(("SM_Cabin", "SM_Tent", "SM_Car", "SM_Tree")) else 4.0
    blend_path = os.path.join(os.path.dirname(OUT_DIR), "blender", "survival_assets.blend")
    if os.path.isdir(os.path.dirname(blend_path)):
        bpy.ops.wm.save_as_mainfile(filepath=blend_path, compress=True)
        print("saved", blend_path)
    print("done: %d models" % len(exported))


if __name__ == "__main__":
    main()
