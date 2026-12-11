# Cops & Robbers: the first district's building kit, built from simple shapes in Blender.
# Runs unchanged in Higgsfield's hosted Blender and in a local bpy, so the same buildings
# can be reviewed there and exported here for the Godot prototype.
#
# Every kit item is an empty named KIT_<name> with its parts as children, laid out in a
# row for review. Fronts face -Y (Godot +Z after glTF export); vehicles face +Y (Godot -Z).
# Empties named M_<what> mark gameplay spots: doors, containers, safes, alarm panels, the
# stash, cop spawns. Godot reads them to place interactive pieces.
import bpy, bmesh, math
from mathutils import Matrix, Vector

def lin(h):
    h = h.lstrip('#')
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple((x / 12.92) if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)

MATS = {}
def mat(name, hexc, rough=0.8, metal=0.0, alpha=1.0, emit=0.0):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    c = lin(hexc)
    b.inputs["Base Color"].default_value = (*c, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if alpha < 1.0:
        b.inputs["Alpha"].default_value = alpha
        try:
            m.surface_render_method = 'BLENDED'
        except Exception:
            pass
    if emit > 0:
        b.inputs["Emission Color"].default_value = (*c, 1)
        b.inputs["Emission Strength"].default_value = emit
    MATS[name] = m
    return m

def M():
    return {
        'siding_blue': mat('siding_blue', '#9fb4c4'), 'siding_cream': mat('siding_cream', '#d9cba8'),
        'siding_sage': mat('siding_sage', '#9aa88a'), 'trim': mat('trim_white', '#ecebe4', 0.6),
        'roof': mat('roof_shingle', '#3f4144', 0.9), 'roof_red': mat('roof_brown', '#5a3f34', 0.9),
        'floor_wood': mat('floor_wood', '#8a6542', 0.7), 'floor_tile': mat('floor_tile', '#c9c6bd', 0.5),
        'wall_in': mat('wall_interior', '#e8e2d2', 0.9), 'ceiling': mat('ceiling', '#f1eee6', 0.9),
        'brick': mat('brick_red', '#8c4a3a', 0.9), 'brick_dark': mat('brick_dark', '#5b4038', 0.9),
        'block': mat('concrete_block', '#a4a29b', 0.95), 'concrete': mat('concrete', '#9c9a93', 0.95),
        'glass': mat('glass', '#7fa3b8', 0.08, 0.0, 0.35), 'glass_dark': mat('glass_dark', '#26323a', 0.1),
        'wood': mat('wood', '#7a5434', 0.7), 'wood_dark': mat('wood_dark', '#4a3324', 0.7),
        'fabric': mat('fabric_grey', '#6d7378', 0.95), 'fabric_red': mat('fabric_red', '#8e3b36', 0.95),
        'white': mat('appliance_white', '#e9e9e4', 0.4), 'steel': mat('steel', '#8c9296', 0.35, 0.8),
        'dark_steel': mat('dark_steel', '#32363a', 0.4, 0.7), 'black': mat('black', '#18191b', 0.5),
        'gold': mat('gold', '#c9a24a', 0.3, 0.9), 'green_awning': mat('awning_green', '#2f5a45', 0.8),
        'blue_stripe': mat('police_blue', '#23407a', 0.6), 'rubber': mat('rubber', '#161616', 0.9),
        'lamp': mat('lamp_glow', '#ffe2a8', 0.4, 0.0, 1.0, 4.0), 'tail': mat('tail_light', '#c0201c', 0.4, 0.0, 1.0, 3.0),
        'siren_red': mat('siren_red', '#e0241f', 0.3, 0.0, 1.0, 5.0), 'siren_blue': mat('siren_blue', '#2050e0', 0.3, 0.0, 1.0, 5.0),
        'goods_a': mat('goods_a', '#c8553d', 0.7), 'goods_b': mat('goods_b', '#3d7cc8', 0.7),
        'goods_c': mat('goods_c', '#e0b040', 0.7), 'leaf': mat('leaf', '#4d6b3a', 0.9), 'bark': mat('bark', '#5a4330', 0.95),
        'mailbox': mat('mailbox_blue', '#2c4f8a', 0.5, 0.3), 'hydrant': mat('hydrant_red', '#b3291f', 0.5, 0.2),
        'dumpster': mat('dumpster_green', '#2f5d3c', 0.7, 0.2),
        # homes: motel, apartments, Pine County
        'stucco': mat('stucco_peach', '#d9b48c', 0.9), 'stucco_band': mat('stucco_band', '#9a4e32', 0.85),
        'door_teal': mat('door_teal', '#2c6b6e', 0.5), 'curtain': mat('curtain_dark', '#5a4636', 0.95),
        'curtain_lit': mat('curtain_lit', '#e7ad6a', 0.9, 0.0, 1.0, 1.4), 'blinds_lit': mat('blinds_lit', '#f1d9a6', 0.9, 0.0, 1.0, 1.1),
        'neon_orange': mat('neon_orange', '#ff8a2a', 0.3, 0.0, 1.0, 5.0), 'sign_cream': mat('sign_cream', '#efe4c8', 0.6),
        'vend_red': mat('vend_red', '#c3261d', 0.5, 0.0, 1.0, 0.6), 'carpet': mat('carpet', '#5d4b63', 0.95),
        'wallpaper': mat('wallpaper', '#d8ccb0', 0.9), 'paint_grey': mat('paint_grey', '#cfcac0', 0.9),
        'linen': mat('linen', '#e9e4da', 0.9), 'cover_maroon': mat('cover_maroon', '#7a3b4a', 0.9),
        'cover_blue': mat('cover_blue', '#3e5a74', 0.9), 'rug': mat('rug', '#7c6a55', 0.95),
        'stone': mat('stone_trim', '#c9c2b2', 0.85), 'brick_loft': mat('brick_loft', '#7a3e2e', 0.9),
        'iron': mat('iron_black', '#1f2124', 0.5, 0.6), 'log': mat('log', '#7b5634', 0.85),
        'fieldstone': mat('fieldstone', '#7f7b73', 0.95), 'barn_red': mat('barn_red', '#8c2b22', 0.85),
        'metal_roof': mat('metal_roof', '#5d6a66', 0.45, 0.5), 'tin': mat('tin', '#a9aeb0', 0.5, 0.5),
        'tin_rib': mat('tin_rib', '#8f9497', 0.5, 0.5), 'pole_tan': mat('pole_tan', '#c8b48e', 0.8),
        'pole_rib': mat('pole_rib', '#b4a07a', 0.8), 'pole_trim': mat('pole_trim', '#5b4030', 0.7),
        'trailer': mat('trailer_white', '#e3dfd2', 0.7), 'trailer_stripe': mat('trailer_stripe', '#4c6a88', 0.6),
        'farm_white': mat('farm_white', '#eeece4', 0.8), 'shutter': mat('shutter_green', '#2f4a3a', 0.7),
        'office_green': mat('office_green', '#8fa58a', 0.85), 'pine': mat('pine_needles', '#2c4a2e', 0.95),
        'orange_flag': mat('flag_orange', '#ff6a1a', 0.7), 'sign_red': mat('sign_red', '#b3271f', 0.6),
        'hay': mat('hay', '#c9a64e', 0.95), 'flag_green': mat('flag_green', '#2f6b3a', 0.8),
        'map_green': mat('map_green', '#6f8f5a', 0.9), 'map_tan': mat('map_tan', '#cdb98a', 0.9),
        'tank_wood': mat('tank_wood', '#6e5338', 0.85), 'tile_bath': mat('tile_bath', '#dfe5e3', 0.4),
        # Route 9 Pawn & Loan
        'paint_mustard': mat('paint_mustard', '#a98c52', 0.9), 'rubber_mat': mat('rubber_mat', '#2a2b2d', 0.95),
        'cardboard': mat('cardboard', '#a9814f', 0.95),
        # home add-ons: the crypto rack, the Coin ATM
        'pcb': mat('pcb_green', '#2d5a3a', 0.6), 'led_green': mat('led_green', '#4dff7a', 0.4, 0.0, 1.0, 4.0),
        'atm_orange': mat('atm_orange', '#d9822b', 0.5, 0.2), 'screen_blue': mat('screen_blue', '#3aa0ff', 0.3, 0.0, 1.0, 2.5),
        # the grow tent and its plants
        'tent_black': mat('tent_black', '#141516', 0.95), 'mylar': mat('mylar', '#e4e7ea', 0.3, 0.0),
        'grow_glow': mat('grow_glow', '#ffe3f2', 0.4, 0.0, 1.0, 5.0), 'duct': mat('duct_foil', '#b9bdc1', 0.35, 0.8),
        'soil': mat('soil', '#3a2a1e', 0.98), 'leaf_weed': mat('leaf_weed', '#3d7a2c', 0.65),
        'stem_green': mat('stem_green', '#557a36', 0.7), 'bud': mat('bud', '#5e8a3c', 0.9),
        'pistil': mat('pistil', '#d98a3c', 0.9), 'can_green': mat('can_green', '#3f7f52', 0.5),
        # the chop garage
        'lift_blue': mat('lift_blue', '#2f5d9a', 0.45, 0.3), 'tool_red': mat('tool_red', '#b3261e', 0.4, 0.3),
        'pegboard': mat('pegboard', '#bfa77c', 0.85), 'oil': mat('oil_stain', '#17181a', 0.3),
        'cork': mat('cork', '#b98b58', 0.95), 'hoist_yellow': mat('hoist_yellow', '#d9a922', 0.5, 0.2),
        'shop_floor': mat('shop_floor', '#8e8b84', 0.9), 'tire': mat('tire', '#1b1b1c', 0.9),
        'photo': mat('photo', '#e9e4d8', 0.7), 'string_red': mat('string_red', '#c0201c', 0.7),
    }

class Kit:
    def __init__(self, name, at):
        self.name = name
        self.root = bpy.data.objects.new("KIT_" + name, None)
        self.root.empty_display_size = 1.0
        bpy.context.scene.collection.objects.link(self.root)
        self.root.location = at
        self.parts = {}

    def _bm(self, role, m):
        if role not in self.parts:
            self.parts[role] = [bmesh.new(), m]
        return self.parts[role][0]

    def box(self, role, m, c, s, rz=0.0):
        bm = self._bm(role, m)
        T = Matrix.Translation(Vector(c)) @ Matrix.Rotation(rz, 4, 'Z') @ Matrix.Diagonal((s[0], s[1], s[2], 1))
        bmesh.ops.create_cube(bm, size=1.0, matrix=T)

    def cyl(self, role, m, c, r, h, axis='Z', seg=12, r2=None):
        bm = self._bm(role, m)
        R = Matrix.Identity(4)
        if axis == 'X':
            R = Matrix.Rotation(math.pi / 2, 4, 'Y')
        elif axis == 'Y':
            R = Matrix.Rotation(math.pi / 2, 4, 'X')
        T = Matrix.Translation(Vector(c)) @ R
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r,
                              radius2=(r if r2 is None else r2), depth=h, matrix=T)

    def ball(self, role, m, c, r, sub=1, squash=1.0):
        bm = self._bm(role, m)
        T = Matrix.Translation(Vector(c)) @ Matrix.Diagonal((1, 1, squash, 1))
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=r, matrix=T)

    def prism(self, role, m, pts, zb, zt):
        """A vertical prism over a convex polygon pts [(x,y)...]."""
        bm = self._bm(role, m)
        lo = [bm.verts.new((x, y, zb)) for x, y in pts]
        hi = [bm.verts.new((x, y, zt)) for x, y in pts]
        bm.faces.new(list(reversed(lo)))
        bm.faces.new(hi)
        n = len(pts)
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((lo[i], lo[j], hi[j], hi[i]))

    def solid(self, role, m, verts, faces):
        bm = self._bm(role, m)
        vs = [bm.verts.new(v) for v in verts]
        for f in faces:
            bm.faces.new([vs[i] for i in f])

    def marker(self, name, c, rz=0.0):
        e = bpy.data.objects.new("M_" + name, None)
        e.empty_display_type = 'ARROWS'
        e.empty_display_size = 0.4
        bpy.context.scene.collection.objects.link(e)
        e.parent = self.root
        e.location = c
        e.rotation_euler = (0, 0, rz)

    def finish(self):
        for role, (bm, m) in self.parts.items():
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            me = bpy.data.meshes.new(self.name + "_" + role)
            bm.to_mesh(me)
            bm.free()
            me.materials.append(m)
            ob = bpy.data.objects.new(self.name + "_" + role, me)
            bpy.context.scene.collection.objects.link(ob)
            ob.parent = self.root
        self.parts = {}
        return self.root

# ---- walls, windows, roofs ------------------------------------------------------

def wall(k, role, m, a, b, h, t, openings=(), z0=0.0, glass=None, trim=None):
    """A straight wall from a to b (x,y), height h, thickness t. Openings are
    (distance along from a, width, bottom, top); bottom > 0 makes a window."""
    ax, ay = a
    bx, by = b
    L = math.hypot(bx - ax, by - ay)
    dx, dy = (bx - ax) / L, (by - ay) / L
    ang = math.atan2(dy, dx)

    def seg(s0, s1, zb, zt):
        if s1 - s0 < 0.01 or zt - zb < 0.01:
            return
        mid = (s0 + s1) / 2
        k.box(role, m, (ax + dx * mid, ay + dy * mid, z0 + (zb + zt) / 2), (s1 - s0, t, zt - zb), ang)

    pos = 0.0
    for (c, w, bot, top) in sorted(openings):
        s0, s1 = c - w / 2, c + w / 2
        seg(pos, s0, 0, h)
        seg(s0, s1, top, h)
        seg(s0, s1, 0, bot)
        if bot > 0.05 and glass is not None:
            cx, cy = ax + dx * c, ay + dy * c
            k.box('Glass', glass, (cx, cy, z0 + (bot + top) / 2), (w, 0.03, top - bot), ang)
            if trim is not None:
                k.box('Trim', trim, (cx, cy, z0 + bot - 0.04), (w + 0.16, t + 0.1, 0.08), ang)
                k.box('Trim', trim, (cx, cy, z0 + top + 0.04), (w + 0.16, t + 0.06, 0.08), ang)
        pos = s1
    seg(pos, L, 0, h)

def gable_roof(k, m_roof, m_wall, x0, x1, y0, y1, ze, rise, over=0.45, th=0.16):
    """Ridge along X. Two sloped slabs with an overhang, and the gable triangles in wall material."""
    ym = (y0 + y1) / 2
    half = (y1 - y0) / 2 + over
    slope = rise / ((y1 - y0) / 2)
    zeo = ze - over * slope
    for sgn in (-1, 1):
        ye = ym + sgn * half
        verts = [(x0 - over, ye, zeo), (x1 + over, ye, zeo), (x1 + over, ym, ze + rise), (x0 - over, ym, ze + rise)]
        top = [Vector(v) for v in verts]
        bot = [v - Vector((0, 0, th)) for v in top]
        k.solid('Roof', m_roof, [tuple(v) for v in top + bot],
                [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])
    for x in (x0, x1):
        k.solid('Walls', m_wall, [(x - 0.09, y0, ze), (x - 0.09, y1, ze), (x - 0.09, ym, ze + rise - 0.05),
                                  (x + 0.09, y0, ze), (x + 0.09, y1, ze), (x + 0.09, ym, ze + rise - 0.05)],
                [(0, 2, 1), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)])

def flat_roof(k, m_roof, m_par, x0, x1, y0, y1, ze, par=0.6):
    k.box('Roof', m_roof, ((x0 + x1) / 2, (y0 + y1) / 2, ze + 0.1), (x1 - x0 + 0.2, y1 - y0 + 0.2, 0.2))
    for (a, b) in [((x0, y0), (x1, y0)), ((x1, y0), (x1, y1)), ((x1, y1), (x0, y1)), ((x0, y1), (x0, y0))]:
        wall(k, 'Walls', m_par, a, b, par, 0.25, z0=ze)

def shell(k, x0, x1, y0, y1, h, t, ext, inner, front=(), back=(), left=(), right=(), glass=None, trim=None):
    """Four exterior walls, ends lapped so the corners close. Openings per side as in wall()."""
    e = t / 2
    wall(k, 'Walls', ext, (x0 - e, y0), (x1 + e, y0), h, t, [(c + e, w, b, tp) for c, w, b, tp in front], glass=glass, trim=trim)
    wall(k, 'Walls', ext, (x1 + e, y1), (x0 - e, y1), h, t, [(c + e, w, b, tp) for c, w, b, tp in back], glass=glass, trim=trim)
    wall(k, 'Walls', ext, (x0, y1 - e), (x0, y0 + e), h, t, [(c - e, w, b, tp) for c, w, b, tp in left], glass=glass, trim=trim)
    wall(k, 'Walls', ext, (x1, y0 + e), (x1, y1 - e), h, t, [(c - e, w, b, tp) for c, w, b, tp in right], glass=glass, trim=trim)

# ---- furniture --------------------------------------------------------------------

def bed(k, mm, c, rz=0.0):
    x, y = c
    R = Matrix.Rotation(rz, 3, 'Z')
    def at(dx, dy, z):
        v = R @ Vector((dx, dy, 0))
        return (x + v.x, y + v.y, z)
    k.box('Furniture', mm['wood_dark'], at(0, 0, 0.25), (1.5, 2.0, 0.3), rz)
    k.box('Soft', mm['white'], at(0, 0.05, 0.5), (1.4, 1.85, 0.2), rz)
    k.box('Soft', mm['fabric_red'], at(0, -0.35, 0.62), (1.42, 1.0, 0.06), rz)
    k.box('Furniture', mm['wood_dark'], at(0, 1.0, 0.6), (1.5, 0.08, 1.0), rz)

def sofa(k, mm, c, rz=0.0):
    x, y = c
    R = Matrix.Rotation(rz, 3, 'Z')
    def at(dx, dy, z):
        v = R @ Vector((dx, dy, 0))
        return (x + v.x, y + v.y, z)
    k.box('Soft', mm['fabric'], at(0, 0, 0.25), (2.1, 0.9, 0.4), rz)
    k.box('Soft', mm['fabric'], at(0, 0.38, 0.65), (2.1, 0.18, 0.5), rz)
    for s in (-1, 1):
        k.box('Soft', mm['fabric'], at(s * 0.98, 0, 0.45), (0.16, 0.9, 0.4), rz)

def counter(k, mm, c, size, rz=0.0, top='black'):
    x, y = c
    k.box('Furniture', mm['white'], (x, y, size[2] / 2), (size[0], size[1], size[2] - 0.04), rz)
    k.box('Furniture', mm[top], (x, y, size[2] - 0.02), (size[0] + 0.04, size[1] + 0.04, 0.04), rz)

def shelf_unit(k, mm, c, w, d, h, rz=0.0, goods=True):
    x, y = c
    R = Matrix.Rotation(rz, 3, 'Z')
    def at(dx, dy, z):
        v = R @ Vector((dx, dy, 0))
        return (x + v.x, y + v.y, z)
    for s in (-1, 1):
        k.box('Furniture', mm['steel'], at(s * (w / 2 - 0.03), 0, h / 2), (0.05, d, h), rz)
    k.box('Furniture', mm['steel'], at(0, d / 2 - 0.02, h / 2), (w, 0.03, h), rz)
    levels = [0.12, 0.55, 1.0, 1.45][: max(2, int(h / 0.45))]
    cols = ['goods_a', 'goods_b', 'goods_c']
    for i, z in enumerate(levels):
        k.box('Furniture', mm['steel'], at(0, 0, z), (w, d, 0.03), rz)
        if goods:
            n = int(w / 0.3)
            for j in range(n):
                gx = -w / 2 + 0.15 + j * (w - 0.3) / max(1, n - 1)
                k.box('Goods', mm[cols[(i + j) % 3]], at(gx, -0.02, z + 0.14), (0.22, d * 0.7, 0.24), rz)

