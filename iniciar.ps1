$ErrorActionPreference = 'Stop'
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  throw 'Flutter no está en PATH. Consulta docs/deployment/deployment-guide.md.'
}
Push-Location $PSScriptRoot
try {
  flutter pub get
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  flutter run
  exit $LASTEXITCODE
} finally {
  Pop-Location
}
