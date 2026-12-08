# Regenerate the island from scratch (overwrites world/terrain, world/props, world_info.json, colliders.bin).
# Change SEED / sizes at the top of tools/build_world.gd for a different island.
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "tools\godot.ps1")
$godot = Get-Godot -Console
& $godot --headless --path $PSScriptRoot --script res://tools/make_textures.gd
& $godot --headless --path $PSScriptRoot --import
& $godot --headless --path $PSScriptRoot --script res://tools/build_world.gd
& $godot --headless --path $PSScriptRoot --import
