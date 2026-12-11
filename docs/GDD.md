# Game Design (living document)

**Working title:** SURVIVAL (rename it any time; the title only appears in
`project.godot` and the main menu).

**One line:** an open-world zombie survival game on persistent servers, where the
weather and the seasons are as dangerous as the infected and the other players.

## Why this, and why now

DayZ proved the formula (wash up on a coast, gear up, trust no one), but players
keep asking for the same things: weather that matters, a world that changes over a
server's life, infected that react to more than line of sight, and bases that
aren't floating walls in a field. Those four gaps are the design pillars.

## Pillars

1. **Weather is a threat and a tool.** Cold, wet and wind drain you. But a storm
   also covers your footsteps and gunshots (`NoiseMasking`), and fog blinds the
   infected as much as it blinds you (`Visibility`). Good players loot during
   thunderstorms.
2. **Seasons per server wipe.** A server starts in Late Summer, rolls into Autumn,
   and Winter holds until the wipe. Food gets scarcer and nights deadlier as the
   cycle goes on, so the world itself pushes toward an endgame.
3. **Noise is the stealth stat.** Everything makes noise: sprinting, fighting,
   gunshots. Infected hear it, groan, and pull others in. Crouch-walking is nearly
   silent; a rifle shot rings across the valley (160 m).
4. **Fortify, don't float** *(planned)*. Base building happens inside the world's
   existing buildings: barricade doors and windows, lock a cabin, stash in a cellar.
5. **Risk gradient.** Fresh spawns land on the south coast with almost nothing.
   The best loot is inland, at the military checkpoints in **The Burn**.

## Core loop

Spawn on the coast → scavenge a town → manage food, water, warmth and wounds →
move inland as gear improves → fight or avoid other players → risk The Burn for
military loot → survive the season, or die and wash up on the coast again.

## World

- 8.2 × 8.2 km (config `WorldSizeMeters`), generated from a seed. Every machine
  builds the same world from it, so terrain never crosses the network.
- North: a snowy mountain range ringed by pine forest. Middle: farmland, forest,
  swamps. South and east: coastline and ocean.
- **Towns** (≈40 per map, procedurally named, e.g. *Coldcreek*, *Stonewood*):
  cabins with loot spots, car wrecks.
- **The Burn:** firebombed quarantine zones, ash ground and dead trees. They hold
  **military checkpoints** (tents, crates) with Tier 3 loot and twice the infected.

| Biome | Temp | Trees | Infected/km² | Loot table |
|---|---|---|---|---|
| Coast | +1 °C | — | 5 | Coastal (tier 1) |
| Farmland | +1 °C | sparse oak | 8 | Farm |
| Forest | 0 | oak, pine | 5 | Wilderness |
| Pine Forest | −3 °C | pine | 4 | Wilderness |
| Swamp | +2.5 °C | dead, oak | 10 | Wilderness |
| Mountains | −6 °C (plus altitude) | sparse pine | 2 | Wilderness |
| The Burn | +1.5 °C | dead | 16 | Military (tier 3) |

All of it lives in `data/biomes.json`.

## Time, weather and seasons

- Day/night cycle at 8× speed by default (a full day is 3 real hours). Nights are
  dark: the flashlight (F) matters, and other players can see yours.
- Weather states: Clear, Overcast, Fog, Rain, Thunderstorm, Snow. Each lasts a
  random time, then transitions by weight (`data/weather.json`), biased by season
  (`data/seasons.json`). Rain turns to snow below ~1.5 °C.
- Air temperature = season curve (coldest 04:00, warmest 16:00) + weather + biome
  offset − altitude lapse (6.5 °C per km).

## The survivor (`core/survival_model.gd`)

| Stat | Drains from | Fix |
|---|---|---|
| Food | time, effort, cold | cans, fruit, chocolate |
| Water | time, effort, heat | bottles, soda |
| Blood | open wounds (per wound) | bandage stops bleeding, blood bag |
| Body temp | wind, wet clothes, cold air | clothing (Warmth), shelter, moving |
| Wetness | rain/snow | rain coat (Waterproof), roofs |
| Stamina | sprinting | rest |
| Infection | bites (chance per hit) | antibiotics before it reaches 100 |

Health falls when you're starving, dehydrated, low on blood, hypothermic or deep
into infection, and slowly regenerates when you're fed, watered and warm.
Death drops everything on the ground where you fell.

## The infected (`actors/infected/infected.gd`, `data/infected.json`)

- **Walker** (common), **Runner** (fast, more common at night), **Brute** (slow, tanky).
- Sight: a cone with line of sight. Range shrinks in fog and at night, and halves
  if you're crouched.
- Hearing: reacts to NoiseBus events within range × HearingMultiplier.
- Groans when it spots you, which pulls nearby infected in.
- States: Idle → Wander → Investigate (noise) → Chase → Attack. Night makes them
  15% faster.
- The director keeps a believable population around each player (biome density,
  towns, night) and despawns the ones nobody is near.

## Loot (`data/loot_tables.json`)

Towns wake up when a player is within ~230 m: loot rolls into each building's loot
spots and a few residents shamble around. When nobody has been near for 2 minutes,
the town packs away and remembers what was left. Loot respawns after
`LootRespawnMinutes` (30).

## Multiplayer

- One authoritative server (dedicated, or a player hosting co-op), up to 32
  players by default, ENet/UDP.
- `PvpEnabled` server rule (config or `--pvp=off`). PvE servers block
  player-on-player damage.
- Characters persist on the server: log out in the woods, log back in there with
  the same gear.
- Clients can only *ask* (attack, pick up, use, drop). The server checks range,
  cooldowns, ammo and rules.

## Controls

WASD move · Shift sprint · C crouch · Space jump · Mouse look · LMB attack/shoot ·
R reload · E pick up · F flashlight · V first/third person · Tab inventory · Esc menu
