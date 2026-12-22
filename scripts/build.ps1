param(
  [ValidateSet('web', 'windows', 'android')]
  [string]$Target = 'web',
  [ValidateSet('debug', 'release', 'production')]
  [string]$Profile = 'production',
  [string]$BaseHref = '/',
  [string]$Out = '',
  [switch]$SkipInstall,
  [switch]$SkipCodegen
)

$ErrorActionPreference = 'Stop'
$RootDir = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Set-Location $RootDir

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  if (Test-Path 'C:\Users\ASUS\dev\flutter\bin\flutter.bat') {
    $env:Path = "C:\Users\ASUS\dev\flutter\bin;$env:Path"
  } else {
    throw 'Flutter SDK not found in PATH.'
  }
}

$Config = Get-Content (Join-Path $RootDir 'build.config.json') -Raw | ConvertFrom-Json
$ProfileCfg = $Config.profiles.$Profile
$FlutterMode = $ProfileCfg.flutterMode
$AnticEnv = if ($env:ANTIC_ENV) { $env:ANTIC_ENV } else { $ProfileCfg.env }
$VersionLine = (Select-String -Path (Join-Path $RootDir 'pubspec.yaml') -Pattern '^version:\s*(.+)$').Matches[0].Groups[1].Value.Trim()

if (-not $SkipInstall) {
  Write-Host '[build.ps1] Running flutter pub get...'
  flutter pub get
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  if (-not $SkipCodegen) {
    Write-Host '[build.ps1] Running build_runner...'
    dart run build_runner build --delete-conflicting-outputs
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  }
}

$Defines = @(
  "--dart-define=ANTIC_ENV=$AnticEnv",
  "--dart-define=ANTIC_VERSION=$VersionLine"
)
if ($env:ANTIC_API_BASE_URL) {
  $Defines += "--dart-define=ANTIC_API_BASE_URL=$($env:ANTIC_API_BASE_URL)"
}
$ExtraFlags = @($ProfileCfg.extraFlags)

$OutDir = if ($Out) { $Out } else { Join-Path $RootDir "dist\$Target" }
$SrcDir = ''
$RequiredFile = ''

switch ($Target) {
  'web' {
    flutter build web "--$FlutterMode" --pwa-strategy=none --base-href $BaseHref @ExtraFlags @Defines
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    $KillSw = Join-Path $RootDir 'web\flutter_service_worker.js'
    if (Test-Path $KillSw) {
      Copy-Item -Force $KillSw (Join-Path $RootDir 'build\web\flutter_service_worker.js')
    }
    $SrcDir = Join-Path $RootDir 'build\web'
    $RequiredFile = 'index.html'
  }
  'windows' {
    flutter build windows "--$FlutterMode" @ExtraFlags @Defines
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    $ModeCap = $FlutterMode.Substring(0, 1).ToUpper() + $FlutterMode.Substring(1)
    $SrcDir = Join-Path $RootDir "build\windows\x64\runner\$ModeCap"
    $RequiredFile = 'antic.exe'
  }
  'android' {
    flutter build apk "--$FlutterMode" @ExtraFlags @Defines
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    $SrcDir = Join-Path $RootDir 'build\app\outputs\flutter-apk'
    $RequiredFile = "app-$FlutterMode.apk"
  }
}

if (Test-Path $OutDir) { Remove-Item -Recurse -Force $OutDir }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Copy-Item -Recurse -Force (Join-Path $SrcDir '*') $OutDir

$Manifest = @{
  app = 'antic'
  version = $VersionLine
  target = $Target
  profile = $Profile
  env = $AnticEnv
  builtAtUtc = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
} | ConvertTo-Json -Depth 3
Set-Content -Path (Join-Path $OutDir 'build-manifest.json') -Value $Manifest -Encoding UTF8

if (-not (Test-Path (Join-Path $OutDir $RequiredFile))) {
  throw "Validation failed: $RequiredFile missing in $OutDir"
}

Write-Host "[build.ps1] Verified $Target ($Profile) -> $OutDir"
