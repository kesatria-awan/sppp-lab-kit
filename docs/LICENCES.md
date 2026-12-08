# Licences and content review

This is a practical review note, not legal advice.

## Original content in this repository

| Item | Licence | Notes |
|---|---|---|
| `setup.ps1`, `scripts\*`, `docs\*` | MIT | Company-authored tooling. |
| `lab-build\install-webstack.ps1` | MIT | Company-authored Lab 1A script. |
| `lab-build\labapp\*` | MIT | Company-authored demo app. |
| `labapp\data\orders.csv` | MIT | Synthetic rows (`Sample Freight`, `Demo Shipping`, `Example Logistics`). No real customer, vessel, or SPPP data. |
| `labapp\uploads\2026\*.svg` | MIT | Synthetic bill-of-lading placeholders marked "lab sample". |

No SPPP confidential content, participant names, VM credentials, DSM password, or real company records are included.

## Third-party files

These are **not committed** to the repository. `setup.ps1` downloads them from the vendor, or the trainer places them from the USB kit.

| Component | Licence | Bundled in public repo? | What to check |
|---|---|---|---|
| Microsoft Visual C++ 2015-2022 Redistributable | Microsoft Visual Studio licence | No | Microsoft permits redistribution only as part of your application and under its terms. Linking to the official download is the safe route. Do not mirror it publicly. |
| Apache httpd 2.4 (Apache Lounge VS17 build) | Apache License 2.0 | No | Keep `ReadMe.txt` and licence files from the ZIP. The build also carries OpenSSL and other notices; check the Apache Lounge licence page. |
| PHP 8.3 (windows.php.net Thread Safe x64) | PHP Licence 3.01 | No | Keep the `LICENSE` file from the ZIP. |
| Zabbix agent 2 | GNU GPL v2 | No | If you redistribute the MSI, keep the GPL notice and a written offer for the corresponding source, or point to Zabbix's source download. |
| Synology Active Backup for Business Agent / Recovery Media Creator | Proprietary Synology licence | **No, never by default** | Redistribution is not confirmed. Keep it manual or in a private mirror after a licence check. |
| Uptime Kuma | MIT | No | Pulled by Docker at lab time; not part of this kit. |
| Docker Engine / Compose (Ubuntu packages) | Apache 2.0 and others | No | Installed by the participant from Ubuntu packages, not shipped here. |

## Why the default is vendor-download, not a binary mirror

A public repository that hosts Microsoft, Synology, and other installers creates three avoidable problems:

1. **Licence risk.** Some vendors allow redistribution only under conditions that a public GitHub release does not satisfy.
2. **Size.** The four Windows files alone are about 86 MB; a full ABB bundle can add hundreds of MB. GitHub allows large release assets, but the repository becomes a software mirror that must be maintained.
3. **Security updates.** A pinned mirror freezes old installers and hides the need to review a new version.

The default keeps the repository small and reviewable, and still gives the trainer one command.

## If a private binary mirror is approved later

`scripts\build-release.ps1 -IncludeWindows -WindowsSource <folder>` can build a self-contained ZIP for an **internal/private** release. ABB stays excluded unless `-IncludeABB -AcknowledgeAbbLicence` is supplied after a licence review.

Do not switch the public repository to a binary mirror without that review.
