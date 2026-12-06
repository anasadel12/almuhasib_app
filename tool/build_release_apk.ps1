param(
    [string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = "Stop"
Set-Location $ProjectRoot

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw "Flutter SDK is not installed or not in PATH."
}

# 1. Generate Android/Windows runners if missing
if (-not (Test-Path (Join-Path $ProjectRoot "android"))) {
    flutter create . --platforms=android,windows --org com.almuhasib --project-name almuhasib_app
}

flutter pub get

# 2. Apply Android security hardening files
$hardeningDir = Join-Path $ProjectRoot "android_hardening"
$androidMain = Join-Path $ProjectRoot "android\app\src\main"
$xmlDir = Join-Path $androidMain "res\xml"
New-Item -ItemType Directory -Path $xmlDir -Force | Out-Null

Copy-Item (Join-Path $hardeningDir "AndroidManifest.xml") (Join-Path $androidMain "AndroidManifest.xml") -Force
Copy-Item (Join-Path $hardeningDir "network_security_config.xml") (Join-Path $xmlDir "network_security_config.xml") -Force
Copy-Item (Join-Path $hardeningDir "data_extraction_rules.xml") (Join-Path $xmlDir "data_extraction_rules.xml") -Force
Copy-Item (Join-Path $hardeningDir "proguard-rules.pro") (Join-Path $ProjectRoot "android\app\proguard-rules.pro") -Force

# Place MainActivity.kt in matching Kotlin package path
$ktTargetDir = Join-Path $androidMain "kotlin\com\almuhasib\pro"
New-Item -ItemType Directory -Path $ktTargetDir -Force | Out-Null
Copy-Item (Join-Path $hardeningDir "MainActivity.kt") (Join-Path $ktTargetDir "MainActivity.kt") -Force

# 3. Apply external branding (App Name + Launcher Icon)
& (Join-Path $ProjectRoot "tool\apply_branding.ps1") -ProjectRoot $ProjectRoot

# 4. Run unit tests before building APK
flutter test

# 5. Build hardened, R8-obfuscated, Dart-obfuscated split APKs
flutter build apk --release --obfuscate --split-debug-info=build/debug-info --split-per-abi

Write-Host "`nRelease APKs built under: $ProjectRoot\build\app\outputs\flutter-apk\" -ForegroundColor Green
