$ErrorActionPreference = "Stop"

$env:PUB_CACHE = "D:\Dev\.pub-cache"

Push-Location $PSScriptRoot\..
try {
  flutter analyze --no-pub --no-fatal-infos
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

  flutter test --no-pub
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

  flutter build windows --release
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally {
  Pop-Location
}
