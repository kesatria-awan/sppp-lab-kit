# SPPP lab kit

Reproducible Windows installer kit for the SPPP **Server Management, Monitoring & Backup** course (9-10 Dec 2026).

The old flow copied two folders from a DSM SMB share:

```
\\<DSM>\lab-installers\windows    ->  C:\lab\installers
\\<DSM>\lab-installers\lab-build  ->  C:\lab\build
Get-ChildItem C:\lab -Recurse -File | Unblock-File
```

This repository keeps the **same destination layout** but replaces the SMB source with a pinned GitHub release plus official vendor downloads:

```
GitHub release (lab-build + scripts)  ->  C:\lab\build
Vendor HTTPS files (hash-checked)     ->  C:\lab\installers
```

No lab VM address, DSM address, password, or participant credential is stored here. The script is address-agnostic and resolves hosts at run time.

## Quick start (on WIN-&lt;nn&gt;, PowerShell as Administrator)

Tag `v1.0.0` is published, but its default bootstrap path fails because GitHub serves the `.sha256` sidecar as a binary. `v1.0.1` is the local candidate that fixes it; its URLs return 404 until Syafi approves the re-cut. The command below targets `v1.0.1`.

The SHA-256 below is the reviewed bootstrap pin. Compare against the value printed in the offline course handout, not against the sidecar on the release page: a replaced release can replace its own sidecar.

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

Full student walkthrough, the high-assurance ZIP pin, expected output, and vendor split: [`docs/STUDENT-QUICKSTART.md`](docs/STUDENT-QUICKSTART.md). Release update rules: [`docs/BOOTSTRAP-TRUST.md`](docs/BOOTSTRAP-TRUST.md).

Then run the existing Lab 1A script:

```powershell
powershell -ExecutionPolicy Bypass -File C:\lab\build\install-webstack.ps1
```

Expected: `OK: web stack and labapp ready`.

## What ends up on disk

```
C:\lab\
  build\
    install-webstack.ps1        # unchanged Lab 1A script
    labapp\                     # unchanged lab app (synthetic data only)
      config.php
      index.php
      data\orders.csv
      uploads\2026\*.svg
    dkr\compose.yaml            # trainer reference; participants type it themselves
  installers\
    VC_redist.x64.exe
    httpd-2.4.66-251206-Win64-VS17.zip
    php-8.3.37-Win32-vs16-x64.zip
    zabbix_agent2-7.0.32-windows-amd64-openssl.msi   # Lab 3B
    Synology ... ABB Agent*.msi                      # Lab 4A, manual placement
```

`trainer\trainer-faults.ps1` is deliberately **not** part of the participant kit.

## Integrity and safety

- The release ZIP is checked against its `.sha256` before extraction.
- ZIP entries are checked for path traversal before extraction.
- Every vendor file has a pinned size and SHA-256 in [`config/lab-kit.lock.json`](config/lab-kit.lock.json).
- Microsoft and Zabbix binaries are also checked with Authenticode where a valid signature is expected.
- Nothing is executed before its hash is verified.
- A mismatch deletes the temporary file and stops the script.
- `Unblock-File` runs only after the files are in place.
- No credential is written, logged, or downloaded.

## Modes

| Mode | Command | Use |
|---|---|---|
| Default | `.\setup.ps1` | GitHub release + vendor HTTPS downloads |
| Offline verify | `.\setup.ps1 -Offline` | Skip vendor downloads and verify the existing `C:\lab\installers`; add `-ZipPath` for a fully offline run |
| Local kit | `.\setup.ps1 -ZipPath .\dist\sppp-lab-kit-v1.0.1.zip -Sha256 <hash>` | Test a release before publishing |
| Local vendor files | `.\scripts\fetch-labkit.ps1 -SourceDir D:\usb\windows` | USB fallback, same hash checks |
| Lab-build only | `.\setup.ps1 -SkipVendors` | Copy scripts now, installers later |

## Lab dependencies that remain

This kit removes the **Lab 1A** dependency on `\\<DSM>\lab-installers`. It does **not** remove the DSM from the course:

- **Lab 4 (ABB)** still needs the DSM package, task, portal, and TCP 5510.
- **Lab 5B** still copies the zip to `\\<DSM>\backup-p<nn>`.
- **Lab 6** can still use the `backup-p01` copy as a fallback.

ABB is intentionally **manual**: Synology's redistribution terms and a stable public URL are not confirmed. The trainer places the ABB agent from the USB kit or a private mirror. Lab 4 already has a screenshot fallback.

See [`docs/LAYOUT-AND-LABS.md`](docs/LAYOUT-AND-LABS.md) for the full mapping.

## Repository status

`v1.0.0` was published on 8 Dec 2026 at `kesatria-awan/sppp-lab-kit`. Its default path fails on the binary `.sha256` sidecar, so `v1.0.1` is a **local-only candidate**: not pushed, not tagged, not released. It needs a fresh approval card before publication.

Published v1.0.0 (default path broken): `https://github.com/kesatria-awan/sppp-lab-kit/releases/tag/v1.0.0`

Candidate v1.0.1 (local, not live): `https://github.com/kesatria-awan/sppp-lab-kit/releases/tag/v1.0.1`

## Licence

Original scripts, docs, and lab app: MIT. Third-party files are **not** bundled by default and keep their own licences. See [`docs/LICENCES.md`](docs/LICENCES.md).
