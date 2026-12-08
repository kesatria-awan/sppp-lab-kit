# Layout and lab mapping

## Address policy

No lab VM, DSM, gateway, or subnet address is stored in this repository. The kit is address-agnostic.

Network changes are owned by Infra Ops / Network Engineer. If the VM subnet, gateway, or DSM address changes, only the trainer's run-sheet and the live lab details change; this kit and its scripts do not.

Use the confirmed mapping when it is published. Do not hardcode an address in the kit.

## What the old command did

```powershell
net use \\<DSM>\lab-installers /user:<account>
robocopy \\<DSM>\lab-installers\windows   C:\lab\installers /E
robocopy \\<DSM>\lab-installers\lab-build C:\lab\build /E
net use \\<DSM>\lab-installers /delete
Get-ChildItem C:\lab -Recurse -File | Unblock-File
```

## What the new command does

```powershell
powershell -ExecutionPolicy Bypass -File .\setup.ps1
```

It produces the same two destinations:

| Old source | New source | Destination |
|---|---|---|
| `lab-installers\windows` | Vendor HTTPS files, size + SHA-256 checked | `C:\lab\installers` |
| `lab-installers\lab-build` | GitHub release ZIP, SHA-256 checked | `C:\lab\build` |

The old SMB command remains a valid **offline fallback**. `fetch-labkit.ps1 -SourceDir <folder>` verifies a USB copy with the same hashes.

## Proposed lab-guide replacement (for approval, not applied)

Current v5.1 step in Lab 1A:

```powershell
net use \\<DSM>\lab-installers /user:<account>
robocopy \\<DSM>\lab-installers\windows   C:\lab\installers /E
robocopy \\<DSM>\lab-installers\lab-build C:\lab\build /E
net use \\<DSM>\lab-installers /delete
Get-ChildItem C:\lab -Recurse -File | Unblock-File
```

Proposed replacement, if the GitHub release is approved (the exact student block lives in [`STUDENT-QUICKSTART.md`](STUDENT-QUICKSTART.md)):

```powershell
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Tag         = 'v1.0.0'
$SetupSha256 = '248b12e49d94146c3812c98d49f23adae9ceef7451415ef0dc0cefaa576fac23'
$Base        = "https://github.com/kesatria-awan/sppp-lab-kit/releases/download/$Tag"
$Tmp         = Join-Path $env:TEMP "sppp-labkit-$Tag"
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null
Remove-Item "$Tmp\setup.ps1" -Force -ErrorAction SilentlyContinue
Invoke-WebRequest "$Base/setup.ps1" -OutFile "$Tmp\setup.ps1" -UseBasicParsing
$Got = (Get-FileHash "$Tmp\setup.ps1" -Algorithm SHA256).Hash.ToLowerInvariant()
if ($Got -ne $SetupSha256.ToLowerInvariant()) { throw 'setup.ps1 does not match the reviewed handout hash. Do not continue.' }
powershell -ExecutionPolicy Bypass -File "$Tmp\setup.ps1" -Ref $Tag
```

The trainer can pre-stage `setup.ps1` on the VM and hand out only the last line if the room has no GitHub access. The USB fallback is unchanged.

This removes the DSM password prompt from Lab 1A. The guide's later `backup-p<nn>` step (Lab 5B) still asks for it.

## Lab-by-lab mapping

| Lab | What it needs | Exact path | Provided by | Still needs DSM? |
|---|---|---|---|---|
| **1A** | VC++ runtime | `C:\lab\installers\VC_redist.x64.exe` | `fetch-labkit.ps1` | No |
| **1A** | Apache 2.4 x64 | `C:\lab\installers\httpd-2.4*.zip` | `fetch-labkit.ps1` | No |
| **1A** | PHP 8.3 Thread Safe x64 | `C:\lab\installers\php-8.3*.zip` | `fetch-labkit.ps1` | No |
| **1A** | Install script + lab app | `C:\lab\build\install-webstack.ps1`, `C:\lab\build\labapp\` | GitHub release | No |
| **3B** | Zabbix agent 2 MSI | `C:\lab\installers\zabbix_agent2-7.0.32-windows-amd64-openssl.msi` | `fetch-labkit.ps1` | No |
| **4A / 4D** | ABB agent + Recovery Media Creator | `C:\lab\installers\Synology ...` | Manual / private mirror | **Yes** (ABB package, task, portal, TCP 5510) |
| **5B** | Second copy of the app zip | `\\<DSM>\backup-p<nn>\files` | DSM share, resolved at run time | **Yes** |
| **6** | Restore source fallback | `\\<DSM>\backup-p01\files` | DSM share, resolved at run time | **Yes** |

## Why ABB is not in the public kit

Synology's Active Backup for Business agent is proprietary. A stable public download URL and the redistribution terms were not confirmed. Putting it in a public repository could breach Synology's licence.

Handling:

1. Keep ABB out of the public release by default (`build-release.ps1` does this).
2. The trainer places the matching agent and Recovery Media Creator in `C:\lab\installers` from the USB kit or a private mirror.
3. Lab 4 still has its documented screenshot fallback if ABB does not work on the virtual DSM.

## What does not change

- `install-webstack.ps1` is byte-for-byte the tested Lab 1A script. It still expects `C:\lab\installers` and `C:\lab\build`.
- The lab app still reads `labapp\data\orders.csv` and has no database.
- The participant does not type a DSM password for Lab 1A any more. The trainer places ABB files separately for Lab 4.
- The DSM remains the backup target and ABB host for Labs 4-6.

## Version pins

Pins live in `config/lab-kit.lock.json`. Current pins were computed on 8 Dec 2026 from the vendor files:

| File | Version | Size |
|---|---|---|
| `VC_redist.x64.exe` | 14.44.35211 | 25,635,768 |
| `httpd-2.4.66-251206-Win64-VS17.zip` | Apache 2.4.66 VS17 | 11,527,838 |
| `php-8.3.37-Win32-vs16-x64.zip` | PHP 8.3.37 TS x64 | 34,336,253 |
| `zabbix_agent2-7.0.32-windows-amd64-openssl.msi` | Zabbix 7.0.32 | 18,415,616 |

If the trainer's tested USB kit has different versions, run:

```powershell
.\scripts\lock-labkit.ps1 -SourceDir D:\usb\windows
```

Review `config/lab-kit.lock.new.json`, then replace the lock with `-Write`. Do not mix versions between the USB kit and the network kit.
