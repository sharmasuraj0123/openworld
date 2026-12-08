<#
.SYNOPSIS
  One-time setup: downloads Godot and the two GDExtension add-ons (pinned versions,
  SHA-256 verified), installs them, and runs Godot's first import.

.PARAMETER EffekseerEditor
  Also install the Effekseer desktop editor (for authoring new effects) into .tools\effekseer.

.PARAMETER RebuildWorld
  Regenerate the island instead of using the terrain data committed to the repo.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\setup.ps1
#>
param([switch]$EffekseerEditor, [switch]$RebuildWorld)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$root = $PSScriptRoot
$tools = Join-Path $root ".tools"
$cache = Join-Path $tools "downloads"
New-Item -ItemType Directory -Force $cache | Out-Null
# Keep Godot from scanning the downloaded engine/editor folders as project files.
Set-Content -Path (Join-Path $tools ".gdignore") -Value "" -Encoding ascii

$packages = @{
    Godot = @{
        Url    = "https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_win64.exe.zip"
        Sha256 = "731980f9608d61333e5baf54a2ef17210acc7a538446c0cb9969f002aca1e953"
    }
    Terrain3D = @{
        Url    = "https://github.com/TokisanGames/Terrain3D/releases/download/v1.1.0-stable/Terrain3D_v1.1.0-stable.zip"
        Sha256 = "51b78bc758f5759cbc8eaaab14e5cf4e8661717e265fdd760f5abf945f15b243"
    }
    Effekseer = @{
        Url    = "https://github.com/effekseer/EffekseerForGodot4/releases/download/1.80.5.1/EffekseerForGodot4-180_5_1.zip"
        Sha256 = "1a4987f748156b4707659e9b96b9e28dad42614e2862dc63ec0da8408e089cb6"
    }
    EffekseerEditor = @{
        Url    = "https://github.com/effekseer/Effekseer/releases/download/1808/Effekseer1.80.8Win.zip"
        Sha256 = "99a61cd6dae02a63a2025e615e73f0c8f63683e9c141539bc0ab25b6f0b64c45"
    }
}

function Get-Package([string]$name) {
    $p = $packages[$name]
    $file = Join-Path $cache ([IO.Path]::GetFileName($p.Url))
    $ok = (Test-Path $file) -and ((Get-FileHash $file -Algorithm SHA256).Hash -ieq $p.Sha256)
    if (-not $ok) {
        Write-Host "  downloading $([IO.Path]::GetFileName($p.Url)) ..."
        & curl.exe -sSL --fail --retry 3 -o $file $p.Url
        if ($LASTEXITCODE -ne 0) { throw "Download failed: $($p.Url)" }
        $hash = (Get-FileHash $file -Algorithm SHA256).Hash
        if ($hash -ine $p.Sha256) {
            Remove-Item $file -Force
            throw "Checksum mismatch for $name (got $hash). Refusing to install."
        }
    } else {
        Write-Host "  using cached $([IO.Path]::GetFileName($file))"
    }
    return $file
}

function Expand-Fresh([string]$zip) {
    $dest = Join-Path $tools ("extract_" + [IO.Path]::GetFileNameWithoutExtension($zip))
    if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }
    Expand-Archive -Path $zip -DestinationPath $dest -Force
    return $dest
}

function Install-Addon([string]$extracted, [string]$addonName) {
    $src = Get-ChildItem -Path $extracted -Directory -Recurse -Filter $addonName |
        Where-Object { $_.Parent.Name -eq "addons" } | Select-Object -First 1
    if (-not $src) { throw "addons/$addonName not found in package" }
    $dst = Join-Path $root "addons\$addonName"
    if (Test-Path $dst) { Remove-Item $dst -Recurse -Force }
    New-Item -ItemType Directory -Force (Join-Path $root "addons") | Out-Null
    Copy-Item $src.FullName $dst -Recurse
    Remove-Item $extracted -Recurse -Force
}

Write-Host "[1/4] Godot 4.7.2"
if ($env:GODOT -and (Test-Path $env:GODOT)) {
    Write-Host "  using `$env:GODOT = $env:GODOT"
} else {
    $godotDir = Join-Path $tools "godot"
    if (-not (Test-Path (Join-Path $godotDir "Godot_v4.7.2-stable_win64_console.exe"))) {
        $x = Expand-Fresh (Get-Package "Godot")
        if (Test-Path $godotDir) { Remove-Item $godotDir -Recurse -Force }
        Move-Item $x $godotDir
    } else {
        Write-Host "  already installed"
    }
}

Write-Host "[2/4] Terrain3D 1.1.0 and Effekseer for Godot 1.80.5"
Install-Addon (Expand-Fresh (Get-Package "Terrain3D")) "terrain_3d"
Install-Addon (Expand-Fresh (Get-Package "Effekseer")) "effekseer"

if ($EffekseerEditor) {
    Write-Host "  Effekseer editor 1.80.8"
    $edDir = Join-Path $tools "effekseer"
    $x = Expand-Fresh (Get-Package "EffekseerEditor")
    if (Test-Path $edDir) { Remove-Item $edDir -Recurse -Force }
    Move-Item $x $edDir
}

. (Join-Path $root "tools\godot.ps1")
$godot = Get-Godot -Console

if ($RebuildWorld) {
    Write-Host "[3/4] Regenerating the island"
    & (Join-Path $root "build.ps1")
} else {
    Write-Host "[3/4] Using committed island data (world/terrain)"
}

Write-Host "[4/4] First import (registers add-ons, imports textures and effects)"
# Run Godot as its own process: Windows PowerShell turns harmless stderr warnings into terminating
# errors when native output is redirected. Output goes to .tools\import.log instead.
$log = Join-Path $tools "import.log"
function Invoke-GodotImport([int]$pass) {
    $p = Start-Process -FilePath $godot -ArgumentList @("--headless", "--path", "`"$root`"", "--import") `
        -NoNewWindow -Wait -PassThru -RedirectStandardOutput "$log.$pass.out" -RedirectStandardError "$log.$pass.err"
    if ($p.ExitCode -ne 0) { throw "Godot import pass $pass failed (exit $($p.ExitCode)). See $log.$pass.err" }
}
# Two passes: the first discovers the GDExtensions, the second imports with their importers active.
Invoke-GodotImport 1
Invoke-GodotImport 2
if (-not (Test-Path (Join-Path $root ".godot\extension_list.cfg"))) { throw "Godot import did not register the add-ons." }
$effects = @(Get-ChildItem (Join-Path $root ".godot\imported") -Filter "*.efkefc-*" -ErrorAction SilentlyContinue).Count
if ($effects -eq 0) { throw "Effekseer effects were not imported. See $log.2.err" }
Write-Host "  imported $effects effects"

Write-Host ""
Write-Host "Setup complete. Play with .\run.ps1, edit with .\edit.ps1"
