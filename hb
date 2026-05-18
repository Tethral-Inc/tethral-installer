#!/usr/bin/env sh
#
# Tethral Homebridge installer — bash entrypoint
#
# What this does:
#   1. Detects your OS
#   2. Installs Homebridge + the Config UI plugin if not already present
#      (delegates to the official homebridge install script)
#   3. Installs the @tethralinc/homebridge-tethral plugin
#   4. Restarts Homebridge if it was already running
#   5. Prints the URL for the Homebridge UI where you finish configuration
#
# Run from any terminal:
#     curl -fsSL https://get.tethral.ai/hb | sh
#
# The Tethral API token is configured via the Homebridge UI, NOT during
# install. After this script finishes, open the UI URL it prints, go to
# the Plugins tab, find Tethral, click the gear icon, and paste your token.
#
# Source + issues: https://github.com/Tethral-Inc/tethral-installer
# SHA-256 sums:    https://get.tethral.ai/

set -eu

# ---------------- pretty output ----------------
if [ -t 1 ]; then
  C_BOLD="$(printf '\033[1m')"; C_DIM="$(printf '\033[2m')"
  C_RED="$(printf '\033[31m')"; C_GREEN="$(printf '\033[32m')"
  C_YELLOW="$(printf '\033[33m')"; C_BLUE="$(printf '\033[34m')"
  C_RESET="$(printf '\033[0m')"
else
  C_BOLD=""; C_DIM=""; C_RED=""; C_GREEN=""; C_YELLOW=""; C_BLUE=""; C_RESET=""
fi
say()  { printf '%s%s%s\n' "$C_BOLD" "$*" "$C_RESET"; }
note() { printf '%s%s%s\n' "$C_DIM"  "$*" "$C_RESET"; }
ok()   { printf '%s✓%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn() { printf '%s!%s %s\n' "$C_YELLOW" "$C_RESET" "$*"; }
fail() { printf '%s✗%s %s\n' "$C_RED"   "$C_RESET" "$*" >&2; exit 1; }

cat <<EOF
${C_BLUE}
  Tethral × Homebridge installer
  https://get.tethral.ai/hb
${C_RESET}
EOF

# ---------------- OS detection ----------------
UNAME_S="$(uname -s 2>/dev/null || echo unknown)"
UNAME_M="$(uname -m 2>/dev/null || echo unknown)"
IS_WSL=0
DISTRO=""
case "$UNAME_S" in
  Linux)
    if grep -qiE 'microsoft|wsl' /proc/version 2>/dev/null; then
      IS_WSL=1
    fi
    if [ -f /etc/os-release ]; then
      # shellcheck disable=SC1091
      . /etc/os-release
      DISTRO="${ID:-unknown}"
    fi
    OS="linux"
    ;;
  Darwin)
    OS="macos"
    DISTRO="macos"
    ;;
  *)
    fail "Unsupported OS: $UNAME_S. Supported: Linux (incl. WSL2), macOS. Windows users: use the PowerShell installer at https://get.tethral.ai/hb.ps1"
    ;;
esac

note "Detected: $OS / $DISTRO / $UNAME_M$([ "$IS_WSL" = 1 ] && echo ' (WSL2)')"

# ---------------- sudo helper ----------------
SUDO=""
if [ "$(id -u)" -ne 0 ]; then
  if command -v sudo >/dev/null 2>&1; then
    SUDO="sudo"
  else
    fail "This script needs root. Install sudo, or re-run as root."
  fi
fi

# ---------------- Node check ----------------
need_node() {
  if ! command -v node >/dev/null 2>&1; then
    return 0  # needs install
  fi
  v=$(node -p 'process.versions.node.split(".").map(Number)[0]')
  if [ "$v" -lt 22 ]; then
    warn "Node $v detected, but Homebridge 2.0 requires Node 22 or 24."
    return 0  # needs upgrade
  fi
  return 1  # ok
}