def safe(k, mm, c, rz=0.0, big=False):
    x, y = c
    s = (0.9, 0.8, 1.2) if big else (0.6, 0.6, 0.8)
    k.box('Safe', mm['dark_steel'], (x, y, s[2] / 2), s, rz)
    R = Matrix.Rotation(rz, 3, 'Z')
    f = R @ Vector((0, -s[1] / 2 - 0.02, 0))
    k.cyl('Safe', mm['steel'], (x + f.x, y + f.y, s[2] * 0.6), 0.09, 0.04, axis='Y', seg=16)

def display_case(k, mm, c, w=1.6, rz=0.0):
    x, y = c
    k.box('Furniture', mm['wood_dark'], (x, y, 0.45), (w, 0.6, 0.9), rz)
    k.box('Glass', mm['glass'], (x, y, 1.1), (w - 0.04, 0.56, 0.4), rz)
    R = Matrix.Rotation(rz, 3, 'Z')
    for j in range(3):
        v = R @ Vector((-w / 3 + j * w / 3, 0, 0))
        k.box('Goods', mm['gold'], (x + v.x, y + v.y, 0.95), (0.14, 0.14, 0.05), rz)

# ---- buildings --------------------------------------------------------------------

def house(mm, name, at, siding, roof, mirror=False):
    """Single-storey ranch house, 12 x 9 m: living room, kitchen, bedroom, bathroom."""
    k = Kit(name, at)
    f = -1 if mirror else 1
    H, T = 2.8, 0.2
    X0, X1, Y0, Y1 = -6, 6, 0, 9
    door = (0.95, 0, 2.1)
    win = lambda c, w=1.2: (c, w, 0.9, 2.1)
    # openings measured from the start of each wall run (front runs -x to +x, so mirror flips them)
    fx = lambda x: x - X0
    front = [(fx(-3 * f), *door), win(fx(-5 * f)), (fx(3.5 * f), 1.6, 0.9, 2.1)]
    back = [(X1 - (-4 * f), *door), (X1 - (-1.5 * f), 1.2, 0.9, 2.1), (X1 - (4.5 * f), 0.6, 1.5, 2.1)]
    left = [(Y1 - 2.5, 1.2, 0.9, 2.1), (Y1 - 7.0, 1.2, 0.9, 2.1)]
    right = [(3.0, 1.4, 0.9, 2.1)]
    if mirror:
        left, right = [(Y1 - y, *r) for (y, *r) in [(3.0, 1.4, 0.9, 2.1)]], [(Y0 + y, *r) for (y, *r) in [(2.5, 1.2, 0.9, 2.1), (7.0, 1.2, 0.9, 2.1)]]
    shell(k, X0, X1, Y0, Y1, H, T, siding, mm['wall_in'], front, back, left, right, glass=mm['glass'], trim=mm['trim'])
    k.box('Floor', mm['floor_wood'], (0, 4.5, 0.05), (12, 9, 0.1))
    k.box('Ceiling', mm['ceiling'], (0, 4.5, H - 0.05), (12, 9, 0.1))
    # interior walls
    xi = 1 * f
    wall(k, 'Inner', mm['wall_in'], (xi, Y0 + T / 2), (xi, Y1 - T / 2), H, 0.12, [(2.4, 0.9, 0, 2.05), (7.3, 0.9, 0, 2.05)])
    a, b = (X0 + T / 2, 5) if f == 1 else (X1 - T / 2, 5), (xi, 5)
    wall(k, 'Inner', mm['wall_in'], a, b, H, 0.12, [(abs(-2.5 * f - a[0]), 1.6, 0, 2.2)])
    a, b = (xi, 6), (X1 - T / 2, 6) if f == 1 else (X0 + T / 2, 6)
    wall(k, 'Inner', mm['wall_in'], a, b, H, 0.12, [(2.5, 0.9, 0, 2.05)])
    gable_roof(k, roof, siding, X0, X1, Y0, Y1, H, 2.2)
    k.box('Trim', mm['concrete'], (-3 * f, -0.55, 0.06), (1.8, 1.0, 0.12))
    # furniture
    sofa(k, mm, (-1.0 * f, 3.6), math.pi)
    k.box('Furniture', mm['wood_dark'], (-1.0 * f, 0.6, 0.3), (1.6, 0.45, 0.6))
    k.box('Electronics', mm['black'], (-1.0 * f, 0.6, 0.95), (1.2, 0.08, 0.7))
    k.box('Furniture', mm['wood'], (-1.0 * f, 2.2, 0.22), (1.0, 0.6, 0.44))
    counter(k, mm, (-5.4 * f, 6.6), (0.62, 2.8, 0.92), 0.0)
    k.box('Furniture', mm['white'], (-5.35 * f, 8.45, 0.9), (0.72, 0.68, 1.8))
    k.box('Furniture', mm['wood'], (-2.4 * f, 7.2, 0.38), (1.2, 0.8, 0.76))
    bed(k, mm, (4.4 * f, 3.0), math.pi / 2 * f)
    k.box('Furniture', mm['wood'], (2.0 * f, 5.4, 0.45), (1.1, 0.5, 0.9))
    k.box('Furniture', mm['wood'], (5.5 * f, 0.6, 0.9), (0.8, 0.55, 1.8))
    safe(k, mm, (5.5 * f, 5.35), 0.0)
    k.box('Furniture', mm['white'], (4.6 * f, 8.2, 0.3), (1.6, 0.8, 0.6))
    k.box('Furniture', mm['white'], (2.0 * f, 8.6, 0.42), (0.6, 0.45, 0.84))
    # gameplay markers
    k.marker('door_front', (-3 * f, 0, 0), 0.0)
    k.marker('door_back', (-4 * f, Y1, 0), math.pi)
    k.marker('alarm_panel', (X0 * f + 0.15 * f, 1.5, 1.4), -math.pi / 2 * f)
    k.marker('loot_tv', (-1.0 * f, 0.95, 0.6), math.pi)
    k.marker('loot_kitchen', (-5.0 * f, 6.6, 0.95), math.pi / 2 * f)
    k.marker('loot_dresser', (2.0 * f, 5.15, 0.9), math.pi)
    k.marker('loot_wardrobe', (5.5 * f, 0.95, 0.9), math.pi)
    k.marker('safe', (5.5 * f, 5.0, 0.4), 0.0)
    k.marker('resident_1', (-2.5 * f, 3.0, 0), 0.0)
    k.marker('resident_2', (-2.0 * f, 6.6, 0), 0.0)
    return k.finish()

def corner_store(mm, at):
    """Corner store, 14 x 10 m: glass front, shelves, a counter with the register, a back room with a safe."""
    k = Kit('corner_store', at)
    H, T = 3.6, 0.25
    X0, X1, Y0, Y1 = -7, 7, 0, 10
    front = [(7.0, 1.8, 0, 2.3), (3.0, 4.6, 0.6, 2.9), (11.0, 4.6, 0.6, 2.9)]
    back = [(10.5, 1.0, 0, 2.1)]
    shell(k, X0, X1, Y0, Y1, H, T, mm['brick'], mm['wall_in'], front, back, [], [(3.0, 1.4, 1.2, 2.4)], glass=mm['glass'], trim=mm['trim'])
    k.box('Floor', mm['floor_tile'], (0, 5, 0.05), (14, 10, 0.1))
    k.box('Ceiling', mm['ceiling'], (0, 5, H - 0.05), (14, 10, 0.1))
    wall(k, 'Inner', mm['wall_in'], (X0 + T / 2, 7.2), (X1 - T / 2, 7.2), H, 0.15, [(10.4, 1.0, 0, 2.1)])
    flat_roof(k, mm['roof'], mm['brick'], X0, X1, Y0, Y1, H)
    k.box('Trim', mm['green_awning'], (0, -0.6, 3.1), (14.2, 1.2, 0.12))
    k.box('Sign', mm['white'], (0, -0.18, 3.75), (6.0, 0.15, 0.9))
    for x in (-4.5, -1.5, 1.5):
        shelf_unit(k, mm, (x, 3.9), 3.4, 0.6, 1.6, math.pi / 2)
    shelf_unit(k, mm, (-4.0, 6.7), 5.0, 0.5, 1.8, 0.0)
    counter(k, mm, (4.6, 2.4), (2.8, 0.7, 1.0), 0.0, 'wood_dark')
    k.box('Electronics', mm['black'], (4.2, 2.45, 1.15), (0.4, 0.35, 0.3))
    k.box('Furniture', mm['white'], (6.4, 5.2, 0.95), (0.7, 2.6, 1.9))
    safe(k, mm, (-5.8, 9.2), 0.0, big=True)
    k.box('Furniture', mm['wood'], (-2.5, 9.3, 0.38), (1.4, 0.7, 0.76))
    for x in (1.5, 3.0, 4.5):
        k.box('Goods', mm['wood'], (x, 9.2, 0.4), (1.1, 0.9, 0.8))
    k.marker('door_front', (0, 0, 0), 0.0)
    k.marker('door_back', (-3.5, Y1, 0), math.pi)
    k.marker('alarm_panel', (X1 - 0.2, 1.2, 1.4), math.pi / 2)
    k.marker('register', (4.2, 2.1, 1.0), math.pi)
    k.marker('safe', (-5.8, 8.7, 0.5), 0.0)
    k.marker('loot_shelf_1', (-4.5, 3.6, 1.0), 0.0)
    k.marker('loot_shelf_2', (1.5, 3.6, 1.0), 0.0)
    k.marker('loot_backroom', (3.0, 8.7, 0.8), 0.0)
    k.marker('clerk', (4.6, 3.3, 0), math.pi)
    k.marker('sign', (0, -0.3, 3.75), 0.0)
    return k.finish()

def jeweler(mm, at):
    """Jeweler, 10 x 9 m in dark brick: display windows, a U of glass cases, a back office with a vault safe."""
    k = Kit('jeweler', at)
    H, T = 3.6, 0.25
    X0, X1, Y0, Y1 = -5, 5, 0, 9
    front = [(5.0, 1.4, 0, 2.3), (1.9, 2.6, 0.7, 2.6), (8.1, 2.6, 0.7, 2.6)]
    back = [(2.0, 1.0, 0, 2.1)]
    shell(k, X0, X1, Y0, Y1, H, T, mm['brick_dark'], mm['wall_in'], front, back, glass=mm['glass'], trim=mm['trim'])
    k.box('Floor', mm['floor_tile'], (0, 4.5, 0.05), (10, 9, 0.1))
    k.box('Ceiling', mm['ceiling'], (0, 4.5, H - 0.05), (10, 9, 0.1))
    wall(k, 'Inner', mm['wall_in'], (X0 + T / 2, 6.2), (X1 - T / 2, 6.2), H, 0.15, [(7.5, 1.0, 0, 2.1)])
    flat_roof(k, mm['roof'], mm['brick_dark'], X0, X1, Y0, Y1, H)
    k.solid('Trim', mm['green_awning'], [(-5.2, 0, 3.0), (5.2, 0, 3.0), (5.2, -1.3, 2.5), (-5.2, -1.3, 2.5),
                                          (-5.2, 0, 3.1), (5.2, 0, 3.1), (5.2, -1.3, 2.6), (-5.2, -1.3, 2.6)],
            [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])
    k.box('Sign', mm['black'], (0, -0.18, 3.35), (4.0, 0.12, 0.5))
    display_case(k, mm, (-3.4, 3.2), 2.2, math.pi / 2)
    display_case(k, mm, (3.4, 3.2), 2.2, math.pi / 2)
    display_case(k, mm, (0, 5.0), 3.0, 0.0)
    for x in (-3.4, 3.4):
        display_case(k, mm, (x, 1.0), 1.2, 0.0)
    safe(k, mm, (-4.0, 8.3), 0.0, big=True)
    k.box('Furniture', mm['wood_dark'], (-1.5, 7.6, 0.38), (1.6, 0.8, 0.76))
    k.box('Electronics', mm['black'], (-1.5, 7.8, 0.95), (0.5, 0.05, 0.35))
    k.marker('door_front', (0, 0, 0), 0.0)
    k.marker('door_back', (3.0, Y1, 0), math.pi)
    k.marker('alarm_panel', (X0 + 0.2, 1.0, 1.4), -math.pi / 2)
    k.marker('case_1', (-3.4, 3.2, 1.0), -math.pi / 2)
    k.marker('case_2', (3.4, 3.2, 1.0), math.pi / 2)
    k.marker('case_3', (0, 5.0, 1.0), 0.0)
    k.marker('case_4', (-3.4, 1.0, 1.0), 0.0)
    k.marker('case_5', (3.4, 1.0, 1.0), 0.0)
    k.marker('safe', (-4.0, 7.8, 0.6), 0.0)
    k.marker('clerk', (0, 5.75, 0), math.pi)
    k.marker('sign', (0, -0.3, 3.35), 0.0)
    return k.finish()

def safehouse_garage(mm, at):
    """A rented lock-up garage, 7 x 7 m: roll-up door, side door, the stash locker and a workbench."""
    k = Kit('safehouse_garage', at)
    H, T = 3.2, 0.25
    X0, X1, Y0, Y1 = -3.5, 3.5, 0, 7
    front = [(3.5, 3.0, 0, 2.8)]
    shell(k, X0, X1, Y0, Y1, H, T, mm['block'], mm['wall_in'], front, [], [], [(2.0, 0.95, 0, 2.1)])
    k.box('Floor', mm['concrete'], (0, 3.5, 0.03), (7, 7, 0.06))
    flat_roof(k, mm['roof'], mm['block'], X0, X1, Y0, Y1, H, 0.3)
    k.box('Door', mm['steel'], (0, -0.02, 3.0), (3.2, 0.35, 0.35))
    k.box('Furniture', mm['dark_steel'], (-2.8, 6.4, 0.95), (1.2, 0.55, 1.9))
    k.box('Furniture', mm['wood'], (1.8, 6.5, 0.45), (2.2, 0.8, 0.9))
    k.box('Furniture', mm['wood_dark'], (1.8, 6.85, 1.5), (2.2, 0.05, 1.0))
    shelf_unit(k, mm, (3.0, 3.6), 1.6, 0.5, 1.8, math.pi / 2, goods=True)
    k.marker('door_roll', (0, 0, 0), 0.0)
    k.marker('door_side', (X1, 2.0, 0), math.pi / 2)
    k.marker('stash', (-2.8, 6.0, 1.0), math.pi)
    k.marker('bench', (1.8, 6.0, 0.9), math.pi)
    k.marker('car', (0, 3.0, 0), 0.0)
    k.marker('spawn', (-1.5, 2.0, 0), 0.0)
    return k.finish()

def police_station(mm, at):
    """Police station, 22 x 14 m: glass entrance, a lobby with the duty desk, a blue band round the top."""
    k = Kit('police_station', at)
    H, T = 4.2, 0.3
    X0, X1, Y0, Y1 = -11, 11, 0, 14
    front = [(11.0, 2.4, 0, 2.6), (4.0, 3.0, 1.0, 3.2), (18.0, 3.0, 1.0, 3.2), (7.5, 1.6, 1.0, 3.2), (14.5, 1.6, 1.0, 3.2)]
    back = [(5.0, 1.0, 0, 2.2)]
    shell(k, X0, X1, Y0, Y1, H, T, mm['concrete'], mm['wall_in'], front, back, [(7.0, 2.0, 1.0, 3.2)], [(7.0, 2.0, 1.0, 3.2)], glass=mm['glass'], trim=mm['trim'])
    k.box('Floor', mm['floor_tile'], (0, 7, 0.05), (22, 14, 0.1))
    k.box('Ceiling', mm['ceiling'], (0, 7, H - 0.05), (22, 14, 0.1))
    wall(k, 'Inner', mm['wall_in'], (X0 + T / 2, 6.0), (X1 - T / 2, 6.0), H, 0.15, [(10.85, 1.2, 0, 2.2)])
    flat_roof(k, mm['roof'], mm['concrete'], X0, X1, Y0, Y1, H)
    for (a, b) in [((X0 - 0.17, Y0 - 0.17), (X1 + 0.17, Y0 - 0.17)), ((X1 + 0.17, Y0 - 0.17), (X1 + 0.17, Y1 + 0.17)),
                   ((X1 + 0.17, Y1 + 0.17), (X0 - 0.17, Y1 + 0.17)), ((X0 - 0.17, Y1 + 0.17), (X0 - 0.17, Y0 - 0.17))]:
        wall(k, 'Trim', mm['blue_stripe'], a, b, 0.5, 0.06, z0=3.55)
    k.solid('Trim', mm['concrete'], [(-2.6, 0, 3.0), (2.6, 0, 3.0), (2.6, -2.2, 3.0), (-2.6, -2.2, 3.0),
                                      (-2.6, 0, 3.25), (2.6, 0, 3.25), (2.6, -2.2, 3.25), (-2.6, -2.2, 3.25)],
            [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])
    for x in (-2.4, 2.4):
        k.cyl('Trim', mm['concrete'], (x, -2.0, 1.5), 0.15, 3.0, seg=10)
    counter(k, mm, (0, 4.0), (4.0, 0.8, 1.1), 0.0, 'wood_dark')
    for x in (-7.0, -5.5, 5.5, 7.0):
        k.box('Furniture', mm['fabric'], (x, 1.0, 0.25), (1.2, 0.5, 0.5))
    k.box('Sign', mm['blue_stripe'], (0, -2.25, 3.55), (4.6, 0.12, 0.5))
    k.marker('door_front', (0, 0, 0), 0.0)
    k.marker('duty_desk', (0, 3.4, 1.1), 0.0)
    k.marker('cop_spawn', (0, 5.0, 0), 0.0)
    k.marker('sign', (0, -2.35, 3.55), 0.0)
    for i, x in enumerate((-8.0, -4.5, 4.5, 8.0)):
        k.marker('car_%d' % (i + 1), (x, -9.0, 0), 0.0)
    return k.finish()

# ---- vehicles ---------------------------------------------------------------------

