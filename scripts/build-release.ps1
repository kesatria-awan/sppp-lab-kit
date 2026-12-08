#Requires -Version 5.1
<#
.SYNOPSIS
  Build the reviewable release ZIP for the SPPP lab kit.

.DESCRIPTION
  Creates dist/sppp-lab-kit-<Version>.zip and its .sha256 sidecar. The ZIP is
  what setup.ps1 downloads. Nothing is published.

  By default the ZIP contains our own scripts and lab-build content only, plus
  an empty windows\ folder. The installer binaries are fetched from the official
  vendors at setup time. This avoids redistributing Microsoft, Synology or other
  third-party binaries from a public repository.

  -IncludeWindows adds a windows\ folder from a known-good local kit. Only use
  that for a private/internal mirror after a licence review. ABB files are
  excluded unless -IncludeABB and -AcknowledgeAbbLicence are both present.

  The build refuses to run when config\bootstrap.sha256 does not match the
  current setup.ps1, so a release cannot ship with a stale student handout pin.

.PARAMETER Version
  Release tag written into the file name. Default v1.0.0.

.PARAMETER OutputDir
  Output folder. Default dist.

.PARAMETER IncludeWindows
  Bundle the Windows installers from -WindowsSource.

.PARAMETER WindowsSource
  The known-good windows folder (USB/DSM copy).

.PARAMETER IncludeABB
  Also bundle Synology ABB files. Requires -AcknowledgeAbbLicence.

.PARAMETER AcknowledgeAbbLicence
  Confirms that the publisher has checked Synology's terms for this distribution.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\scripts\build-release.ps1 -Version v1.0.0

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\scripts\build-release.ps1 -Version v1.0.0 -IncludeWindows -WindowsSource D:\usb\windows
#>
[CmdletBinding()]
param(
  [string]$Version = 'v1.0.0',
  [string]$OutputDir = 'dist',
  [switch]$IncludeWindows,
  [string]$WindowsSource = '',
  [switch]$IncludeABB,
  [switch]$AcknowledgeAbbLicence
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

function Write-Info([string]$Message) { Write-Host "== $Message" -ForegroundColor Cyan }
function Write-Ok([string]$Message)   { Write-Host "[ok]   $Message" -ForegroundColor Green }

function Join-Part([string]$Base, [string[]]$Parts) {
  $p = $Base
  foreach ($part in $Parts) { $p = [System.IO.Path]::Combine($p, $part) }
  return $p
}

function Get-Prop($Object, [string]$Name, $Default = $null) {
  if ($null -eq $Object) { return $Default }
  if ($Object.PSObject.Properties.Name -contains $Name) { return $Object.$Name }
  return $Default
}

$repoRoot = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path -LiteralPath (Join-Part $repoRoot @('lab-build', 'install-webstack.ps1')))) {
  throw "Run this from the repository layout: lab-build\install-webstack.ps1 not found under $repoRoot"
}

# The reviewed bootstrap pin must match the script being shipped. A stale pin
# would make the printed handout authenticate a different setup.ps1.
$pinPath = Join-Part $repoRoot @('config', 'bootstrap.sha256')
if (-not (Test-Path -LiteralPath $pinPath)) { throw "Bootstrap pin not found: $pinPath" }
$pinParts = @((Get-Content -LiteralPath $pinPath -Raw) -split '\s+' | Where-Object { $_ })
if ($pinParts.Count -eq 0 -or $pinParts[0] -notmatch '^[0-9a-fA-F]{64}$') {
  throw "Bootstrap pin is not a SHA-256: $pinPath"
}
$bootstrapPin = $pinParts[0].ToLowerInvariant()
$actualSetupHash = (Get-FileHash -LiteralPath (Join-Part $repoRoot @('setup.ps1')) -Algorithm SHA256).Hash.ToLowerInvariant()
if ($bootstrapPin -ne $actualSetupHash) {
  throw "Bootstrap pin does not match setup.ps1. Review the change, then update config\bootstrap.sha256 and the student handout. Pin $bootstrapPin, actual $actualSetupHash."
}
Write-Info "Bootstrap pin verified for setup.ps1"

if ($IncludeABB -and -not $AcknowledgeAbbLicence) {
  throw 'ABB redistribution is not confirmed. Re-run with -AcknowledgeAbbLicence only after a licence review, or leave ABB out and place it manually.'
}
if ($IncludeWindows -and -not $WindowsSource) { throw '-IncludeWindows requires -WindowsSource.' }
if ($IncludeWindows -and -not (Test-Path -LiteralPath $WindowsSource)) { throw "WindowsSource not found: $WindowsSource" }

$outPath = if ([System.IO.Path]::IsPathRooted($OutputDir)) { $OutputDir } else { Join-Path $repoRoot $OutputDir }
New-Item -ItemType Directory -Force -Path $outPath | Out-Null

