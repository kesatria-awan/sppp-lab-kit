# Student quick start: Lab 1A

Use this on **WIN-nn** (Windows Server 2022, PowerShell 5.1, **Run as Administrator**).

Planned repository: `kesatria-awan/sppp-lab-kit`
Candidate release tag: `v1.0.1` (local, not published)

> **Status:** `v1.0.0` is published, but its default path fails because GitHub serves the `.sha256` sidecar as a binary. This `v1.0.1` candidate fixes that. Its URLs return 404 until Syafi approves the re-cut. Until then, use the published v1.0.0 high-assurance ZIP-pin path or the DSM share.

## Trust pin: read this first

The release publishes `setup.ps1` and `setup.ps1.sha256` in the same place. That sidecar catches a broken download, but it **cannot prove** that the release was not replaced: an attacker who can replace the script can replace its sidecar too.

The real trust anchor is the **SHA-256 printed in your offline course handout**, taken from a reviewed release. Compare against that value, not against the copy on the release page.

Reviewed draft pin for `v1.0.1`:

```text
4a941a3a81e200299837cd9a6a5025224481a4515940073650a571d40e94c130
```

If the trainer re-cuts the release, the handout and this value change together. Do not install if they differ.

## The command

Copy this whole block into an elevated PowerShell window. Change `$Tag` and `$SetupSha256` only when the handout gives you a different reviewed release.

```powershell
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Tag         = 'v1.0.1'
$SetupSha256 = '4a941a3a81e200299837cd9a6a5025224481a4515940073650a571d40e94c130'
$Base        = "https://github.com/kesatria-awan/sppp-lab-kit/releases/download/$Tag"
$Tmp         = Join-Path $env:TEMP "sppp-labkit-$Tag"
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null
Remove-Item "$Tmp\setup.ps1" -Force -ErrorAction SilentlyContinue

Invoke-WebRequest "$Base/setup.ps1" -OutFile "$Tmp\setup.ps1" -UseBasicParsing

$Got = (Get-FileHash "$Tmp\setup.ps1" -Algorithm SHA256).Hash.ToLowerInvariant()
if ($Got -ne $SetupSha256.ToLowerInvariant()) {
  throw 'setup.ps1 does not match the reviewed hash in your handout. Do not continue.'
}

powershell -ExecutionPolicy Bypass -File "$Tmp\setup.ps1" -Ref $Tag
```

`setup.ps1` then downloads `sppp-lab-kit-v1.0.1.zip` and its `.sha256`, checks them, extracts safely, copies `lab-build` to `C:\lab\build`, fetches the vendor installers into `C:\lab\installers`, and runs `Unblock-File`. No DSM password is needed for this step.

## High-assurance path: pin the ZIP too

The step above authenticates `setup.ps1` but lets it verify the ZIP against a same-origin sidecar. If the handout also prints the release ZIP SHA-256, you can authenticate the payload as well. This uses the existing local-ZIP mode; no extra code runs from the release.

```powershell
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Tag         = 'v1.0.1'
$SetupSha256 = '4a941a3a81e200299837cd9a6a5025224481a4515940073650a571d40e94c130'
$ZipSha256   = '<release ZIP SHA-256 from your handout>'
$Base        = "https://github.com/kesatria-awan/sppp-lab-kit/releases/download/$Tag"
$Tmp         = Join-Path $env:TEMP "sppp-labkit-$Tag"
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null
Remove-Item "$Tmp\setup.ps1", "$Tmp\kit.zip" -Force -ErrorAction SilentlyContinue

Invoke-WebRequest "$Base/setup.ps1" -OutFile "$Tmp\setup.ps1" -UseBasicParsing
$Got = (Get-FileHash "$Tmp\setup.ps1" -Algorithm SHA256).Hash.ToLowerInvariant()
if ($Got -ne $SetupSha256.ToLowerInvariant()) { throw 'setup.ps1 hash mismatch. Do not continue.' }

Invoke-WebRequest "$Base/sppp-lab-kit-$Tag.zip" -OutFile "$Tmp\kit.zip" -UseBasicParsing
$GotZip = (Get-FileHash "$Tmp\kit.zip" -Algorithm SHA256).Hash.ToLowerInvariant()
if ($GotZip -ne $ZipSha256.ToLowerInvariant()) { throw 'Release ZIP hash mismatch. Do not continue.' }

powershell -ExecutionPolicy Bypass -File "$Tmp\setup.ps1" -ZipPath "$Tmp\kit.zip" -Sha256 $ZipSha256 -Ref $Tag
```

Use the high-assurance path when the handout can be printed or saved before class. `setup.ps1` never downloads the ZIP or its sidecar in that mode.

## Expected output

```text
[ok]   Release ZIP SHA-256 verified: <hash>
[ok]   lab-build copied to C:\lab\build
[ok]   VC_redist.x64.exe ... SHA-256 verified for Lab 1A.
[ok]   httpd-2.4.66-251206-Win64-VS17.zip ... SHA-256 verified for Lab 1A.
[ok]   php-8.3.37-Win32-vs16-x64.zip ... SHA-256 verified for Lab 1A.
[ok]   zabbix_agent2-7.0.32-windows-amd64-openssl.msi ... SHA-256 verified for Lab 3B.
READY: lab-build and the Windows installers are in place.
Next: powershell -ExecutionPolicy Bypass -File C:\lab\build\install-webstack.ps1
```

If ABB is not present, expect this instead; Lab 1A still works:

```text
READY for Lab 1A, with optional files still to place (see warnings).
Next: powershell -ExecutionPolicy Bypass -File C:\lab\build\install-webstack.ps1
```

That is a yellow warning and exit code `2` instead of `0`.

## Then run Lab 1A

```powershell
powershell -ExecutionPolicy Bypass -File C:\lab\build\install-webstack.ps1
```

Expected final line: `OK: web stack and labapp ready`.

## What the release contains, and what it downloads

| Item | Source | In the release ZIP? |
|---|---|---|
| `install-webstack.ps1`, `labapp\`, `dkr\compose.yaml` | GitHub release | **Yes** |
| `VC_redist.x64.exe` | Microsoft official URL | No, fetched and hash-checked |
| `httpd-2.4*.zip` | Apache Lounge official URL | No, fetched and hash-checked |
| `php-8.3*.zip` | windows.php.net official URL | No, fetched and hash-checked |
| `zabbix_agent2-*.msi` | Zabbix official URL | No, fetched and hash-checked |
| Synology ABB Agent / Recovery Media Creator | **Manual** | **No** |

The release does **not** carry third-party binaries. Each vendor file has a pinned size and SHA-256 in `config/lab-kit.lock.json`, and Microsoft/Zabbix files also get an Authenticode check on Windows.

## If GitHub is unreachable

Use the trainer's USB copy with the same checks:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\fetch-labkit.ps1 -SourceDir D:\usb\windows
```

## What still needs the DSM

- **Lab 4:** ABB agent, backup task, portal, TCP 5510.
- **Lab 5B:** copy the zip to `\\<DSM>\backup-p<nn>`.
- **Lab 6:** optional restore from `backup-p01`.

ABB files are placed by the trainer from the USB kit or a private mirror. Do not upload them to the public repository.
