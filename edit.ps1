# Open the project in the Godot editor (Terrain3D sculpt/paint tools appear when Terrain3D is selected).
. (Join-Path $PSScriptRoot "tools\godot.ps1")
& (Get-Godot) --path $PSScriptRoot --editor
