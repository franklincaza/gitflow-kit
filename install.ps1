# gitflow-kit · instalador para Windows (PowerShell)
# Uso:
#   irm https://raw.githubusercontent.com/franklincaza/gitflow-kit/main/install.ps1 | iex
#   .\install.ps1 [-Target C:\ruta\repo] [-Commit] [-NoBranch]
# Requiere Git for Windows (trae bash). Los hooks de git corren con ese bash.
param(
  [string]$Target = ".",
  [switch]$Commit,
  [switch]$NoBranch
)
$ErrorActionPreference = "Stop"

$bash = $null
$candidates = @(
  "$env:ProgramFiles\Git\bin\bash.exe",
  "${env:ProgramFiles(x86)}\Git\bin\bash.exe",
  "$env:LOCALAPPDATA\Programs\Git\bin\bash.exe"
)
foreach ($c in $candidates) { if ($c -and (Test-Path $c)) { $bash = $c; break } }
if (-not $bash) {
  $gitCmd = Get-Command git -ErrorAction SilentlyContinue
  if ($gitCmd) {
    $guess = Join-Path (Split-Path (Split-Path $gitCmd.Source)) "bin\bash.exe"
    if (Test-Path $guess) { $bash = $guess }
  }
}
if (-not $bash) { throw "No encontré bash de Git for Windows. Instálalo desde https://git-scm.com/download/win" }

$argsList = @()
if ($Commit)   { $argsList += "--commit" }
if ($NoBranch) { $argsList += "--no-branch" }

$local = if ($PSScriptRoot) { Join-Path $PSScriptRoot "install.sh" } else { $null }
$targetFull = (Resolve-Path $Target).Path

if ($local -and (Test-Path $local)) {
  & $bash $local $targetFull @argsList
} else {
  $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("gitflow-kit-" + [guid]::NewGuid())
  git clone --quiet --depth 1 https://github.com/franklincaza/gitflow-kit.git $tmp
  try { & $bash (Join-Path $tmp "install.sh") $targetFull @argsList }
  finally { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue }
}
exit $LASTEXITCODE
