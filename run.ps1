# Play the game.
#   -Tour  scripted check: saves screenshots, logs and the audio mix to .\shots
#   -Clip  records a 5 s scripted drive to .\shots\gameplay.avi (and .mp4 if ffmpeg is on PATH)
param([switch]$Tour, [switch]$Clip)
. (Join-Path $PSScriptRoot "tools\godot.ps1")
$godot = Get-Godot -Console
if ($Tour) {
    & $godot --path $PSScriptRoot -- --tour
} elseif ($Clip) {
    $shots = Join-Path $PSScriptRoot "shots"
    New-Item -ItemType Directory -Force $shots | Out-Null
    $avi = Join-Path $shots "gameplay.avi"
    & $godot --path $PSScriptRoot --write-movie $avi --resolution 1280x720 --fixed-fps 60 -- --clip
    if (Get-Command ffmpeg -ErrorAction SilentlyContinue) {
        $mp4 = Join-Path $shots "gameplay.mp4"
        & ffmpeg -y -loglevel error -i $avi -c:v libx264 -pix_fmt yuv420p -crf 20 -preset slow -c:a aac -b:a 160k -movflags +faststart $mp4
        Write-Host "Saved $mp4"
    } else {
        Write-Host "Saved $avi"
    }
} else {
    & $godot --path $PSScriptRoot
}