# ---------------- Homebridge install ----------------
HB_ALREADY=0
if command -v homebridge >/dev/null 2>&1 || command -v hb-service >/dev/null 2>&1; then
  HB_ALREADY=1
  ok "Homebridge already installed: $(command -v homebridge || command -v hb-service)"
else
  say "Installing Homebridge..."
  case "$OS:$DISTRO" in
    linux:ubuntu|linux:debian|linux:raspbian)
      # Official apt repo (handles Node 22 too)
      $SUDO apt-get update -y
      $SUDO apt-get install -y curl gnupg
      curl -sSfL https://repo.homebridge.io/KEY.gpg | $SUDO gpg --dearmor -o /usr/share/keyrings/homebridge.gpg
      echo "deb [signed-by=/usr/share/keyrings/homebridge.gpg] https://repo.homebridge.io stable main" | $SUDO tee /etc/apt/sources.list.d/homebridge.list >/dev/null
      $SUDO apt-get update -y
      $SUDO apt-get install -y homebridge
      ;;
    linux:*)
      # Fedora / RHEL / other Linux — use the catch-all install script from the HB project
      curl -fsSL https://raw.githubusercontent.com/homebridge/homebridge/latest/install.sh | $SUDO bash
      ;;
    macos:*)
      # macOS — same official script (handles brew + node + launchd)
      $SUDO curl -fsSL https://raw.githubusercontent.com/homebridge/homebridge/latest/install.sh | sh
      ;;
  esac
  ok "Homebridge installed"
fi

# ---------------- Tethral plugin install ----------------
say "Installing @tethralinc/homebridge-tethral..."

# Some HB setups create a 'homebridge' OS user that owns the global npm prefix.
# If that user exists, install as them so file ownership stays consistent.
if id homebridge >/dev/null 2>&1; then
  $SUDO -u homebridge -H npm install -g @tethralinc/homebridge-tethral
else
  $SUDO npm install -g @tethralinc/homebridge-tethral
fi
ok "Plugin installed"

# ---------------- Restart Homebridge if needed ----------------
if [ "$HB_ALREADY" = 1 ]; then
  if command -v hb-service >/dev/null 2>&1; then
    $SUDO hb-service restart || warn "Could not auto-restart hb-service; restart Homebridge yourself."
  else
    note "Homebridge wasn't managed by hb-service; restart it however you normally do."
  fi
fi

# ---------------- Find the UI URL ----------------
UI_HOST="localhost"
UI_PORT="8581"
# Best-effort: pull the host's LAN IP for the printed URL
if command -v hostname >/dev/null 2>&1; then
  H_IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
  [ -n "$H_IP" ] && UI_HOST="$H_IP"
fi

# ---------------- Next-steps message ----------------
cat <<EOF

${C_GREEN}${C_BOLD}Install complete.${C_RESET}

  Open Homebridge UI:  ${C_BOLD}http://${UI_HOST}:${UI_PORT}${C_RESET}
  1. Sign in (first run: create admin user)
  2. Plugins tab → find ${C_BOLD}Tethral${C_RESET} → gear icon → paste your API token
  3. Save → Restart
  4. On your iPhone: Home app → + → Add Accessory → More options →
     pick the Homebridge bridge → enter the PIN from the UI's Status page

  Don't have a Tethral API token yet? https://tethral.ai/support
EOF

if [ "$IS_WSL" = 1 ]; then
  cat <<EOF

${C_YELLOW}${C_BOLD}WSL2 note:${C_RESET}
  Mirrored networking is required for HomeKit pairing to work. If you
  haven't already, on your Windows host add this to %USERPROFILE%\\.wslconfig:

    [wsl2]
    networkingMode=mirrored

  Then from PowerShell:  ${C_BOLD}wsl --shutdown${C_RESET}  (next start uses mirrored mode)
EOF
fi

echo ""
exit 0
