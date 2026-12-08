#Requires -Version 5.1
<#
.SYNOPSIS
  Preflight check for the SPPP lab kit.

.DESCRIPTION
  Confirms that the exact layout needed by Labs 1A, 3B, 4A, 4D, 5B and 6 is in
  place, that required installers are present and match their pinned SHA-256,
  that the archives contain the expected files, and that the trainer fault
  script did not leak into the participant kit.

  Exit codes:
    0  ready for Lab 1A and the optional files used later are present
    1  a required file is missing or invalid
    2  Lab 1A is ready, but an optional file (Zabbix agent / ABB) is missing

.PARAMETER KitRoot
  Lab root. Default C:\lab.

.PARAMETER Json
  Emit one JSON object instead of the human report.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\scripts\verify-labkit.ps1
#>
[CmdletBinding()]
param(
  [string]$KitRoot = 'C:\lab',
  [switch]$Json
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

$script:Results = New-Object System.Collections.Generic.List[object]
$script:RequiredFail = 0
$script:OptionalMissing = 0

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

function Add-Result([string]$Check, [string]$State, [string]$Detail) {
  $script:Results.Add([pscustomobject]@{ check = $Check; state = $State; detail = $Detail }) | Out-Null
}

function Test-File([string]$Path, [string]$Check, [bool]$Required = $true) {
  if (Test-Path -LiteralPath $Path -PathType Leaf) {
    Add-Result $Check 'ok' $Path
    return $true
  }
  if ($Required) { Add-Result $Check 'fail' "missing: $Path"; $script:RequiredFail++ }
  else { Add-Result $Check 'warn' "missing (optional): $Path"; $script:OptionalMissing++ }
  return $false
}

function Test-ZipEntry([string]$ZipPath, [string]$Pattern, [string]$Check) {
  try {
    $zip = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)
    try {
      $hit = $zip.Entries | Where-Object { $_.FullName -match $Pattern } | Select-Object -First 1
      if ($hit) { Add-Result $Check 'ok' "$(Split-Path $ZipPath -Leaf) contains $($hit.FullName)"; return $true }
      Add-Result $Check 'fail' "$(Split-Path $ZipPath -Leaf) has no entry matching $Pattern"; $script:RequiredFail++
      return $false
    } finally { $zip.Dispose() }
  } catch {
    Add-Result $Check 'fail' "cannot read $(Split-Path $ZipPath -Leaf): $($_.Exception.Message)"; $script:RequiredFail++
    return $false
  }
}

