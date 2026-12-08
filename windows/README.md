# `windows\` is intentionally empty in Git

The public repository does **not** carry third-party installers. This folder exists so the expected layout is obvious, and so a release built with `-IncludeWindows` has a place for the files.

`scripts\fetch-labkit.ps1` downloads the following into `C:\lab\installers` (not here, unless you build a bundled release):

- `VC_redist.x64.exe`
- `httpd-2.4.66-251206-Win64-VS17.zip`
- `php-8.3.37-Win32-vs16-x64.zip`
- `zabbix_agent2-7.0.32-windows-amd64-openssl.msi`

ABB files are **not** downloaded automatically. Synology's redistribution terms and a stable public URL are not confirmed. The trainer places them from the USB kit or a private mirror. Lab 4 has a screenshot fallback.

Do not commit `.exe`, `.msi`, or `.zip` files here. See `docs/LICENCES.md` for why.