def car(mm, name, at, body_hex, kind='sedan'):
    """A low-poly car facing +Y. Wheels are separate objects so Godot can spin them."""
    k = Kit(name, at)
    body = mat('paint_' + name, body_hex, 0.35, 0.4)
    if kind == 'van':
        L, W, H = 5.0, 2.0, 2.1
        k.box('Body', body, (0, 0, 1.25), (W, L, 1.7))
        k.box('Glass', mm['glass_dark'], (0, L / 2 - 0.02, 1.6), (W - 0.2, 0.06, 0.6))
        for s in (-1, 1):
            k.box('Glass', mm['glass_dark'], (s * (W / 2 + 0.01), L / 2 - 0.7, 1.6), (0.04, 0.9, 0.5))
        wheel_y = 1.7
    else:
        L, W = 4.6, 1.8
        k.box('Body', body, (0, 0, 0.62), (W, L, 0.6))
        verts = [(-W / 2 + 0.06, -1.35, 0.92), (W / 2 - 0.06, -1.35, 0.92), (W / 2 - 0.06, 1.05, 0.92), (-W / 2 + 0.06, 1.05, 0.92),
                 (-W / 2 + 0.18, -0.95, 1.42), (W / 2 - 0.18, -0.95, 1.42), (W / 2 - 0.18, 0.45, 1.42), (-W / 2 + 0.18, 0.45, 1.42)]
        k.solid('Glass', mm['glass_dark'], verts, [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])
        k.box('Body', body, (0, -0.25, 1.44), (W - 0.36, 1.42, 0.05))
        wheel_y = 1.45
    k.box('Trim', mm['black'], (0, L / 2 + 0.03, 0.45), (W, 0.12, 0.22))
    k.box('Trim', mm['black'], (0, -L / 2 - 0.03, 0.45), (W, 0.12, 0.22))
    for s in (-1, 1):
        k.box('Lights', mm['lamp'], (s * (W / 2 - 0.25), L / 2 + 0.01, 0.75), (0.35, 0.04, 0.14))
        k.box('Tail', mm['tail'], (s * (W / 2 - 0.25), -L / 2 - 0.01, 0.75), (0.35, 0.04, 0.14))
    if kind == 'police':
        for s in (-1, 1):
            k.box('Doors', mm['white'], (s * (W / 2 + 0.005), 0.1, 0.65), (0.02, 1.9, 0.5))
        k.box('Siren', mm['siren_red'], (-0.3, -0.25, 1.53), (0.55, 0.25, 0.12))
        k.box('Siren', mm['siren_blue'], (0.3, -0.25, 1.53), (0.55, 0.25, 0.12))
        k.box('Trim', mm['black'], (0, L / 2 + 0.12, 0.6), (W - 0.2, 0.1, 0.4))
    root = k.finish()
    for side, sx in (('L', -1), ('R', 1)):
        for end, sy in (('F', 1), ('B', -1)):
            wn = "%s_Wheel_%s%s" % (name, end, side)
            bm = bmesh.new()
            R = Matrix.Rotation(math.pi / 2, 4, 'Y')
            bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=14, radius1=0.34, radius2=0.34, depth=0.24, matrix=R)
            me = bpy.data.meshes.new(wn)
            bm.to_mesh(me)
            bm.free()
            me.materials.append(mm['rubber'])
            ob = bpy.data.objects.new(wn, me)
            bpy.context.scene.collection.objects.link(ob)
            ob.parent = root
            ob.location = (sx * (W / 2 - 0.1), sy * wheel_y, 0.34)
    return root

# ---- street props -----------------------------------------------------------------

def props(mm, at):
    roots = []
    x0, y0, z0 = at
    k = Kit('prop_street_lamp', (x0, y0, z0))
    k.cyl('Pole', mm['dark_steel'], (0, 0, 3.0), 0.08, 6.0, seg=10)
    k.box('Pole', mm['dark_steel'], (0, -0.6, 5.95), (0.1, 1.3, 0.1))
    k.box('Lamp', mm['lamp'], (0, -1.15, 5.85), (0.35, 0.5, 0.12))
    k.marker('light', (0, -1.15, 5.7), 0.0)
    roots.append(k.finish())
    k = Kit('prop_picket_fence', (x0 + 4, y0, z0))
    for i in range(9):
        k.box('Fence', mm['trim'], (-1.0 + i * 0.25, 0, 0.5), (0.09, 0.03, 1.0))
    for z in (0.3, 0.75):
        k.box('Fence', mm['trim'], (0, 0.03, z), (2.1, 0.03, 0.08))
    roots.append(k.finish())
    k = Kit('prop_mailbox', (x0 + 8, y0, z0))
    k.box('Box', mm['mailbox'], (0, 0, 0.75), (0.5, 0.45, 1.1))
    k.cyl('Box', mm['mailbox'], (0, 0, 1.3), 0.225, 0.5, axis='X', seg=12)
    roots.append(k.finish())
    k = Kit('prop_trash_can', (x0 + 11, y0, z0))
    k.cyl('Can', mm['dark_steel'], (0, 0, 0.45), 0.3, 0.9, seg=14, r2=0.33)
    k.cyl('Can', mm['black'], (0, 0, 0.93), 0.35, 0.06, seg=14)
    roots.append(k.finish())
    k = Kit('prop_dumpster', (x0 + 15, y0, z0))
    k.box('Bin', mm['dumpster'], (0, 0, 0.7), (2.0, 1.2, 1.2))
    k.box('Bin', mm['black'], (0, 0, 1.33), (2.04, 1.24, 0.06))
    roots.append(k.finish())
    k = Kit('prop_hydrant', (x0 + 19, y0, z0))
    k.cyl('Body', mm['hydrant'], (0, 0, 0.35), 0.13, 0.7, seg=12)
    k.ball('Body', mm['hydrant'], (0, 0, 0.72), 0.14, 1)
    k.cyl('Body', mm['hydrant'], (0, 0, 0.45), 0.06, 0.45, axis='X', seg=8)
    roots.append(k.finish())
    k = Kit('prop_tree', (x0 + 24, y0, z0))
    k.cyl('Trunk', mm['bark'], (0, 0, 1.4), 0.18, 2.8, seg=8, r2=0.12)
    k.ball('Leaves', mm['leaf'], (0, 0, 3.6), 1.9, 2, 0.85)
    k.ball('Leaves', mm['leaf'], (0.8, 0.4, 3.0), 1.2, 1)
    k.ball('Leaves', mm['leaf'], (-0.7, -0.5, 3.2), 1.2, 1)
    roots.append(k.finish())
    return roots

# ---- homes: shared helpers ---------------------------------------------------------

def rot_at(c, rz):
    x, y = c[0], c[1]
    R = Matrix.Rotation(rz, 3, 'Z')
    def at(dx, dy, z):
        v = R @ Vector((dx, dy, 0))
        return (x + v.x, y + v.y, z)
    return at

def facade_window(k, role, glass, frame, c, w, h, rz=0.0, sill=True):
    """A window drawn onto a closed wall. c is the centre of the glass on the wall face;
    rz turns it to face a side other than the front (pi = back, -pi/2 = left, pi/2 = right)."""
    at = rot_at(c, rz)
    z = c[2]
    k.box(role, glass, at(0, 0, z), (w, 0.04, h), rz)
    k.box('Frame', frame, at(0, -0.03, z + h / 2 + 0.05), (w + 0.2, 0.08, 0.1), rz)
    k.box('Frame', frame, at(-w / 2 - 0.05, -0.03, z), (0.1, 0.08, h), rz)
    k.box('Frame', frame, at(w / 2 + 0.05, -0.03, z), (0.1, 0.08, h), rz)
    if sill:
        k.box('Frame', frame, at(0, -0.06, z - h / 2 - 0.05), (w + 0.3, 0.14, 0.1), rz)

def xz_prism(k, role, m, pts, y0, y1):
    """A convex outline in the XZ plane, pushed along Y from y0 to y1 (gable ends, barn ends)."""
    bm = k._bm(role, m)
    a = [bm.verts.new((x, y0, z)) for x, z in pts]
    b = [bm.verts.new((x, y1, z)) for x, z in pts]
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[i], a[j], b[j], b[i]))

def slab(k, role, m, quad, th=0.15):
    """A slab under a sloped quad of four (x, y, z) corners, th thick (roofs, ramps)."""
    top = [Vector(v) for v in quad]
    bot = [v - Vector((0, 0, th)) for v in top]
    k.solid(role, m, [tuple(v) for v in top + bot],
            [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])

def beam_yz(k, role, m, x, w, a, b, h):
    """A sloped beam in the YZ plane at x, w wide, from a=(y, z) to b=(y, z), h deep below the line."""
    (ya, za), (yb, zb) = a, b
    x0, x1 = x - w / 2, x + w / 2
    slab(k, role, m, [(x0, ya, za), (x1, ya, za), (x1, yb, zb), (x0, yb, zb)], h)

def box_ry(k, role, m, c, s, ry):
    """A box turned about Y (for braces that lean in a wall's plane)."""
    bm = k._bm(role, m)
    T = Matrix.Translation(Vector(c)) @ Matrix.Rotation(ry, 4, 'Y') @ Matrix.Diagonal((s[0], s[1], s[2], 1))
    bmesh.ops.create_cube(bm, size=1.0, matrix=T)

def railing(k, role, m, a, b, z0, h=1.0, gap=0.6, post=0.035):
    (ax, ay), (bx, by) = a, b
    L = math.hypot(bx - ax, by - ay)
    ang = math.atan2(by - ay, bx - ax)
    for zz in (z0 + h - 0.02, z0 + h * 0.5):
        k.box(role, m, ((ax + bx) / 2, (ay + by) / 2, zz), (L, 0.05, 0.05), ang)
    n = max(1, int(L / gap))
    for i in range(n + 1):
        t = i / n
        k.box(role, m, (ax + (bx - ax) * t, ay + (by - ay) * t, z0 + h / 2), (post, post, h), ang)

def bed2(k, mm, c, rz, cover, role='Cover'):
    at = rot_at(c, rz)
    k.box('Wood', mm['wood_dark'], at(0, 0, 0.2), (1.6, 2.05, 0.3), rz)
    k.box('Linen', mm['linen'], at(0, 0, 0.47), (1.5, 1.95, 0.24), rz)
    k.box(role, cover, at(0, -0.25, 0.61), (1.56, 1.45, 0.05), rz)
    for s in (-1, 1):
        k.box('Linen', mm['linen'], at(s * 0.38, 0.72, 0.66), (0.6, 0.35, 0.14), rz)
    k.box('Wood', mm['wood_dark'], at(0, 1.05, 0.65), (1.6, 0.08, 1.1), rz)

def log_wall(k, m, axis, fixed, lo, hi, z0, rows, r, openings=()):
    """Stacked logs along X (axis 'X', at y=fixed) or Y, skipping the door and window openings."""
    for i in range(rows):
        z = z0 + r + i * 2 * r
        segs = [(lo, hi)]
        for (c, w, bot, top) in openings:
            if z + r * 0.6 > bot and z - r * 0.6 < top:
                cut = []
                for (s0, s1) in segs:
                    if c - w / 2 > s0:
                        cut.append((s0, min(s1, c - w / 2)))
                    if c + w / 2 < s1:
                        cut.append((max(s0, c + w / 2), s1))
                segs = cut
        for (s0, s1) in segs:
            if s1 - s0 < 0.05:
                continue
            mid, L = (s0 + s1) / 2, s1 - s0
            if axis == 'X':
                k.cyl('Logs', m, (mid, fixed, z), r, L, axis='X', seg=8)
            else:
                k.cyl('Logs', m, (fixed, mid, z), r, L, axis='Y', seg=8)

# ---- homes: walls with real openings ---------------------------------------------------

def wall_openings(k, role, m, a, b, h, t, openings, z0=0.0, frame=None, out=1):
    """A straight wall from a to b (x, y), h high and t thick, with real openings that can
    stack in columns (a door with a window above it on the next floor). Each opening is
    (c, w, bot, top, glass): c is the distance from a, bot and top are heights, and glass is
    None for an open doorway or (role, material) for a pane. frame adds trim on the outside,
    which is to the right of a→b when out is 1 and to the left when out is -1."""
    ax, ay = a
    bx, by = b
    L = math.hypot(bx - ax, by - ay)
    dx, dy = (bx - ax) / L, (by - ay) / L
    ang = math.atan2(dy, dx)
    nx, ny = dy * out, -dx * out

    def piece(s0, s1, zb, zt):
        if s1 - s0 < 0.01 or zt - zb < 0.01:
            return
        mid = (s0 + s1) / 2
        k.box(role, m, (ax + dx * mid, ay + dy * mid, z0 + (zb + zt) / 2), (s1 - s0, t, zt - zb), ang)

    cols = {}
    for o in openings:
        cols.setdefault((round(o[0], 3), round(o[1], 3)), []).append(o)
    pos = 0.0
    for (c, w) in sorted(cols):
        s0, s1 = c - w / 2, c + w / 2
        piece(pos, s0, 0, h)
        zc = 0.0
        for (_, _, bot, top, glass) in sorted(cols[(c, w)], key=lambda o: o[2]):
            piece(s0, s1, zc, bot)
            cx, cy = ax + dx * c, ay + dy * c
            if glass is not None:
                k.box(glass[0], glass[1], (cx, cy, z0 + (bot + top) / 2), (w, 0.04, top - bot), ang)
            if frame is not None:
                fx, fy = cx + nx * (t / 2 + 0.03), cy + ny * (t / 2 + 0.03)
                k.box('Frame', frame, (fx, fy, z0 + top + 0.05), (w + 0.2, 0.08, 0.1), ang)
                for s in (-1, 1):
                    k.box('Frame', frame, (fx + dx * s * (w / 2 + 0.05), fy + dy * s * (w / 2 + 0.05), z0 + (bot + top) / 2), (0.1, 0.08, top - bot), ang)
                if glass is not None:
                    k.box('Frame', frame, (cx + nx * (t / 2 + 0.06), cy + ny * (t / 2 + 0.06), z0 + bot - 0.05), (w + 0.3, 0.14, 0.1), ang)
            zc = top
        piece(s0, s1, zc, h)
        pos = s1
    piece(pos, L, 0, h)

def wall_x(k, role, m, y, x0, x1, h, t, ops=(), z0=0.0, frame=None, out=1):
    """A wall along X at y, from x0 to x1. Openings use real x positions. out=1: outside is -y."""
    wall_openings(k, role, m, (x0, y), (x1, y), h, t, [(o[0] - x0,) + tuple(o[1:]) for o in ops], z0, frame, out)

def wall_y(k, role, m, x, y0, y1, h, t, ops=(), z0=0.0, frame=None, out=1):
    """A wall along Y at x, from y0 to y1. Openings use real y positions. out=1: outside is +x."""
    wall_openings(k, role, m, (x, y0), (x, y1), h, t, [(o[0] - y0,) + tuple(o[1:]) for o in ops], z0, frame, out)

def no_glass(ops):
    return [(o[0], o[1], o[2], o[3], None) for o in ops]

def flight_x(k, mm, y0, y1, xa, za, xb, zb, base=None, n=10):
    """A stair flight along X across the lane y0..y1, climbing from (xa, za) to (xb, zb).
    The treads are drawn; underneath is what you walk on: a solid wedge down to base, or a
    slab when base is None so the space below stays open."""
    run, rise = (xb - xa) / n, (zb - za) / n
    for i in range(n):
        k.box('Steps', mm['concrete'], (xa + (i + 0.5) * run, (y0 + y1) / 2, za + (i + 1) * rise - 0.04), (abs(run) + 0.02, y1 - y0, 0.08))
    xs = xa - run
    if base is None:
        slab(k, 'StairCore', mm['concrete'], [(xs, y0, za), (xb, y0, zb), (xb, y1, zb), (xs, y1, za)], 0.22)
    else:
        lo, hi = sorted((xs, xb))
        zlo, zhi = (za, zb) if xs < xb else (zb, za)
        pts = []
        for p in [(lo, base), (hi, base), (hi, zhi), (lo, zlo)]:
            if not pts or (abs(p[0] - pts[-1][0]) > 1e-4 or abs(p[1] - pts[-1][1]) > 1e-4):
                pts.append(p)
        if abs(pts[0][0] - pts[-1][0]) < 1e-4 and abs(pts[0][1] - pts[-1][1]) < 1e-4:
            pts.pop()
        xz_prism(k, 'StairCore', mm['concrete'], pts, y0, y1)

# ---- homes: the motel --------------------------------------------------------------------

def motel_room_furnish(k, mm, cx, z0, num, D, FL):
    """One motel room behind its door: bed, TV, a table by the window, the closet (your stash
    if it's your room) and a bathroom at the back. Markers are tagged with the room number."""
    tag = 'r%d' % num
    ceil = 2.7 if z0 == 0 else 2.88
    Z = lambda z: z0 + z
    k.box('Carpet', mm['carpet'], (cx, 3.15, Z(0.02)), (4.85, 6.3, 0.04))
    k.box('FloorBath', mm['tile_bath'], (cx, 7.15, Z(0.02)), (4.85, 1.7, 0.04))
    wall(k, 'Inner', mm['wallpaper'], (cx - 2.43, 6.3), (cx + 2.43, 6.3), FL, 0.12, [(3.43, 0.8, 0, 2.05)], z0=z0)
    bed2(k, mm, (cx + 1.3, 3.0), -math.pi / 2, mm['cover_maroon'])
    k.box('Wood', mm['wood_dark'], (cx + 2.05, 4.3, Z(0.28)), (0.45, 0.5, 0.55))
    k.cyl('LampGlow', mm['lamp'], (cx + 2.05, 4.3, Z(0.75)), 0.13, 0.32, seg=10)
    k.box('Cover', mm['cover_maroon'], (cx + 2.37, 3.0, Z(1.65)), (0.03, 0.9, 0.6))
    k.box('Wood', mm['wood_dark'], (cx - 2.05, 3.0, Z(0.4)), (0.5, 1.5, 0.8))
    k.box('Dark', mm['black'], (cx - 1.95, 3.0, Z(1.15)), (0.08, 1.0, 0.6))
    k.cyl('WoodLight', mm['wood'], (cx + 0.9, 0.95, Z(0.72)), 0.42, 0.05, seg=14)
    k.cyl('WoodLight', mm['wood'], (cx + 0.9, 0.95, Z(0.36)), 0.05, 0.7, seg=6)
    for x in (cx + 0.25, cx + 1.55):
        k.box('Chair', mm['fabric'], (x, 1.0, Z(0.23)), (0.45, 0.45, 0.46))
    k.box('White', mm['white'], (cx + 0.9, 0.3, Z(0.4)), (0.8, 0.3, 0.45))
    k.box('WoodLight', mm['wood'], (cx - 2.0, 4.6, Z(1.0)), (0.6, 1.1, 2.0))
    k.box('Dark', mm['black'], (cx - 1.69, 4.6, Z(1.0)), (0.02, 0.02, 1.8))
    k.box('Bath', mm['white'], (cx - 1.3, 7.45, Z(0.28)), (2.0, 0.75, 0.55))
    k.box('Bath', mm['white'], (cx + 1.9, 7.75, Z(0.42)), (0.42, 0.22, 0.8))
    k.box('Bath', mm['white'], (cx + 1.9, 7.42, Z(0.22)), (0.38, 0.5, 0.42))
    k.box('Bath', mm['white'], (cx + 0.1, 7.6, Z(0.43)), (0.8, 0.5, 0.85))
    k.box('Steel', mm['steel'], (cx + 0.1, 7.86, Z(1.5)), (0.7, 0.03, 0.8))
    k.box('LampGlow', mm['lamp'], (cx, 3.0, Z(ceil - 0.02)), (0.5, 0.5, 0.03))
    k.marker('stash_' + tag, (cx - 1.65, 4.6, Z(1.0)), -math.pi / 2)
    k.marker('bed_' + tag, (cx + 0.9, 3.0, Z(0.6)), 0.0)
    k.marker('light_' + tag, (cx, 3.0, Z(ceil - 0.3)), 0.0)
    k.marker('spawn_' + tag, (cx - 1.3, 1.3, z0), 0.0)
    k.marker('table_' + tag, (cx + 0.9, 0.95, Z(0.77)), 0.0)
    # the home panel by the door
    k.box('Panel', mm['white'], (cx - 2.15, 0.15, Z(1.45)), (0.24, 0.03, 0.34))
    k.box('PanelScreen', mm['screen_blue'], (cx - 2.15, 0.17, Z(1.48)), (0.18, 0.01, 0.2))
    k.marker('panel_' + tag, (cx - 2.15, 0.35, Z(1.3)), math.pi)
    k.marker('host_' + tag, (cx + 1.95, 1.75, z0), 0.0)