function Get-Sha256([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }

# ---------------------------------------------------------------------------

$repoRoot = Split-Path -Parent $PSScriptRoot
$lockPath = Join-Part $repoRoot @('config', 'lab-kit.lock.json')
$buildDir = Join-Path $KitRoot 'build'
$instDir = Join-Path $KitRoot 'installers'

if (-not (Test-Path -LiteralPath $lockPath)) { throw "Lock file not found: $lockPath" }
$lock = Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json
$files = @(Get-Prop $lock 'files' @())

# Exact layout the lab scripts and guide expect.
Test-File (Join-Path $buildDir 'install-webstack.ps1') 'Lab 1A script' $true | Out-Null
Test-File (Join-Part $buildDir @('labapp', 'index.php')) 'Lab app index.php' $true | Out-Null
Test-File (Join-Part $buildDir @('labapp', 'config.php')) 'Lab app config.php' $true | Out-Null
Test-File (Join-Part $buildDir @('labapp', 'data', 'orders.csv')) 'Lab app orders.csv' $true | Out-Null
Test-File (Join-Part $buildDir @('dkr', 'compose.yaml')) 'Docker Compose reference' $true | Out-Null

$uploads = Join-Part $buildDir @('labapp', 'uploads', '2026')
$svg = @(Get-ChildItem -LiteralPath $uploads -Filter '*.svg' -File -ErrorAction SilentlyContinue)
if ($svg.Count -ge 6) { Add-Result 'Lab app uploads' 'ok' "$($svg.Count) SVG documents" }
else { Add-Result 'Lab app uploads' 'fail' "expected at least 6 SVG files in $uploads, found $($svg.Count)"; $script:RequiredFail++ }

# The fault script is trainer-only and must never be on the participant kit.
$leak = @(Get-ChildItem -LiteralPath $buildDir -Recurse -File -Filter 'trainer-faults.ps1' -ErrorAction SilentlyContinue)
if ($leak.Count -eq 0) { Add-Result 'Trainer script excluded' 'ok' 'no trainer-faults.ps1 under build' }
else { Add-Result 'Trainer script excluded' 'fail' "trainer-faults.ps1 found at $($leak[0].FullName)"; $script:RequiredFail++ }

# Lab 1A expects C:\lab. Warn if a different KitRoot was chosen.
if ($KitRoot.TrimEnd('\') -ne 'C:\lab') {
  Add-Result 'KitRoot matches lab guide' 'warn' "KitRoot is $KitRoot; install-webstack.ps1 expects C:\lab"
  $script:OptionalMissing++
}

# Manifest files: hash, size, archive shape.
foreach ($f in $files) {
  $id = Get-Prop $f 'id' '(unnamed)'
  $label = Get-Prop $f 'filename' (Get-Prop $f 'filenamePattern' $id)
  $requiredFor = @(Get-Prop $f 'requiredFor' @())
  $neededByLab1A = $requiredFor -contains 'Lab 1A'
  $manual = [bool](Get-Prop $f 'manual' $false)
  $optional = [bool](Get-Prop $f 'optional' $false)

  if ($manual) {
    $pattern = Get-Prop $f 'filenamePattern' $label
    $hit = @(Get-ChildItem -LiteralPath $instDir -Filter $pattern -File -ErrorAction SilentlyContinue)
    if ($hit.Count -gt 0) { Add-Result "$label (manual)" 'ok' $hit[0].Name }
    else { Add-Result "$label (manual)" 'warn' "not present; needed for $($requiredFor -join ', '); place it from the USB kit"; $script:OptionalMissing++ }
    continue
  }

  $path = Join-Path $instDir (Get-Prop $f 'filename' $label)
  if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
    if ($neededByLab1A -and -not $optional) {
      Add-Result "$label" 'fail' "missing from $instDir"; $script:RequiredFail++
    } else {
      Add-Result "$label" 'warn' "missing (needed for $($requiredFor -join ', '))"; $script:OptionalMissing++
    }
    continue
  }

  $expectedHash = (Get-Prop $f 'sha256' '').ToLowerInvariant()
  $expectedSize = [long](Get-Prop $f 'size' 0)
  $actualSize = (Get-Item -LiteralPath $path).Length
  if ($expectedSize -gt 0 -and $actualSize -ne $expectedSize) {
    Add-Result "$label" 'fail' "size $actualSize, expected $expectedSize"; $script:RequiredFail++
    continue
  }
  if ($expectedHash) {
    $actualHash = Get-Sha256 $path
    if ($actualHash -eq $expectedHash) { Add-Result "$label" 'ok' "SHA-256 verified ($actualSize bytes)" }
    else { Add-Result "$label" 'fail' "SHA-256 mismatch"; $script:RequiredFail++ }
  } else {
    Add-Result "$label" 'warn' 'present but not pinned'
    $script:OptionalMissing++
  }
}

# Cheap structural checks that catch a wrong PHP build or a wrong Apache ZIP.
$php = Join-Path $instDir (Get-Prop (($files | Where-Object { (Get-Prop $_ 'id') -eq 'php' } | Select-Object -First 1)) 'filename' 'php.zip')
if (Test-Path -LiteralPath $php) { Test-ZipEntry $php 'php8apache2_4\.dll$' 'PHP is Thread Safe x64' | Out-Null }
$httpd = Join-Path $instDir (Get-Prop (($files | Where-Object { (Get-Prop $_ 'id') -eq 'apache-httpd' } | Select-Object -First 1)) 'filename' 'httpd.zip')
if (Test-Path -LiteralPath $httpd) { Test-ZipEntry $httpd 'Apache24/bin/httpd\.exe$' 'Apache archive shape' | Out-Null }

# ---------------------------------------------------------------------------

$state = if ($script:RequiredFail -gt 0) { 'not-ready' } elseif ($script:OptionalMissing -gt 0) { 'ready-with-warnings' } else { 'ready' }
$code = if ($script:RequiredFail -gt 0) { 1 } elseif ($script:OptionalMissing -gt 0) { 2 } else { 0 }

if ($Json) {
  [pscustomobject]@{
    kitRoot = $KitRoot
    state = $state
    exitCode = $code
    requiredFailures = $script:RequiredFail
    warnings = $script:OptionalMissing
    results = $script:Results
  } | ConvertTo-Json -Depth 6
  exit $code
}

Write-Host "== SPPP lab kit preflight: $KitRoot" -ForegroundColor Cyan
foreach ($r in $script:Results) {
  switch ($r.state) {
    'ok'   { Write-Host ("[ok]   {0}: {1}" -f $r.check, $r.detail) -ForegroundColor Green }
    'warn' { Write-Host ("[warn] {0}: {1}" -f $r.check, $r.detail) -ForegroundColor Yellow }
    'fail' { Write-Host ("[fail] {0}: {1}" -f $r.check, $r.detail) -ForegroundColor Red }
  }
}
Write-Host ''
switch ($state) {
  'ready' { Write-Host 'READY: Lab 1A and the optional Lab 3/4 files are present.' -ForegroundColor Green }
  'ready-with-warnings' { Write-Host 'READY for Lab 1A. Some optional files are missing; see warnings.' -ForegroundColor Yellow }
  default { Write-Host 'NOT READY. Fix the failed checks before the class.' -ForegroundColor Red }
}
exit $code
