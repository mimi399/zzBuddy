# Rebuild with the Godot 4.6 editor and x86_64-w64-mingw32 GCC.
[CmdletBinding()]
param(
    [string]$Godot = 'Godot_v4.6.1-stable_win64_console.exe',
    [string]$Gcc = 'gcc.exe'
)
$ErrorActionPreference = 'Stop'
$sdk = Join-Path $env:TEMP 'zzbuddy-gdextension-4.6'
[void][IO.Directory]::CreateDirectory($sdk)
Push-Location -LiteralPath $sdk
try {
    & $Godot --headless --dump-gdextension-interface
    if ($LASTEXITCODE -ne 0) { throw 'Could not generate the Godot C interface.' }
    # A fixed preferred base makes separate build paths reproducible. ASLR remains enabled.
    & $Gcc -std=c11 -Os -Wall -Wextra -Werror -shared -static-libgcc -s '-Wl,--no-insert-timestamp,--dynamicbase,--image-base,0x3b2510000' -I $sdk (Join-Path $PSScriptRoot 'buddy_tray.c') -o (Join-Path $PSScriptRoot 'buddy_tray.dll') -luser32
    if ($LASTEXITCODE -ne 0) { throw 'Could not compile buddy_tray.dll.' }
} finally {
    Pop-Location
}
