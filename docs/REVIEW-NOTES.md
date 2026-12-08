# Review notes: GitHub replacement for the DSM installer share

Prepared 8 Dec 2026 for Personal Chief / Syafi. Local draft only.

## What was inspected

| Source | Finding |
|---|---|
| `lab/build/install-webstack.ps1` | Tested Lab 1A script. Expects `C:\lab\installers` (VC++, Apache zip, PHP zip) and `C:\lab\build\labapp`. |
| `lab/build/labapp/` | Demo app. `config.php` has no secret. `orders.csv` has 200 synthetic rows. Six synthetic SVG uploads. |
| `lab/build/dkr/compose.yaml` | Uptime Kuma reference; participants type it themselves. No secret. |
| `lab/build/trainer/trainer-faults.ps1` | Trainer-only fault injection. Must never reach the participant share. Excluded. |
| `source/build/build-labguide.js` | Exact old command: `net use`, two `robocopy` lines to `C:\lab\installers` and `C:\lab\build`, then `Unblock-File`. |
| `source/build/build-forms.js` | Lab kit list: VC++ runtime, Apache Lounge, PHP 8.3 Thread Safe, Zabbix agent 2 MSI, ABB agent + Recovery Media Creator. |
| `lab/SPPP-Hands-on-Lab-Guide.pdf/.docx` | Labs 1A and 5B use the DSM share. Lab 4/5B/6 still need DSM. |
| Local `windows` folder | **Not present anywhere on this host.** The checklist describes it, but the actual binaries are not in `Shared/training`. |

Because the tested USB kit was not available locally, I downloaded the current vendor files on 8 Dec 2026 to compute real pins. If the trainer's tested kit has different versions, re-pin from that folder with `lock-labkit.ps1` before release.

## What actually moves

| Current source | New source | Destination | Notes |
|---|---|---|---|
| `lab-installers\lab-build\install-webstack.ps1` | GitHub release ZIP | `C:\lab\build\install-webstack.ps1` | Byte-identical to the tested script (SHA-256 `7bfb1a71...`). |
| `lab-installers\lab-build\labapp\` | GitHub release ZIP | `C:\lab\build\labapp\` | Byte-identical. Synthetic data only. |
| `lab-installers\windows\VC_redist.x64.exe` | Microsoft official URL | `C:\lab\installers\` | 25.6 MB, SHA-256 pinned, Authenticode checked. |
| `lab-installers\windows\httpd-2.4*.zip` | Apache Lounge VS17 | `C:\lab\installers\` | 11.5 MB, SHA-256 pinned, archive shape checked. |
| `lab-installers\windows\php-8.3*.zip` | windows.php.net | `C:\lab\installers\` | 34.3 MB, SHA-256 pinned, `php8apache2_4.dll` checked. |
| `lab-installers\windows\zabbix_agent2-*.msi` | Zabbix CDN | `C:\lab\installers\` | 18.4 MB, SHA-256 pinned. |
| `lab-installers\windows\Synology ABB ...` | **Manual / private mirror** | `C:\lab\installers\` | Not fetched by the public script. Licence and stable URL unconfirmed. |
| `lab-installers\trainer\` | **Never moved** | n/a | Excluded by the build and removed by setup if it appears. |

## Repo name and structure

Suggested name: **`kesatria-awan/sppp-lab-kit`** (free in the org today; no repo exists with that name).

```
sppp-lab-kit/
  setup.ps1                  # one-command bootstrap
  config/
    lab-kit.lock.json        # vendor URLs, versions, sizes, SHA-256
    bootstrap.sha256         # reviewed setup.ps1 pin; build refuses a mismatch
  scripts/
    fetch-labkit.ps1         # download/copy + verify installers
    lock-labkit.ps1          # re-pin from the tested USB kit
    verify-labkit.ps1        # preflight for Labs 1A/3B/4/5B/6
    build-release.ps1        # build ZIP + .sha256 (no publish)
  lab-build/                 # unchanged Lab 1A payload
  windows/                   # empty in Git; README explains why
  docs/
    STUDENT-QUICKSTART.md    # pinned student command
    BOOTSTRAP-TRUST.md       # trust anchor + release update procedure
  tests/test_draft.py        # offline checks