def motel(mm, at):
    """Sunset Motel, in the Outskirts: twelve real rooms on two floors off an outside walkway,
    the office at the west end and a pole sign by the road. Every door has its room behind
    it; only the room you rent opens for you."""
    k = Kit('motel', at)
    st, band = mm['stucco'], mm['stucco_band']
    X0, X1, D, FL, T = -10.5, 19.5, 8.0, 3.0, 0.25
    OX0, OH = -19.0, 3.4
    H = 2 * FL
    front, back = [], []
    for f in range(2):
        z = f * FL
        for i in range(6):
            cx = X0 + 2.5 + 5 * i
            lit = (i * 2 + f * 3) % 5 in (0, 3)
            front.append((cx - 1.3, 0.95, z, z + 2.1, None))
            front.append((cx + 0.9, 1.7, z + 1.0, z + 2.1, ('CurtainLit', mm['curtain_lit']) if lit else ('Curtain', mm['curtain'])))
            back.append((cx + 1.5, 0.6, z + 1.65, z + 2.15, ('BackGlass', mm['glass_dark'])))
    wall_x(k, 'Walls', st, 0.0, X0 - T / 2, X1 + T / 2, H, T, front, frame=mm['trim'], out=1)
    wall_x(k, 'Walls', st, D, X0 - T / 2, X1 + T / 2, H, T, back, frame=mm['trim'], out=-1)
    wall_y(k, 'Walls', st, X0, T / 2, D - T / 2, H, T)
    wall_y(k, 'Walls', st, X1, T / 2, D - T / 2, H, T)
    wall_x(k, 'Lining', mm['wallpaper'], T / 2 + 0.01, X0 + T / 2, X1 - T / 2, H, 0.02, no_glass(front))
    wall_x(k, 'Lining', mm['wallpaper'], D - T / 2 - 0.01, X0 + T / 2, X1 - T / 2, H, 0.02, no_glass(back))
    wall_y(k, 'Lining', mm['wallpaper'], X0 + T / 2 + 0.01, T / 2, D - T / 2, H, 0.02)
    wall_y(k, 'Lining', mm['wallpaper'], X1 - T / 2 - 0.01, T / 2, D - T / 2, H, 0.02)
    k.box('Ceiling', mm['ceiling'], ((X0 + X1) / 2, D / 2, FL - 0.15), (X1 - X0, D, 0.3))
    k.box('Ceiling', mm['ceiling'], ((X0 + X1) / 2, D / 2, H - 0.06), (X1 - X0, D, 0.12))
    k.box('Roof', mm['roof'], ((X0 + X1) / 2, D / 2, H + 0.08), (X1 - X0 + 0.3, D + 0.3, 0.16))
    for (cx, cy, sx, sy) in [((X0 + X1) / 2, -0.05, X1 - X0 + 0.5, 0.25), ((X0 + X1) / 2, D + 0.05, X1 - X0 + 0.5, 0.25),
                             (X0 - 0.05, D / 2, 0.25, D + 0.5), (X1 + 0.05, D / 2, 0.25, D + 0.5)]:
        k.box('Band', band, (cx, cy, H - 0.25), (sx, sy, 0.7))
    for i in range(1, 6):
        x = X0 + 5 * i
        wall(k, 'Inner', mm['wallpaper'], (x, T / 2), (x, D - T / 2), H, 0.15)
    for f in range(2):
        for i in range(6):
            cx = X0 + 2.5 + 5 * i
            num = (f + 1) * 100 + i + 1
            motel_room_furnish(k, mm, cx, f * FL, num, D, FL)
            k.box('Lamp', mm['lamp'], (cx - 0.55, -0.2, f * FL + 2.3), (0.16, 0.12, 0.22))
            k.box('AC', mm['white'], (cx + 0.9, -0.3, f * FL + 0.62), (0.72, 0.36, 0.42))
            k.marker('room%d' % num, (cx - 1.3, 0.0, f * FL), 0.0)
    # walkways: the upstairs one runs on to the stair landing at the east end
    SX0, SX1 = X1 + 0.2, X1 + 1.8
    k.box('Slab', mm['concrete'], ((X0 + SX1) / 2, -1.0, FL - 0.1), (SX1 - X0, 2.0, 0.2))
    k.box('Slab', mm['concrete'], ((OX0 + SX1) / 2, -1.0, 0.04), (SX1 - OX0, 2.0, 0.08))
    for x in [X0 + 0.2 + 5 * i for i in range(6)] + [SX1 - 0.1]:
        k.box('Posts', mm['dark_steel'], (x, -1.88, (FL - 0.2) / 2), (0.16, 0.16, FL - 0.2))
    railing(k, 'Rail', mm['iron'], (X0, -1.95), (SX1, -1.95), FL)
    railing(k, 'Rail', mm['iron'], (X0 + 0.03, -1.95), (X0 + 0.03, -0.05), FL)
    railing(k, 'Rail', mm['iron'], (SX1 - 0.03, -1.95), (SX1 - 0.03, -0.05), FL)
    SL, n = 7.5, 14
    rise, run = FL / n, SL / n
    for i in range(n):
        k.box('Steps', mm['concrete'], ((SX0 + SX1) / 2, SL - (i + 0.5) * run, (i + 1) * rise - 0.04), (SX1 - SX0 - 0.1, run + 0.03, 0.08))
    for x in (SX0 + 0.04, SX1 - 0.04):
        beam_yz(k, 'Steps', mm['concrete'], x, 0.08, (SL + run, 0.15), (0.0, FL + 0.05), 0.3)
    beam_yz(k, 'Ramp', mm['concrete'], (SX0 + SX1) / 2, SX1 - SX0, (SL + run, 0.0), (0.0, FL), 0.1)
    beam_yz(k, 'Rail', mm['iron'], SX1 - 0.03, 0.05, (SL, rise + 0.95), (0.0, FL + 0.95), 0.05)
    for i in range(0, n + 1, 3):
        k.box('Rail', mm['iron'], (SX1 - 0.03, SL - i * run, i * rise + 0.5), (0.035, 0.035, 1.0))
    # the office: walls on three sides, the room block's end wall is its fourth
    wall_x(k, 'Walls', st, 0.0, OX0 - T / 2, X0, OH, T, [(-14.6, 1.1, 0, 2.2, None), (-17.1, 2.8, 0.75, 2.6, ('Glass', mm['glass']))], frame=mm['trim'], out=1)
    wall_x(k, 'Walls', st, D, OX0 - T / 2, X0, OH, T, out=-1)
    wall_y(k, 'Walls', st, OX0, T / 2, D - T / 2, OH, T, [(4.0, 1.6, 0.9, 2.3, ('Glass', mm['glass']))], frame=mm['trim'], out=-1)
    k.box('Floor', mm['floor_tile'], ((OX0 + X0) / 2, D / 2, 0.05), (X0 - OX0, D, 0.1))
    k.box('Ceiling', mm['ceiling'], ((OX0 + X0) / 2, D / 2, OH - 0.05), (X0 - OX0, D, 0.1))
    flat_roof(k, mm['roof'], st, OX0, X0, 0, D, OH, 0.5)
    k.box('Band', band, (-14.6, -1.0, 2.95), (2.6, 2.0, 0.14))
    k.box('Wood', mm['wood_dark'], (-15.2, 3.4, 0.55), (3.4, 0.65, 1.1))
    k.box('WoodLight', mm['wood'], (-15.2, 3.4, 1.12), (3.5, 0.75, 0.05))
    k.box('Dark', mm['black'], (-14.4, 3.55, 1.32), (0.45, 0.05, 0.32))
    k.box('Wood', mm['wood_dark'], (-15.2, D - 0.2, 1.7), (1.4, 0.06, 0.9))
    for r in range(3):
        for c in range(5):
            k.box('Keys', mm['gold'], (-15.7 + c * 0.25, D - 0.25, 1.45 + r * 0.25), (0.05, 0.03, 0.09))
    for x in (-18.3, -17.5):
        k.box('Soft', mm['fabric_red'], (x, 1.0, 0.24), (0.62, 0.62, 0.48))
        k.box('Soft', mm['fabric_red'], (x, 1.28, 0.7), (0.62, 0.1, 0.5))
    k.cyl('Dark', mm['black'], (-11.2, 6.8, 0.25), 0.25, 0.5, seg=10)
    k.ball('Leaf', mm['leaf'], (-11.2, 6.8, 0.95), 0.5, 1)
    k.box('Vend', mm['vend_red'], (-12.05, -0.5, 0.93), (0.9, 0.72, 1.86))
    k.box('AC', mm['white'], (-13.2, -0.45, 0.8), (0.8, 0.65, 1.6))
    k.cyl('SignPole', mm['dark_steel'], (-23.5, -10.5, 3.6), 0.18, 7.2, seg=10)
    k.box('SignBox', mm['sign_cream'], (-23.5, -10.5, 6.3), (5.2, 0.5, 2.0))
    for z in (5.25, 7.33):
        k.box('Band', band, (-23.5, -10.5, z), (5.4, 0.56, 0.12))
    k.cyl('SignSun', mm['neon_orange'], (-23.5, -10.5, 7.35), 1.3, 0.3, axis='Y', seg=18)
    k.box('SignDark', mm['iron'], (-23.5, -10.5, 4.55), (3.0, 0.3, 0.6))
    k.marker('sign', (-23.5, -10.77, 6.25), 0.0)
    k.marker('vacancy', (-23.5, -10.67, 4.55), 0.0)
    k.marker('door_office', (-14.6, 0, 0), 0.0)
    k.marker('desk', (-15.2, 2.85, 1.0), 0.0)
    k.marker('clerk', (-15.2, 4.3, 0), math.pi)
    for i, x in enumerate((-5.0, 10.0)):
        k.marker('light_%d' % (i + 1), (x, -1.2, 2.55), 0.0)
    k.marker('light_3', (2.5, -1.2, 5.55), 0.0)
    return k.finish()

# ---- homes: Elm Court -------------------------------------------------------------------

def apt_furnish(k, mm, x0, x1, y0, y1, z0, tag, FH, cover):
    """One apartment: bedroom with the wardrobe (your stash if it's yours), bathroom, living
    room, kitchen along the hall wall and a workbench. The front (y0) has the windows and the
    hall wall (y1) has the door, 1.3 m in from the right."""
    W, Dp = x1 - x0, y1 - y0
    ceil = FH - 0.25
    P = lambda u, v, z: (x0 + u, y0 + v, z0 + z)
    k.box('FloorWood', mm['floor_wood'], P(W / 2, Dp / 2, 0.02), (W, Dp, 0.04))
    k.box('FloorTile', mm['tile_bath'], P(1.2, (4.6 + Dp) / 2, 0.024), (2.4, Dp - 4.6, 0.045))
    wall(k, 'Inner', mm['wall_in'], (x0 + 3.6, y0), (x0 + 3.6, y0 + 4.66), ceil, 0.12, [(3.8, 0.9, 0, 2.1)], z0=z0)
    wall(k, 'Inner', mm['wall_in'], (x0, y0 + 4.6), (x0 + 3.66, y0 + 4.6), ceil, 0.12, z0=z0)
    wall(k, 'Inner', mm['wall_in'], (x0 + 2.4, y0 + 4.6), (x0 + 2.4, y1), ceil, 0.12, [(1.2, 0.8, 0, 2.05)], z0=z0)
    # bedroom
    bed2(k, mm, P(1.1, 2.1, 0)[:2], math.pi / 2, cover, 'Cover' if cover is mm['cover_blue'] else 'CoverRed')
    k.box('Wood', mm['wood_dark'], P(1.8, 4.25, 1.0), (1.6, 0.6, 2.0))
    k.box('Dark', mm['black'], P(1.8, 3.94, 1.0), (0.02, 0.02, 1.8))
    k.box('Wood', mm['wood_dark'], P(0.3, 3.3, 0.28), (0.45, 0.45, 0.55))
    k.cyl('LampGlow', mm['lamp'], P(0.3, 3.3, 0.75), 0.13, 0.32, seg=10)
    k.box('LampGlow', mm['lamp'], P(1.8, 2.3, ceil - 0.02), (0.45, 0.45, 0.03))
    # bathroom
    k.box('Bath', mm['white'], P(1.2, Dp - 0.42, 0.28), (2.2, 0.7, 0.55))
    k.box('Bath', mm['white'], P(0.3, 5.1, 0.22), (0.38, 0.5, 0.42))
    k.box('Bath', mm['white'], P(0.08, 5.1, 0.42), (0.2, 0.42, 0.8))
    k.box('Bath', mm['white'], P(1.5, 4.92, 0.43), (0.7, 0.45, 0.85))
    # living room and kitchen
    # your place (3B) has the lounge pushed back from the windows, leaving the front of the
    # living room clear for grow tables; the other units keep a dining table there
    grow = tag == '3B'
    lv = 3.2 if grow else 2.4
    k.box('Rug', mm['rug'], P(W - 2.1, lv, 0.045), (2.2, 2.6, 0.01))
    k.box('Wood', mm['wood_dark'], P(W - 0.3, lv - 0.1 if grow else lv, 0.28), (0.45, 1.6, 0.55))
    k.box('Dark', mm['black'], P(W - 0.28, lv - 0.1 if grow else lv, 0.95), (0.06, 1.3, 0.75))
    k.box('Soft', mm['fabric'], P(W - 3.2, lv, 0.21), (0.9, 2.1, 0.42))
    k.box('Soft', mm['fabric'], P(W - 3.57, lv, 0.62), (0.2, 2.1, 0.5))
    for s in (-1, 1):
        k.box('Soft', mm['fabric'], P(W - 3.2, lv + s * 0.98, 0.45), (0.9, 0.16, 0.4))
    k.box('WoodLight', mm['wood'], P(W - 1.9, lv, 0.2), (0.5, 1.0, 0.4))
    k.box('White', mm['white'], P((4.4 + W - 2.0) / 2, Dp - 0.31, 0.45), (W - 6.4, 0.62, 0.9))
    k.box('Dark', mm['black'], P((4.4 + W - 2.0) / 2, Dp - 0.33, 0.92), (W - 6.36, 0.66, 0.04))
    k.box('White', mm['white'], P((4.4 + W - 2.0) / 2, Dp - 0.18, 1.85), (W - 6.4, 0.35, 0.7))
    k.box('Steel', mm['steel'], P(4.05, Dp - 0.38, 0.93), (0.7, 0.75, 1.86))
    if not grow:
        k.box('WoodLight', mm['wood'], P(5.6, 4.3, 0.75), (1.0, 0.8, 0.05))
        for (du, dv) in ((-0.42, -0.32), (0.42, -0.32), (-0.42, 0.32), (0.42, 0.32)):
            k.box('WoodLight', mm['wood'], P(5.6 + du, 4.3 + dv, 0.37), (0.05, 0.05, 0.74))
        for dv in (-0.65, 0.65):
            k.box('Chair', mm['fabric'], P(5.6, 4.3 + dv, 0.23), (0.45, 0.45, 0.46))
    # the home panel by the door: alarm keypad and touchscreen
    k.box('Panel', mm['white'], P(W - 0.45, Dp - 0.02, 1.45), (0.26, 0.03, 0.36))
    k.box('PanelScreen', mm['screen_blue'], P(W - 0.45, Dp - 0.04, 1.48), (0.2, 0.01, 0.22))
    k.marker('panel_' + tag, P(W - 0.45, Dp - 0.2, 1.3), 0.0)
    k.box('WoodLight', mm['wood'], P(W - 0.35, 4.6, 0.45), (0.7, 1.4, 0.9))
    k.box('LampGlow', mm['lamp'], P(W - 2.5, 3.0, ceil - 0.02), (0.5, 0.5, 0.03))
    k.marker('stash_' + tag, P(1.8, 3.6, 1.0), math.pi)
    k.marker('bed_' + tag, P(1.1, 2.1, 0.6), 0.0)
    k.marker('bench_' + tag, P(W - 0.9, 4.6, 0.9), -math.pi / 2)
    k.marker('light_' + tag, P(W - 2.5, 3.0, ceil - 0.3), 0.0)
    k.marker('lightb_' + tag, P(1.8, 2.3, ceil - 0.3), 0.0)
    k.marker('spawn_' + tag, P(W - 1.3, Dp - 1.3, 0), math.pi)
    # where home add-ons go if you buy them: two crypto racks against the bedroom's inner
    # wall, facing the bed, and two grow tables under the living room windows
    k.marker('rack1_' + tag, P(3.28, 0.95, 0), -math.pi / 2)
    k.marker('rack2_' + tag, P(3.28, 2.35, 0), -math.pi / 2)
    k.marker('table1_' + tag, P(4.95, 0.72, 0), math.pi)
    k.marker('table2_' + tag, P(7.55, 0.72, 0), math.pi)

