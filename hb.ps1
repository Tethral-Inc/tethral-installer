# Tethral Homebridge installer - Windows / PowerShell entrypoint
#
# What this does:
#   1. Verifies Windows 11 22H2+ (required for WSL2 mirrored networking)
#   2. Installs WSL2 + Ubuntu if missing
#   3. Writes the .wslconfig snippet that enables mirrored networking
#      (the one thing that makes HomeKit pairing work from inside WSL)
#   4. Runs the bash installer (get.tethral.ai/hb) inside WSL2 to install
#      Homebridge + the @tethralinc/homebridge-tethral plugin
#   5. Prints the WSL IP + Homebridge UI URL
#
# Run in an elevated PowerShell (right-click PowerShell -> Run as administrator):
#     iwr -useb https://get.tethral.ai/hb.ps1 | iex
#
# Why WSL2 instead of native Windows:
#   - Windows' built-in DNS Client intercepts mDNS by default, making
#     Homebridge undiscoverable to iPhones
#   - Chrome and Android Debug Bridge compete for UDP 5353
#   - WSL2 with mirrored networking gives Homebridge its own kernel and
#     network stack, sidestepping all of the above
#
# Source + issues: https://github.com/Tethral-Inc/tethral-installer

$ErrorActionPreference = 'Stop'

# ----------------- pretty output -----------------
function Say   { param([string]$m) Write-Host $m -ForegroundColor White }
function Note  { param([string]$m) Write-Host $m -ForegroundColor DarkGray }
function Ok    { param([string]$m) Write-Host "  $m" -ForegroundColor Green }
function Warn  { param([string]$m) Write-Host "  $m" -ForegroundColor Yellow }
function Fail  { param([string]$m) Write-Host "  $m" -ForegroundColor Red; exit 1 }

Write-Host ""
Write-Host "  Tethral x Homebridge installer (Windows)" -ForegroundColor Cyan
Write-Host "  https://get.tethral.ai/hb.ps1" -ForegroundColor DarkGray
Write-Host ""

# ----------------- Elevation check -----------------
$isAdmin = ([Security.Principal.WindowsPrincipal] `
  [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole( `
  [Security.Principal.WindowsBuiltInRole] 'Administrator')
if (-not $isAdmin) {
  Fail "This installer must run in an elevated PowerShell. Right-click PowerShell -> Run as administrator, then re-run."
}

# ----------------- Windows version check -----------------
$build = [int](Get-CimInstance Win32_OperatingSystem).BuildNumber
if ($build -lt 22621) {
  Write-Host ""
  Warn "Detected Windows build $build."
  Warn "WSL2 mirrored networking (required for HomeKit pairing) needs Windows 11"
  Warn "22H2 (build 22621) or later."
  Write-Host ""
  Note "Options:"
  Note "  1. Update Windows: Settings -> Windows Update"
  Note "  2. Run Homebridge on a Raspberry Pi instead. Guide:"
  Note "     https://github.com/Tethral-Inc/homebridge-tethral/blob/latest/docs/install/raspberry-pi.md"
  exit 1
}
Ok "Windows 11 build $build (22H2+) - meets requirements"

# ----------------- WSL detection / install -----------------
$wslPath = (Get-Command wsl.exe -ErrorAction SilentlyContinue)?.Source
if (-not $wslPath) {
  Say ""
  Say "WSL2 not detected. Installing WSL2 + Ubuntu..."
  Note "This will require a REBOOT. After rebooting, run this script again."
  Note "Ubuntu will prompt you to create a Linux username and password"
  Note "the first time it launches - set them, they're separate from Windows."
  Write-Host ""
  $resp = Read-Host "Continue? [Y/n]"
  if ($resp -notin @('', 'y', 'Y')) { Fail "Aborted." }

  wsl --install --no-launch -d Ubuntu
  Write-Host ""
  Warn "WSL2 installed. REBOOT NOW, then re-run this script:"
  Warn "  iwr -useb https://get.tethral.ai/hb.ps1 | iex"
  exit 0
}
Ok "WSL2 already installed"

# ----------------- Default distro check -----------------
$distros = (wsl.exe --list --quiet 2>$null) -replace "`0", "" | Where-Object { $_ -ne '' }
if (-not ($distros -contains 'Ubuntu' -or $distros -contains 'Ubuntu-22.04' -or $distros -contains 'Ubuntu-24.04')) {
  Say ""
  Say "No Ubuntu distro found in WSL. Installing Ubuntu..."
  wsl --install -d Ubuntu --no-launch
  Write-Host ""
  Warn "Ubuntu installed. Open the Ubuntu app once from your Start menu to"
  Warn "create your Linux username and password, then re-run this script."
  exit 0
}
Ok "Ubuntu distro is present in WSL"

# ----------------- Write .wslconfig for mirrored networking -----------------
$wslConfigPath = Join-Path $env:USERPROFILE '.wslconfig'
$desiredBlock = "[wsl2]`r`nnetworkingMode=mirrored`r`n"
$needsRewrite = $true
if (Test-Path $wslConfigPath) {
  $existing = Get-Content $wslConfigPath -Raw
  if ($existing -match 'networkingMode\s*=\s*mirrored') {
    $needsRewrite = $false
    Ok ".wslconfig already has mirrored networking enabled"
  } else {
    Warn ".wslconfig exists but does not enable mirrored networking."
    Warn "Backing up to .wslconfig.bak and replacing."
    Copy-Item $wslConfigPath "$wslConfigPath.bak" -Force
  }
}
if ($needsRewrite) {
  Set-Content -Path $wslConfigPath -Value $desiredBlock -Encoding ASCII
  Ok "Wrote $wslConfigPath with mirrored networking"
  Note "Shutting down WSL so the new config takes effect..."
  wsl --shutdown
  Start-Sleep -Seconds 2
}

# ----------------- Run the bash installer inside WSL -----------------
Say ""
Say "Running the bash installer inside WSL2..."
Note "(This installs Homebridge + the @tethralinc/homebridge-tethral plugin"
Note "inside Ubuntu. You'll be prompted for your Linux sudo password.)"
Write-Host ""

wsl.exe -e bash -c "curl -fsSL https://get.tethral.ai/hb | sh"
if ($LASTEXITCODE -ne 0) {
  Fail "The bash installer inside WSL2 failed. Re-run this script after fixing the issue inside WSL."
}

# ----------------- Find WSL's LAN IP for the success message -----------------
$wslIp = (wsl.exe -e bash -c "hostname -I | awk '{print `$1}'" 2>$null).Trim()
$uiHost = if ($wslIp) { $wslIp } else { 'localhost' }

# ----------------- Success message -----------------
Write-Host ""
Write-Host "Install complete." -ForegroundColor Green
Write-Host ""
Write-Host "  Open Homebridge UI:  http://${uiHost}:8581" -ForegroundColor White
Write-Host "  1. Sign in (first run: create admin user)"
Write-Host "  2. Plugins tab -> find Tethral -> gear icon -> paste your API token"
Write-Host "  3. Save -> Restart"
Write-Host "  4. On your iPhone: Home app -> + -> Add Accessory -> More options ->"
Write-Host "     pick the Homebridge bridge -> enter the PIN from the UI's Status page"
Write-Host ""
Write-Host "  Don't have a Tethral API token yet? https://tethral.ai/support"
Write-Host ""
Note "Tip: keep your Windows machine awake while Homebridge runs."
Note "Settings -> System -> Power & battery -> set Sleep timers to Never."
Write-Host ""
