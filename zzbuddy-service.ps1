# Keep a dedicated parent process for each service started by this checkout.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Start', 'Run', 'Stop')][string] $Action,
    [ValidateSet('Desktop', 'Web', 'Backend', 'Ollama')][string] $Service
)

$ErrorActionPreference = 'Stop'
if ($Action -ne 'Stop' -and -not $Service) { throw 'A service name is required.' }

if ($Action -eq 'Run') {
    switch ($Service) {
        'Desktop' {
            $desktop = Join-Path $PSScriptRoot 'desktop'
            # This is the interactive pet window. Keep its hidden parent alive.
            Start-Process -FilePath $env:GODOT_EXE -ArgumentList ('--path "{0}"' -f $desktop) -WorkingDirectory $desktop -Wait
        }
        'Web' {
            Set-Location -LiteralPath (Join-Path $PSScriptRoot 'server\web')
            & npm.cmd run dev
        }
        'Backend' {
            Set-Location -LiteralPath (Join-Path $PSScriptRoot 'server')
            & air.exe
        }
        'Ollama' {
            $env:OLLAMA_HOST = "127.0.0.1:$env:OLLAMA_PORT"
            & $env:OLLAMA_EXE serve
        }
    }
    return
}

$launcher = Join-Path $PSHOME 'powershell.exe'
$session = [System.Diagnostics.Process]::GetCurrentProcess().SessionId
$parents = Get-CimInstance -ClassName Win32_Process -Filter "Name='powershell.exe' AND SessionId=$session"
$names = if ($Action -eq 'Stop') { 'Desktop', 'Web', 'Backend', 'Ollama' } else { $Service }
foreach ($name in $names) {
    $arguments = '-NoProfile -NonInteractive -File "{0}" -Action Run -Service {1}' -f $PSCommandPath, $name
    $owned = @($parents | Where-Object {
        $_.SessionId -eq $session -and $_.ExecutablePath -eq $launcher -and $_.CommandLine -and
        ($_.CommandLine.Trim() -eq ('"{0}" {1}' -f $launcher, $arguments) -or $_.CommandLine.Trim() -eq "$launcher $arguments")
    })
    if ($Action -eq 'Start') {
        if (-not $owned.Count) {
            Start-Process -FilePath $launcher -ArgumentList $arguments -WorkingDirectory $PSScriptRoot -WindowStyle Hidden
        }
        continue
    }

    if (-not $owned.Count) {
        Write-Host "  $name - no matching project launcher"
    }
    foreach ($parent in $owned) {
        $process = Get-Process -Id $parent.ProcessId -ErrorAction SilentlyContinue
        if (-not $process) { continue }
        try {
            # Hold an open handle and reject PIDs recycled since the CIM snapshot.
            $null = $process.Handle
            if ($process.HasExited) { continue }
            if (-not $parent.CreationDate -or [Math]::Abs(($process.StartTime - $parent.CreationDate).TotalMilliseconds) -ge 1) {
                throw "Could not verify the $name launcher. Skipping."
            }
            Write-Host "  Stopping $name launcher and children"
            & "$env:SystemRoot\System32\taskkill.exe" /PID $process.Id /T /F
            if ($LASTEXITCODE -ne 0) { throw "Could not stop the $name launcher." }
        } finally {
            $process.Dispose()
        }
    }
}
