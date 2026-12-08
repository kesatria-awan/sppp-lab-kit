#Requires -Version 5.1
<#
.SYNOPSIS
  Install the SPPP lab kit into C:\lab from a pinned GitHub release.

.DESCRIPTION
  Replaces the old SMB copy from \\<DSM>\lab-installers. It downloads one
  release ZIP and its .sha256 sidecar from GitHub, verifies the hash, extracts
  safely, copies lab-build to C:\lab\build, and then either uses the vendored
  windows folder in the release or fetches the vendor installers with
  scripts\fetch-labkit.ps1.

  It creates the same paths the existing lab guide and install-webstack.ps1
  expect:
      C:\lab\build\install-webstack.ps1
      C:\lab\build\labapp\
      C:\lab\build\dkr\compose.yaml
      C:\lab\installers\VC_redist.x64.exe
      C:\lab\installers\httpd-2.4*.zip
      C:\lab\installers\php-8.3*.zip
      C:\lab\installers\zabbix_agent2-*.msi        (optional, Lab 3B)

  No lab VM address is hardcoded. The script only talks to GitHub and the
  official vendor download hosts.

.PARAMETER Repo
  GitHub owner/repo. Default kesatria-awan/sppp-lab-kit.

.PARAMETER Ref
  Release tag. Default v1.0.2.

.PARAMETER KitRoot
  Lab root. Default C:\lab. The lab guide assumes C:\lab.

.PARAMETER ZipPath
  Use a local release ZIP instead of downloading one. Pair with -Sha256.

.PARAMETER Sha256
  Expected SHA-256 for -ZipPath. Required when -ZipPath is used.

.PARAMETER SkipVendors
  Only install lab-build. Do not fetch the Windows installers.

.PARAMETER Offline
  Do not download vendor files; verify what is already in C:\lab\installers.