$temp = Join-Path ([System.IO.Path]::GetTempPath()) ('sppp-labkit-release-' + [guid]::NewGuid().ToString('N'))
$stage = Join-Path $temp 'sppp-lab-kit'
New-Item -ItemType Directory -Force -Path $stage | Out-Null

try {
  Write-Info "Staging $Version in $stage"

  foreach ($name in 'README.md', 'SECURITY.md', 'LICENSE', 'setup.ps1') {
    $src = Join-Path $repoRoot $name
    if (Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination $stage -Force }
  }

  foreach ($dir in 'config', 'scripts', 'docs', 'lab-build') {
    $src = Join-Path $repoRoot $dir
    if (Test-Path -LiteralPath $src) {
      Copy-Item -LiteralPath $src -Destination $stage -Recurse -Force
    }
  }

  $winStage = Join-Path $stage 'windows'
  New-Item -ItemType Directory -Force -Path $winStage | Out-Null
  $winReadme = Join-Part $repoRoot @('windows', 'README.md')
  if (Test-Path -LiteralPath $winReadme) { Copy-Item -LiteralPath $winReadme -Destination $winStage -Force }

  if ($IncludeWindows) {
    Write-Info "Bundling installers from $WindowsSource"
    $lockPath = Join-Part $repoRoot @('config', 'lab-kit.lock.json')
    if (-not (Test-Path -LiteralPath $lockPath)) { throw "Lock file not found: $lockPath" }
    $lock = Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json
    foreach ($entry in @(Get-Prop $lock 'files' @())) {
      $label = Get-Prop $entry 'filename' (Get-Prop $entry 'filenamePattern' (Get-Prop $entry 'id' '(unnamed)'))
      $isAbb = [bool](Get-Prop $entry 'manual' $false)
      if ($isAbb -and -not ($IncludeABB -and $AcknowledgeAbbLicence)) {
        Write-Host "[skip] $label (ABB excluded)" -ForegroundColor Yellow
        continue
      }
      $match = $null
      $exact = Get-Prop $entry 'filename'
      if ($exact) {
        $candidate = Join-Path $WindowsSource $exact
        if (Test-Path -LiteralPath $candidate) { $match = $candidate }
      }
      if (-not $match) {
        $pattern = Get-Prop $entry 'filenamePattern'
        if ($pattern) {
          $hit = Get-ChildItem -LiteralPath $WindowsSource -Filter $pattern -File -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1
          if ($hit) { $match = $hit.FullName }
        }
      }
      if (-not $match) {
        Write-Host "[miss] $label (not in WindowsSource)" -ForegroundColor Yellow
        continue
      }
      Copy-Item -LiteralPath $match -Destination $winStage -Force
      Write-Host "[add]  $(Split-Path $match -Leaf)" -ForegroundColor DarkGray
    }
  }

  # Never ship the trainer fault script, local observed hashes, or backups.
  $trainer = Join-Part $stage @('lab-build', 'trainer')
  if (Test-Path -LiteralPath $trainer) { Remove-Item -LiteralPath $trainer -Recurse -Force }
  Get-ChildItem -LiteralPath $stage -Recurse -File -Include 'lab-kit.observed.json', '*.bak' -ErrorAction SilentlyContinue |
    Remove-Item -Force -ErrorAction SilentlyContinue
  Get-ChildItem -LiteralPath $stage -Recurse -Directory -Filter '__pycache__' -ErrorAction SilentlyContinue |
    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue

  $zipName = "sppp-lab-kit-$Version.zip"
  $zipPath = Join-Path $outPath $zipName
  if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }

  # Compress the container folder so the ZIP root is sppp-lab-kit/.
  Compress-Archive -Path $stage -DestinationPath $zipPath -CompressionLevel Optimal -Force

  $hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
  $sidecar = "$hash  $zipName"
  Set-Content -LiteralPath "$zipPath.sha256" -Value $sidecar -Encoding ASCII

  # Also publish the bootstrap hash separately, so setup.ps1 can be checked alone.
  $setup = Join-Path $outPath 'setup.ps1'
  Copy-Item -LiteralPath (Join-Path $repoRoot 'setup.ps1') -Destination $setup -Force
  $setupHash = (Get-FileHash -LiteralPath $setup -Algorithm SHA256).Hash.ToLowerInvariant()
  Set-Content -LiteralPath "$setup.sha256" -Value "$setupHash  setup.ps1" -Encoding ASCII

  $size = (Get-Item -LiteralPath $zipPath).Length
  Write-Ok "Built $zipPath ($([math]::Round($size / 1MB, 1)) MB)"
  Write-Ok "SHA-256: $hash"
  Write-Ok "Bootstrap: $setup + $setup.sha256"
  Write-Host ''
  Write-Host 'Nothing was uploaded. Review the ZIP and the diff before publishing.' -ForegroundColor Yellow
} finally {
  Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}
