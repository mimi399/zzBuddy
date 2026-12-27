# Build a Windows x64 template from the official Godot 4.6.1 source once.
# Later builds reuse the template and only need the Godot editor.
[CmdletBinding()]
param(
    [string]$Godot = 'godot.exe',
    [string]$GodotSource,
    [string]$SevenZip,
    [ValidatePattern('^[a-zA-Z0-9_-]{0,48}$')][string]$BuildLabel = '',
    [ValidateRange(1, 128)][int]$Jobs = [Math]::Min(12, [Environment]::ProcessorCount)
)
$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$cache = Join-Path $project 'build/templates'
$output = Join-Path $project 'build/windows/compact'
if ($BuildLabel) { $output += "-$BuildLabel" }
$template = Join-Path $cache 'zzBuddy-4.6.1-x86_64.exe'
$exe = Join-Path $output 'zzBuddy.exe'
if (Get-Process -Name zzBuddy -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe }) {
    throw 'The target is running. Use -BuildLabel for a separate output folder.'
}
$notices = 'Godot-LICENSE.txt', 'Godot-COPYRIGHT.txt'
foreach ($folder in $cache, $output) {
    [void][IO.Directory]::CreateDirectory($folder)
    $marker = Join-Path $folder '.gdignore'
    if (-not (Test-Path -LiteralPath $marker)) { [IO.File]::WriteAllText($marker, '') }
}

if ($GodotSource) {
    $source = (Resolve-Path -LiteralPath $GodotSource).Path
    $version = Get-Content -LiteralPath (Join-Path $source 'version.py')
    foreach ($line in 'major = 4', 'minor = 6', 'patch = 1', 'status = "stable"') {
        if ($version -notcontains $line) { throw 'Expected Godot 4.6.1 stable sources.' }
    }
    $options = @(
        'platform=windows', 'target=template_release', 'arch=x86_64', 'production=yes',
        'optimize=size_extra', 'lto=none', 'use_static_cpp=yes', 'disable_3d=yes',
        'disable_navigation_2d=yes', 'disable_physics_2d=yes',
        'vulkan=no', 'd3d12=no', 'opengl3=yes', 'modules_enabled_by_default=no', 'graphite=no'
    )
    # Preserve text shaping, SVG art, imported skins, secure HTTP and the social client.
    $modules = 'gdscript', 'jpg', 'webp', 'svg', 'mbedtls', 'regex', 'websocket',
               'freetype', 'text_server_adv', 'multiplayer', 'jsonrpc'
    foreach ($module in $modules) { $options += "module_$($module)_enabled=yes" }
    Push-Location -LiteralPath $source
    try {
        python.exe -m SCons "-j$Jobs" @options
        if ($LASTEXITCODE -ne 0) { throw 'Template build failed.' }
        & python.exe (Join-Path $PSScriptRoot 'portable-template.py') 'bin/godot.windows.template_release.x86_64.exe' $template --source-root $source
        if ($LASTEXITCODE -ne 0) { throw 'Could not prepare a portable Windows template.' }
        foreach ($notice in $notices) {
            Copy-Item -LiteralPath $notice.Substring(6) -Destination (Join-Path $cache $notice)
        }
    } finally {
        Pop-Location
    }
}
if (-not (Test-Path -LiteralPath $template)) {
    throw 'First run requires -GodotSource and a working MSVC, Python and SCons toolchain.'
}
foreach ($notice in $notices) {
    Copy-Item -LiteralPath (Join-Path $cache $notice) -Destination $output -Force
}
$editorVersion = & $Godot --version | Out-String
if ($editorVersion.Trim() -notlike '4.6.1.stable*') { throw 'Expected the Godot 4.6.1 editor.' }
& $Godot --headless --path $project --export-release 'Windows Compact' $exe | Out-Host
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe)) { throw 'Windows export failed.' }

# Include the native tray extension alongside the executable in both archives.
$trayLibrary = Join-Path $output 'buddy_tray.dll'
if (-not (Test-Path -LiteralPath $trayLibrary)) { throw 'Windows export is missing buddy_tray.dll.' }
$items = @($exe, $trayLibrary) + @($notices | ForEach-Object { Join-Path $output $_ })
$archive = Join-Path $output 'zzBuddy-win64.zip'
Compress-Archive -LiteralPath $items -DestinationPath $archive -CompressionLevel Optimal -Force
if ($SevenZip) {
    $small = Join-Path $output 'zzBuddy-win64.7z'
    $temp = Join-Path $output ("package-" + [Guid]::NewGuid().ToString('N') + ".7z")
    & $SevenZip a -t7z -mx=9 -mmt=2 $temp @items
    if ($LASTEXITCODE -ne 0) { throw '7z compression failed.' }
    & $SevenZip t $temp
    if ($LASTEXITCODE -ne 0) { throw '7z verification failed.' }
    Move-Item -LiteralPath $temp -Destination $small -Force
    Get-Item -LiteralPath $small
}
Get-Item -LiteralPath $exe, $archive
