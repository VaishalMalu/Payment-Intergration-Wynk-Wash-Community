# Clears stale Flutter CLI locks and starts the app on Chrome.
# Run manually:  powershell -ExecutionPolicy Bypass -File scripts/flutter-run.ps1

$ErrorActionPreference = 'Stop'

function Get-FlutterRoot {
    if ($env:FLUTTER_ROOT -and (Test-Path $env:FLUTTER_ROOT)) {
        return $env:FLUTTER_ROOT
    }

    $flutterCmd = Get-Command flutter -ErrorAction SilentlyContinue
    if ($flutterCmd) {
        return (Resolve-Path (Join-Path (Split-Path $flutterCmd.Source -Parent) '..')).Path
    }

    return $null
}

$flutterRoot = Get-FlutterRoot
if ($flutterRoot) {
    $lockFile = Join-Path $flutterRoot 'bin\cache\flutter.bat.lock'
    if (Test-Path $lockFile) {
        Write-Host 'Removing stale Flutter lock file...'
        Remove-Item $lockFile -Force -ErrorAction SilentlyContinue
    }
}

$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
$env:CI = 'true'

Set-Location $PSScriptRoot\..

Write-Host 'Fetching dependencies...'
flutter pub get
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host 'Starting Flutter on Chrome (port 8080)...'
flutter run -d chrome --web-port=8080
