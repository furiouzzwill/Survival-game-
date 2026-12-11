"""
Places every town building / car wreck from export/unreal/towns.json into the
open Unreal level. Run inside the Unreal Editor:
    Tools > Execute Python Script... > unreal/Scripts/place_towns.py
(Python Editor Script Plugin must be enabled.)

Before running:
  1. godot --headless --path . -s tools/bake_world_for_unreal.gd   (writes towns.json)
  2. Import art/fbx/*.fbx into /Game/Art/Models/
  3. Import the Landscape from export/unreal (see docs/PORTING_UE5.md section 4)

Not yet run against a real UE project: if meshes come in turned 90 or 180
degrees, change MESH_YAW_OFFSET below and run it again (it clears its own
folder first).
"""
import json
import os

import unreal

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TOWNS_JSON = os.path.join(REPO, "export", "unreal", "towns.json")
MESH_FOLDER = "/Game/Art/Models"
OUTLINER_FOLDER = "Towns"
MESH_YAW_OFFSET = 0.0   # degrees, added to every placement


def main():
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    for a in actors.get_all_level_actors():
        if str(a.get_folder_path()).startswith(OUTLINER_FOLDER):
            actors.destroy_actor(a)

    with open(TOWNS_JSON, "r", encoding="utf-8") as f:
        towns = json.load(f)

    cache = {}
    placed = 0
    for town in towns:
        folder = "%s/%s" % (OUTLINER_FOLDER, town["Name"])
        for p in town["Placements"]:
            name = p["Mesh"]
            if name not in cache:
                cache[name] = unreal.load_asset("%s/%s.%s" % (MESH_FOLDER, name, name))
            mesh = cache[name]
            if mesh is None:
                unreal.log_warning("Missing mesh %s, import art/fbx first" % name)
                continue
            x, y, z = p["Location_cm"]
            rot = unreal.Rotator(roll=0.0, pitch=0.0, yaw=p["Yaw_deg"] + MESH_YAW_OFFSET)
            actor = actors.spawn_actor_from_object(mesh, unreal.Vector(x, y, z), rot)
            actor.set_actor_label("%s_%s" % (town["Name"], name))
            actor.set_folder_path(folder)
            placed += 1
    unreal.log("Placed %d meshes in %d towns" % (placed, len(towns)))


main()
