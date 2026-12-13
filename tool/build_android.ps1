$ErrorActionPreference = "Stop"

# Pin all SDK, Gradle, and Pub caches cleanly onto D:
$env:ANDROID_HOME = "D:\Dev\android-sdk"
$env:ANDROID_SDK_ROOT = "D:\Dev\android-sdk"
$env:GRADLE_USER_HOME = "D:\Dev\.gradle"
$env:PUB_CACHE = "D:\Dev\.pub-cache"

if (-not $env:JAVA_HOME -or -not (Test-Path "$env:JAVA_HOME\bin\java.exe")) {
  if (Test-Path "C:\Program Files\Java\jdk-21\bin\java.exe") {
    $env:JAVA_HOME = "C:\Program Files\Java\jdk-21"
  }
}

Write-Host "Using JAVA_HOME=$env:JAVA_HOME"
Write-Host "Using ANDROID_SDK_ROOT=$env:ANDROID_SDK_ROOT"
Write-Host "Using GRADLE_USER_HOME=$env:GRADLE_USER_HOME"

Push-Location $PSScriptRoot\..
try {
  flutter analyze --no-pub --no-fatal-infos
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

  flutter test --no-pub
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

  flutter build apk --release
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally {
  Pop-Location
}
