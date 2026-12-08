#Requires -Version 5.1
<#
.SYNOPSIS
  Pin the exact vendor files from a known-good local kit.

.DESCRIPTION
  Reads config/lab-kit.lock.json, finds each file in -SourceDir, computes its
  SHA-256 and size, and writes an updated lock file. This is how the trainer
  turns the USB/DSM copy that was actually tested into reproducible pins.

  By default it writes config/lab-kit.lock.new.json and prints a diff summary.
  Use -Write to replace the lock file (a .bak copy is kept).

.PARAMETER SourceDir
  The known-good "windows" folder, for example D:\usb\windows.

.PARAMETER Write
  Replace config/lab-kit.lock.json after writing a .bak copy.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\scripts\lock-labkit.ps1 -SourceDir D:\usb\windows

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\scripts\lock-labkit.ps1 -SourceDir D:\usb\windows -Write
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)][string]$SourceDir,
  [switch]$Write
)

$ErrorActionPreference = 'Stop'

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

function Get-Sha256([string]$Path) {
  (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Find-Match([string]$Dir, $Item) {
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

if (-not (Test-Path -LiteralPath $SourceDir)) { throw "SourceDir not found: $SourceDir" }

$repoRoot = Split-Path -Parent $PSScriptRoot
$lockPath = Join-Part $repoRoot @('config', 'lab-kit.lock.json')
$outPath = Join-Part $repoRoot @('config', 'lab-kit.lock.new.json')

if (-not (Test-Path -LiteralPath $lockPath)) { throw "Lock file not found: $lockPath" }
$lock = Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json
$files = @(Get-Prop $lock 'files' @())

Write-Host "== Pinning from $SourceDir" -ForegroundColor Cyan
$changed = 0
$missing = 0

foreach ($f in $files) {
  $label = Get-Prop $f 'filename' (Get-Prop $f 'filenamePattern' (Get-Prop $f 'id' '(unnamed)'))
  if ([bool](Get-Prop $f 'manual' $false)) {
    Write-Host "[skip] $label (manual by design)" -ForegroundColor DarkGray
    continue
  }

  $match = Find-Match $SourceDir $f
  if (-not $match) {
    Write-Host "[miss] $label" -ForegroundColor Yellow
    $missing++
    continue
  }

  $hash = Get-Sha256 $match
  $size = (Get-Item -LiteralPath $match).Length
  $oldHash = (Get-Prop $f 'sha256' '').ToLowerInvariant()
  $oldSize = [long](Get-Prop $f 'size' 0)

  if ($f.PSObject.Properties.Name -contains 'filename') { $f.filename = Split-Path $match -Leaf }
  if ($f.PSObject.Properties.Name -contains 'sha256') { $f.sha256 = $hash }
  if ($f.PSObject.Properties.Name -contains 'size') { $f.size = $size }

  if ($hash -ne $oldHash -or $size -ne $oldSize) {
    Write-Host "[pin]  $label -> $hash ($size bytes)" -ForegroundColor Green
    $changed++
  } else {
    Write-Host "[same] $label -> $hash" -ForegroundColor DarkGray
  }
}

$lock.generated = (Get-Date -Format 'yyyy-MM-dd')
$json = $lock | ConvertTo-Json -Depth 10
Set-Content -LiteralPath $outPath -Value $json -Encoding UTF8

Write-Host ''
Write-Host "Wrote $outPath ($changed changed, $missing missing)." -ForegroundColor Cyan
if ($Write) {
  $bak = "$lockPath.bak"
  Copy-Item -LiteralPath $lockPath -Destination $bak -Force
  Move-Item -LiteralPath $outPath -Destination $lockPath -Force
  Write-Host "Replaced $lockPath (backup: $bak)." -ForegroundColor Green
} else {
  Write-Host "Review the new file, then run again with -Write to replace the lock." -ForegroundColor Yellow
}

if ($missing -gt 0) { exit 2 }
exit 0