.PARAMETER AllowUnpinned
  Trainer-only. See fetch-labkit.ps1.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\setup.ps1

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\setup.ps1 -ZipPath .\dist\sppp-lab-kit-v1.0.2.zip -Sha256 <hash>
#>
[CmdletBinding()]
param(
  [string]$Repo = 'kesatria-awan/sppp-lab-kit',
  [string]$Ref = 'v1.0.2',
  [string]$KitRoot = 'C:\lab',
  [string]$ZipPath = '',
  [string]$Sha256 = '',
  [switch]$SkipVendors,
  [switch]$Offline,
  [switch]$AllowUnpinned,
  [switch]$KeepTemp
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem

$onWindows = ([System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT)

function Write-Info([string]$Message) { Write-Host "== $Message" -ForegroundColor Cyan }
function Write-Ok([string]$Message)   { Write-Host "[ok]   $Message" -ForegroundColor Green }
function Write-Warn2([string]$Message){ Write-Host "[warn] $Message" -ForegroundColor Yellow }

function Join-Part([string]$Base, [string[]]$Parts) {
  $p = $Base
  foreach ($part in $Parts) { $p = [System.IO.Path]::Combine($p, $part) }
  return $p
}

if ($onWindows) {
  $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
  $principal = New-Object Security.Principal.WindowsPrincipal($identity)
  if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run PowerShell as Administrator: the kit writes to C:\lab and the installer needs admin rights.'
  }
}

if ($KitRoot.TrimEnd('\') -ne 'C:\lab') {
  Write-Warn2 "KitRoot is $KitRoot. The lab guide and install-webstack.ps1 assume C:\lab, so use this only for testing."
}

$tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ('sppp-labkit-setup-' + [guid]::NewGuid().ToString('N'))
$extractDir = Join-Path $tempDir 'extract'
New-Item -ItemType Directory -Force -Path $extractDir | Out-Null

try {
  # ---------------------------------------------------------------- get ZIP
  if ($ZipPath) {
    if (-not (Test-Path -LiteralPath $ZipPath)) { throw "ZipPath not found: $ZipPath" }
    if (-not $Sha256) { throw '-Sha256 is required with -ZipPath; an unverified local ZIP is not accepted.' }
    $zipFile = (Resolve-Path -LiteralPath $ZipPath).Path
    $expectedHash = $Sha256.Trim().ToLowerInvariant()
    Write-Info "Using local ZIP $zipFile"
  } else {
    $assetName = "sppp-lab-kit-$Ref.zip"
    $assetUrl = "https://github.com/$Repo/releases/download/$Ref/$assetName"
    $shaUrl = "$assetUrl.sha256"
    $zipFile = Join-Path $tempDir $assetName
    Write-Info "Downloading $assetUrl"
    Invoke-WebRequest -Uri $assetUrl -OutFile $zipFile -UseBasicParsing -UserAgent 'sppp-lab-kit/1.0' -TimeoutSec 300
    Write-Info "Downloading the SHA-256 sidecar"
    $sidecar = (Invoke-WebRequest -Uri $shaUrl -UseBasicParsing -UserAgent 'sppp-lab-kit/1.0' -TimeoutSec 60).Content
    # GitHub serves .sha256 assets as application/octet-stream, which PowerShell
    # exposes as byte[]. Decode it before parsing, or every default install fails.
    if ($sidecar -is [byte[]]) { $sidecar = [System.Text.Encoding]::UTF8.GetString($sidecar) }
    $sidecarParts = @($sidecar -split '\s+' | Where-Object { $_ })
    if ($sidecarParts.Count -eq 0) { throw "Empty SHA-256 sidecar at $shaUrl" }
    $expectedHash = $sidecarParts[0].ToLowerInvariant()
    if ($expectedHash -notmatch '^[0-9a-f]{64}$') { throw "Could not read a SHA-256 from $shaUrl" }
  }

  $actualHash = (Get-FileHash -LiteralPath $zipFile -Algorithm SHA256).Hash.ToLowerInvariant()
  if ($actualHash -ne $expectedHash) {
    throw "Release ZIP SHA-256 mismatch. Expected $expectedHash, got $actualHash. Do not continue."
  }
  Write-Ok "Release ZIP SHA-256 verified: $actualHash"

  # ---------------------------------------------------------------- safe extract
  $rootFull = [System.IO.Path]::GetFullPath($extractDir)
  $zip = [System.IO.Compression.ZipFile]::OpenRead($zipFile)
  try {
    foreach ($entry in $zip.Entries) {
      $target = [System.IO.Path]::GetFullPath((Join-Path $rootFull $entry.FullName))
      if (-not $target.StartsWith($rootFull + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Unsafe path in ZIP: $($entry.FullName)"
      }
    }
  } finally { $zip.Dispose() }

  Expand-Archive -LiteralPath $zipFile -DestinationPath $extractDir -Force
  Write-Ok 'ZIP extracted and path-checked'

  $buildSource = Get-ChildItem -LiteralPath $extractDir -Directory -Recurse -Filter 'lab-build' -ErrorAction SilentlyContinue |
    Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'install-webstack.ps1') } |
    Select-Object -First 1
  if (-not $buildSource) { throw 'The ZIP does not contain lab-build\install-webstack.ps1.' }

  $scriptsSource = Get-ChildItem -LiteralPath $extractDir -Directory -Recurse -Filter 'scripts' -ErrorAction SilentlyContinue |
    Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'fetch-labkit.ps1') } |
    Select-Object -First 1
  if (-not $scriptsSource) {
    throw 'The ZIP does not contain scripts\fetch-labkit.ps1. A release without the verification scripts is not accepted.'
  }

  # ---------------------------------------------------------------- copy lab-build
  $buildDest = Join-Path $KitRoot 'build'
  New-Item -ItemType Directory -Force -Path $buildDest | Out-Null
  Copy-Item -Path (Join-Path $buildSource.FullName '*') -Destination $buildDest -Recurse -Force
  Write-Ok "lab-build copied to $buildDest"

  # The fault script is trainer-only. Remove it even if a release was built wrong.
  $trainerLeak = Join-Path $buildDest 'trainer'
  if (Test-Path -LiteralPath $trainerLeak) {
    Remove-Item -LiteralPath $trainerLeak -Recurse -Force
    Write-Warn2 'Removed a trainer\ folder from the participant kit.'
  }

  # ---------------------------------------------------------------- installers
  $instDest = Join-Path $KitRoot 'installers'
  New-Item -ItemType Directory -Force -Path $instDest | Out-Null

  $windowsSource = Get-ChildItem -LiteralPath $extractDir -Directory -Recurse -Filter 'windows' -ErrorAction SilentlyContinue |
    Where-Object {
      @(Get-ChildItem -LiteralPath $_.FullName -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -in '.exe', '.msi', '.zip' }).Count -gt 0
    } | Select-Object -First 1

  $fetchCode = 0
  $verifyCode = 0
  if ($windowsSource) {
    $fetch = Join-Path $scriptsSource.FullName 'fetch-labkit.ps1'
    Write-Info "Verifying bundled installers into $instDest"
    & $fetch -KitRoot $KitRoot -SourceDir $windowsSource.FullName -AllowUnpinned:$AllowUnpinned
    $fetchCode = $LASTEXITCODE
  } elseif (-not $SkipVendors) {
    $fetch = Join-Path $scriptsSource.FullName 'fetch-labkit.ps1'
    Write-Info "Fetching vendor installers into $instDest"
    & $fetch -KitRoot $KitRoot -Offline:$Offline -AllowUnpinned:$AllowUnpinned
    $fetchCode = $LASTEXITCODE
  } else {
    Write-Warn2 'Skipping vendor installers (-SkipVendors). Lab 1A will fail until they are present.'
  }

  # ---------------------------------------------------------------- verify
  $verify = Join-Path $scriptsSource.FullName 'verify-labkit.ps1'
  Write-Info 'Preflight check'
  & $verify -KitRoot $KitRoot
  $verifyCode = $LASTEXITCODE

  # ---------------------------------------------------------------- unblock
  if ($onWindows) {
    Get-ChildItem -LiteralPath $KitRoot -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue
    Write-Ok 'Unblock-File applied to the kit'
  }

  # ---------------------------------------------------------------- result
  $nextScript = Join-Part $KitRoot @('build', 'install-webstack.ps1')
  Write-Host ''
  if ($fetchCode -eq 1 -or $verifyCode -eq 1) {
    Write-Host 'NOT READY: a required file is missing or invalid. Fix the [fail] lines above.' -ForegroundColor Red
    exit 1
  }
  if ($fetchCode -eq 2 -or $verifyCode -eq 2) {
    Write-Host 'READY for Lab 1A, with optional files still to place (see warnings).' -ForegroundColor Yellow
    Write-Host "Next: powershell -ExecutionPolicy Bypass -File $nextScript" -ForegroundColor Cyan
    exit 2
  }

  Write-Host 'READY: lab-build and the Windows installers are in place.' -ForegroundColor Green
  Write-Host "Next: powershell -ExecutionPolicy Bypass -File $nextScript" -ForegroundColor Cyan
  exit 0
} finally {
  if ($KeepTemp) {
    Write-Host "Temp files kept at $tempDir" -ForegroundColor DarkGray
  } else {
    Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
  }
}
