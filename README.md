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

```powershell
# 1. Download the bootstrap script and its published hash
Invoke-WebRequest 'https://github.com/kesatria-awan/sppp-lab-kit/releases/download/v1.0.0/setup.ps1' -OutFile setup.ps1 -UseBasicParsing
Invoke-WebRequest 'https://github.com/kesatria-awan/sppp-lab-kit/releases/download/v1.0.0/setup.ps1.sha256' -OutFile setup.ps1.sha256 -UseBasicParsing

# 2. Verify the bootstrap before running it
$want = (Get-Content .\setup.ps1.sha256).Split()[0].ToUpper()
$got  = (Get-FileHash .\setup.ps1 -Algorithm SHA256).Hash
if ($want -ne $got) { throw "setup.ps1 hash mismatch: want $want, got $got" }

# 3. Install the kit and verify it
powershell -ExecutionPolicy Bypass -File .\setup.ps1
```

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
| Offline verify | `.\setup.ps1 -Offline` | Check an existing `C:\lab\installers` with no network |
| Local kit | `.\setup.ps1 -ZipPath .\dist\sppp-lab-kit-v1.0.0.zip -Sha256 <hash>` | Test a release before publishing |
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

This is a **local review draft**. Nothing has been pushed, published, or made public. The intended repository name is `kesatria-awan/sppp-lab-kit`, visibility **public**, but that decision stays with Syafi after review.

## Licence

Original scripts, docs, and lab app: MIT. Third-party files are **not** bundled by default and keep their own licences. See [`docs/LICENCES.md`](docs/LICENCES.md).
