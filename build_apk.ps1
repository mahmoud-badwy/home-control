# Run from PowerShell: powershell -ExecutionPolicy Bypass -File .\build_apk.ps1
# Creates the Android build scaffold with your installed Flutter SDK, preserving our source.
param([switch]$SkipTests, [switch]$SetupOnly)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) { throw 'Flutter is not on PATH. Install Flutter and Android SDK, then run flutter doctor.' }
function Invoke-Flutter {
    & flutter @args
    if ($LASTEXITCODE -ne 0) { throw "Flutter failed: $args" }
}
$temporary = Join-Path ([System.IO.Path]::GetTempPath()) ('home_control_' + [Guid]::NewGuid().ToString('N'))
try {
    Write-Host 'Preparing Android scaffold (your custom sources are preserved)...'
    Invoke-Flutter create --platforms=android --org com.homecontrol --project-name home_control --android-language java --no-pub $temporary
    $generated = Join-Path $temporary 'android'
    foreach ($file in (Get-ChildItem $generated -Recurse -File -Force)) {
        $relative = $file.FullName.Substring($generated.Length + 1)
        $destination = Join-Path (Join-Path $root 'android') $relative
        if (-not (Test-Path $destination)) {
            New-Item -ItemType Directory -Path (Split-Path $destination) -Force | Out-Null
            Copy-Item -LiteralPath $file.FullName -Destination $destination
        }
    }
    $metadata = Join-Path $temporary '.metadata'
    if ((Test-Path $metadata) -and -not (Test-Path (Join-Path $root '.metadata'))) { Copy-Item $metadata (Join-Path $root '.metadata') }
} finally {
    if (Test-Path $temporary) { Remove-Item $temporary -Recurse -Force }
}
Push-Location $root
try {
    Invoke-Flutter pub get
    if (-not $SetupOnly) {
        if (-not $SkipTests) {
            Invoke-Flutter analyze --no-fatal-infos
            Invoke-Flutter test
        }
        Invoke-Flutter build apk --release
        $source = Join-Path $root 'build\app\outputs\flutter-apk\app-release.apk'
        if (-not (Test-Path $source)) { throw 'Build finished but APK was not found.' }
        Copy-Item $source (Join-Path $root 'Home_Control.apk') -Force
        Write-Host "APK: $(Join-Path $root 'Home_Control.apk')"
    }
} finally { Pop-Location }