def elm_court(mm, at):
    """Elm Court, on the Outskirts: a three-storey brick walk-up you can walk all the way
    through. The lobby with the leasing desk, a stairwell to every floor, hallways, laundry
    and storage, and eight apartments. Only yours (3B) opens for you."""
    k = Kit('elm_court', at)
    X0, X1, D, FH, NF, T = -14.0, 14.0, 12.0, 3.2, 3, 0.3
    H = FH * NF
    HALL0, HALL1 = 7.3, 9.0          # upper-floor hallway between the apartments and the back rooms
    SW = 4.5                         # lobby and stairwell half-width
    # outside walls with every window cut through
    front, back, west, east = [], [], [], []
    for f in range(NF):
        z = f * FH
        cols = [-12.0, -9.0, -6.0, 6.0, 9.0, 12.0] if f == 0 else [-12.0, -9.0, -6.0, -3.0, 0.0, 3.0, 6.0, 9.0, 12.0]
        for j, x in enumerate(cols):
            lit = ((f * 5 + j * 3) % 7) in (0, 2, 5)
            front.append((x, 1.3, z + 0.85, z + 2.35, ('GlassLit', mm['blinds_lit']) if lit else ('GlassDark', mm['glass_dark'])))
        for j, x in enumerate([-12.0, -9.0, -6.0, -3.0, 0.0, 3.0, 6.0, 9.0, 12.0]):
            lit = ((f * 3 + j * 5) % 7) in (1, 4)
            back.append((x, 1.3, z + 0.85, z + 2.35, ('GlassLit', mm['blinds_lit']) if lit else ('GlassDark', mm['glass_dark'])))
        for j, y in enumerate((2.5, 6.0, 9.5)):
            lit = (f + j) % 3 == 0
            west.append((y, 1.3, z + 0.85, z + 2.35, ('GlassLit', mm['blinds_lit']) if lit else ('GlassDark', mm['glass_dark'])))
            east.append((y, 1.3, z + 0.85, z + 2.35, ('GlassDark', mm['glass_dark'])))
    front += [(0.0, 1.3, 0, 2.5, None), (-3.0, 1.3, 0.9, 2.4, ('Glass', mm['glass'])), (3.0, 1.3, 0.9, 2.4, ('Glass', mm['glass']))]
    wall_x(k, 'Walls', mm['brick'], 0.0, X0 - T / 2, X1 + T / 2, H, T, front, frame=mm['stone'], out=1)
    wall_x(k, 'Walls', mm['brick'], D, X0 - T / 2, X1 + T / 2, H, T, back, frame=mm['stone'], out=-1)
    wall_y(k, 'Walls', mm['brick'], X0, T / 2, D - T / 2, H, T, west, frame=mm['stone'], out=-1)
    wall_y(k, 'Walls', mm['brick'], X1, T / 2, D - T / 2, H, T, east, frame=mm['stone'], out=1)
    li = T / 2 + 0.01
    wall_x(k, 'Lining', mm['wall_in'], li, X0 + T / 2, X1 - T / 2, H, 0.02, no_glass(front))
    wall_x(k, 'Lining', mm['wall_in'], D - li, X0 + T / 2, X1 - T / 2, H, 0.02, no_glass(back))
    wall_y(k, 'Lining', mm['wall_in'], X0 + li, T / 2, D - T / 2, H, 0.02, no_glass(west))
    wall_y(k, 'Lining', mm['wall_in'], X1 - li, T / 2, D - T / 2, H, 0.02, no_glass(east))
    flat_roof(k, mm['roof'], mm['brick'], X0, X1, 0, D, H, 0.9)
    k.box('Ceiling', mm['ceiling'], (0, D / 2, H - 0.06), (X1 - X0, D, 0.12))
    # floor slabs, with the stairwell left open
    for f in (1, 2):
        z = f * FH - 0.125
        k.box('Ceiling', mm['ceiling'], (0, HALL1 / 2, z), (X1 - X0, HALL1, 0.25))
        for (a, b) in ((X0, -SW), (SW, X1)):
            k.box('Ceiling', mm['ceiling'], ((a + b) / 2, (HALL1 + D) / 2, z), (b - a, D - HALL1, 0.25))
    # ground floor: the lobby, two apartments either side, the stair door
    wall_y(k, 'Inner', mm['wall_in'], -SW, T / 2, HALL1, FH, 0.2, [(8.2, 1.0, 0, 2.1, None)])
    wall_y(k, 'Inner', mm['wall_in'], SW, T / 2, HALL1, FH, 0.2, [(8.2, 1.0, 0, 2.1, None)])
    wall_x(k, 'Inner', mm['wall_in'], HALL1, -SW, SW, FH, 0.2, [(2.6, 1.0, 0, 2.1, None)])
    k.box('Floor', mm['floor_tile'], (0, HALL1 / 2, 0.05), (2 * SW, HALL1, 0.1))
    for (a, b) in ((X0 + T / 2, -SW - 0.1), (SW + 0.1, X1 - T / 2)):
        wall_x(k, 'Inner', mm['wall_in'], HALL0, a, b, FH, 0.12, [(b - 1.3, 0.95, 0, 2.1, None)])
        apt_furnish(k, mm, a, b, T / 2, HALL0 - 0.06, 0.0, '1A' if a < 0 else '1B', FH, mm['cover_blue'])
        k.box('FloorWood', mm['floor_wood'], ((a + b) / 2, (HALL0 + D - T / 2) / 2, 0.02), (b - a, D - T / 2 - HALL0, 0.04))
        bx = a + 1.1 if a < 0 else b - 1.1
        bed2(k, mm, (bx, 10.3), math.pi / 2 if a < 0 else -math.pi / 2, mm['cover_maroon'], 'CoverRed')
        k.box('Wood', mm['wood_dark'], ((a + b) / 2 + (1.5 if a < 0 else -1.5), D - T / 2 - 0.35, 0.38), (1.4, 0.6, 0.76))
    # upper floors: hallway, three apartments along the front, storage and laundry at the back
    units = (('A', X0 + T / 2, -SW - 0.075), ('B', -SW + 0.075, SW - 0.075), ('C', SW + 0.075, X1 - T / 2))
    for f in (1, 2):
        z0 = f * FH
        doors = [(x1 - 1.3, 0.95, 0, 2.1, None) for (_, _, x1) in units]
        wall_x(k, 'Inner', mm['wall_in'], HALL0, X0 + T / 2, X1 - T / 2, FH, 0.15, doors, z0=z0)
        wall_x(k, 'Inner', mm['wall_in'], HALL1, X0 + T / 2, -SW, FH, 0.15, [(-9.0, 0.95, 0, 2.1, None)], z0=z0)
        wall_x(k, 'Inner', mm['wall_in'], HALL1, SW, X1 - T / 2, FH, 0.15, [(9.0, 0.95, 0, 2.1, None)], z0=z0)
        wall_x(k, 'Inner', mm['wall_in'], HALL1, -SW, SW, FH, 0.15, [(2.4, 3.6, 0, 2.3, None)], z0=z0)
        for x in (-SW, SW):
            wall_y(k, 'Inner', mm['wall_in'], x, T / 2, HALL0, FH, 0.15, z0=z0)
        k.box('HallFloor', mm['rug'], (0, (HALL0 + HALL1) / 2, z0 + 0.02), (X1 - X0 - T, HALL1 - HALL0, 0.04))
        for (name, x0, x1) in units:
            tag = '%d%s' % (f + 1, name)
            apt_furnish(k, mm, x0, x1, T / 2, HALL0 - 0.075, z0, tag, FH, mm['cover_blue'] if tag == '3B' else mm['cover_maroon'])
            k.marker('unit_' + tag, (x1 - 1.3, HALL0, z0), math.pi)
        # storage (west) and laundry (east)
        k.box('FloorConcrete', mm['concrete'], ((X0 - SW) / 2, (HALL1 + D) / 2, z0 + 0.02), (-SW - X0 - T, D - HALL1 - T / 2, 0.04))
        k.box('LaundryFloor', mm['floor_tile'], ((X1 + SW) / 2, (HALL1 + D) / 2, z0 + 0.02), (X1 - SW - T, D - HALL1 - T / 2, 0.04))
        for x in (-12.5, -6.4):
            shelf_unit(k, mm, (x, D - 0.6), 1.8, 0.5, 1.8, 0.0)
        for i in range(4):
            k.box('White', mm['white'], (6.0 + i * 0.75, D - 0.55, z0 + 0.45), (0.68, 0.65, 0.9))
            k.cyl('Dark', mm['black'], (6.0 + i * 0.75, D - 0.88, z0 + 0.5), 0.22, 0.03, axis='Y', seg=14)
        k.box('WoodLight', mm['wood'], (11.5, D - 0.7, z0 + 0.45), (1.8, 0.8, 0.9))
        k.marker('storage_%d' % (f + 1), (-9.0, HALL1, z0), 0.0)
        if f == 1:
            # Dale works out of the 2nd-floor storage room: a folding table, boxes, a bare bulb
            k.box('White', mm['white'], (-9.4, 10.75, z0 + 0.74), (1.4, 0.6, 0.03))
            for dx in (-0.62, 0.62):
                for dy in (-0.25, 0.25):
                    k.box('Steel', mm['steel'], (-9.4 + dx, 10.75 + dy, z0 + 0.37), (0.03, 0.03, 0.72))
            for (bx, by, bz, sx, sy, sz) in ((-10.6, 11.35, 0.25, 0.7, 0.6, 0.5), (-10.6, 11.35, 0.7, 0.55, 0.5, 0.4),
                                             (-8.1, 11.4, 0.22, 0.6, 0.5, 0.44), (-9.75, 10.8, 0.86, 0.4, 0.3, 0.22)):
                k.box('Cardboard', mm['cardboard'], (bx, by, z0 + bz), (sx, sy, sz))
            k.box('Electronics', mm['black'], (-9.0, 10.7, z0 + 0.8), (0.5, 0.32, 0.06))
            k.cyl('Steel', mm['black'], (-9.4, 10.6, z0 + FH - 0.25), 0.01, 0.5, seg=6)
            k.ball('LampGlow', mm['lamp'], (-9.4, 10.6, z0 + FH - 0.55), 0.07)
            k.marker('dale_table', (-9.4, 10.42, z0 + 0.76), 0.0)
            k.marker('dale', (-9.4, 11.4, z0), math.pi)
            k.marker('storagelight_2', (-9.4, 10.6, z0 + FH - 0.7), 0.0)
        k.marker('laundry_%d' % (f + 1), (9.0, HALL1, z0), 0.0)
        k.marker('laundrylight_%d' % (f + 1), (9.5, 10.5, z0 + FH - 0.6), 0.0)
        k.box('LampGlow', mm['lamp'], (9.5, 10.5, z0 + FH - 0.27), (0.4, 0.4, 0.03))
        k.marker('hall_%d' % (f + 1), (0, (HALL0 + HALL1) / 2, z0 + FH - 0.6), 0.0)
        k.marker('hallw_%d' % (f + 1), (-9.5, (HALL0 + HALL1) / 2, z0 + FH - 0.6), 0.0)
        k.marker('halle_%d' % (f + 1), (9.5, (HALL0 + HALL1) / 2, z0 + FH - 0.6), 0.0)
        for x in (-9.5, 0.0, 9.5):
            k.box('LampGlow', mm['lamp'], (x, (HALL0 + HALL1) / 2, z0 + FH - 0.27), (0.4, 0.4, 0.03))
    for i, (x, y) in enumerate(((-SW, 8.2), (SW, 8.2))):
        k.marker('unit_1' + 'AB'[i], (x, y, 0), math.pi / 2 if x < 0 else -math.pi / 2)
    # the stairwell: switchback flights, half a floor each, between the lobby and the hallways
    for x in (-SW, SW):
        wall_y(k, 'Inner', mm['wall_in'], x, HALL1, D - T / 2, H, 0.2)
    k.box('FloorConcrete', mm['concrete'], (0, (HALL1 + D) / 2, 0.02), (2 * SW, D - HALL1 - T / 2, 0.04))
    LA, LB, XE, XW = (10.525, 11.85), (9.1, 10.425), 0.4, -3.0
    for f in range(NF - 1):
        zb = f * FH
        solid = 0.0 if f == 0 else None
        flight_x(k, mm, LA[0], LA[1], XE, zb, XW, zb + FH / 2, solid)
        flight_x(k, mm, LB[0], LB[1], XW, zb + FH / 2, XE, zb + FH, solid)
        lz = zb + FH / 2
        if f == 0:
            k.box('StairCore', mm['concrete'], ((-SW + 0.1 + XW) / 2, (LB[0] + LA[1]) / 2, lz / 2), (XW + SW - 0.1, LA[1] - LB[0], lz))
        else:
            k.box('StairCore', mm['concrete'], ((-SW + 0.1 + XW) / 2, (LB[0] + LA[1]) / 2, lz - 0.11), (XW + SW - 0.1, LA[1] - LB[0], 0.22))
        k.box('StairCore', mm['concrete'], ((XE + SW - 0.1) / 2, (LB[0] + LA[1]) / 2, zb + FH - 0.11), (SW - 0.1 - XE, LA[1] - LB[0], 0.22))
    k.box('StairCore', mm['concrete'], ((XW + XE) / 2, (LB[1] + LA[0]) / 2, (H - FH + 1.0) / 2), (XE - XW, LA[0] - LB[1], H - FH + 1.0))
    railing(k, 'Rail', mm['iron'], (XE, LA[0]), (XE, LA[1]), H - FH, 1.0, 0.3, 0.04)
    for i in range(NF):
        k.marker('stairlight_%d' % (i + 1), (2.4, 10.5, i * FH + FH - 0.6), 0.0)
        k.box('LampGlow', mm['lamp'], (2.4, 10.5, i * FH + FH - 0.27), (0.4, 0.4, 0.03))
    # bands, cornice, base, canopy and lamps
    for z in (FH, 2 * FH):
        k.box('Band', mm['stone'], (0, -T / 2 - 0.05, z), (X1 - X0 + 0.42, 0.12, 0.18))
        k.box('Band', mm['stone'], (0, D + T / 2 + 0.05, z), (X1 - X0 + 0.42, 0.12, 0.18))
        for x in (X0 - T / 2 - 0.05, X1 + T / 2 + 0.05):
            k.box('Band', mm['stone'], (x, D / 2, z), (0.12, D + 0.42, 0.18))
    k.box('Band', mm['stone'], (0, -T / 2 - 0.12, H + 0.85), (X1 - X0 + 0.7, 0.3, 0.22))
    for (a, b) in ((X0 - T / 2, -0.75), (0.75, X1 + T / 2)):
        k.box('Band', mm['stone'], ((a + b) / 2, -T / 2 - 0.03, 0.25), (b - a, 0.06, 0.5))
    k.box('Canopy', mm['iron'], (0, -1.15, 2.85), (3.2, 2.0, 0.18))
    for s in (-1, 1):
        k.box('Canopy', mm['iron'], (s * 1.45, -2.0, 1.38), (0.08, 0.08, 2.76))
        k.box('LampGlow', mm['lamp'], (s * 1.05, -0.22, 2.2), (0.15, 0.12, 0.3))
    # lobby: mailboxes, the leasing desk, a dead elevator, a bench and a plant
    k.box('Steel', mm['steel'], (-SW + 0.17, 3.5, 1.35), (0.06, 2.2, 1.3))
    for r in range(5):
        for c in range(8):
            k.box('Gold', mm['gold'], (-SW + 0.21, 2.53 + c * 0.276, 0.82 + r * 0.25), (0.02, 0.22, 0.2))
    k.box('Wood', mm['wood_dark'], (3.0, 4.5, 0.55), (0.7, 2.6, 1.1))
    k.box('WoodLight', mm['wood'], (3.0, 4.5, 1.12), (0.82, 2.7, 0.05))
    k.box('Dark', mm['black'], (3.3, 4.5, 1.33), (0.05, 0.5, 0.32))
    k.box('Soft', mm['fabric'], (3.9, 4.5, 0.25), (0.5, 0.5, 0.5))
    k.box('Steel', mm['steel'], (-1.5, HALL1 - 0.13, 1.05), (1.2, 0.05, 2.1))
    k.box('Dark', mm['black'], (-1.5, HALL1 - 0.16, 1.05), (0.02, 0.02, 2.1))
    k.box('Wood', mm['wood_dark'], (-2.9, 0.65, 0.23), (1.6, 0.45, 0.45))
    k.cyl('Dark', mm['black'], (3.7, 1.0, 0.25), 0.25, 0.5, seg=10)
    k.ball('Leaf', mm['leaf'], (3.7, 1.0, 0.95), 0.5, 1)
    k.box('Rug', mm['rug'], (0, 3.0, 0.105), (2.0, 3.2, 0.01))
    k.box('LampGlow', mm['lamp'], (0, 4.5, FH - 0.27), (0.6, 0.6, 0.03))
    # fire escape down the east side
    fx = X1 + T / 2
    for z in (FH, 2 * FH):
        k.box('Escape', mm['iron'], (fx + 0.6, 6.0, z), (1.2, 4.0, 0.06))
        railing(k, 'Escape', mm['iron'], (fx + 1.18, 4.0), (fx + 1.18, 8.0), z, 0.95, 0.5, 0.03)
        for y in (4.02, 7.98):
            railing(k, 'Escape', mm['iron'], (fx, y), (fx + 1.18, y), z, 0.95, 0.5, 0.03)
    beam_yz(k, 'Escape', mm['iron'], fx + 0.6, 0.9, (4.6, FH + 0.05), (7.4, 2 * FH + 0.05), 0.08)
    for x in (fx + 0.35, fx + 0.85):
        k.box('Escape', mm['iron'], (x, 7.7, FH - 0.9), (0.04, 0.04, 1.8))
    k.box('Walls', mm['brick'], (-2.0, 7.5, H + 1.2), (2.6, 3.0, 2.0))
    for (x, y) in ((-9.0, 4.0), (6.0, 3.5), (9.5, 8.0)):
        k.box('Steel', mm['steel'], (x, y, H + 0.6), (1.2, 0.9, 0.8))
    k.marker('door_front', (0, 0, 0), 0.0)
    k.marker('door_stairs', (2.6, HALL1, 0), 0.0)
    k.marker('sign', (0, -2.17, 2.86), 0.0)
    k.marker('leasing', (2.45, 4.5, 1.0), 0.0)
    k.marker('clerk', (3.85, 4.5, 0), math.pi / 2)
    k.marker('stairs_sign', (2.6, HALL1 - 0.17, 2.4), 0.0)
    k.marker('elevator_sign', (-1.5, HALL1 - 0.18, 1.45), 0.0)
    k.marker('light', (0, 4.5, 2.6), 0.0)
    return k.finish()


def harbor_lofts(mm, at):
    """Harbor Lofts, for Downtown: a brick warehouse turned into lofts, with a water tower."""
    k = Kit('harbor_lofts', at)
    X0, X1, D, FH, NF = -15.0, 15.0, 16.0, 4.0, 4
    H = FH * NF
    k.box('Walls', mm['brick_loft'], (0, D / 2, H / 2), (X1 - X0, D, H))
    k.box('Walls', mm['brick_loft'], (0, -0.1, H + 0.6), (X1 - X0, 0.4, 1.2))
    k.box('Roof', mm['roof'], (0, D / 2, H + 0.1), (X1 - X0 + 0.2, D + 0.2, 0.2))
    k.box('Band', mm['stone'], (0, -0.3, H + 1.25), (X1 - X0 + 0.6, 0.5, 0.18))
    bays = 7
    bw = (X1 - X0) / bays
    for i in range(bays + 1):
        k.box('Walls', mm['brick_loft'], (X0 + i * bw, -0.12, H / 2), (0.6, 0.25, H))
    for f in range(NF):
        for i in range(bays):
            x = X0 + (i + 0.5) * bw
            if f == 0:
                if i == 3:
                    k.box('Iron', mm['iron'], (x, -0.04, 1.4), (2.2, 0.05, 2.8))
                    k.box('GlassLit', mm['blinds_lit'], (x, -0.07, 1.3), (1.6, 0.03, 2.3))
                    k.box('Iron', mm['iron'], (x, -1.0, 3.1), (3.2, 2.0, 0.12))
                    continue
                if i == 6:
                    k.box('Steel', mm['steel'], (x, -0.04, 2.6), (3.2, 0.06, 3.2))
                    k.box('Slab', mm['concrete'], (x, -1.0, 0.55), (bw - 0.3, 2.0, 1.1))
                    continue
            w, h = 2.6, (2.2 if f == 0 else 2.6)
            z = f * FH + (1.7 if f == 0 else 2.0)
            lit = f > 0 and (f * 3 + i * 2) % 5 in (0, 3)
            k.box('GlassLit' if lit else 'GlassDark', mm['blinds_lit'] if lit else mm['glass_dark'], (x, -0.03, z), (w, 0.04, h))
            for s in (-1, 1):
                k.box('Iron', mm['iron'], (x + s * w / 6, -0.06, z), (0.06, 0.05, h))
                k.box('Iron', mm['iron'], (x, -0.06, z + s * h / 6), (w, 0.05, 0.06))
            k.box('Band', mm['stone'], (x, -0.1, z - h / 2 - 0.08), (w + 0.3, 0.2, 0.14))
            k.box('Band', mm['stone'], (x, -0.08, z + h / 2 + 0.15), (w + 0.2, 0.16, 0.3))
    for f in range(1, NF):
        for y in (3.0, 8.0, 13.0):
            for (x, rz) in ((X0 - 0.02, -math.pi / 2), (X1 + 0.02, math.pi / 2)):
                k.box('GlassDark', mm['glass_dark'], (x, y, f * FH + 2.0), (0.04, 2.0, 2.4))
    # water tower on the roof
    for (dx, dy) in ((-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)):
        k.cyl('Iron', mm['iron'], (8.0 + dx, 10.0 + dy, H + 1.7), 0.08, 3.0, seg=6)
    k.cyl('Tank', mm['tank_wood'], (8.0, 10.0, H + 4.5), 1.6, 2.6, seg=16)
    for z in (H + 3.6, H + 4.5, H + 5.4):
        k.cyl('Iron', mm['iron'], (8.0, 10.0, z), 1.63, 0.08, seg=16)
    k.cyl('Iron', mm['iron'], (8.0, 10.0, H + 6.3), 1.75, 1.0, seg=16, r2=0.1)
    k.marker('door_front', (X0 + 3.5 * bw, 0, 0), 0.0)
    k.marker('sign', (0, -0.32, H + 0.6), 0.0)
    return k.finish()

