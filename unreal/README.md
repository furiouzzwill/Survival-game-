# Unreal port (not started)

The Unreal Engine 5 project will live here (`unreal/SurvivalGame/`). Godot ignores
this folder (`.gdignore`).

Read `docs/PORTING_UE5.md` first: class map, networking map, DataTable structs,
landscape import values and the porting order.

- `Scripts/place_towns.py`: Editor Python that places all town buildings from
  `export/unreal/towns.json` (produced by `tools/bake_world_for_unreal.gd`).
