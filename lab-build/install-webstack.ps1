# Lab 1A: build the web stack and the lab app on a fresh WIN-<nn> in one step.
# Run in PowerShell as Administrator. Installs the Visual C++ runtime, Apache 2.4 (service Apache2.4)
# and PHP 8.3, then deploys the lab app (no database: it reads labapp\data\orders.csv).
# Needs C:\lab\installers (VC_redist.x64.exe, httpd-2.4*.zip, php-8.3*.zip) and C:\lab\build\labapp.
# Safe to run again: steps that are already done are skipped.
# Usage:  powershell -ExecutionPolicy Bypass -File C:\lab\build\install-webstack.ps1
$ErrorActionPreference = 'Stop'
$inst = 'C:\lab\installers'; $build = 'C:\lab\build'
function Step($m) { Write-Host "== $m" -ForegroundColor Cyan }

$vc  = Get-ChildItem "$inst\VC_redist.x64.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
$apz = Get-ChildItem "$inst\httpd-2.4*.zip"   -ErrorAction SilentlyContinue | Select-Object -First 1
$phz = Get-ChildItem "$inst\php-8.3*.zip"     -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not ($vc -and $apz -and $phz)) { throw "Missing installers in $inst (need VC_redist.x64.exe, httpd-2.4*.zip, php-8.3*.zip). Copy the lab kit first." }
if (-not (Test-Path "$build\labapp\index.php")) { throw "Missing $build\labapp. Copy the lab kit first." }

Step 'Visual C++ runtime'
$p = Start-Process $vc.FullName -ArgumentList '/install', '/quiet', '/norestart' -Wait -PassThru
if ($p.ExitCode -notin 0, 1638, 3010) { throw "VC++ runtime install failed (exit code $($p.ExitCode))" }

Step "Apache 2.4 from $($apz.Name)"
if (-not (Test-Path 'C:\Apache24\bin\httpd.exe')) {
  Expand-Archive $apz.FullName 'C:\lab\apache-tmp' -Force
  Move-Item 'C:\lab\apache-tmp\Apache24' 'C:\Apache24'
  Remove-Item 'C:\lab\apache-tmp' -Recurse -Force
}

Step "PHP 8.3 from $($phz.Name)"
if (-not (Test-Path 'C:\php\php.exe')) { Expand-Archive $phz.FullName 'C:\php' -Force }
if (-not (Test-Path 'C:\php\php8apache2_4.dll')) { throw 'C:\php\php8apache2_4.dll not found: use the x64 Thread Safe PHP zip.' }
New-Item -ItemType Directory -Force 'C:\php\logs', 'C:\www', 'C:\backup' | Out-Null
if (-not (Test-Path 'C:\php\php.ini')) {
  Copy-Item 'C:\php\php.ini-production' 'C:\php\php.ini'
  Add-Content 'C:\php\php.ini' "`r`nlog_errors = On`r`nerror_log = `"C:\php\logs\php_errors.log`"`r`ndate.timezone = Asia/Kuala_Lumpur`r`n"
}
$path = [Environment]::GetEnvironmentVariable('Path', 'Machine')
if ($path -notlike '*C:\php*') { [Environment]::SetEnvironmentVariable('Path', "$path;C:\php;C:\Apache24\bin", 'Machine') }

Step 'Connect PHP to Apache (httpd.conf)'
$conf = 'C:\Apache24\conf\httpd.conf'
$c = [IO.File]::ReadAllText($conf)
if ($c -notmatch 'php_module') {
  $c = $c.Replace('#ServerName www.example.com:80', 'ServerName localhost:80')
  $c += "`r`n# --- SPPP lab ---`r`nLoadModule php_module `"C:/php/php8apache2_4.dll`"`r`nAddHandler application/x-httpd-php .php`r`nPHPIniDir `"C:/php`"`r`n`r`nAlias /labapp `"C:/www/labapp`"`r`n<Directory `"C:/www/labapp`">`r`n    Require all granted`r`n    DirectoryIndex index.php`r`n</Directory>`r`n"
  [IO.File]::WriteAllText($conf, $c)
}
& 'C:\Apache24\bin\httpd.exe' -t
if ($LASTEXITCODE) { throw 'httpd -t found an error in httpd.conf: read the message above.' }

Step 'Apache2.4 Windows service'
if (-not (Get-Service Apache2.4 -ErrorAction SilentlyContinue)) { & 'C:\Apache24\bin\httpd.exe' -k install }
Set-Service Apache2.4 -StartupType Automatic

Step 'Lab app'
Copy-Item "$build\labapp" 'C:\www\' -Recurse -Force
if (-not (Get-NetFirewallRule -DisplayName 'Lab web 80' -ErrorAction SilentlyContinue)) {
  New-NetFirewallRule -DisplayName 'Lab web 80' -Direction Inbound -Protocol TCP -LocalPort 80 -Action Allow | Out-Null }
Restart-Service Apache2.4

Step 'Smoke check'
try { $r = Invoke-WebRequest 'http://localhost/labapp/' -UseBasicParsing } catch { $r = $null }
if ($r -and $r.Content -match 'orders loaded') { Write-Host 'OK: web stack and labapp ready. Open http://<WIN IP>/labapp from your laptop.' -ForegroundColor Green }
else { Write-Warning 'labapp did not load: read C:\Apache24\logs\error.log and C:\php\logs\php_errors.log' }
