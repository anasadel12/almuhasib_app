param(
    [string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = "Stop"
Set-Location $ProjectRoot

$brandingPath = Join-Path $ProjectRoot "branding\app_branding.json"
if (-not (Test-Path $brandingPath)) {
    throw "Missing branding\app_branding.json"
}

$branding = Get-Content $brandingPath -Raw -Encoding UTF8 | ConvertFrom-Json
$appName = $branding.app_name
$bgColor = if ($branding.adaptive_icon_background) { $branding.adaptive_icon_background } else { "#0F4C5C" }

$logoSource = Join-Path $ProjectRoot $branding.logo_file
$defaultAssetLogo = Join-Path $ProjectRoot "assets\images\default_logo.png"
if (Test-Path $logoSource) {
    Copy-Item $logoSource $defaultAssetLogo -Force
    Write-Host "Copied custom logo from $logoSource to assets\images\default_logo.png"
}

# Update flutter_launcher_icons.yaml
$iconConfig = @"
flutter_launcher_icons:
  android: "launcher_icon"
  ios: false
  image_path: "assets/images/default_logo.png"
  min_sdk_android: 21
  adaptive_icon_background: "$bgColor"
  adaptive_icon_foreground: "assets/images/default_logo.png"
"@
Set-Content -Path (Join-Path $ProjectRoot "flutter_launcher_icons.yaml") -Value $iconConfig -Encoding UTF8

# Update Android strings.xml if android/ exists
$valuesDir = Join-Path $ProjectRoot "android\app\src\main\res\values"
if (Test-Path (Join-Path $ProjectRoot "android")) {
    New-Item -ItemType Directory -Path $valuesDir -Force | Out-Null
    $stringsXml = @"
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">$appName</string>
</resources>
"@
    Set-Content -Path (Join-Path $valuesDir "strings.xml") -Value $stringsXml -Encoding UTF8
    Write-Host "Updated Android app_name in strings.xml to: $appName"
}

if (Get-Command dart -ErrorAction SilentlyContinue) {
    dart run flutter_launcher_icons
} else {
    Write-Warning "Dart/Flutter not in PATH; run 'dart run flutter_launcher_icons' after installing Flutter."
}
