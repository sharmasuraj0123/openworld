# Play the game.  -Tour runs the scripted check that saves screenshots to .\shots
param([switch]$Tour)
. (Join-Path $PSScriptRoot "tools\godot.ps1")
$godot = Get-Godot -Console
if ($Tour) { & $godot --path $PSScriptRoot -- --tour } else { & $godot --path $PSScriptRoot }
