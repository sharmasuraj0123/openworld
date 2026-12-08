# Open World Prototype

A 2 km island you explore on foot or in a 4x4 truck. Find the 12 light beacons; three sit on the highest summits.
Built with **Godot 4.7.2**, **Terrain3D**, **Jolt Physics**, **Effekseer** and **Recast** navigation.

## Setup (Windows)

Requirements: Windows 10/11, PowerShell 5.1+, a Vulkan-capable GPU, about 400 MB of disk.

```powershell
git clone <this repo> openworld
cd openworld
powershell -ExecutionPolicy Bypass -File .\setup.ps1
```

`setup.ps1` downloads pinned releases from GitHub, checks each SHA-256, and installs them:

| Package | Version | Installed to |
|---|---|---|
| Godot (win64) | 4.7.2-stable | `.tools/godot/` |
| Terrain3D | 1.1.0-stable | `addons/terrain_3d/` |
| Effekseer for Godot 4 | 1.80.5.1 | `addons/effekseer/` |
| Effekseer editor (optional, `-EffekseerEditor`) | 1.80.8 | `.tools/effekseer/` |

It then runs Godot's first import. Downloads are cached in `.tools/downloads/`, so re-running is cheap.
To use a Godot you already have, set `$env:GODOT` to its executable before running the scripts.
Other options: `-RebuildWorld` regenerates the island instead of using the committed terrain data.

## Run

```powershell
.\run.ps1          # play
.\run.ps1 -Tour    # scripted check: walks, drives, collects a beacon, saves screenshots to .\shots
.\edit.ps1         # open in the Godot editor
.\build.ps1        # regenerate the island (overwrites world data)
```

If PowerShell blocks scripts, run once: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`.

On Linux/macOS: install Godot 4.7.2, unzip the Terrain3D and Effekseer releases listed above into `addons/`,
then open the project with `godot --path . --editor` (the `.ps1` helpers are Windows-only).

## Controls

| Key | Action |
|---|---|
| WASD | move / drive |
| Mouse, wheel | look, zoom |
| Shift | sprint |
| Space | jump / handbrake |
| E | enter or exit the truck |
| R | flip the truck upright |
| L | headlights |
| F | firework |
| T | fast time (x60) |
| H | toggle help |
| Esc, F11 | free mouse, fullscreen |

## How the libraries are used

| Library | Where |
|---|---|
| **Jolt Physics** | Godot's built-in 3D engine (`physics/3d/physics_engine="Jolt Physics"`): truck (`VehicleBody3D`), player and villagers (`CharacterBody3D`), terrain heightfield collision. |
| **Terrain3D** | Heightmap, auto-shader (grass/cliff by slope, sand shoreline), foliage instancer (trees, rocks, grass). Data in `world/terrain/`, editable with Terrain3D's tools in the editor. |
| **Effekseer** | Beacon aura, collect fireworks, impact hits, water splash (`scripts/fx.gd`). Effects are CC0 samples in `effects/`. |
| **Recast** | Through Godot's `NavigationServer3D` baker (`scripts/nav_baker.gd`): navmesh from Terrain3D faces plus camp tents; villagers path on it. |

## Project layout

```
main.tscn               scene root; scripts/main.gd wires spawn, camp, villagers, beacons, input, HUD, --tour
scenes/                 player, vehicle, npc, beacon
scripts/                gameplay scripts (player, vehicle, camera_rig, npc, beacon, nav_baker,
                        day_night, hud, water, world_colliders, fx)
tools/build_world.gd    island generator: noise heightmap, control map, foliage, spawn and beacon placement
tools/make_textures.gd  procedural sand and grass-card textures
tools/godot.ps1         finds the Godot binary for the .ps1 helpers
world/                  generated terrain regions, assets, props, world_info.json, colliders.bin
effects/                Effekseer sample effects (CC0)
setup.ps1, run.ps1, edit.ps1, build.ps1
```

## Known limits

- Terrain3D's instancer has no collision. `world_colliders.gd` streams pooled colliders for trees and big
  rocks from `world/colliders.bin`, which only `build_world.gd` writes, so foliage painted by hand in the
  editor renders but isn't solid.
- The navmesh is baked once, 220 m around the camp; villagers stay there.
- Placeholder art: capsule characters, box truck, primitive tents.

## Credits

- Terrain textures: [ambientCG](https://ambientcg.com) Ground037, Rock023 (CC0), via the Terrain3D demo.
- Effects: Effekseer sample effects (CC0).
- Add-ons installed by setup keep their own licenses: Terrain3D (MIT), Effekseer (MIT), Godot (MIT).