```

## How the new flow works

```text
offline handout: reviewed setup.ps1 SHA-256
        |
        v
download setup.ps1 -- compare to handout pin -- run only if equal
        |
        v
GitHub release ZIP + .sha256 (or handout-pinned ZIP with -ZipPath)
        |
        v
setup.ps1 -- verify ZIP hash -- safe extract -- copy lab-build
        |
        v
fetch-labkit.ps1 -- HTTPS vendor files -- verify size + SHA-256 + signature
        |
        v
C:\lab\build + C:\lab\installers -- Unblock-File -- verify-labkit.ps1
        |
        v
install-webstack.ps1 (unchanged) -- OK: web stack and labapp ready
```

## Size and licence

| Item | Size | Public-repo verdict |
|---|---|---|
| Our scripts, docs, lab app | ~110 KB uncompressed, ~45 KB ZIP | Safe. MIT. |
| VC++ redist | 25.6 MB | Do not mirror. Microsoft redistribution terms. |
| Apache Lounge ZIP | 11.5 MB | Do not mirror without checking notices. Apache 2.0 plus bundled components. |
| PHP ZIP | 34.3 MB | Do not mirror without keeping the PHP licence. |
| Zabbix MSI | 18.4 MB | GPLv2; mirroring needs source offer. |
| ABB agent / Recovery Media | unknown, likely 100+ MB | **Do not publish.** Proprietary Synology licence; redistribution unconfirmed. |

A full binary mirror would be about 90 MB plus ABB, and would freeze old versions. The default keeps the public repo small and downloads from vendors. A private/internal binary release is available with `build-release.ps1 -IncludeWindows` after review.

## Security review

Controls in the draft:

- bootstrap `setup.ps1` is compared to a reviewed SHA-256 from the offline handout, not the same-release sidecar;
- the release builder refuses to ship when `config/bootstrap.sha256` does not match `setup.ps1`;
- the high-assurance path can pin the release ZIP hash too, via `-ZipPath` and `-Sha256`;
- release ZIP hash checked before extraction;
- ZIP path traversal blocked;
- per-file size + SHA-256;
- Authenticode for Microsoft and Zabbix (required for Microsoft, advisory for Zabbix);
- downloads go to a temp folder, verified, then moved;
- no execution before verification;
- `Unblock-File` only at the end;
- `trainer-faults.ps1` excluded and checked;
- no DSM/VM address, password, token, or participant data.

Not covered: a compromised reviewer who prints a malicious handout, a compromised GitHub account or tag when the student ignores the handout, a compromised vendor host, or a local admin who bypasses a hash. Recommended: org 2FA, protected `main`, protected release tags, review for lock-file changes, and a handout produced outside GitHub.

## DSM and ABB dependencies

The GitHub kit removes **only** the `lab-installers` SMB dependency for Lab 1A and the Windows installer part of Labs 3 and 4.

Still requires the DSM:

| Lab | Dependency | Removed by this kit? |
|---|---|---|
| Lab 1A | Copy installers + build folder over SMB | **Yes** |
| Lab 3B | Zabbix agent MSI from `C:\lab\installers` | **Yes** (file now fetched) |
| Lab 4A/4B/4C | ABB package, task, portal, TCP 5510 | **No** |
| Lab 4D | ABB Recovery Media Creator | **No** (manual file, no server dependency) |
| Lab 5B | Copy zip to `\\<DSM>\backup-p<nn>` | **No** |
| Lab 6 | Optional restore from `backup-p01` | **No** |

ABB on a virtual DSM is still untested. The screenshot fallback in the lab guide is unchanged.

## Address-agnostic change

The steering update moved the lab to a new subnet and gateway. This draft stores **no** lab address:

- no old subnet, no DSM IP, no gateway;
- `setup.ps1` only contacts GitHub and vendor HTTPS hosts;
- `docs/LAYOUT-AND-LABS.md` explicitly says addresses are resolved at run time;
- the lab guide's DSM path remains a placeholder (`\\<DSM>\...`).

Nothing needs to change in the kit when Infra Ops publishes the confirmed mapping. Only the run-sheet and live lab details change.

## Verification performed

| Check | Result |
|---|---|
| PowerShell parser on 7 scripts (pwsh 7.7) | 0 errors |
| `build-release.ps1` on Linux | Built `dist/sppp-lab-kit-v1.0.1.zip` (~46 KB) + `.sha256`; bootstrap pin gate passed |
| `build-release.ps1` v1.0.2 (status text and default tag) | Built `dist/sppp-lab-kit-v1.0.2.zip` + `.sha256`; bootstrap pin changed with the default tag and passed |
| Bootstrap pin gate, wrong pin | Build refused with a mismatch error; no artifact written |
| Bootstrap pin, wrong value | Wrapper rejected `dist/setup.ps1` before running it |
| Bundled release (`-IncludeWindows`) | Earlier v1.0.0-tree run: 83.5 MB ZIP with only the four pinned files; ABB excluded; builder unchanged |
| `setup.ps1` default path, GitHub binary sidecar | `.sha256` decoded from `byte[]`; ZIP `3b6c970b...` verified; READY for Lab 1A |
| `setup.ps1` default path, v1.0.1 local octet-stream server | Candidate ZIP verified; READY for Lab 1A |
| `setup.ps1` local ZIP + correct hash | Candidate ZIP verified; extracted, copied, preflight ran |
| `setup.ps1` full vendor-download path | Downloaded all four vendor files over HTTPS, verified, READY for Lab 1A |
| `setup.ps1` wrong hash | Stopped before install; no `C:\lab` created |
| `setup.ps1 -Offline` with pre-placed installers | 4/4 verified, READY for Lab 1A; no vendor download |
| `setup.ps1 -Offline` with missing installers | Fails with the required files listed as missing |
| `fetch-labkit.ps1 -SourceDir` with real vendor files | 4/4 hashes + sizes verified |
| Corrupted VC++ copy | Size mismatch rejected; nothing placed |
| `verify-labkit.ps1` on complete kit | READY for Lab 1A, ABB warnings only |
| `tests/test_draft.py` | 81 checks pass, including 4 vendor hashes (69 without them) |
| `install-webstack.ps1` vs source | Byte-identical (`7bfb1a71...`) |
| ZIP contents | No `trainer-faults.ps1`, no ABB, no vendor binaries |

Not tested: actual execution on Windows Server 2022 / PowerShell 5.1. The lab VMs are unreachable from this host. The `install-webstack.ps1` script itself is unchanged and already tested per the course notes.

## Decisions and remaining actions

Settled:

1. **Repository and visibility:** public under the Kesatria Awan org, `kesatria-awan/sppp-lab-kit`.
2. **Distribution:** vendor-download only; no third-party binaries in the public repo.
3. **ABB:** manual and DSM-dependent; never published in the public repo. Lab 4 keeps its screenshot fallback.
4. **Lab 1A:** the pinned GitHub command replaces the `net use` + `robocopy` SMB fetch; the participant guide uses it when republished.
5. **Licence:** own content MIT; third-party files keep their own licences.
6. **Version pins:** the 8 Dec 2026 pins in `config/lab-kit.lock.json`; do not mix with a different USB kit.

Remaining actions:

1. **v1.0.2 status-text patch:** review the local correction; it also moves the default tag, so the bootstrap pin changes. Push, tag, and release still need their own approval card. `v1.0.1` is published and fixes the `v1.0.0` default path.
2. **Handout:** print or distribute the reviewed bootstrap pin (and preferably the ZIP pin) from `docs/BOOTSTRAP-TRUST.md`.
3. **Windows validation:** one fresh Windows Server 2022 / PowerShell 5.1 smoke test on WIN-nn before class. Keep docs staged until it passes.
