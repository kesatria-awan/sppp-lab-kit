#Requires -Version 5.1
<#
.SYNOPSIS
  Download and verify the Windows installers used by the SPPP lab kit.

.DESCRIPTION
  Reads config/lab-kit.lock.json, downloads each vendor file over HTTPS, checks
  its exact size and SHA-256, optionally checks the Authenticode signature, and
  only then places it in <KitRoot>\installers.

  Nothing is executed. A file that fails a check is left out and the script
  returns a non-zero code.

  Two safe alternatives to the network:
    -SourceDir  Copy from a known-good local "windows" folder (USB/DSM fallback)
                and verify the same hashes.
    -Offline    Do not download; report what is already present in installers.

.PARAMETER KitRoot
  Lab root. Default C:\lab. Installers go to <KitRoot>\installers.

.PARAMETER SourceDir
  A local folder that already holds the vendor files. Files are copied and hashed,
  never downloaded.

.PARAMETER AllowUnpinned
  Trainer-only escape hatch. If a manifest entry has no SHA-256, accept the
  downloaded file, print a warning, and write the observed hash to
  config/lab-kit.observed.json. Never use this for a public release.

.PARAMETER Offline
  Do not touch the network. Verify what is already in <KitRoot>\installers.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\scripts\fetch-labkit.ps1

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\scripts\fetch-labkit.ps1 -SourceDir D:\usb\windows
#>
[CmdletBinding()]
param(
  [string]$KitRoot = 'C:\lab',
  [string]$SourceDir = '',
  [switch]$AllowUnpinned,
  [switch]$Offline
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$script:OnWindows = ([System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT)
$script:Failures = New-Object System.Collections.Generic.List[string]
$script:Warnings = New-Object System.Collections.Generic.List[string]
$script:Observed = @{}

function Write-Info([string]$Message) { Write-Host "== $Message" -ForegroundColor Cyan }
function Write-Ok([string]$Message)   { Write-Host "[ok]   $Message" -ForegroundColor Green }
function Write-Warn2([string]$Message) {
  Write-Host "[warn] $Message" -ForegroundColor Yellow
  $script:Warnings.Add($Message) | Out-Null
}
function Write-Fail([string]$Message) {
  Write-Host "[fail] $Message" -ForegroundColor Red
  $script:Failures.Add($Message) | Out-Null
}

function Get-Prop($Object, [string]$Name, $Default = $null) {
  if ($null -eq $Object) { return $Default }
  if ($Object.PSObject.Properties.Name -contains $Name) { return $Object.$Name }
  return $Default
}

function Join-Part([string]$Base, [string[]]$Parts) {
  $p = $Base
  foreach ($part in $Parts) { $p = [System.IO.Path]::Combine($p, $part) }
  return $p
}

function Format-Size([long]$Bytes) {
  if ($Bytes -ge 1GB) { return ('{0:N1} GB' -f ($Bytes / 1GB)) }
  if ($Bytes -ge 1MB) { return ('{0:N1} MB' -f ($Bytes / 1MB)) }
  if ($Bytes -ge 1KB) { return ('{0:N1} KB' -f ($Bytes / 1KB)) }
  return "$Bytes B"
}

function Get-Sha256([string]$Path) {
  (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Test-Authenticode($Item, [string]$Path) {
  $publisher = Get-Prop $Item 'authenticodePublisher'
  if (-not $publisher) { return }
  if (-not $script:OnWindows) {
    Write-Warn2 "$(Split-Path $Path -Leaf): Authenticode check skipped (not Windows). SHA-256 already checked."
    return
  }
  $required = [bool](Get-Prop $Item 'authenticodeRequired' $false)
  try {
    $sig = Get-AuthenticodeSignature -LiteralPath $Path
  } catch {
    if ($required) { throw "Cannot read the Authenticode signature: $($_.Exception.Message)" }
    Write-Warn2 "$(Split-Path $Path -Leaf): signature could not be read."
    return
  }
  if ($sig.Status -ne 'Valid') {
    if ($required) { throw "Authenticode status is '$($sig.Status)', expected Valid." }
    Write-Warn2 "$(Split-Path $Path -Leaf): Authenticode status is '$($sig.Status)' (not required)."
    return
  }
  $subject = ''
  if ($sig.SignerCertificate) { $subject = $sig.SignerCertificate.Subject }
  if ($subject -notmatch [regex]::Escape($publisher)) {
    if ($required) { throw "Signer '$subject' does not contain the expected publisher '$publisher'." }
    Write-Warn2 "$(Split-Path $Path -Leaf): signer '$subject' does not contain '$publisher' (not required)."
    return
  }
  Write-Ok "$(Split-Path $Path -Leaf): Authenticode valid ($publisher)"
}

function Get-RemoteFile([string]$Url, [string]$OutFile, [long]$MaxBytes) {
  # A HEAD request rejects an obviously oversized file before writing to disk.
  try {
    $head = Invoke-WebRequest -Uri $Url -Method Head -UseBasicParsing -UserAgent 'sppp-lab-kit/1.0' -TimeoutSec 30
    $len = [long]$head.Headers['Content-Length']
    if ($len -gt 0 -and $MaxBytes -gt 0 -and $len -gt $MaxBytes) {
      throw "Remote file is $len bytes, above the $MaxBytes byte limit."
    }
  } catch {
    if ($_.Exception.Message -match 'above the') { throw }
    # Some vendors reject HEAD. Continue; the after-download size check still applies.
  }

  Invoke-WebRequest -Uri $Url -OutFile $OutFile -UseBasicParsing -UserAgent 'sppp-lab-kit/1.0' -TimeoutSec 300

  $actual = (Get-Item -LiteralPath $OutFile).Length
  if ($MaxBytes -gt 0 -and $actual -gt $MaxBytes) {
    throw "Downloaded file is $actual bytes, above the $MaxBytes byte limit."
  }
}

function Find-LocalFile([string]$Dir, $Item) {
  $name = Get-Prop $Item 'filename'
  if ($name) {
    $exact = Join-Path $Dir $name
    if (Test-Path -LiteralPath $exact) { return $exact }
  }
  $pattern = Get-Prop $Item 'filenamePattern'
  if ($pattern) {
    $hit = Get-ChildItem -LiteralPath $Dir -Filter $pattern -File -ErrorAction SilentlyContinue |
      Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($hit) { return $hit.FullName }
  }
  return $null
}

function Test-OneFile($Item, [string]$InstallDir) {
  $id = Get-Prop $Item 'id' '(unnamed)'
  $manual = [bool](Get-Prop $Item 'manual' $false)
  $optional = [bool](Get-Prop $Item 'optional' $false)
  $label = Get-Prop $Item 'filename' (Get-Prop $Item 'filenamePattern' $id)
  $requiredFor = @(Get-Prop $Item 'requiredFor' @())
  $purpose = if ($requiredFor.Count -gt 0) { $requiredFor -join ', ' } else { 'lab' }

  if ($manual) {
    $local = Find-LocalFile $InstallDir $Item
    if ($local) {
      Write-Ok "$label is present (manual placement)."
    } else {
      Write-Warn2 "$label is not in $InstallDir (manual). Needed for $purpose. Place it from the USB kit or a private mirror."
    }
    return
  }

  $dest = Join-Path $InstallDir (Get-Prop $Item 'filename' $label)
  $expectedHash = (Get-Prop $Item 'sha256' '').ToLowerInvariant()
  $expectedSize = [long](Get-Prop $Item 'size' 0)
  $maxBytes = [long](Get-Prop $Item 'maxBytes' 0)
  $url = Get-Prop $Item 'url' ''

  if ($Offline) {
    if (Test-Path -LiteralPath $dest) {
      if ($expectedHash) {
        if ((Get-Sha256 $dest) -eq $expectedHash) { Write-Ok "$label is present and verified." }
        else { Write-Fail "$label is present but its SHA-256 does not match the lock file." }
      } else { Write-Warn2 "$label is present but has no pinned SHA-256 in the lock file." }
    } elseif ($optional) { Write-Warn2 "$label is missing (optional for $purpose)." }
    else { Write-Fail "$label is missing (needed for $purpose)." }
    return
  }

  if ($SourceDir) {
    $source = Find-LocalFile $SourceDir $Item
    if (-not $source) {
      if ($optional) { Write-Warn2 "$label is not in $SourceDir (optional for $purpose)." }
      else { Write-Fail "$label is not in $SourceDir (needed for $purpose)." }
      return
    }
    Copy-Item -LiteralPath $source -Destination $dest -Force
  } else {
    if (-not $url) {
      if ($optional) { Write-Warn2 "$label has no download URL (optional for $purpose)." }
      else { Write-Fail "$label has no download URL (needed for $purpose)." }
      return
    }
    Write-Info "Downloading $label"
    Get-RemoteFile -Url $url -OutFile $dest -MaxBytes $maxBytes
  }

  $actualSize = (Get-Item -LiteralPath $dest).Length
  if ($expectedSize -gt 0 -and $actualSize -ne $expectedSize) {
    Remove-Item -LiteralPath $dest -Force -ErrorAction SilentlyContinue
    throw "$label is $actualSize bytes, expected $expectedSize."
  }

  $actualHash = Get-Sha256 $dest
  if ($expectedHash) {
    if ($actualHash -ne $expectedHash) {
      Remove-Item -LiteralPath $dest -Force -ErrorAction SilentlyContinue
      throw "$label SHA-256 mismatch. Expected $expectedHash, got $actualHash."
    }
  } elseif ($AllowUnpinned) {
    $script:Observed[$id] = @{ filename = (Split-Path $dest -Leaf); sha256 = $actualHash; size = $actualSize }
    Write-Warn2 "$label had no pinned SHA-256. Accepted under -AllowUnpinned; observed $actualHash."
  } else {
    Remove-Item -LiteralPath $dest -Force -ErrorAction SilentlyContinue
    throw "$label has no pinned SHA-256. Refusing. Run lock-labkit.ps1 against the known-good kit, or use -AllowUnpinned once."
  }

  Test-Authenticode $Item $dest
  Write-Ok "$label ($(Format-Size $actualSize)) SHA-256 verified for $purpose."
}

# ---------------------------------------------------------------------------

$repoRoot = Split-Path -Parent $PSScriptRoot
$lockPath = Join-Part $repoRoot @('config', 'lab-kit.lock.json')
$installDir = Join-Path $KitRoot 'installers'

if (-not (Test-Path -LiteralPath $lockPath)) { throw "Lock file not found: $lockPath" }
if (-not (Test-Path -LiteralPath $installDir)) { New-Item -ItemType Directory -Force -Path $installDir | Out-Null }

$lock = Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json
$files = @(Get-Prop $lock 'files' @())
if ($files.Count -eq 0) { throw "No files listed in $lockPath" }

Write-Info "SPPP lab kit vendors -> $installDir"
if ($SourceDir) {
  if (-not (Test-Path -LiteralPath $SourceDir)) { throw "SourceDir not found: $SourceDir" }
  Write-Info "Source: local folder $SourceDir (no downloads)"
} elseif ($Offline) {
  Write-Info "Mode: offline verification only"
} else {
  Write-Info "Source: vendor HTTPS URLs from the lock file"
}

$tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ('sppp-labkit-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tempDir | Out-Null
$realInstallDir = $installDir
# Offline mode verifies the real installers folder. Only download/source runs
# need the temp staging folder, so a bad file never lands half-written.
if (-not $Offline) { $installDir = $tempDir }

try {
  foreach ($f in $files) { Test-OneFile $f $installDir }

  # Move verified files into place in one pass; never leave a half-written installer.
  if (-not $Offline) {
    Get-ChildItem -LiteralPath $tempDir -File | ForEach-Object {
      $target = Join-Path $realInstallDir $_.Name
      Move-Item -LiteralPath $_.FullName -Destination $target -Force
    }
  }
} finally {
  Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:Observed.Count -gt 0) {
  $observedPath = Join-Part $repoRoot @('config', 'lab-kit.observed.json')
  $script:Observed | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $observedPath -Encoding UTF8
  Write-Warn2 "Observed hashes written to $observedPath. Review before pinning them in lab-kit.lock.json."
}

Write-Host ''
if ($script:Failures.Count -gt 0) {
  Write-Host "Required files missing or invalid: $($script:Failures.Count)" -ForegroundColor Red
  foreach ($f in $script:Failures) { Write-Host "  - $f" -ForegroundColor Red }
}
if ($script:Warnings.Count -gt 0) {
  Write-Host "Warnings: $($script:Warnings.Count)" -ForegroundColor Yellow
  foreach ($w in $script:Warnings) { Write-Host "  - $w" -ForegroundColor Yellow }
}

if ($script:Failures.Count -gt 0) { exit 1 }
if ($script:Warnings.Count -gt 0) { exit 2 }
Write-Host 'All required lab kit files are present and verified.' -ForegroundColor Green
exit 0