def for_sale_sign(mm, at):
    """A realtor's yard sign. The city houses are limited; these are the ones on the market."""
    k = Kit('prop_for_sale', at)
    k.box('Post', mm['trim'], (0, 0, 0.75), (0.09, 0.09, 1.5))
    k.box('Post', mm['trim'], (0.45, 0, 1.42), (0.95, 0.07, 0.07))
    for s in (-1, 1):
        k.box('Post', mm['trim'], (0.55 + s * 0.33, 0, 1.31), (0.015, 0.015, 0.16))
    k.box('Board', mm['sign_red'], (0.55, 0, 0.98), (0.8, 0.04, 0.55))
    k.box('Rider', mm['white'], (0.55, 0, 0.62), (0.8, 0.03, 0.18))
    k.marker('text', (0.55, -0.025, 0.98), 0.0)
    k.marker('rider', (0.55, -0.02, 0.62), 0.0)
    return k.finish()

# ---- homes: Pine County ------------------------------------------------------------

def land_office(mm, at):
    """Pine County Land Office: a clapboard office with a porch. Plots are bought here, from the county."""
    k = Kit('land_office', at)
    X0, X1, D, H = -6.0, 6.0, 9.0, 3.2
    shell(k, X0, X1, 0, D, H, 0.2, mm['office_green'], mm['wall_in'],
          [(6.0, 1.0, 0, 2.15), (2.4, 1.3, 0.9, 2.2), (9.6, 1.3, 0.9, 2.2)], [(6.0, 1.2, 0.9, 2.2)],
          [(4.5, 1.2, 0.9, 2.2)], [(4.5, 1.2, 0.9, 2.2)], glass=mm['glass'], trim=mm['trim'])
    k.box('Floor', mm['floor_wood'], (0, D / 2, 0.05), (12, D, 0.1))
    k.box('Ceiling', mm['ceiling'], (0, D / 2, H - 0.05), (12, D, 0.1))
    gable_roof(k, mm['metal_roof'], mm['office_green'], X0, X1, 0, D, H, 2.0)
    for (x, y) in ((X0 - 0.06, -0.06), (X1 + 0.06, -0.06), (X0 - 0.06, D + 0.06), (X1 + 0.06, D + 0.06)):
        k.box('Corner', mm['trim'], (x, y, H / 2), (0.16, 0.16, H))
    k.box('Deck', mm['wood'], (0, -1.25, 0.04), (12.4, 2.5, 0.08))
    for x in (-5.9, -2.0, 2.0, 5.9):
        k.box('Corner', mm['trim'], (x, -2.35, 1.35), (0.15, 0.15, 2.7))
    slab(k, 'Roof', mm['metal_roof'], [(-6.3, -0.1, 3.05), (6.3, -0.1, 3.05), (6.3, -2.7, 2.7), (-6.3, -2.7, 2.7)], 0.1)
    k.box('Corner', mm['trim'], (0, -2.38, 2.55), (12.2, 0.12, 0.2))
    k.box('SignBoard', mm['wood_dark'], (0, -2.72, 3.0), (5.0, 0.08, 0.6))
    # inside: the counter, the plat map, filing cabinets
    k.box('Wood', mm['wood_dark'], (-1.0, 4.6, 0.55), (7.0, 0.6, 1.1))
    k.box('WoodLight', mm['wood'], (-1.0, 4.6, 1.12), (7.1, 0.7, 0.05))
    k.box('Wood', mm['wood_dark'], (2.0, 7.0, 0.38), (1.6, 0.8, 0.76))
    k.box('Soft', mm['fabric'], (2.0, 7.7, 0.25), (0.5, 0.5, 0.5))
    for x in (-4.6, -4.0, -3.4):
        k.box('Steel', mm['steel'], (x, 8.5, 0.65), (0.55, 0.6, 1.3))
    k.box('WoodLight', mm['wood'], (-5.87, 2.4, 1.6), (0.05, 3.0, 1.6))
    for r in range(3):
        for c in range(4):
            k.box('MapGreen' if (r + c) % 2 == 0 else 'MapTan', mm['map_green'] if (r + c) % 2 == 0 else mm['map_tan'],
                  (-5.84, 1.35 + c * 0.7, 1.15 + r * 0.45), (0.02, 0.6, 0.38))
    k.cyl('Pole', mm['steel'], (7.5, -3.5, 4.0), 0.06, 8.0, seg=8)
    k.box('Flag', mm['flag_green'], (8.35, -3.5, 7.4), (1.6, 0.03, 1.0))
    k.marker('door_front', (0, 0, 0), 0.0)
    k.marker('desk', (-1.0, 4.0, 1.0), 0.0)
    k.marker('clerk', (-1.0, 5.4, 0), math.pi)
    k.marker('map', (-5.82, 2.4, 2.55), math.pi / 2)
    k.marker('sign', (0, -2.77, 3.0), 0.0)
    k.marker('light', (0, 4.5, 2.9), 0.0)
    k.marker('porch_light', (0, -1.2, 2.5), 0.0)
    return k.finish()

def trailer(mm, at):
    """Home pad, tier 1: a single-wide trailer on blocks with a wood deck."""
    k = Kit('trailer', at)
    L, W, Z0, BH = 16.0, 4.6, 0.65, 2.6
    k.box('Body', mm['trailer'], (0, W / 2, Z0 + BH / 2), (L, W, BH))
    k.box('Skirt', mm['tin'], (0, W / 2, Z0 / 2), (L - 0.2, W - 0.2, Z0))
    k.box('Stripe', mm['trailer_stripe'], (0, W / 2, Z0 + 1.8), (L + 0.03, W + 0.03, 0.16))
    k.box('Roof', mm['tin'], (0, W / 2, Z0 + BH + 0.06), (L + 0.1, W + 0.15, 0.12))
    k.box('Roof', mm['tin'], (0, W / 2, Z0 + BH + 0.14), (L + 0.1, 1.4, 0.06))
    for x in (-6.5, -1.5, 1.5, 4.5, 6.8):
        facade_window(k, 'Glass', mm['glass_dark'], mm['white'], (x, -0.02, Z0 + 1.55), 1.1, 0.85)
    for x in (-6.0, -2.5, 2.0, 6.0):
        facade_window(k, 'Glass', mm['glass_dark'], mm['white'], (x, W + 0.02, Z0 + 1.55), 1.1, 0.85, math.pi)
    k.box('Door', mm['white'], (-4.0, -0.03, Z0 + 1.0), (0.85, 0.05, 1.95))
    k.box('Steel', mm['steel'], (-3.7, -0.07, Z0 + 0.95), (0.05, 0.06, 0.05))
    # deck and steps, with a hidden ramp to walk up
    k.box('Deck', mm['wood'], (-4.0, -0.9, Z0 - 0.05), (3.2, 1.8, 0.1))
    for (x, y) in ((-5.5, -1.7), (-2.5, -1.7)):
        k.box('Deck', mm['wood'], (x, y, (Z0 - 0.1) / 2), (0.12, 0.12, Z0 - 0.1))
    for i in range(3):
        k.box('Deck', mm['wood'], (-4.0, -1.95 - i * 0.38, Z0 - 0.2 - i * 0.2), (1.2, 0.36, 0.06))
    beam_yz(k, 'Ramp', mm['wood'], -4.0, 1.2, (-3.0, 0.0), (-1.8, Z0), 0.1)
    for x in (-5.58, -2.42):
        railing(k, 'Rail', mm['wood'], (x, -1.78), (x, -0.05), Z0, 0.9, 0.45, 0.05)
    # hitch, propane tank, AC
    for s in (-1, 1):
        k.box('Hitch', mm['dark_steel'], (L / 2 + 0.75, W / 2 + s * 0.55, 0.45), (1.7, 0.1, 0.1), -s * 0.6)
    k.cyl('Tank', mm['white'], (L / 2 - 1.2, W + 0.8, 0.6), 0.35, 1.3, axis='X', seg=12)
    k.box('Hitch', mm['dark_steel'], (L / 2 - 1.2, W + 0.8, 0.15), (0.8, 0.5, 0.3))
    k.box('AC', mm['white'], (3.0, W + 0.4, 0.4), (0.8, 0.8, 0.8))
    k.marker('door', (-4.0, 0, Z0), 0.0)
    k.marker('porch_light', (-3.3, -0.12, Z0 + 2.0), 0.0)
    return k.finish()

def cabin(mm, at):
    """Home pad, tier 2: a log cabin with a stone chimney and a front porch."""
    k = Kit('cabin', at)
    X0, X1, D, H, r = -5.0, 5.0, 8.0, 3.0, 0.17
    k.box('Core', mm['wood_dark'], (0, D / 2, H / 2), (X1 - X0 - 0.2, D - 0.2, H))
    front_open = [(-1.5, 1.0, 0, 2.1), (-3.6, 1.2, 0.9, 2.0), (2.6, 1.2, 0.9, 2.0)]
    log_wall(k, mm['log'], 'X', 0.1, X0 - 0.3, X1 + 0.3, 0, 8, r, front_open)
    log_wall(k, mm['log'], 'X', D - 0.1, X0 - 0.3, X1 + 0.3, 0, 8, r, [(-2.0, 1.2, 0.9, 2.0), (2.5, 1.2, 0.9, 2.0)])
    log_wall(k, mm['log'], 'Y', X0 + 0.1, -0.3, D + 0.3, r, 7, r, [(4.0, 1.2, 0.9, 2.0)])
    log_wall(k, mm['log'], 'Y', X1 - 0.1, -0.3, D + 0.3, r, 7, r, [])
    for x in (-3.6, 2.6):
        facade_window(k, 'Glass', mm['curtain_lit'], mm['wood_dark'], (x, 0.06, 1.45), 1.2, 1.1)
    for x in (-2.0, 2.5):
        facade_window(k, 'Glass', mm['curtain_lit'], mm['wood_dark'], (x, D - 0.06, 1.45), 1.2, 1.1, math.pi)
    facade_window(k, 'Glass', mm['curtain_lit'], mm['wood_dark'], (X0 + 0.06, 4.0, 1.45), 1.2, 1.1, -math.pi / 2)
    k.box('Door', mm['wood'], (-1.5, 0.07, 1.05), (1.0, 0.06, 2.1))
    gable_roof(k, mm['metal_roof'], mm['wood'], X0 - 0.15, X1 + 0.15, 0, D, H, 2.0, over=0.6)
    k.box('Stone', mm['fieldstone'], (X1 + 0.55, D / 2, 3.1), (1.0, 1.1, 6.2))
    k.box('Deck', mm['wood'], (0, -1.2, 0.04), (X1 - X0 + 0.4, 2.2, 0.08))
    for x in (-4.8, -0.2, 4.8):
        k.cyl('Logs', mm['log'], (x, -2.15, 1.12), 0.1, 2.2, seg=8)
    slab(k, 'Roof', mm['metal_roof'], [(X0 - 0.3, -0.1, 2.45), (X1 + 0.3, -0.1, 2.45), (X1 + 0.3, -2.55, 2.15), (X0 - 0.3, -2.55, 2.15)], 0.08)
    k.marker('door', (-1.5, 0, 0), 0.0)
    k.marker('porch_light', (-0.6, -0.15, 2.0), 0.0)
    return k.finish()

def farmhouse(mm, at):
    """Home pad, tier 3: a two-storey farmhouse with a wraparound porch."""
    k = Kit('farmhouse', at)
    X0, X1, D, FH = -6.0, 6.0, 9.0, 2.9
    H = 2 * FH
    k.box('Walls', mm['farm_white'], (0, D / 2, H / 2), (X1 - X0, D, H))
    gable_roof(k, mm['roof'], mm['farm_white'], X0, X1, 0, D, H, 2.8, over=0.5)
    for f, xs in ((0, (-4.2, -2.0, 2.0, 4.2)), (1, (-4.2, -1.4, 1.4, 4.2))):
        for j, x in enumerate(xs):
            lit = (f + j) % 3 == 0
            z = f * FH + 1.55
            facade_window(k, 'GlassLit' if lit else 'Glass', mm['curtain_lit'] if lit else mm['glass_dark'], mm['trim'], (x, -0.02, z), 1.0, 1.5)
            for s in (-1, 1):
                k.box('Shutter', mm['shutter'], (x + s * 0.78, -0.04, z), (0.42, 0.05, 1.55))
        for j, x in enumerate((-3.5, 0.0, 3.5)):
            facade_window(k, 'Glass', mm['glass_dark'], mm['trim'], (x, D + 0.02, f * FH + 1.55), 1.0, 1.5, math.pi)
        for y in (2.5, 6.5):
            facade_window(k, 'Glass', mm['glass_dark'], mm['trim'], (X1 + 0.02, y, f * FH + 1.55), 1.0, 1.5, math.pi / 2)
            facade_window(k, 'GlassLit' if f == 0 else 'Glass', mm['curtain_lit'] if f == 0 else mm['glass_dark'], mm['trim'],
                          (X0 - 0.02, y, f * FH + 1.55), 1.0, 1.5, -math.pi / 2)
    k.box('Door', mm['sign_red'], (0, -0.03, 1.1), (1.0, 0.05, 2.2))
    k.box('Frame', mm['trim'], (0, -0.04, 2.27), (1.2, 0.08, 0.14))
    k.box('Walls', mm['brick'], (-3.5, 5.5, 8.2), (0.9, 0.9, 2.4))
    # wraparound porch: across the front and down the east side
    PY, PX = -2.6, X1 + 2.6
    k.box('Deck', mm['wood'], ((X0 - 0.3 + PX) / 2, PY / 2, 0.04), (PX - X0 + 0.3, -PY, 0.08))
    k.box('Deck', mm['wood'], ((X1 + PX) / 2, D * 0.3, 0.04), (PX - X1, D * 0.6 - 0.02, 0.08))
    posts = [(x, PY + 0.12) for x in (X0 - 0.15, -3.2, -1.1, 1.1, 3.2, X1, PX - 0.12)] + [(PX - 0.12, y) for y in (1.5, 3.5, D * 0.6 - 0.1)]
    for (x, y) in posts:
        k.box('Posts', mm['trim'], (x, y, 1.4), (0.15, 0.15, 2.8))
    slab(k, 'Roof', mm['roof'], [(X0 - 0.4, 0.0, 3.05), (PX + 0.2, 0.0, 3.05), (PX + 0.2, PY - 0.3, 2.65), (X0 - 0.4, PY - 0.3, 2.65)], 0.1)
    slab(k, 'Roof', mm['roof'], [(X1, D * 0.6 + 0.2, 3.05), (X1, 0.0, 3.05), (PX + 0.2, 0.0, 2.65), (PX + 0.2, D * 0.6 + 0.2, 2.65)], 0.1)
    railing(k, 'Rail', mm['trim'], (X0 - 0.15, PY + 0.12), (-1.1, PY + 0.12), 0.08, 0.9, 0.3, 0.04)
    railing(k, 'Rail', mm['trim'], (1.1, PY + 0.12), (PX - 0.12, PY + 0.12), 0.08, 0.9, 0.3, 0.04)
    railing(k, 'Rail', mm['trim'], (PX - 0.12, PY + 0.12), (PX - 0.12, D * 0.6 - 0.1), 0.08, 0.9, 0.3, 0.04)
    k.marker('door', (0, 0, 0), 0.0)
    k.marker('porch_light', (1.0, -0.15, 2.5), 0.0)
    return k.finish()

def shed(mm, at):
    """Barn pad, tier 1: a small metal shed."""
    k = Kit('shed', at)
    W, D, H = 4.0, 3.2, 2.3
    k.box('Walls', mm['tin'], (0, D / 2, H / 2), (W, D, H))
    for i in range(int(W / 0.3) + 1):
        x = -W / 2 + i * 0.3
        for y in (-0.02, D + 0.02):
            k.box('Ribs', mm['tin_rib'], (x, y, (H - 0.12) / 2), (0.05, 0.04, H - 0.12))
    gable_roof(k, mm['metal_roof'], mm['tin'], -W / 2, W / 2, 0, D, H, 0.6, over=0.2, th=0.06)
    for s in (-1, 1):
        k.box('Door', mm['tin_rib'], (s * 0.47, -0.06, 0.98), (0.9, 0.04, 1.9))
    k.box('Steel', mm['steel'], (0, -0.1, 1.0), (0.1, 0.05, 0.15))
    k.marker('door', (0, 0, 0), 0.0)
    return k.finish()

def barn(mm, at):
    """Barn pad, tier 2: a red barn with a gambrel roof. Big enough for a grow op."""
    k = Kit('barn', at)
    X0, X1, D, H = -7.0, 7.0, 12.0, 4.4
    k.box('Walls', mm['barn_red'], (0, D / 2, H / 2), (X1 - X0, D, H))
    prof = [(X0, H), (-5.0, H + 2.6), (0.0, H + 3.9), (5.0, H + 2.6), (X1, H)]
    xz_prism(k, 'Walls', mm['barn_red'], prof, 0.0, D)
    o = 0.45
    roof = [(X0 - 0.45, H - 0.585), (-5.0, H + 2.6), (0.0, H + 3.9), (5.0, H + 2.6), (X1 + 0.45, H - 0.585)]
    for i in range(4):
        (xa, za), (xb, zb) = roof[i], roof[i + 1]
        slab(k, 'Roof', mm['metal_roof'], [(xa, -o, za + 0.14), (xb, -o, zb + 0.14), (xb, D + o, zb + 0.14), (xa, D + o, za + 0.14)], 0.14)
    for (x, y) in ((X0 - 0.06, -0.06), (X1 + 0.06, -0.06), (X0 - 0.06, D + 0.06), (X1 + 0.06, D + 0.06)):
        k.box('Trim', mm['trim'], (x, y, (H - 0.35) / 2), (0.2, 0.2, H - 0.35))
    k.box('Trim', mm['trim'], (0, -0.06, H), (X1 - X0 + 0.2, 0.1, 0.18))
    # sliding doors with white X braces, the hayloft door and its beam
    for s in (-1, 1):
        cx = s * 1.05
        k.box('Door', mm['barn_red'], (cx, -0.06, 1.72), (2.0, 0.08, 3.44))
        for (dz, sz) in ((0.03, 0.12), (3.41, 0.12)):
            k.box('Trim', mm['trim'], (cx, -0.11, dz + 0.0), (2.0, 0.04, sz))
        for dx in (-0.95, 0.95):
            k.box('Trim', mm['trim'], (cx + dx, -0.11, 1.72), (0.12, 0.04, 3.44))
        ang = math.atan2(3.2, 1.8)
        for sg in (-1, 1):
            box_ry(k, 'Trim', mm['trim'], (cx, -0.12, 1.72), (math.hypot(1.8, 3.2), 0.04, 0.12), sg * ang)
    k.box('Door', mm['barn_red'], (0, -0.06, H + 1.0), (1.6, 0.08, 1.6))
    for dz in (H + 0.2, H + 1.8):
        k.box('Trim', mm['trim'], (0, -0.11, dz), (1.7, 0.04, 0.1))
    for dx in (-0.8, 0.8):
        k.box('Trim', mm['trim'], (dx, -0.11, H + 1.0), (0.1, 0.04, 1.6))
    k.box('Trim', mm['trim'], (0, -0.5, H + 3.0), (0.16, 1.0, 0.16))
    for y in (3.0, 6.0, 9.0):
        for (x, rz) in ((X0 - 0.02, -math.pi / 2), (X1 + 0.02, math.pi / 2)):
            facade_window(k, 'Glass', mm['glass_dark'], mm['trim'], (x, y, 2.6), 0.8, 0.8, rz, False)
    # cupola on the ridge
    cz = H + 3.9
    k.box('Walls', mm['barn_red'], (0, D / 2, cz + 0.5), (1.2, 1.2, 1.0))
    for (dx, dy, sx, sy) in ((0, -0.61, 0.8, 0.03), (0, 0.61, 0.8, 0.03), (-0.61, 0, 0.03, 0.8), (0.61, 0, 0.03, 0.8)):
        k.box('Trim', mm['trim'], (dx, D / 2 + dy, cz + 0.55), (sx, sy, 0.6))
    k.solid('Roof', mm['metal_roof'], [(-0.8, D / 2 - 0.8, cz + 1.0), (0.8, D / 2 - 0.8, cz + 1.0), (0.8, D / 2 + 0.8, cz + 1.0), (-0.8, D / 2 + 0.8, cz + 1.0), (0, D / 2, cz + 1.8)],
            [(0, 3, 2, 1), (0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)])
    k.marker('door', (0, 0, 0), 0.0)
    return k.finish()

