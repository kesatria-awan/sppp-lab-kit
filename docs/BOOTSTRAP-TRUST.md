# Bootstrap trust and release updates

## The problem

Publishing `setup.ps1` and `setup.ps1.sha256` in the same release is useful for spotting a broken transfer, but it is **not authentication**. Anyone who can replace one can replace the other. The student needs one value that came from a different, reviewed channel.

## The trust anchor

The offline course handout carries the SHA-256 of `setup.ps1` for a reviewed release. The student compares the downloaded script against that printed value before running it.

```text
reviewed release  ->  setup.ps1 SHA-256  ->  printed handout (offline)
                                      \->  config/bootstrap.sha256 (repository record)
```

`config/bootstrap.sha256` is the repository's record of the reviewed pin. It is **not** the trust anchor by itself: a compromised repository can change it. The printed handout is the anchor. The repository value exists so tests and the release builder can refuse a stale or accidental build.

Current reviewed draft pin for `v1.0.1` (local candidate; `v1.0.0` is published but its default path fails):

```text
4a941a3a81e200299837cd9a6a5025224481a4515940073650a571d40e94c130  setup.ps1
```

## Release update procedure

1. Review the `setup.ps1` diff and the rest of the release diff.
2. Build the release candidate with `scripts/build-release.ps1`.
3. Compute the bootstrap hash:
   ```powershell
   (Get-FileHash .\dist\setup.ps1 -Algorithm SHA256).Hash.ToLowerInvariant()
   ```
4. Update three places to the same value:
   - `config/bootstrap.sha256`
   - the `$SetupSha256` line in `docs/STUDENT-QUICKSTART.md`
   - the `$SetupSha256` line in `README.md`
5. Rebuild. `build-release.ps1` refuses to build when `config/bootstrap.sha256` does not match `setup.ps1`.
6. Print the handout with the repo, tag, bootstrap hash, release ZIP hash, reviewer, and date.
7. Publish the release, then publish the handout. Never edit a published tag; cut a new tag instead.

The release builder writes `dist/setup.ps1.sha256` for the release page. Treat that file as convenience only. The handout is the reviewed pin.

## If the bootstrap hash does not match

1. Do not run the script.
2. Do not continue with the trainer's sidecar value.
3. Compare the handout, the tag, and the printed date.
4. Report it. A mismatch on an unchanged tag is a supply-chain warning.

## Also pin the ZIP for full payload authentication

The default bootstrap verifies the release ZIP against a sidecar downloaded from the same release. That protects against corruption, not against a replaced release. When the handout prints the ZIP hash too, use the high-assurance path in [`STUDENT-QUICKSTART.md`](STUDENT-QUICKSTART.md): download the ZIP yourself, compare it to the handout, and pass it with `-ZipPath` and `-Sha256`. `setup.ps1` then verifies the payload against the handout value and never downloads the sidecar.

For a class with printed handouts, prefer this path. It authenticates both the code that runs and the payload it installs.

## Handout template

```text
SPPP Server Management, Monitoring & Backup
Lab kit handout (WIN-nn)

Repository : https://github.com/kesatria-awan/sppp-lab-kit
Release tag: v1.0.1
setup.ps1 SHA-256 : 4a941a3a81e200299837cd9a6a5025224481a4515940073650a571d40e94c130
Release ZIP SHA-256: <fill after the final build>
Reviewed by / date: <name> / <date>

Use docs/STUDENT-QUICKSTART.md. Do not take the setup hash from the
release page; use the value printed above.
```

## What this does not protect against

- A compromised reviewer who prints a malicious hash.
- A compromised GitHub organization that replaces both the release and the repository, **if** the student ignores the handout and copies the hash from the repository or release page.
- A local administrator who removes the check or runs an unverified copy.

The handout must be produced and distributed outside GitHub for the anchor to mean anything.
