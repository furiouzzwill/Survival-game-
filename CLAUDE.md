# CLAUDE.md: working on this repo

Open-world zombie survival game. Godot 4.7 (GDScript) now, Unreal Engine 5 later.
Read `docs/GDD.md` (design) and `docs/PORTING_UE5.md` (how everything maps to Unreal)
before big changes.

## Run & test

```bash
godot --headless --import --path .                       # after adding/changing assets or class_names
godot --headless --path . -s tests/run_tests.gd          # unit tests, must print "0 failed"
godot --headless --path . -- --server --port=24680       # dedicated server
godot --headless --path . -- --join=127.0.0.1 --name=Bot --autotest=30   # bot client smoke test
godot --path . -- --host --spawn=town --god              # play next to a town, can't die
godot --headless --path . -s tools/bake_world_for_unreal.gd              # Unreal landscape bake
blender --background --python art/blender/build_assets.py -- --out art/models   # rebuild models
```

Dev flags (after `--`): `--server --host --join=IP --port= --name= --seed= --pvp=on|off
--spawn=town --god --hour=17.5 --weather=Fog|Rain|Storm|Snow --season=Winter
--autotest=SECONDS --screenshot=PATH --screenshot_at=SECONDS`

## Rules that keep the Unreal port easy

1. **`core/` stays engine-agnostic**: `RefCounted` classes only, no `Node`, no scene
   tree, no autoloads. Pass data in. Each class names its UE5 equivalent in its header comment.
2. **Data lives in `data/*.json` in DataTable shape**: an array of rows, a unique `Name`,
   and the *same fields on every row* (`test_data_tables_are_unreal_datatable_shaped`
   enforces it). Add a field to every row, then to the C++ struct in `docs/PORTING_UE5.md`.
3. **Server-authoritative.** Clients only request (`server_*` RPCs); the server
   validates range, cooldown, ammo and PvP. Naming: `server_*` / `client_*` /
   `multicast_*` map to `UFUNCTION(Server|Client|NetMulticast)`.
4. **Units are meters** (Godot axes) everywhere, including JSON. Use `Units` to convert
   for Unreal. Never store centimeters.
5. **Assets are `SM_*`, collision hulls `UCX_<Mesh>_NN`** (convex). Models come from
   `art/blender/build_assets.py`; change the script, re-run, commit glb + fbx + blend.
6. Static typing everywhere (`var x: float`, `-> void`). It reads like C++ and catches bugs.
7. When you add a system, add its row to the class map in `docs/PORTING_UE5.md` and a test.

## Layout

```
core/      pure game logic (survival, inventory, weather, loot, data, units)
world/     world generation, terrain streaming, sky/weather visuals, asset loading
actors/    player, infected, world items (+ .tscn with MultiplayerSynchronizers)
systems/   autoloads: GameData, NoiseBus, WeatherService
net/       Net autoload (host/join/handshake), server persistence
main/      Game root (server rules, spawning, towns, director), input bindings
ui/        HUD, inventory, menus (built in code)
data/      DataTable-shaped JSON
config/    server_config.json (override with user://server_config.json)
art/       blender/ (source scripts + .blend), models/ (glb for Godot), fbx/ (for Unreal)
tools/     bake_world_for_unreal.gd
tests/     run_tests.gd
unreal/    future UE5 project + editor scripts (ignored by Godot)
```
