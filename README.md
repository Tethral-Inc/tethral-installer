# tethral-installer

Source for the one-line installers served at:

- **`https://get.tethral.ai/hb`** — bash, for Linux / macOS / Raspberry Pi / WSL2
- **`https://get.tethral.ai/hb.ps1`** — PowerShell, for Windows 11 (bootstraps WSL2 + runs the bash installer inside)

Both install:

1. Node 22 (if missing)
2. Homebridge + the Homebridge Config UI plugin (if missing) — via the official `homebridge` install path for the platform (apt repo / universal install script / brew)
3. The `@tethralinc/homebridge-tethral` npm package
4. Restart Homebridge if it was already running

The Tethral API token is **not** part of the install flow — the user configures it via the Homebridge UI after install. This keeps tokens out of shell pipes and out of any log file.

## Quick start

```sh
# macOS, Linux, Raspberry Pi, WSL2
curl -fsSL https://get.tethral.ai/hb | sh

# Windows 11 (in elevated PowerShell)
iwr -useb https://get.tethral.ai/hb.ps1 | iex
```

## Design notes

- **Idempotent.** Re-running the installer is safe — it detects existing Homebridge and Tethral plugin installs and skips reinstall.
- **Delegates the hard parts.** OS-specific Node + Homebridge install is delegated to the official `homebridge` install scripts (`https://repo.homebridge.io` apt repo for Debian/Ubuntu, the universal `install.sh` for everything else). We don't reimplement what the upstream already handles.
- **No secrets in the install flow.** Tokens, pair codes, and HomeKit pairing are all UI-driven after the installer finishes.
- **Trust-able.** Scripts are public, short, and reviewable. SHA-256 sums for each release are visible at the landing page.
- **WSL2 mirrored networking.** The PowerShell installer writes `%USERPROFILE%\.wslconfig` with `networkingMode=mirrored` so the Linux VM appears as its own device on the LAN — required for HomeKit pairing to work from inside WSL.

## Hosting

The two scripts + `index.html` are served from this repo via Cloudflare Pages. The repo root is the deploy directory; no build step. Custom domain: `get.tethral.ai`.

## Repository layout

```
tethral-installer/
├── hb            served at https://get.tethral.ai/hb
├── hb.ps1        served at https://get.tethral.ai/hb.ps1
├── index.html    served at https://get.tethral.ai/
├── README.md     (this file)
└── LICENSE       Apache 2.0
```

## Versioning

This repo is unversioned — the latest commit is what `get.tethral.ai/hb` serves. The thing being installed (the plugin) IS versioned at `@tethralinc/homebridge-tethral` on npm and the installer always pulls `latest`. If you need to pin a specific plugin version, install Homebridge manually and `npm install -g @tethralinc/homebridge-tethral@x.y.z`.

## Issues

File at https://github.com/Tethral-Inc/tethral-installer/issues. For Tethral plugin or account issues, file at https://github.com/Tethral-Inc/homebridge-tethral/issues.
