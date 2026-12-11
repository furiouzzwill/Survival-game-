# Renders an icon for every item in the catalog: simple Blender models, studio-lit,
# transparent background, sized to the item's grid footprint (128 px per cell).
#   .bpy/bin/python tools/icons.py art/icons
import bpy, math, sys, os
from mathutils import Vector, Euler

OUT = sys.argv[-1]
CELL = 128
SIZES = {  # id: (w, h) in grid cells, same as scripts/items.gd
    "cash_roll": (1, 1), "cash_bundle": (1, 1), "safe_cash": (2, 1), "watch": (1, 1), "gold_chain": (1, 1),
    "jewelry_box": (2, 1), "phone": (1, 1), "tablet": (1, 2), "laptop": (2, 2), "console": (2, 1), "tv": (4, 3),
    "liquor": (1, 2), "cigarettes": (2, 1), "lottery": (1, 1), "handbag": (2, 2), "sunglasses": (1, 1),
    "car_stereo": (2, 1), "power_drill": (2, 2), "ski_mask": (1, 1), "duffel_small": (2, 2), "duffel_large": (3, 2),
    "vest_light": (2, 2), "vest_heavy": (2, 3), "tool_pouch": (1, 1), "pistol": (2, 1), "lockpick": (1, 1),
    "crowbar": (1, 3), "medkit": (1, 1), "ammo_9mm": (1, 1),
    "gpu": (2, 1), "cold_wallet": (1, 1), "envelope": (1, 1), "atm_cash": (1, 1), "seeds": (1, 1), "weed": (1, 1),
}

def lin(h):
    h = h.lstrip('#')
    return tuple(((int(h[i:i + 2], 16) / 255) / 12.92) if int(h[i:i + 2], 16) / 255 <= 0.04045 else (((int(h[i:i + 2], 16) / 255) + 0.055) / 1.055) ** 2.4 for i in (0, 2, 4))

MATS = {}
def M(hexc, rough=0.5, metal=0.0, emit=0.0, glass=False):
    key = (hexc, rough, metal, emit, glass)
    if key in MATS:
        return MATS[key]
    m = bpy.data.materials.new(hexc)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    c = lin(hexc)
    b.inputs["Base Color"].default_value = (*c, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if glass:
        b.inputs["Transmission Weight"].default_value = 0.85
        b.inputs["IOR"].default_value = 1.45
    if emit:
        b.inputs["Emission Color"].default_value = (*c, 1)
        b.inputs["Emission Strength"].default_value = emit
    MATS[key] = m
    return m

def _fin(o, m, bevel=0.0, smooth=False):
    o.data.materials.append(m)
    if bevel:
        bv = o.modifiers.new("b", 'BEVEL')
        bv.width = bevel
        bv.segments = 3
        bv.limit_method = 'ANGLE'
    if smooth:
        for p in o.data.polygons:
            p.use_smooth = True
    return o

def box(size, loc, m, rot=(0, 0, 0), bevel=0.015):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.object
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return _fin(o, m, bevel)

def cyl(r, d, loc, m, rot=(0, 0, 0), v=32, r2=None, bevel=0.0):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=d, location=loc, rotation=rot, vertices=v)
    else:
        bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r2, depth=d, location=loc, rotation=rot, vertices=v)
    return _fin(bpy.context.object, m, bevel, smooth=True)

def ball(r, loc, m, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=32, ring_count=16)
    o = bpy.context.object
    o.scale = scale
    return _fin(o, m, smooth=True)

def ring(R, r, loc, m, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, location=loc, rotation=rot, major_segments=40, minor_segments=12)
    return _fin(bpy.context.object, m, smooth=True)

R90 = math.pi / 2
GREEN = '#6c9558'
BAND = '#e9e4d2'
GOLD = '#d7a93c'
BLACK = '#1c1d1f'
STEEL = '#9aa1a6'

def bills(cx, cy, cz, band=BAND):
    box((0.62, 0.3, 0.16), (cx, cy, cz), M(GREEN, 0.7), bevel=0.01)
    box((0.12, 0.31, 0.165), (cx, cy, cz), M(band, 0.6), bevel=0.005)
    box((0.5, 0.18, 0.005), (cx, cy, cz + 0.083), M('#5a7f49', 0.7), bevel=0)