def carport(mm, at):
    """Garage pad, tier 1: a steel carport."""
    k = Kit('carport', at)
    W, D, H = 6.4, 6.6, 2.6
    for x in (-W / 2 + 0.1, W / 2 - 0.1):
        for y in (0.2, D / 2, D - 0.2):
            k.box('Posts', mm['steel'], (x, y, H / 2), (0.1, 0.1, H))
        k.box('Posts', mm['steel'], (x, D / 2, H), (0.12, D, 0.14))
    o = 0.3
    for s in (-1, 1):
        slab(k, 'Roof', mm['metal_roof'], [(s * (W / 2 + o), -o, H + 0.05), (0, -o, H + 0.6), (0, D + o, H + 0.6), (s * (W / 2 + o), D + o, H + 0.05)], 0.06)
    k.marker('car', (0, D / 2, 0), 0.0)
    return k.finish()

def pole_garage(mm, at):
    """Garage pad, tier 2: a steel pole-barn garage with a roll-up door. Room for a chop shop."""
    k = Kit('pole_garage', at)
    X0, X1, D, H = -4.5, 4.5, 9.0, 3.4
    k.box('Walls', mm['pole_tan'], (0, D / 2, H / 2), (X1 - X0, D, H))
    xz_prism(k, 'Walls', mm['pole_tan'], [(X0, H), (0, H + 1.4), (X1, H)], 0.0, D)
    k.box('Trim', mm['pole_trim'], (0, D / 2, 0.45), (X1 - X0 + 0.06, D + 0.06, 0.9))
    for i in range(int((X1 - X0) / 0.4) + 1):
        x = X0 + i * 0.4
        if abs(x) < 1.8 or abs(x - 3.2) < 0.55:
            continue
        k.box('Ribs', mm['pole_rib'], (x, -0.02, H / 2 + 0.45), (0.05, 0.04, H - 0.9))
    for (x, y) in ((X0 - 0.04, -0.04), (X1 + 0.04, -0.04), (X0 - 0.04, D + 0.04), (X1 + 0.04, D + 0.04)):
        k.box('Trim', mm['pole_trim'], (x, y, H / 2), (0.14, 0.14, H))
    o = 0.35
    for s in (-1, 1):
        slab(k, 'Roof', mm['pole_trim'], [(s * (X1 + o), -o, H - 0.11), (0, -o, H + 1.55), (0, D + o, H + 1.55), (s * (X1 + o), D + o, H - 0.11)], 0.1)
    k.box('Door', mm['white'], (0, -0.04, 1.5), (3.4, 0.06, 3.0))
    for i in range(10):
        k.box('Ribs', mm['pole_rib'], (0, -0.08, 0.15 + i * 0.3), (3.4, 0.02, 0.03))
    k.box('Door', mm['white'], (3.2, -0.04, 1.05), (0.9, 0.06, 2.1))
    k.marker('door', (0, 0, 0), 0.0)
    k.marker('side_door', (3.2, 0, 0), 0.0)
    k.marker('porch_light', (3.2, -0.15, 2.5), 0.0)
    return k.finish()

def county_props(mm, at):
    roots = []
    x0, y0, z0 = at
    k = Kit('prop_plot_stake', (x0, y0, z0))
    for x in (-0.5, 0.5):
        k.box('Post', mm['wood'], (x, 0, 0.6), (0.08, 0.08, 1.2))
    k.box('Board', mm['white'], (0, -0.06, 0.85), (1.2, 0.04, 0.7))
    k.box('Flag', mm['orange_flag'], (-0.5, 0, 1.15), (0.1, 0.1, 0.1))
    k.box('Flag', mm['orange_flag'], (-0.62, 0, 1.0), (0.24, 0.01, 0.05), 0.4)
    k.marker('text', (0, -0.085, 0.85), 0.0)
    roots.append(k.finish())
    k = Kit('prop_corner_stake', (x0 + 3, y0, z0))
    k.box('Post', mm['wood'], (0, 0, 0.45), (0.05, 0.05, 0.9))
    k.box('Flag', mm['orange_flag'], (0, 0, 0.85), (0.07, 0.07, 0.08))
    k.box('Flag', mm['orange_flag'], (0.12, 0, 0.72), (0.22, 0.01, 0.05), 0.3)
    roots.append(k.finish())
    k = Kit('prop_wire_fence', (x0 + 6, y0, z0))
    k.cyl('Post', mm['wood'], (0, 0, 0.65), 0.07, 1.3, seg=6)
    for z in (0.45, 0.8, 1.15):
        k.box('Wire', mm['steel'], (2.0, 0, z), (4.0, 0.015, 0.015))
    roots.append(k.finish())
    k = Kit('prop_pine', (x0 + 14, y0, z0))
    k.cyl('Trunk', mm['bark'], (0, 0, 1.5), 0.2, 3.0, seg=7, r2=0.12)
    for (r, zb, h) in ((2.6, 1.4, 3.6), (2.0, 3.2, 3.2), (1.5, 4.9, 2.8), (0.9, 6.5, 2.4)):
        k.cyl('Needles', mm['pine'], (0, 0, zb + h / 2), r, h, seg=8, r2=0.05)
    roots.append(k.finish())
    k = Kit('prop_county_sign', (x0 + 22, y0, z0))
    for x in (-2.2, 2.2):
        k.box('Post', mm['wood_dark'], (x, 0, 1.4), (0.22, 0.22, 2.8))
    k.box('Frame', mm['wood_dark'], (0, -0.06, 1.9), (5.6, 0.12, 1.8))
    k.box('Board', mm['wood'], (0, -0.08, 1.9), (5.4, 0.14, 1.6))
    k.box('Stone', mm['fieldstone'], (0, 0, 0.3), (6.0, 0.8, 0.6))
    k.marker('text', (0, -0.16, 1.95), 0.0)
    roots.append(k.finish())
    k = Kit('prop_hay_bale', (x0 + 30, y0, z0))
    k.cyl('Hay', mm['hay'], (0, 0, 0.6), 0.6, 1.2, axis='X', seg=12)
    roots.append(k.finish())
    k = Kit('prop_barricade', (x0 + 34, y0, z0))
    for x in (-1.1, 1.1):
        for s in (-1, 1):
            k.box('Legs', mm['wood'], (x, s * 0.2, 0.55), (0.08, 0.06, 1.15), 0.0)
    for i in range(6):
        k.box('White' if i % 2 == 0 else 'Orange', mm['white'] if i % 2 == 0 else mm['orange_flag'], (-1.25 + i * 0.5, -0.23, 0.95), (0.5, 0.05, 0.3))
    k.marker('text', (0, -0.27, 1.45), 0.0)
    roots.append(k.finish())
    return roots

# ---- build ------------------------------------------------------------------------

def pawn_shop(mm, at):
    """Route 9 Pawn & Loan, 12 x 10 m in painted block with a false front: barred display
    windows, TVs and tools on the shop floor, and one long counter that keeps you on your
    side. The owner works behind it under a camera. A back room door and a safe for later."""
    k = Kit('pawn_shop', at)
    H, T = 3.6, 0.25
    X0, X1, Y0, Y1 = -6, 6, 0, 10
    front = [(6.0, 1.2, 0, 2.3), (2.4, 3.0, 0.8, 2.5), (9.6, 3.0, 0.8, 2.5)]
    back = [(2.5, 1.0, 0, 2.1)]
    shell(k, X0, X1, Y0, Y1, H, T, mm['paint_mustard'], mm['wall_in'], front, back, glass=mm['glass'], trim=mm['trim'])
    k.box('Floor', mm['floor_tile'], (0, 5, 0.05), (12, 10, 0.1))
    k.box('Ceiling', mm['ceiling'], (0, 5, H - 0.05), (12, 10, 0.1))
    flat_roof(k, mm['roof'], mm['paint_mustard'], X0, X1, Y0, Y1, H)
    # false front above the roofline, carrying the sign
    k.box('Walls', mm['paint_mustard'], (0, 0, H + 0.6 + 0.65), (12.25, T, 1.3))
    k.box('Trim', mm['trim'], (0, 0, H + 1.95 + 0.05), (12.4, T + 0.12, 0.1))
    k.box('Sign', mm['black'], (0, -0.2, 4.35), (7.4, 0.14, 1.1))
    k.box('Awning', mm['sign_red'], (0, -0.6, 2.95), (12.3, 1.2, 0.1))
    # bars over the display windows
    for wx in (-3.6, 3.6):
        for i in range(13):
            k.box('Bars', mm['iron'], (wx - 1.5 + i * 0.25, -0.2, 1.65), (0.03, 0.03, 1.75))
        for z in (0.82, 2.48):
            k.box('Bars', mm['iron'], (wx, -0.2, z), (3.1, 0.04, 0.04))
    k.box('Floor', mm['rubber_mat'], (0, 0.8, 0.105), (1.6, 1.1, 0.01))
    # the counter, wall to wall: your side in front, the owner's behind
    CY = 5.6
    k.box('Furniture', mm['wood_dark'], (0, CY, 0.5), (11.75, 0.7, 1.0))
    k.box('Furniture', mm['black'], (0, CY, 1.02), (11.79, 0.74, 0.04))
    for x in (-4.0, -1.3):
        k.box('Glass', mm['glass'], (x, CY, 1.24), (2.4, 0.62, 0.4))
        for j in range(5):
            k.box('Goods', mm['gold'], (x - 0.9 + j * 0.45, CY, 1.08), (0.16, 0.16, 0.04))
    k.box('Electronics', mm['black'], (2.2, CY + 0.05, 1.18), (0.42, 0.36, 0.28))
    k.box('Electronics', mm['black'], (2.2, CY - 0.05, 1.42), (0.36, 0.04, 0.22))
    # the camera over the counter, and its red light
    k.box('Electronics', mm['dark_steel'], (4.6, CY + 0.35, H - 0.35), (0.16, 0.3, 0.16))
    k.box('Electronics', mm['dark_steel'], (4.6, CY + 0.45, H - 0.18), (0.04, 0.04, 0.2))
    k.box('Tail', mm['tail'], (4.65, CY + 0.19, H - 0.31), (0.03, 0.02, 0.03))
    # shop floor: glass case down the left, TVs on a stand and a tool board on the right
    display_case(k, mm, (-5.35, 2.7), 2.8, math.pi / 2)
    k.box('Wood', mm['wood_dark'], (5.45, 2.9, 0.4), (0.6, 3.6, 0.8))
    for y, w, h in ((1.6, 1.0, 0.6), (2.9, 1.3, 0.75), (4.15, 0.9, 0.55)):
        k.box('Electronics', mm['black'], (5.45, y, 0.8 + h / 2 + 0.04), (0.1, w, h))
        k.box('Electronics', mm['dark_steel'], (5.5, y, 0.82), (0.25, 0.3, 0.04))
    k.box('Steel', mm['steel'], (-5.83, 4.9, 1.9), (0.04, 1.6, 1.4))
    for (dy, dz) in ((-0.5, 2.25), (0.0, 2.25), (0.5, 2.25), (-0.3, 1.65), (0.3, 1.65)):
        k.box('Goods', mm['goods_c'], (-5.72, 4.9 + dy, dz), (0.12, 0.28, 0.2))
        k.box('Goods', mm['black'], (-5.72, 4.9 + dy, dz - 0.16), (0.1, 0.07, 0.14))
    # behind the counter: shelves, guitars on the back wall, the safe, the back door
    for x in (-4.1, -1.0):
        shelf_unit(k, mm, (x, 9.5), 2.8, 0.55, 1.8, 0.0)
    for i, x in enumerate((-4.8, -3.6, -2.4, -1.2, 0.0)):
        role, m = ('GuitarA', mm['fabric_red']) if i % 2 == 0 else ('GuitarB', mm['wood'])
        k.box(role, m, (x, 9.82, 2.2), (0.44, 0.07, 0.34))
        k.box(role, m, (x, 9.82, 2.47), (0.34, 0.07, 0.26))
        k.box('Wood', mm['wood_dark'], (x, 9.84, 2.97), (0.06, 0.05, 0.8))
        k.box('Wood', mm['wood_dark'], (x, 9.84, 3.42), (0.1, 0.05, 0.16))
    safe(k, mm, (5.2, 9.3), 0.0, big=True)
    k.box('Furniture', mm['wood'], (1.6, 8.9, 0.38), (1.3, 0.6, 0.76))
    k.box('Soft', mm['fabric'], (1.6, 8.3, 0.25), (0.45, 0.45, 0.5))
    for y in (2.8, 7.8):
        k.box('LampGlow', mm['lamp'], (0, y, H - 0.06), (2.4, 0.3, 0.04))
    k.marker('door_front', (0, 0, 0), 0.0)
    k.marker('door_back', (3.5, Y1, 0), math.pi)
    k.marker('clerk', (1.2, 6.45, 0), math.pi)
    k.marker('buyer', (1.2, CY - 0.4, 1.05), 0.0)
    k.marker('sign', (0, -0.28, 4.35), 0.0)
    k.marker('win_l', (-3.6, -0.05, 1.7), 0.0)
    k.marker('win_r', (3.6, -0.05, 1.7), 0.0)
    k.marker('cam_sign', (4.3, 9.85, 2.7), 0.0)
    k.marker('light', (0, 2.8, H - 0.4), 0.0)
    k.marker('light_b', (0, 7.8, H - 0.4), 0.0)
    k.marker('safe', (5.2, 8.8, 0.5), 0.0)
    # the Coin ATM: cash out a cold wallet at today's price
    AX, AY = -5.5, 4.55
    k.box('Atm', mm['atm_orange'], (AX, AY, 0.85), (0.55, 0.6, 1.7))
    k.box('AtmScreen', mm['screen_blue'], (AX + 0.28, AY, 1.25), (0.02, 0.42, 0.32))
    k.box('Electronics', mm['black'], (AX + 0.3, AY, 0.95), (0.08, 0.36, 0.12))
    k.box('Electronics', mm['black'], (AX + 0.29, AY, 0.72), (0.03, 0.2, 0.04))
    k.marker('coin_atm', (AX + 0.55, AY, 1.0), math.pi / 2)
    k.box('Electronics', mm['black'], (AX, AY, 1.83), (0.55, 0.6, 0.26))
    k.marker('coin_atm_sign', (AX + 0.29, AY, 1.83), math.pi / 2)
    return k.finish()

def crypto_rack(mm, at):
    """A home add-on: a steel shelf rack holding four graphics cards on a mining board, a
    power supply, a box fan on top and a green LED strip. Front faces -Y (Godot +Z)."""
    k = Kit('crypto_rack', at)
    W, D, H = 1.2, 0.55, 1.75
    for x in (-W / 2 + 0.02, W / 2 - 0.02):
        for y in (-D / 2 + 0.02, D / 2 - 0.02):
            k.box('Steel', mm['steel'], (x, y, H / 2), (0.04, 0.04, H))
    for z in (0.08, 0.72, 1.36, H - 0.015):
        k.box('Steel', mm['steel'], (0, 0, z), (W, D, 0.03))
    # mining board and four cards standing on the middle shelf
    k.box('Board', mm['pcb'], (0, 0.05, 0.75), (1.05, 0.4, 0.02))
    for i in range(4):
        x = -0.39 + i * 0.26
        k.box('Gpu', mm['black'], (x, 0.0, 0.94), (0.05, 0.42, 0.34))
        for fy in (-0.1, 0.1):
            k.cyl('Fan', mm['dark_steel'], (x - 0.03, fy, 0.94), 0.07, 0.01, axis='X', seg=10)
    # power supply and cables on the bottom shelf
    k.box('Psu', mm['dark_steel'], (-0.35, 0.05, 0.2), (0.3, 0.3, 0.18))
    for i in range(4):
        k.box('Cable', mm['black'], (-0.39 + i * 0.26, 0.15, 0.45), (0.02, 0.02, 0.5))
    # a box fan on top, and the LED strip along the front of the middle shelf
    k.box('Fan', mm['dark_steel'], (0, 0, H + 0.2), (0.5, 0.14, 0.42))
    k.cyl('FanBlade', mm['black'], (0, -0.075, H + 0.2), 0.17, 0.01, axis='Y', seg=12)
    k.box('Led', mm['led_green'], (0, -D / 2, 0.69), (W - 0.1, 0.01, 0.015))
    k.marker('use', (0, -D / 2 - 0.15, 0.9), 0.0)
    for i in range(4):
        k.marker('gpu%d' % (i + 1), (-0.39 + i * 0.26, -0.22, 1.13), 0.0)
    return k.finish()

