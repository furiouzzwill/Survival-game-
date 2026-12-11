# Roadmap

## M0: Foundation ✅ (this commit)
- Seeded 8 km world: 8 biomes, ~40 towns, The Burn + military checkpoints, coast spawns
- Terrain streaming, trees/rocks/bushes, building pads, ocean
- Day/night, 6 weather states, 3 seasons, rain/snow/lightning, fog
- Survival model: food, water, blood, bleeding, body temp, wetness, stamina, infection
- Inventory with weight, equipment slots, clothing warmth, backpacks, firearms + reload
- Infected AI (sight, hearing, noise, director), town loot + respawn
- Dedicated server, co-op hosting, PvP rule, character persistence
- 25 Blender-made models (script-generated), HUD, inventory, menus
- Unreal handoff: DataTable-shaped data, Landscape bake, porting guide

## M1: Feels like survival
- [ ] Audio: footsteps per surface, gunshots with distance falloff, infected groans, rain/wind/thunder
- [ ] Real animations: rigged survivor/infected (Mixamo or UE Mannequin retarget), first-person arms
- [ ] Containers to search (cupboards, car trunks, crates) in place of loose floor loot
- [ ] Crafting basics: rags from clothes → bandages, campfire (warmth + cooking + boiling water)
- [ ] Drink from ponds/wells (risk of sickness unless boiled)
- [ ] Map + compass UI, town name popups
- [ ] Grid inventory (DayZ/Tarkov style) to replace the list

## M2: A world worth exploring
- [ ] Roads connecting towns, rivers and lakes, bridges
- [ ] More POIs: gas station, police station, hospital (medical loot), farmhouse + barn, military base
- [ ] Season visuals: autumn colors, snow on the ground in winter, footprints in snow
- [ ] Wildlife: deer, wolves (packs at night), bears; hunting + skinning

## M3: Server-grade
- [ ] Network relevancy (only replicate what's near each player)
- [ ] Movement validation / server-side rewind for hits
- [ ] World persistence: dropped items, containers, barricades survive restarts
- [ ] Base building in existing buildings: barricade windows/doors, locks, stashes
- [ ] Admin tools (kick/ban/teleport/spawn), server config UI, wipe scheduling
- [ ] Platform login (Steam/EOS) to replace name-keyed saves

## M4: Infected 2.0
- [ ] Hordes that migrate with weather and time of day
- [ ] Crawlers, armored military infected in The Burn, a rare "screamer" that calls hordes
- [ ] Doors the infected can break

## M5: Unreal Engine 5 port
- [ ] Follow `docs/PORTING_UE5.md` once a stable UE 5.9.x (or later) is out
