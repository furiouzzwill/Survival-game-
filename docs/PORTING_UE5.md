# Porting to Unreal Engine 5 (5.9 and later)

This project is built in Godot so we can find the fun fast, but every system is
laid out so the move to Unreal is a translation job, not a rewrite. This file is
the map. It's written so an agent (Claude Code in the terminal, or Unreal
Assistant inside the editor) can follow it step by step.

> **UE 5.9 status (Dec 2026):** 5.9 shipped as a *Preview* build for the Epic AI
> MegaJam. Its Unreal Assistant external agents (Claude Code / Codex over the Agent
> Client Protocol), the expanded Unreal MCP toolsets and Python APIs are marked
> **Experimental**. It's fine for trying the port, but move the real project onto
> the first stable 5.9.x (or later) release, and keep this Godot version playable
> until the Unreal one has caught up.

---

## 1. What carries over as-is

| Thing | Where | How it gets into Unreal |
|---|---|---|
| Item, loot, infected, biome, weather and season data | `data/*.json` | Each file is already in **DataTable JSON format** (array of rows, unique `Name`, same fields on every row; `tests/run_tests.gd` enforces this). Create the row structs below, then drag the JSON into the Content Browser and pick the struct. |
| The map | `tools/bake_world_for_unreal.gd` | Bakes the exact same procedural world into a 16-bit Landscape heightmap, one weight map per biome, and every town and building in Unreal coordinates. |
| 3D models | `art/models/*.glb`, `art/fbx/*.fbx`, source in `art/blender/` | Same names (`SM_*`), meters, collision hulls named `UCX_<Mesh>_NN` (Unreal's own convention). |
| Game rules and tuning | `core/*.gd` | Pure logic with no scene-tree access: port line by line into components and subsystems. |
| Network design | `net/`, `actors/` | Server-authoritative, with RPC names that map 1:1 onto UFUNCTION specifiers. |

## 2. Class map

| Godot (this repo) | Unreal 5 | Notes |
|---|---|---|
| `core/survival_model.gd` `SurvivalModel` | `USurvivalComponent : UActorComponent` | Stats become `UPROPERTY(Replicated)`. `tick()` runs in `TickComponent` on the server only (`GetOwnerRole() == ROLE_Authority`). Tuning constants become `UPROPERTY(EditDefaultsOnly)`. |
| `core/inventory_model.gd` `InventoryModel` | `UInventoryComponent` | Stacks become `TArray<FInventoryStack>` in a `FFastArraySerializer`. Equipment becomes `TMap<FName, FInventoryStack>` (or one property per slot). |
| `core/weather_model.gd` `WeatherModel` | `AWeatherManager` (replicated actor) or `UWorldSubsystem` plus a replicated state actor | Same state machine. Replicate `State`, `PrevState`, `Blend`, `TimeOfDay`, `Day`, `SeasonIndex`, `Wind*`. |
| `core/loot_roller.gd` | `ULootLibrary : UBlueprintFunctionLibrary` | Use `FRandomStream` in place of `RandomNumberGenerator`. |
| `core/data_registry.gd`, `systems/game_data.gd` | DataTable assets + `UGameDataSubsystem : UGameInstanceSubsystem` | `FindRow<FItemRow>(Name, Context)`. |
| `core/units.gd` | `SurvivalUnits.h` (static inline helpers) | See section 5. |
| `world/world_generator.gd` | **Baked**: Landscape + PCG | Bake once (section 4). Towns come from `towns.json` (`unreal/Scripts/place_towns.py`); foliage becomes PCG graphs that read the biome weight layers. |
| `world/terrain_streamer.gd`, `terrain_chunk.gd` | World Partition + Landscape | Delete them. Unreal streams for you. |
| `world/sky_controller.gd` | `BP_Sky`: SkyAtmosphere, DirectionalLight (sun + moon), ExponentialHeightFog, VolumetricCloud, Niagara rain/snow | Reads `AWeatherManager`. Lumen handles night ambient light. |
| `world/asset_library.gd` | `TSoftObjectPtr<UStaticMesh>` columns in the DataTables | `Model` columns hold the `SM_*` name. Point them at the imported assets. |
| `actors/player/player.gd` `Player` | `ASurvivorCharacter : ACharacter`, `ASurvivorPlayerController`, Enhanced Input | `UCharacterMovementComponent` gives server-authoritative movement **with client prediction**, an upgrade over the prototype (which trusts the client's position). |
| `actors/infected/infected.gd` `Infected` | `AInfectedCharacter` + `AInfectedAIController` + `UAIPerceptionComponent` (Sight + Hearing) + StateTree | States `IDLE/WANDER/INVESTIGATE/CHASE/ATTACK/DEAD` become StateTree states. For big hordes, look at Mass / Mass Characters (Experimental in 5.9). |
| `actors/loot/world_item.gd` `WorldItem` | `AWorldItem : AActor` (`bReplicates = true`) | `ItemId` + `Qty` + `Ammo` replicated; interaction via an `IInteractable` interface. |
| `systems/noise_bus.gd` | `UAISense_Hearing::ReportNoiseEvent(World, Location, Loudness, Instigator, MaxRange)` | Multiply MaxRange by the weather's `NoiseMasking`, exactly as here. |
| `systems/weather_service.gd` | `AWeatherManager` replication | Server ticks, clients interpolate. |
| `net/network_manager.gd` | `ASurvivalGameMode::PreLogin / PostLogin`, `AGameSession` | Version and name checks move to `PreLogin`. |
| `net/server_persistence.gd` | `USaveGame` written by the GameMode (or a backend) | Key players by platform ID (EOS/Steam), not by name. |
| `main/game.gd` `Game` | `ASurvivalGameMode` (spawning, towns, infected director, loot) + `ASurvivalGameState` | Every `server_*` function in `game.gd` is GameMode logic. |
| `main/input_setup.gd` | Enhanced Input: one `IA_*` per action, `IMC_Default` | Same action names. |
| `ui/hud.gd`, `ui/main_menu.gd` | UMG `WBP_HUD`, `WBP_MainMenu` (MVVM view models bound to the components) | |

## 3. Networking map

| Godot | Unreal |
|---|---|
| `MultiplayerSpawner` + `add_child(node, true)` on the server | `GetWorld()->SpawnActor<>()` on the server, actor has `bReplicates = true` |
| `MultiplayerSynchronizer`, `replication_mode = ALWAYS` | `UPROPERTY(Replicated)` + `DOREPLIFETIME` |
| `replication_mode = ON_CHANGE` | `UPROPERTY(ReplicatedUsing = OnRep_X)` |
| `spawn = true` properties | Values set before `FinishSpawning` / `ExposeOnSpawn` (sent with the initial bunch) |
| `set_multiplayer_authority(peer)` on the player | The PlayerController possesses the pawn (autonomous proxy) |
| `server_*` RPC (`@rpc("any_peer")` + sender check) | `UFUNCTION(Server, Reliable, WithValidation)` |
| `client_*` RPC (`rpc_id(owner, ...)`) | `UFUNCTION(Client, Reliable)` |
| `multicast_*` RPC | `UFUNCTION(NetMulticast, Unreliable)` |
| *(not done yet)* visibility filtering | `NetCullDistanceSquared`, Iris / Replication Graph spatial grid |

The trust boundary stays where it is: clients only *ask* (`server_attack`,
`server_interact`, `server_use_item`...), and the server checks distance,
cooldowns, ammo and PvP rules. Keep it that way in C++.

## 4. Bringing the map across

```bash
godot --headless --path . -s tools/bake_world_for_unreal.gd -- --seed=1337 --res=2017
```

That writes to `export/unreal/` (git-ignored, regenerate any time):

- `Heightmap_2017.r16`: in Landscape Mode go to **New > Import from File** and use the
  **Location** and **Scale** from `landscape_import.json` (8192 m map = X/Y scale
  `406.35`, Z scale `200`, location `(-409600, -409600, 0)`).
- `Weight_<Biome>.png`: create one Landscape paint layer per biome (`Ocean`, `Beach`,
  `Farmland`, `Forest`, `PineForest`, `Swamp`, `Mountain`, `TheBurn`) and import
  each mask into its layer. Your landscape material, PCG foliage and audio can then
  key off the layer.
- `towns.json`: every building and car wreck in centimeters with Unreal yaw.
  `unreal/Scripts/place_towns.py` spawns them in the open level (run it from
  **Tools > Execute Python Script**).
- Sea level is Z = 0. Add the Water plugin's Ocean or a plane there.

Orientation: image column = Unreal +X (north), image row = Unreal +Y (east).

## 5. Units and axes

| | Godot | Unreal |
|---|---|---|
| Length | meters | centimeters (×100) |
| Up | +Y | +Z |
| Forward | −Z | +X |
| Right | +X | +Y |
| Handedness | right | left |

```cpp
// SurvivalUnits.h: mirrors core/units.gd
inline FVector GodotToUnreal(const FVector& G) { return FVector(-G.Z, G.X, G.Y) * 100.0; }
inline FVector UnrealToGodot(const FVector& U) { return FVector(U.Y, U.Z, -U.X) / 100.0; }
inline float GodotYawToUnrealYawDeg(float YawRad) { return -FMath::RadiansToDegrees(YawRad); }
```

Gameplay numbers in `data/*.json` are in meters and m/s (`Range`, `NoiseRadius`,
`SightRange`, `WalkSpeed`...). Convert them **once**, in the code that reads them
(`Row->Range * 100.f`), and keep the JSON in meters so both engines share it.

## 6. DataTable row structs

UE's JSON importer matches fields by name. Colors are hex strings in the JSON,
so keep them as `FString` and convert with `FColor::FromHex()` at runtime.

```cpp
// Source/SurvivalGame/Data/SurvivalDataTypes.h
#pragma once
#include "CoreMinimal.h"
#include "Engine/DataTable.h"
#include "SurvivalDataTypes.generated.h"

USTRUCT(BlueprintType)
struct FItemRow : public FTableRowBase
{
    GENERATED_BODY()
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FText DisplayName;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Category;      // Food, Drink, Medical, Weapon, Ammo, Clothing
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FString Description;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Weight = 0.1f; // kg
    UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 MaxStack = 1;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Model;         // SM_* asset name
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Hunger = 0.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Thirst = 0.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Health = 0.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Blood = 0.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Infection = 0.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) bool StopsBleeding = false;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FName EquipSlot;     // None, Hands, Torso, Head, Back
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Warmth = 0.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Waterproof = 0.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Capacity = 0.f;  // kg added (backpacks)
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FName WeaponType;    // None, Melee, Firearm
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Damage = 0.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Range = 0.f;   // meters
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float FireRate = 0.f; // attacks per second
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FName AmmoItem;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 MagSize = 0;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float NoiseRadius = 0.f; // meters
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float BleedChance = 0.f;
};

USTRUCT(BlueprintType)
struct FLootEntry
{
    GENERATED_BODY()
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Item;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Weight = 1.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 MinQty = 1;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 MaxQty = 1;
};

USTRUCT(BlueprintType)
struct FLootTableRow : public FTableRowBase
{
    GENERATED_BODY()
    UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 Tier = 1;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 RollsMin = 1;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 RollsMax = 2;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) TArray<FLootEntry> Entries;
};

USTRUCT(BlueprintType)
struct FInfectedRow : public FTableRowBase
{
    GENERATED_BODY()
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FText DisplayName;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Health = 100.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float WalkSpeed = 1.1f;   // m/s
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float ChaseSpeed = 3.4f;  // m/s
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float SightRange = 38.f;  // m
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float SightAngleDeg = 120.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float HearingMultiplier = 1.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float AttackDamage = 14.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float AttackRange = 1.7f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float AttackCooldown = 1.4f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float BleedChance = 0.3f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float InfectChance = 0.12f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Scale = 1.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float SpawnWeight = 1.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float NightSpawnWeight = 1.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FName Model;
};

USTRUCT(BlueprintType)
struct FBiomeRow : public FTableRowBase
{
    GENERATED_BODY()
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FText DisplayName;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FString GroundColor;     // "#rrggbb"
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FString GroundColorAlt;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float TempOffsetC = 0.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float TreeDensity = 0.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) TArray<FName> TreeModels;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float RockDensity = 0.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float BushDensity = 0.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float InfectedPerKm2 = 6.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float TownChance = 0.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FName LootTable;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FString MapColor;
};

USTRUCT(BlueprintType)
struct FWeatherTransition
{
    GENERATED_BODY()
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FName To;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Weight = 1.f;
};

USTRUCT(BlueprintType)
struct FWeatherRow : public FTableRowBase
{
    GENERATED_BODY()
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FText DisplayName;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float MinDurationMin = 60.f;   // in-game minutes
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float MaxDurationMin = 180.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float TempModC = 0.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float WindMin = 0.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float WindMax = 4.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Precipitation = 0.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float FogDensity = 0.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float CloudCover = 0.1f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Visibility = 1.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float NoiseMasking = 1.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) bool Lightning = false;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) TArray<FWeatherTransition> Transitions;
};

USTRUCT(BlueprintType)
struct FWeatherBias
{
    GENERATED_BODY()
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FName State;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float Multiplier = 1.f;
};

USTRUCT(BlueprintType)
struct FSeasonRow : public FTableRowBase
{
    GENERATED_BODY()
    UPROPERTY(EditAnywhere, BlueprintReadOnly) FText DisplayName;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) int32 LengthDays = 7;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float DayTempC = 22.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) float NightTempC = 12.f;
    UPROPERTY(EditAnywhere, BlueprintReadOnly) TArray<FWeatherBias> WeatherBias;
};
```

## 7. Models

- Import `art/fbx/*.fbx` (best for collision: Unreal's FBX importer reads `UCX_`
  hulls as simple collision) or `art/models/*.glb` (Interchange glTF) into
  `/Game/Art/Models/`. If an import ignores the `UCX_` meshes, set the building to
  **Collision Complexity: Use Complex Collision As Simple**.
- Characters (`SM_Survivor`, `SM_Infected`) are prototype stand-ins built from
  separate limbs. In Unreal, use a skinned mesh on the UE5 Mannequin skeleton and
  retarget animations. Keep the names.
- To change or add models, edit `art/blender/build_assets.py` and re-run it. It
  re-exports both glb and fbx and saves `art/blender/survival_assets.blend`.

## 8. Using UE 5.9's AI tools for the port

1. Create a **C++** project from the Third Person template in `unreal/SurvivalGame/`.
2. Enable: Enhanced Input, StateTree, AI Module, PCG, Water, Python Editor Script Plugin.
3. In Editor Preferences, turn on Unreal Assistant's **External Agents**
   (Experimental) and connect Claude Code. Point the Assistant's **Knowledge Base**
   at this repo's `docs/` folder so it reads this file, `GDD.md` and the class map.
4. Port in this order. Each step is playable on its own:
   1. `SurvivalDataTypes.h` (section 6) and import the DataTables.
   2. Landscape from the bake (section 4), then `place_towns.py`.
   3. `UGameDataSubsystem`, `USurvivalComponent`, `UInventoryComponent`, with unit
      tests that mirror `tests/run_tests.gd`. Keep the same numbers so the two
      builds behave the same.
   4. `ASurvivorCharacter` (movement, camera, interact, attack RPCs), `AWorldItem`.
   5. `AWeatherManager` and `BP_Sky`.
   6. `AInfectedCharacter` (AI Perception: Sight + Hearing, StateTree).
   7. `ASurvivalGameMode`: town activation, loot respawn, infected director, saves.
   8. UMG HUD, inventory and menus.
5. A prompt that works well for each step: *"Port `core/survival_model.gd` to
   `USurvivalComponent` following docs/PORTING_UE5.md sections 2 and 5. Same fields,
   same constants, server-only tick, replicated stats. Add an automation test that
   mirrors test_bleeding_and_bandage and test_cold_and_clothing."*