def build(i):
    if i == "cash_roll":
        cyl(0.2, 0.62, (0, 0, 0), M(GREEN, 0.7), rot=(0, R90, 0))
        cyl(0.205, 0.06, (0.12, 0, 0), M('#7a3b2c', 0.6), rot=(0, R90, 0))
        cyl(0.205, 0.06, (-0.14, 0, 0), M('#7a3b2c', 0.6), rot=(0, R90, 0))
    elif i == "cash_bundle":
        bills(0, 0, 0)
        bills(0.04, 0.03, 0.165)
    elif i == "safe_cash":
        for x in (-0.33, 0.33):
            bills(x, 0, 0, '#d9b74a')
        bills(0, 0.02, 0.165, '#d9b74a')
        bills(0.66, 0.02, 0.165, '#d9b74a')
    elif i == "watch":
        box((0.16, 0.8, 0.03), (0, 0, 0), M('#5b3a26', 0.6), bevel=0.01)
        cyl(0.2, 0.09, (0, 0, 0.05), M(GOLD, 0.25, 1.0), bevel=0.01)
        cyl(0.17, 0.02, (0, 0, 0.1), M('#f2efe6', 0.3))
        box((0.012, 0.12, 0.01), (0, 0.05, 0.115), M(BLACK, 0.4), bevel=0)
        box((0.08, 0.012, 0.01), (0.03, 0, 0.115), M(BLACK, 0.4), bevel=0)
    elif i == "gold_chain":
        n = 22
        for k in range(n):
            a = k / n * math.tau
            ring(0.035, 0.011, (math.cos(a) * 0.32, math.sin(a) * 0.22, 0), M(GOLD, 0.2, 1.0), rot=(R90 * (k % 2), 0, a + R90))
        cyl(0.07, 0.025, (0, -0.3, 0), M(GOLD, 0.2, 1.0), rot=(R90 * 0.3, 0, 0))
    elif i == "jewelry_box":
        box((0.9, 0.5, 0.3), (0, 0, 0), M('#6d1f24', 0.5), bevel=0.02)
        box((0.82, 0.42, 0.02), (0, 0, 0.15), M('#e8dcc4', 0.8), bevel=0)
        box((0.9, 0.06, 0.45), (0, 0.27, 0.36), M('#6d1f24', 0.5), rot=(-0.35, 0, 0), bevel=0.02)
        ring(0.09, 0.022, (-0.18, -0.02, 0.24), M(GOLD, 0.2, 1.0), rot=(R90, 0, 0))
        ball(0.04, (-0.18, -0.02, 0.35), M('#3e7bd6', 0.05, 0.0, glass=True))
        ring(0.08, 0.02, (0.2, 0.0, 0.23), M('#cfd3d6', 0.2, 1.0), rot=(R90, 0, 0.5))
        ball(0.035, (0.2, 0.0, 0.32), M('#d6334b', 0.05, glass=True))
    elif i == "phone":
        box((0.36, 0.72, 0.05), (0, 0, 0), M(BLACK, 0.3), bevel=0.04)
        box((0.32, 0.64, 0.01), (0, 0, 0.027), M('#3355aa', 0.1, emit=0.6), bevel=0)
    elif i == "tablet":
        box((0.62, 0.04, 0.86), (0, 0, 0), M('#2b2d30', 0.3), rot=(-0.12, 0, 0), bevel=0.04)
        box((0.56, 0.01, 0.78), (0, -0.026, 0.003), M('#4a6fb5', 0.15, emit=0.5), rot=(-0.12, 0, 0), bevel=0)
    elif i == "laptop":
        box((0.9, 0.62, 0.04), (0, 0, 0), M('#8d9196', 0.35, 0.6), bevel=0.015)
        box((0.8, 0.34, 0.005), (0, -0.06, 0.022), M(BLACK, 0.6), bevel=0)
        box((0.9, 0.04, 0.6), (0, 0.33, 0.28), M('#8d9196', 0.35, 0.6), rot=(-0.25, 0, 0), bevel=0.015)
        box((0.82, 0.01, 0.52), (0, 0.305, 0.285), M('#2f6fc0', 0.1, emit=0.6), rot=(-0.25, 0, 0), bevel=0)
    elif i == "console":
        box((1.0, 0.55, 0.14), (0, 0, 0), M('#202225', 0.25), bevel=0.03)
        box((1.0, 0.02, 0.02), (0, -0.28, 0.0), M('#3a8cff', 0.2, emit=3.0), bevel=0)
        box((0.32, 0.18, 0.08), (0.25, -0.12, 0.11), M('#2a2c30', 0.4), bevel=0.04)
    elif i == "tv":
        box((1.6, 0.06, 0.92), (0, 0, 0.56), M(BLACK, 0.3), bevel=0.01)
        box((1.52, 0.01, 0.84), (0, -0.033, 0.56), M('#284a7a', 0.08, emit=0.45), bevel=0)
        box((0.08, 0.08, 0.16), (0, 0.04, 0.05), M(BLACK, 0.3))
        box((0.6, 0.26, 0.03), (0, 0.02, -0.03), M(BLACK, 0.3))
    elif i == "liquor":
        cyl(0.16, 0.5, (0, 0, 0), M('#9b5a1a', 0.05, glass=True), bevel=0.02)
        cyl(0.165, 0.2, (0, 0, -0.02), M('#efe4c8', 0.6))
        cyl(0.16, 0.1, (0, 0, 0.3), M('#9b5a1a', 0.05, glass=True), r2=0.06)
        cyl(0.055, 0.2, (0, 0, 0.44), M('#9b5a1a', 0.05, glass=True))
        cyl(0.062, 0.07, (0, 0, 0.57), M(GOLD, 0.3, 1.0))
    elif i == "cigarettes":
        box((1.0, 0.28, 0.22), (0, 0, 0), M('#f1efe9', 0.5), bevel=0.01)
        box((1.005, 0.285, 0.08), (0, 0, 0.07), M('#b5232b', 0.5), bevel=0.005)
        box((0.2, 0.005, 0.06), (0, -0.142, -0.04), M('#b5232b', 0.5), bevel=0)
    elif i == "lottery":
        for k, c in enumerate(['#3f9d55', '#d9a72e', '#7b4bc4']):
            box((0.42, 0.62, 0.01), (k * 0.06 - 0.06, 0, k * 0.012), M(c, 0.5), rot=(0, 0, (k - 1) * 0.35), bevel=0)
            box((0.3, 0.2, 0.012), (k * 0.06 - 0.06, -0.08, k * 0.012 + 0.002), M('#c8c8c8', 0.3, 0.8), rot=(0, 0, (k - 1) * 0.35), bevel=0)
    elif i == "handbag":
        box((0.8, 0.3, 0.55), (0, 0, 0), M('#a5653a', 0.55), bevel=0.06)
        ring(0.26, 0.025, (0, 0, 0.3), M('#7d4a29', 0.5), rot=(R90, 0, 0))
        box((0.12, 0.02, 0.08), (0, -0.16, 0.18), M(GOLD, 0.3, 1.0), bevel=0.01)
    elif i == "sunglasses":
        for x in (-0.19, 0.19):
            cyl(0.15, 0.025, (x, 0, 0), M('#151618', 0.05), rot=(R90, 0, 0))
            ring(0.15, 0.018, (x, 0, 0), M(GOLD, 0.3, 1.0), rot=(R90, 0, 0))
        box((0.1, 0.02, 0.02), (0, 0, 0.06), M(GOLD, 0.3, 1.0), bevel=0)
        for x in (-0.33, 0.33):
            box((0.02, 0.4, 0.02), (x, 0.2, 0.05), M(GOLD, 0.3, 1.0), bevel=0)
    elif i == "car_stereo":
        box((1.0, 0.4, 0.26), (0, 0, 0), M('#1c1d20', 0.35), bevel=0.01)
        box((0.4, 0.01, 0.09), (-0.12, -0.205, 0.03), M('#33e0d0', 0.1, emit=2.0), bevel=0)
        cyl(0.07, 0.04, (0.32, -0.21, 0), M(STEEL, 0.3, 1.0), rot=(R90, 0, 0))
        for k in range(5):
            box((0.06, 0.01, 0.03), (-0.3 + k * 0.08, -0.205, -0.07), M('#3a3c40', 0.4), bevel=0)
    elif i == "power_drill":
        cyl(0.13, 0.62, (0, 0, 0.3), M('#e0b21c', 0.45), rot=(0, R90, 0))
        cyl(0.1, 0.16, (0.38, 0, 0.3), M('#222222', 0.4), rot=(0, R90, 0))
        cyl(0.02, 0.24, (0.56, 0, 0.3), M(STEEL, 0.25, 1.0), rot=(0, R90, 0))
        box((0.14, 0.18, 0.42), (-0.08, 0, 0.02), M('#222222', 0.5), rot=(0, 0.25, 0), bevel=0.03)
        box((0.34, 0.26, 0.14), (-0.12, 0, -0.22), M('#e0b21c', 0.45), bevel=0.03)
    elif i == "ski_mask":
        ball(0.36, (0, 0, 0), M('#1a1b1d', 0.95), scale=(1, 1, 1.18))
        box((0.46, 0.2, 0.13), (0, -0.28, 0.08), M('#c9a184', 0.7), bevel=0.05)
        box((0.14, 0.2, 0.08), (0, -0.3, -0.16), M('#b4826a', 0.7), bevel=0.03)
        ring(0.33, 0.04, (0, 0, -0.33), M('#2b2c2f', 0.95))
    elif i in ("duffel_small", "duffel_large"):
        c = '#2c3236' if i == "duffel_small" else '#1f3350'
        L = 0.9 if i == "duffel_small" else 1.3
        cyl(0.3, L, (0, 0, 0), M(c, 0.8), rot=(0, R90, 0), bevel=0.0)
        for x in (-L / 2, L / 2):
            ball(0.3, (x, 0, 0), M(c, 0.8), scale=(0.3, 1, 1))
        for x in (-L * 0.2, L * 0.2):
            ring(0.31, 0.025, (x, 0, 0), M('#111111', 0.7), rot=(0, R90, 0))
        ring(0.25, 0.03, (0, 0, 0.3), M('#111111', 0.7), rot=(R90, 0, 0))
        box((L * 0.7, 0.02, 0.03), (0, -0.04, 0.3), M(STEEL, 0.3, 1.0), bevel=0)
    elif i in ("vest_light", "vest_heavy"):
        c = '#3d4236' if i == "vest_light" else '#5a5140'
        h = 0.8 if i == "vest_light" else 1.1
        box((0.8, 0.22, h), (0, 0, 0), M(c, 0.85), bevel=0.06)
        for x in (-0.26, 0.26):
            box((0.18, 0.22, 0.24), (x, 0, h / 2 + 0.1), M(c, 0.85), bevel=0.05)
        box((0.26, 0.24, 0.16), (0, -0.01, h / 2 - 0.02), M('#1a1a1a', 0.9), bevel=0.02)
        rows = 2 if i == "vest_light" else 3
        for r in range(rows):
            for x in (-0.22, 0.0, 0.22):
                box((0.18, 0.06, 0.18), (x, -0.13, h / 2 - 0.25 - r * 0.24), M(c, 0.8), bevel=0.02)
    elif i == "tool_pouch":
        box((0.5, 0.25, 0.42), (0, 0, 0), M('#4b5237', 0.85), bevel=0.04)
        box((0.5, 0.27, 0.16), (0, -0.01, 0.17), M('#3f452e', 0.85), bevel=0.03)
        box((0.1, 0.02, 0.06), (0, -0.145, 0.1), M('#111111', 0.5), bevel=0.01)
    elif i == "pistol":
        box((0.82, 0.12, 0.16), (0.04, 0, 0.1), M('#26282b', 0.35, 0.5), bevel=0.015)
        box((0.6, 0.11, 0.12), (-0.02, 0, -0.03), M('#1c1d20', 0.5), bevel=0.015)
        box((0.17, 0.11, 0.42), (-0.24, 0, -0.24), M('#1c1d20', 0.6), rot=(0, -0.28, 0), bevel=0.03)
        ring(0.08, 0.015, (0.0, 0, -0.12), M('#1c1d20', 0.5), rot=(R90, 0, 0))
        for k in range(6):
            box((0.012, 0.125, 0.1), (-0.25 + k * 0.03, 0, 0.1), M('#141517', 0.5), bevel=0)
    elif i == "lockpick":
        box((0.5, 0.36, 0.03), (0, 0, -0.03), M('#5a3a24', 0.7), bevel=0.03)
        for k in range(4):
            y = -0.12 + k * 0.08
            box((0.36, 0.012, 0.012), (0.05, y, 0.0), M(STEEL, 0.2, 1.0), bevel=0)
            box((0.12, 0.03, 0.03), (-0.17, y, 0.0), M(BLACK, 0.6), bevel=0.01)
            box((0.03, 0.012, 0.03), (0.22, y, 0.015), M(STEEL, 0.2, 1.0), rot=(0, 0.6 * (k % 2), 0), bevel=0)
    elif i == "crowbar":
        cu = bpy.data.curves.new("bar", 'CURVE')
        cu.dimensions = '3D'
        cu.bevel_depth = 0.035
        cu.bevel_resolution = 6
        sp = cu.splines.new('POLY')
        pts = [(0.09, 0, -0.8), (0.03, 0, -0.74), (0, 0, -0.66), (0, 0, 0.5)]
        for k in range(1, 13):
            a = math.pi * k / 12
            pts.append((0.13 - math.cos(a) * 0.13, 0, 0.5 + math.sin(a) * 0.16))
        pts.append((0.27, 0, 0.42))
        sp.points.add(len(pts) - 1)
        for k, pt in enumerate(pts):
            sp.points[k].co = (*pt, 1)
        o = bpy.data.objects.new("bar", cu)
        bpy.context.scene.collection.objects.link(o)
        cu.materials.append(M('#b3261e', 0.4, 0.3))
        o.rotation_euler = (0, 0.12, 0)
    elif i == "medkit":
        box((0.62, 0.3, 0.46), (0, 0, 0), M('#c4272b', 0.45), bevel=0.04)
        box((0.26, 0.012, 0.08), (0, -0.156, 0), M('#f4f4f4', 0.4), bevel=0)
        box((0.08, 0.012, 0.26), (0, -0.159, 0), M('#f4f4f4', 0.4), bevel=0)
        ring(0.1, 0.02, (0, 0, 0.25), M('#222222', 0.5), rot=(R90, 0, 0))
    elif i == "ammo_9mm":
        pts = [(-0.18, 0.05), (-0.06, -0.05), (0.06, 0.06), (0.18, -0.04)]
        for x, y in pts:
            cyl(0.05, 0.26, (x, y, 0), M('#c59a3a', 0.25, 1.0))
            cyl(0.05, 0.1, (x, y, 0.18), M('#b76a3a', 0.25, 1.0), r2=0.02)
        cyl(0.05, 0.26, (0.0, -0.2, -0.08), M('#c59a3a', 0.25, 1.0), rot=(0, R90, 0.3))
    elif i == "gpu":
        box((1.5, 0.6, 0.1), (0, 0, 0), M('#1f2124', 0.45, 0.3), bevel=0.02)
        box((1.5, 0.6, 0.03), (0, 0, 0.06), M('#2b2e33', 0.35, 0.5), bevel=0.01)
        for x in (-0.36, 0.36):
            cyl(0.24, 0.02, (x, 0, 0.085), M('#111214', 0.5))
            cyl(0.07, 0.03, (x, 0, 0.09), M('#7a8088', 0.3, 0.8))
            for b in range(7):
                box((0.2, 0.03, 0.01), (x + math.cos(b * 0.9) * 0.12, math.sin(b * 0.9) * 0.12, 0.1), M('#26282c', 0.5), rot=(0, 0, b * 0.9 + 0.4), bevel=0)
        box((0.05, 0.62, 0.32), (0.78, 0, 0.05), M('#a9aeb3', 0.3, 0.9), bevel=0.005)
        box((0.6, 0.04, 0.02), (-0.1, -0.31, -0.04), M(GOLD, 0.2, 1.0), bevel=0)
        box((1.2, 0.02, 0.012), (-0.1, 0.29, 0.08), M('#4dff7a', 0.4, emit=2.5), bevel=0)
    elif i == "cold_wallet":
        box((0.62, 0.26, 0.08), (0, 0, 0), M('#2a2d31', 0.35, 0.4), bevel=0.03)
        box((0.4, 0.27, 0.02), (-0.02, 0, 0.035), M('#e8962f', 0.45), bevel=0.005)
        box((0.18, 0.16, 0.05), (0.38, 0, 0), M('#c9cdd1', 0.25, 1.0), bevel=0.005)
        ring(0.07, 0.018, (-0.36, 0, 0), M('#c9cdd1', 0.25, 1.0))
        ring(0.12, 0.012, (-0.5, 0.04, 0), M('#c9cdd1', 0.25, 1.0), rot=(R90 * 0.4, 0, 0.6))
    elif i == "envelope":
        box((0.82, 0.54, 0.05), (0, 0, 0), M('#c8a66a', 0.85), bevel=0.01)
        box((0.6, 0.36, 0.03), (0.08, 0.16, 0.02), M(GREEN, 0.7), rot=(0, 0, 0.12), bevel=0.005)
        box((0.82, 0.3, 0.02), (0, -0.12, 0.035), M('#b89557', 0.85), bevel=0.005)
        box((0.18, 0.06, 0.005), (-0.22, -0.12, 0.048), M('#7a3b2c', 0.6), bevel=0)
    elif i == "atm_cash":
        for k, (dx, a) in enumerate(((-0.06, -0.18), (0.0, 0.0), (0.06, 0.2))):
            box((0.62, 0.3, 0.012), (dx, 0.02 * k, 0.014 * k), M(GREEN, 0.7), rot=(0, 0, a), bevel=0.003)
            box((0.12, 0.31, 0.014), (dx, 0.02 * k, 0.014 * k), M('#5a7f49', 0.7), rot=(0, 0, a), bevel=0)
        box((0.22, 0.5, 0.006), (0.18, -0.12, 0.05), M('#f4f2ea', 0.6), rot=(0, 0, -0.3), bevel=0)
    elif i == "seeds":
        box((0.48, 0.66, 0.04), (0, 0.04, 0), M('#efe6cf', 0.8), bevel=0.01)
        box((0.4, 0.3, 0.01), (0, 0.1, 0.024), M('#3d7a2c', 0.6), bevel=0)
        box((0.48, 0.08, 0.045), (0, 0.33, 0), M('#c9b98f', 0.8), bevel=0.005)
        for k, (x, y) in enumerate(((-0.18, -0.38), (-0.05, -0.42), (0.1, -0.36), (0.22, -0.43))):
            ball(0.04, (x, y, 0), M('#6b4a2c', 0.5), scale=(1.3, 1.0, 0.8))
    elif i == "weed":
        for (x, y, r) in ((-0.1, -0.08, 0.13), (0.1, -0.05, 0.12), (0.0, 0.1, 0.12), (-0.12, 0.14, 0.09), (0.13, 0.15, 0.09)):
            ball(r, (x, y, 0), M('#5e8a3c', 0.85), scale=(1.0, 1.25, 0.8))
            for q in range(4):
                a = q * 1.6 + x * 9
                ball(0.018, (x + math.cos(a) * r * 0.8, y + math.sin(a) * r * 0.9, r * 0.45), M('#d98a3c', 0.8))
        box((0.6, 0.76, 0.16), (0, 0.02, 0), M('#dfe6ea', 0.05, glass=True), bevel=0.04)
        box((0.6, 0.03, 0.17), (0, 0.33, 0), M('#c43a32', 0.4), bevel=0.01)
        box((0.6, 0.02, 0.17), (0, 0.36, 0), M('#2f6fc0', 0.4), bevel=0.01)