def grow_table(mm, at):
    """A home add-on: a 2.2 m flood table on a steel frame with six square pots in two rows
    (markers plant1..6 at the soil), a light frame overhead with three grow bars, clip fans
    on the posts and a reservoir tank underneath. Front faces -Y."""
    k = Kit('grow_table', at)
    L, D, TZ = 2.2, 1.0, 0.78
    hl, hd = L / 2, D / 2
    # frame and legs
    for x in (-hl + 0.05, 0.0, hl - 0.05):
        for y in (-hd + 0.05, hd - 0.05):
            k.box('Frame', mm['dark_steel'], (x, y, TZ / 2), (0.05, 0.05, TZ))
    for y in (-hd + 0.05, hd - 0.05):
        k.box('Frame', mm['dark_steel'], (0, y, 0.18), (L - 0.1, 0.04, 0.04))
    k.box('Frame', mm['dark_steel'], (0, 0, TZ - 0.03), (L, D, 0.05))
    # the flood tray with its lip
    k.box('Tray', mm['white'], (0, 0, TZ + 0.02), (L, D, 0.04))
    for y in (-hd, hd):
        k.box('Tray', mm['white'], (0, y, TZ + 0.07), (L, 0.03, 0.12))
    for x in (-hl, hl):
        k.box('Tray', mm['white'], (x, 0, TZ + 0.07), (0.03, D, 0.12))
    # six square pots
    PZ = TZ + 0.04
    n = 0
    for y in (-0.24, 0.24):
        for x in (-0.7, 0.0, 0.7):
            n += 1
            k.box('Pot', mm['tent_black'], (x, y, PZ + 0.13), (0.32, 0.32, 0.26))
            k.box('Soil', mm['soil'], (x, y, PZ + 0.255), (0.29, 0.29, 0.02))
            k.marker('plant%d' % n, (x, y, PZ + 0.265), 0.0)
    # light frame: posts at the ends, a rectangle overhead, three grow bars under it
    LZ = 2.42
    for x in (-hl - 0.03, hl + 0.03):
        k.box('Post', mm['steel'], (x, 0, (TZ + LZ + 0.1) / 2), (0.045, 0.045, LZ + 0.1 - TZ))
        k.box('Post', mm['steel'], (x, 0, TZ - 0.02), (0.06, D, 0.04))
    for y in (-0.42, 0.42):
        k.box('Post', mm['steel'], (0, y, LZ + 0.08), (L + 0.12, 0.035, 0.035))
    for x in (-hl - 0.03, hl + 0.03):
        k.box('Post', mm['steel'], (x, 0, LZ + 0.08), (0.035, 0.88, 0.035))
    for y in (-0.3, 0.0, 0.3):
        k.box('Board', mm['dark_steel'], (0, y, LZ), (L - 0.1, 0.09, 0.04))
        k.box('GrowGlow', mm['grow_glow'], (0, y, LZ - 0.024), (L - 0.14, 0.07, 0.006))
        for x in (-0.8, 0.8):
            k.box('Cable', mm['black'], (x, y, LZ + 0.05), (0.006, 0.006, 0.06))
    k.box('Board', mm['dark_steel'], (0.0, 0.42, LZ + 0.13), (0.3, 0.1, 0.07))
    # clip fans on the posts
    for sx in (-1, 1):
        x = sx * (hl + 0.03)
        k.box('Fan', mm['black'], (x - sx * 0.08, 0.0, 1.85), (0.05, 0.22, 0.22))
        k.cyl('Fan', mm['black'], (x - sx * 0.11, 0.0, 1.85), 0.085, 0.02, axis='X', seg=12)
    # reservoir and pump under the table, a hose up to the tray
    k.box('Tank', mm['lift_blue'], (0.45, 0.05, 0.22), (0.7, 0.5, 0.42))
    k.box('Tank', mm['lift_blue'], (0.45, 0.05, 0.45), (0.3, 0.2, 0.04))
    k.cyl('Cable', mm['black'], (0.75, 0.05, (0.45 + TZ) / 2), 0.012, TZ - 0.45 + 0.05, seg=6)
    k.marker('use', (0, -hd - 0.4, 0.9), 0.0)
    k.marker('light', (0, 0, LZ - 0.25), 0.0)
    return k.finish()

def _leaflet(k, role, m, T, L, w, th=0.003):
    """One flat, pointed leaflet from the origin along +X, transformed by T."""
    pts = [(0.0, 0.0), (0.38 * L, w / 2), (L, 0.0), (0.38 * L, -w / 2)]
    verts = []
    for z in (th / 2, -th / 2):
        for (x, y) in pts:
            dz = 0.06 * L * math.sin(math.pi * x / L)  # a slight arch
            verts.append(tuple(T @ Vector((x, y, z + dz))))
    faces = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
    k.solid(role, m, verts, faces)

def _fan_leaf(k, mm, base, yaw, L, tilt):
    """A seven-fingered fan leaf, the one everybody knows, rooted at base."""
    rel = (0.42, 0.68, 0.88, 1.0, 0.88, 0.68, 0.42)
    spread = (-1.35, -0.88, -0.42, 0.0, 0.42, 0.88, 1.35)
    T0 = Matrix.Translation(Vector(base)) @ Matrix.Rotation(yaw, 4, 'Z') @ Matrix.Rotation(-tilt, 4, 'Y')
    for r, a in zip(rel, spread):
        T = T0 @ Matrix.Rotation(a, 4, 'Z')
        _leaflet(k, 'Leaf', mm['leaf_weed'], T, L * r, L * r * 0.17)

def weed_plant(mm, at):
    """One plant, grown out to harvest size (about 0.85 m from the soil). The game scales it
    by growth and shows the buds (Bud, Pistil) once it flowers. Origin at the soil."""
    k = Kit('weed_plant', at)
    TOP = 0.78
    k.cyl('Stem', mm['stem_green'], (0, 0, TOP / 2), 0.014, TOP, seg=8, r2=0.007)
    nodes = [0.1, 0.21, 0.32, 0.43, 0.54, 0.64]
    for i, z in enumerate(nodes):
        L = 0.3 - 0.028 * i
        tilt = -0.15 + 0.09 * i
        for side in (0, math.pi):
            yaw = side + (math.pi / 2) * (i % 2) + 0.25 * i
            px, py = math.cos(yaw), math.sin(yaw)
            reach = 0.08 + 0.015 * (5 - i)
            # the leaf stalk out from the stem, then the fan leaf
            k.box('Stem', mm['stem_green'], (px * reach / 2, py * reach / 2, z + 0.01), (reach, 0.008, 0.008), yaw)
            _fan_leaf(k, mm, (px * reach, py * reach, z + 0.02), yaw, L, tilt)
            # a smaller leaf off the side shoot, a quarter turn round
            if i < 5:
                y2 = yaw + math.pi / 2 + 0.4
                _fan_leaf(k, mm, (math.cos(y2) * 0.05, math.sin(y2) * 0.05, z + 0.05), y2, L * 0.62, tilt + 0.2)
            if i >= 2:
                # a side bud where the leaf meets the stem
                k.ball('Bud', mm['bud'], (px * 0.03, py * 0.03, z + 0.04), 0.02 + 0.003 * i, sub=2, squash=1.6)
                for j in range(3):
                    a = yaw + j * 2.1
                    k.ball('Pistil', mm['pistil'], (px * 0.03 + math.cos(a) * 0.018, py * 0.03 + math.sin(a) * 0.018, z + 0.05 + 0.012 * j), 0.006, sub=1)
    # the top cola, with small sugar leaves poking out
    for j in range(8):
        z = 0.62 + j * 0.03
        r = 0.042 - j * 0.003
        k.ball('Bud', mm['bud'], (0.006 * (j % 2), 0, z), r, sub=2, squash=1.3)
        for q in range(4):
            a = q * math.pi / 2 + j * 0.7
            k.ball('Pistil', mm['pistil'], (math.cos(a) * r * 0.9, math.sin(a) * r * 0.9, z + 0.01), 0.008, sub=1)
    for q in range(5):
        a = q * 1.26
        _leaflet(k, 'Leaf', mm['leaf_weed'], Matrix.Translation(Vector((0, 0, 0.7 + 0.03 * q))) @ Matrix.Rotation(a, 4, 'Z') @ Matrix.Rotation(-0.7, 4, 'Y'), 0.11, 0.025)
    return k.finish()

def chop_garage(mm, at):
    """A chop garage for your own land: a 10 x 10 m steel building on a garage pad, a 4 m
    roll-up door, a two-post lift over the bay, tool chests, a workbench and pegboard,
    shelves of tires and rims, an engine hoist, and the contracts board. Front faces -Y."""
    k = Kit('chop_garage', at)
    X0, X1, D, H, T = -5.0, 5.0, 10.0, 4.2, 0.2
    shell(k, X0, X1, 0, D, H, T, mm['pole_tan'], mm['tin'], [(5.0, 4.0, 0, 3.4)])
    xz_prism(k, 'Walls', mm['pole_tan'], [(X0 - 0.1, H - 0.12), (0, H + 1.45), (X1 + 0.1, H - 0.12)], -0.1, D + 0.1)
    o = 0.35
    for sd in (-1, 1):
        slab(k, 'Roof', mm['pole_trim'], [(sd * (X1 + o), -o, H - 0.11), (0, -o, H + 1.62), (0, D + o, H + 1.62), (sd * (X1 + o), D + o, H - 0.11)], 0.1)
    k.box('Ceiling', mm['tin'], (0, D / 2, H - 0.03), (X1 - X0, D, 0.06))
    k.box('Trim', mm['pole_trim'], (0, -0.12, 3.5), (4.4, 0.06, 0.2))
    for x in (-2.15, 2.15):
        k.box('Trim', mm['pole_trim'], (x, -0.12, 1.75), (0.16, 0.06, 3.5))
    # wainscot band round the outside, split for the door
    for x0_, x1_ in ((X0 - 0.13, -2.0), (2.0, X1 + 0.13)):
        k.box('Trim', mm['pole_trim'], ((x0_ + x1_) / 2, -0.13, 0.45), (x1_ - x0_, 0.06, 0.9))
    k.box('Trim', mm['pole_trim'], (0, D + 0.13, 0.45), (X1 - X0 + 0.32, 0.06, 0.9))
    for x in (X0 - 0.13, X1 + 0.13):
        k.box('Trim', mm['pole_trim'], (x, D / 2, 0.45), (0.06, D + 0.32, 0.9))
    k.box('Sign', mm['black'], (0, -0.14, 3.95), (3.6, 0.06, 0.55))
    k.box('Floor', mm['shop_floor'], (0, D / 2, 0.015), (X1 - X0 - 0.1, D - 0.1, 0.03))
    for (x, y, sx, sy) in ((0.4, 4.6, 1.6, 1.1), (-0.8, 6.2, 0.9, 0.7), (1.5, 2.6, 0.8, 0.5), (-3.2, 8.4, 0.7, 0.6)):
        k.box('Oil', mm['oil'], (x, y, 0.032), (sx, sy, 0.004))
    # the two-post lift, arms folded flat
    for x in (-2.3, 2.3):
        k.box('Lift', mm['lift_blue'], (x, 5.0, 1.8), (0.32, 0.32, 3.6))
        k.box('Lift', mm['lift_blue'], (x, 5.0, 0.04), (0.6, 0.6, 0.08))
        for dy in (-0.9, 0.9):
            k.box('LiftArm', mm['dark_steel'], (x * 0.78, 5.0 + dy * 0.6, 0.1), (1.1, 0.12, 0.08), 0.25 * (1 if dy > 0 else -1) * (1 if x > 0 else -1))
    k.box('Lift', mm['lift_blue'], (0, 5.0, 3.7), (4.9, 0.25, 0.2))
    k.box('Steel', mm['steel'], (-2.3, 5.25, 1.1), (0.14, 0.1, 0.3))
    # tool chests and a compressor on the left wall
    for i, y in enumerate((1.4, 2.6)):
        k.box('ToolRed', mm['tool_red'], (X0 + 0.45, y, 0.5), (0.6, 1.0, 1.0))
        k.box('ToolRed', mm['tool_red'], (X0 + 0.42, y, 1.25), (0.5, 0.9, 0.5))
        for z in (0.25, 0.5, 0.75, 1.15, 1.35):
            k.box('Steel', mm['steel'], (X0 + 0.76, y, z), (0.02, 0.6, 0.02))
    k.cyl('ToolRed', mm['tool_red'], (X0 + 0.5, 3.9, 0.4), 0.3, 0.8, axis='Y', seg=14)
    k.box('Steel', mm['dark_steel'], (X0 + 0.5, 3.9, 0.9), (0.3, 0.4, 0.25))
    # the contracts board: cork, pinned photos and red string
    BY, BZ = 6.6, 1.65
    k.box('Cork', mm['cork'], (X0 + 0.12, BY, BZ), (0.04, 1.8, 1.1))
    k.box('Trim', mm['wood'], (X0 + 0.11, BY, BZ), (0.03, 1.9, 1.2))
    for (dy, dz) in ((-0.6, 0.25), (-0.1, 0.3), (0.45, 0.22), (-0.45, -0.2), (0.15, -0.18), (0.6, -0.25)):
        k.box('Photo', mm['photo'], (X0 + 0.15, BY + dy, BZ + dz), (0.01, 0.3, 0.22))
        k.box('Pin', mm['string_red'], (X0 + 0.16, BY + dy, BZ + dz + 0.09), (0.02, 0.03, 0.03))
    for (a, b) in (((-0.6, 0.34), (0.15, -0.09)), ((-0.1, 0.39), (0.6, -0.16)), ((0.45, 0.31), (-0.45, -0.11))):
        ay, az = a
        by_, bz = b
        L = math.hypot(by_ - ay, bz - az)
        ang = math.atan2(bz - az, by_ - ay)
        k.solid('Pin', mm['string_red'], [
            (X0 + 0.165, BY + ay, BZ + az), (X0 + 0.165, BY + by_, BZ + bz), (X0 + 0.165, BY + by_, BZ + bz + 0.008), (X0 + 0.165, BY + ay, BZ + az + 0.008),
            (X0 + 0.17, BY + ay, BZ + az), (X0 + 0.17, BY + by_, BZ + bz), (X0 + 0.17, BY + by_, BZ + bz + 0.008), (X0 + 0.17, BY + ay, BZ + az + 0.008)],
            [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])
    # workbench with a vise, pegboard and tools on the back wall
    k.box('WoodLight', mm['wood'], (-1.0, D - 0.5, 0.92), (3.2, 0.75, 0.06))
    for x in (-2.5, 0.5):
        for y in (D - 0.8, D - 0.2):
            k.box('Steel', mm['dark_steel'], (x, y, 0.45), (0.06, 0.06, 0.9))
    k.box('Steel', mm['dark_steel'], (-1.0, D - 0.5, 0.25), (3.0, 0.65, 0.03))
    k.box('Lift', mm['lift_blue'], (-2.2, D - 0.55, 1.05), (0.2, 0.25, 0.18))
    k.box('Pegboard', mm['pegboard'], (-1.0, D - 0.14, 1.7), (3.0, 0.03, 1.1))
    for i, (x, z, sx, sz) in enumerate(((-2.2, 1.9, 0.05, 0.35), (-1.9, 1.85, 0.06, 0.3), (-1.5, 1.95, 0.25, 0.05),
                                        (-1.0, 1.7, 0.04, 0.45), (-0.6, 1.9, 0.3, 0.06), (-0.2, 1.75, 0.05, 0.3), (0.2, 1.85, 0.07, 0.4))):
        k.box('ToolRed' if i % 3 == 0 else 'Steel', mm['tool_red'] if i % 3 == 0 else mm['steel'], (x, D - 0.17, z), (sx, 0.03, sz))
    # shelves of tires and rims on the right wall
    for y in (2.0, 4.2, 6.4):
        for z in (0.1, 1.0, 1.9):
            k.box('Steel', mm['dark_steel'], (X1 - 0.45, y, z), (0.7, 2.0, 0.04))
        for dy in (-0.95, 0.95):
            k.box('Steel', mm['dark_steel'], (X1 - 0.45, y + dy, 1.1), (0.7, 0.05, 2.2))
        for j in range(3):
            k.cyl('Tire', mm['tire'], (X1 - 0.45, y - 0.6 + j * 0.6, 0.45), 0.33, 0.22, axis='Y', seg=16)
            k.cyl('Steel', mm['steel'], (X1 - 0.45, y - 0.6 + j * 0.6, 0.45), 0.2, 0.235, axis='Y', seg=10)
        for j in range(2):
            k.cyl('Steel', mm['steel'], (X1 - 0.45, y - 0.4 + j * 0.8, 1.32), 0.24, 0.18, axis='Y', seg=12)
    # the parts bin by the shelves (your stash here), and an engine hoist
    k.box('Steel', mm['dark_steel'], (X1 - 0.55, 8.2, 0.45), (0.9, 1.2, 0.9))
    k.box('Steel', mm['steel'], (X1 - 0.55, 8.2, 0.92), (0.95, 1.25, 0.04))
    k.box('Hoist', mm['hoist_yellow'], (3.0, 8.6, 0.08), (0.12, 1.4, 0.12))
    k.box('Hoist', mm['hoist_yellow'], (3.0, 8.0, 1.0), (0.14, 0.14, 2.0))
    k.box('Hoist', mm['hoist_yellow'], (3.0, 7.4, 1.9), (0.12, 1.3, 0.12), 0.0)
    k.box('Steel', mm['dark_steel'], (3.0, 6.8, 1.5), (0.03, 0.03, 0.8))
    # an engine block on a stand, waiting
    k.box('Steel', mm['dark_steel'], (1.8, 8.6, 0.9), (0.7, 0.55, 0.5))
    k.box('Steel', mm['dark_steel'], (1.8, 8.6, 0.32), (0.08, 0.08, 0.65))
    # fluorescent strips
    for y in (3.0, 7.0):
        for x in (-1.6, 1.6):
            k.box('LampGlow', mm['lamp'], (x, y, H - 0.1), (0.2, 2.2, 0.05))
    k.marker('door', (0, 0, 0), 0.0)
    k.marker('bay', (0, 5.0, 0), 0.0)
    k.marker('bay_use', (-3.4, 5.0, 0.9), -math.pi / 2)
    k.marker('board', (X0 + 0.5, BY, 1.0), -math.pi / 2)
    k.marker('bin', (X1 - 1.25, 8.2, 0.9), -math.pi / 2)
    k.marker('sign', (0, -0.18, 3.95), 0.0)
    k.marker('light1', (0, 3.0, H - 0.5), 0.0)
    k.marker('light2', (0, 7.0, H - 0.5), 0.0)
    k.marker('porch_light', (0, -0.4, 3.6), 0.0)
    return k.finish()

def clear_kit():
    # pick everything first: deleting a KIT_ root unparents its parts, which would then slip through
    doomed = [o for o in bpy.data.objects if o.name.startswith(("KIT_", "M_", "TEST_")) or o.parent is not None]
    for o in doomed:
        bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):
        if me.users == 0:
            bpy.data.meshes.remove(me)

def build():
    clear_kit()
    mm = M()
    made = []
    made.append(house(mm, 'house_a', (0, 0, 0), mm['siding_blue'], mm['roof']))
    made.append(house(mm, 'house_b', (20, 0, 0), mm['siding_cream'], mm['roof_red'], mirror=True))
    made.append(house(mm, 'house_c', (40, 0, 0), mm['siding_sage'], mm['roof']))
    made.append(corner_store(mm, (62, 0, 0)))
    made.append(jeweler(mm, (82, 0, 0)))
    made.append(safehouse_garage(mm, (98, 0, 0)))
    made.append(police_station(mm, (122, 0, 0)))
    made.append(car(mm, 'car_sedan', (0, -18, 0), '#7a2d2a'))
    made.append(car(mm, 'car_police', (8, -18, 0), '#1c1d20', 'police'))
    made.append(car(mm, 'car_van', (16, -18, 0), '#d8d6cf', 'van'))
    made += props(mm, (26, -18, 0))
    # homes, laid out in two rows behind the district kit
    made.append(motel(mm, (20, 40, 0)))
    made.append(elm_court(mm, (90, 40, 0)))
    made.append(harbor_lofts(mm, (150, 40, 0)))
    made.append(for_sale_sign(mm, (175, 40, 0)))
    made.append(land_office(mm, (0, 80, 0)))
    made.append(trailer(mm, (25, 80, 0)))
    made.append(cabin(mm, (48, 80, 0)))
    made.append(farmhouse(mm, (68, 80, 0)))
    made.append(shed(mm, (86, 80, 0)))
    made.append(barn(mm, (102, 80, 0)))
    made.append(carport(mm, (122, 80, 0)))
    made.append(pole_garage(mm, (136, 80, 0)))
    made += county_props(mm, (150, 80, 0))
    made.append(pawn_shop(mm, (200, 40, 0)))
    made.append(crypto_rack(mm, (215, 40, 0)))
    made.append(grow_table(mm, (225, 40, 0)))
    made.append(weed_plant(mm, (235, 40, 0)))
    made.append(chop_garage(mm, (250, 40, 0)))
    return [o.name for o in made]

names = build()
result = {"kits": names, "objects": len(bpy.data.objects)}
