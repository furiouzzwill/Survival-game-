# SURVIVAL (working title)

Open-world zombie survival on persistent servers: an 8 km map with biomes,
real weather and seasons, infected that hunt by sight *and* sound, co-op and PvP.
Inspired by DayZ, built to go further. Prototype in **Godot 4.7**, structured to
port to **Unreal Engine 5**.

![In-game](docs/images/screenshot.png)

## What's in it (M0)

- **World:** seeded 8.2 × 8.2 km map. Snowy mountains in the north, pine forest,
  forest, farmland, swamps, a south/east coastline, and **The Burn**: firebombed
  zones with military checkpoints. About 40 named towns. Server and clients build
  the identical world from the seed.
- **Weather & time:** day/night, Clear / Overcast / Fog / Rain / Thunderstorm / Snow,
  and seasons (Late Summer → Autumn → Winter). Weather changes temperature,
  visibility and how far noise carries.
- **Survival:** food, water, blood and bleeding, body temperature, wetness,
  stamina, and infection from bites (antibiotics or you turn).
- **Gear:** weight-based inventory, clothing warmth and waterproofing, backpacks,
  melee weapons, pistol and rifle with magazines and reloads.
- **Infected:** walkers, runners, brutes. Sight cones, hearing, groans that call
  others, faster at night. A director keeps the population right around every player.
- **Loot:** towns wake up as you approach, roll tiered loot into buildings, and
  respawn it later.
- **Multiplayer:** dedicated servers or co-op hosting, up to 32 players, PvP on/off
  rule, server-authoritative combat and loot, characters saved on the server.
- **Assets:** 25 low-poly models made in Blender from a script (`art/blender/`).
- **Unreal-ready:** data in DataTable format, a Landscape heightmap bake of the
  exact map, and a porting guide ([docs/PORTING_UE5.md](docs/PORTING_UE5.md)).

| World (seed 1337) | Starter assets |
|---|---|
| ![map](docs/images/world_map.png) | ![assets](docs/images/asset_sheet.png) |

## Play it

1. Install **Godot 4.7** (standard build; GDScript only, no .NET needed).
2. Open `project.godot` and press **F5**.
3. **Play / Host co-op**: you're the server; friends join with your IP (port 24680,
   UDP, forward it on your router for internet play).

**Dedicated server** (any PC or a Linux box):
```bash
godot --headless --path . -- --server --port=24680 --pvp=on
```
Settings live in `config/server_config.json`. Copy it to the Godot user folder
(`user://server_config.json`) to override per machine.

**Controls:** WASD · Shift sprint · C crouch · Space jump · LMB attack · R reload ·
E pick up · F flashlight · V 1st/3rd person · Tab inventory · Esc menu

## Develop

```bash
godot --headless --path . -s tests/run_tests.gd               # unit tests
godot --path . -- --host --spawn=town --god --hour=20         # spawn by a town at night, invincible
godot --headless --path . -s tools/bake_world_for_unreal.gd   # export the map for Unreal
blender --background --python art/blender/build_assets.py -- --out art/models   # rebuild models
```

More dev flags and the project rules are in [CLAUDE.md](CLAUDE.md).

## Docs

- [docs/GDD.md](docs/GDD.md): design: pillars, world, systems, numbers
- [docs/PORTING_UE5.md](docs/PORTING_UE5.md): Godot → Unreal class map, networking map, DataTable structs, landscape import
- [docs/ROADMAP.md](docs/ROADMAP.md): what's next (audio, animations, crafting, roads, base building, hordes)