def setup():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS.clear()
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = 48
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = 'PNG'
    sc.render.image_settings.color_mode = 'RGBA'
    sc.view_settings.view_transform = 'Standard'
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.57, 0.6, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    sc.world = w
    for rot, e in (((math.radians(50), 0, math.radians(-40)), 3.2), ((math.radians(70), 0, math.radians(140)), 1.6)):
        ld = bpy.data.lights.new("sun", 'SUN')
        ld.energy = e
        ld.angle = math.radians(8)
        lo = bpy.data.objects.new("sun", ld)
        lo.rotation_euler = rot
        sc.collection.objects.link(lo)
    cd = bpy.data.cameras.new("cam")
    cd.type = 'ORTHO'
    co = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(co)
    sc.camera = co
    return sc, co

def frame(sc, co, wpx, hpx, tall):
    sc.render.resolution_x, sc.render.resolution_y = wpx, hpx
    co.rotation_euler = Euler((math.radians(72 if tall else 58), 0, math.radians(22)))
    co.location = (0, 0, 0)
    bpy.context.view_layer.update()
    inv = co.matrix_world.inverted()
    pts = []
    for o in sc.objects:
        if o.type not in ('MESH', 'CURVE'):
            continue
        for c in o.bound_box:
            pts.append(inv @ (o.matrix_world @ Vector(c)))
    xs = [p.x for p in pts]
    ys = [p.y for p in pts]
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    ex, ey = max(xs) - min(xs), max(ys) - min(ys)
    aspect = wpx / hpx
    scale = max(ex, ey * aspect) if aspect >= 1 else max(ex / aspect, ey) * aspect
    co.data.ortho_scale = max(ex * 1.12, ey * aspect * 1.12) if aspect >= 1 else max(ex * 1.12 / aspect, ey * 1.12)
    co.location = co.matrix_world @ Vector((cx, cy, 10.0))
    bpy.context.view_layer.update()

def main():
    os.makedirs(OUT, exist_ok=True)
    only = os.environ.get("ONLY", "")
    for i, (w, h) in SIZES.items():
        if only and i not in only.split(","):
            continue
        sc, co = setup()
        build(i)
        frame(sc, co, w * CELL, h * CELL, h > w)
        sc.render.filepath = os.path.join(OUT, i + ".png")
        bpy.ops.render.render(write_still=True)
        print("ICON", i)

main()
