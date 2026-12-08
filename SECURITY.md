# Security notes

## What this kit protects against

| Risk | Control |
|---|---|
| Corrupted or tampered release ZIP | SHA-256 sidecar checked before extraction |
| Path traversal in a ZIP | Every entry resolved and checked against the destination root |
| Wrong or swapped vendor installer | Pinned size + SHA-256 for every file |
| Tampered Microsoft/Zabbix binary | Authenticode status and publisher checked where expected |
| Partial download left in place | Download to a temporary folder, verify, then move |
| Malicious content executed early | No `Invoke-Expression`, no script run before verification |
| Trainer fault script leaking to participants | `build-release.ps1` and `setup.ps1` remove `trainer\`; `verify-labkit.ps1` fails if `trainer-faults.ps1` is present |
| Credentials in the repo | No DSM, VM, or participant secrets; the lab app data is synthetic |

## What it does not protect against

- A compromised GitHub account, release tag, or organization.
- A compromised vendor download host (hash pinning only detects a change, not a malicious first pin).
- A local administrator who ignores a hash mismatch.
- A malicious PowerShell profile on the VM.

Recommended repository settings before any public release:

- Require 2FA on the GitHub organization.
- Protect the `main` branch and release tags.
- Require review for changes to `config/lab-kit.lock.json`, `setup.ps1`, and `scripts\*`.
- Sign release tags with a maintainer key (optional but useful).
- Publish the ZIP and its `.sha256` in the same release.

## If a hash check fails

1. Do not run the file.
2. Do not bypass the check with `-AllowUnpinned` on a production or public path.
3. Compare the vendor page, the version, and the lock entry.
4. If the vendor published a new version, update the lock deliberately with `lock-labkit.ps1` and review the diff.
5. If the version did not change, treat it as a supply-chain warning and report it.

## Secrets

This kit must never contain:

- the shared DSM admin password or any participant VM password;
- a Zabbix database password, Uptime Kuma admin password, Telegram bot token, or SMTP credential;
- student names or real SPPP data.

If a secret is pasted into an issue, a commit, or a log, rotate it and remove it from history. Do not repeat it in chat.

## Reporting

For a company repo, report the issue to the Kesatria Awan maintainer through the normal internal channel. Do not open a public issue that contains a secret, a live address, or an exploit detail.
