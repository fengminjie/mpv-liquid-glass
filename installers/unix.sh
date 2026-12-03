#!/usr/bin/env bash
# One-line macOS / Linux installer and updater for mpv-liquid-glass (uosc-style).
# Automatically checks for mpv and offers to install it via Homebrew (macOS) or system package manager (Linux).
# Usage:
#   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/fengminjie/mpv-liquid-glass/main/installers/unix.sh)"
set -euo pipefail

REPO="${MPV_LIQUID_GLASS_REPO:-fengminjie/mpv-liquid-glass}"
TAG="${MPV_LIQUID_GLASS_TAG:-latest}"
OS_NAME="$(uname -s)"

if [[ "$REPO" == *"<OWNER>"* ]]; then
  echo "Error: Repository placeholder <OWNER>/mpv-liquid-glass is not configured yet." >&2
  echo "Set MPV_LIQUID_GLASS_REPO='<owner>/<repo>' and re-run." >&2
  exit 1
fi

for cmd in curl unzip; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Error: '$cmd' is required to install mpv-liquid-glass." >&2
    exit 1
  fi
done

echo "==> mpv-liquid-glass Unix Installer"

# 1. Check mpv availability and offer automatic installation if missing
has_mpv() {
  command -v mpv >/dev/null 2>&1     || [[ -x "/opt/homebrew/bin/mpv" ]]     || [[ -x "/usr/local/bin/mpv" ]]     || [[ -x "/Applications/mpv.app/Contents/MacOS/mpv" ]]     || [[ -x "$HOME/Applications/mpv.app/Contents/MacOS/mpv" ]]
}

ask_yes_default() {
  local prompt="$1"
  if [[ "${MPV_AUTO_INSTALL:-}" == "1" ]]; then
    return 0
  fi
  if [[ -r /dev/tty ]]; then
    local ans=""
    printf "%s [Y/n]: " "$prompt" >/dev/tty
    read -r ans </dev/tty || ans="n"
    [[ -z "$ans" || "$ans" =~ ^[Yy]$ ]]
  else
    return 1
  fi
}

find_brew() {
  if command -v brew >/dev/null 2>&1; then
    command -v brew
  elif [[ -x "/opt/homebrew/bin/brew" ]]; then
    echo "/opt/homebrew/bin/brew"
  elif [[ -x "/usr/local/bin/brew" ]]; then
    echo "/usr/local/bin/brew"
  else
    return 1
  fi
}

if ! has_mpv; then
  echo "mpv was not detected on this machine."
  if [[ "$OS_NAME" == "Darwin" ]]; then
    BREW_BIN=""
    if BREW_BIN="$(find_brew 2>/dev/null)"; then
      if ask_yes_default "Install mpv automatically via Homebrew ($BREW_BIN install mpv)?"; then
        echo "Installing mpv via Homebrew..."
        "$BREW_BIN" install mpv
      else
        echo "Tip: Install mpv later with: brew install mpv"
      fi
    else
      if ask_yes_default "Homebrew is not installed. Install Homebrew and mpv automatically?"; then
        echo "Installing Homebrew..."
        /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
        if BREW_BIN="$(find_brew 2>/dev/null)"; then
          echo "Installing mpv via Homebrew..."
          "$BREW_BIN" install mpv
        fi
      else
        echo "Tip: Install mpv manually from https://mpv.io/installation/ or via Homebrew (brew install mpv)."
      fi
    fi
  else
    if command -v apt-get >/dev/null 2>&1; then
      if ask_yes_default "Install mpv automatically via apt (sudo apt-get install -y mpv)?"; then
        sudo apt-get update && sudo apt-get install -y mpv
      fi
    elif command -v dnf >/dev/null 2>&1; then
      if ask_yes_default "Install mpv automatically via dnf (sudo dnf install -y mpv)?"; then
        sudo dnf install -y mpv
      fi
    elif command -v pacman >/dev/null 2>&1; then
      if ask_yes_default "Install mpv automatically via pacman (sudo pacman -S --needed mpv)?"; then
        sudo pacman -S --needed mpv
      fi
    elif command -v zypper >/dev/null 2>&1; then
      if ask_yes_default "Install mpv automatically via zypper (sudo zypper install -y mpv)?"; then
        sudo zypper install -y mpv
      fi
    else
      echo "Please install an mpv build with vo=gpu-next support: https://mpv.io/installation/"
    fi
  fi
fi

# 2. Auto-detect mpv config directory (Homebrew ~/.config/mpv, Flatpak, or macOS .app Application Support)
if [[ -n "${MPV_CONFIG_DIR:-}" ]]; then
  TARGET="$MPV_CONFIG_DIR"
elif [[ -d "./portable_config" ]]; then
  TARGET="$(pwd)/portable_config"
elif [[ "$OS_NAME" == "Darwin" && -d "$HOME/Library/Application Support/mpv" && ! -d "${XDG_CONFIG_HOME:-$HOME/.config}/mpv" ]]; then
  TARGET="$HOME/Library/Application Support/mpv"
elif [[ -d "$HOME/.var/app/io.mpv.Mpv/config/mpv" && ! -d "$HOME/.config/mpv" ]]; then
  TARGET="$HOME/.var/app/io.mpv.Mpv/config/mpv"
else
  TARGET="${XDG_CONFIG_HOME:-$HOME/.config}/mpv"
fi

echo "Target mpv config directory: $TARGET"

if [[ "$TAG" == "latest" ]]; then
  API_URL="https://api.github.com/repos/$REPO/releases/latest"
else
  API_URL="https://api.github.com/repos/$REPO/releases/tags/$TAG"
fi

RELEASE_JSON="$(curl -fsSL -H 'User-Agent: mpv-liquid-glass-installer' "$API_URL")"
ZIP_URL="$(printf '%s
' "$RELEASE_JSON" | grep -Eo 'https://[^"]+mpv-liquid-glass-[^"]+-install\.zip' | head -n 1)"
if [[ -z "$ZIP_URL" ]]; then
  echo "Error: Could not find installer ZIP asset in release." >&2
  exit 1
fi
SHA_URL="${ZIP_URL}.sha256"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

ZIP_PATH="$TMP_DIR/release.zip"
echo "Downloading $(basename "$ZIP_URL") ..."
curl -fsSL "$ZIP_URL" -o "$ZIP_PATH"

if curl -fsSL "$SHA_URL" -o "$TMP_DIR/release.sha256" 2>/dev/null; then
  EXPECTED="$(awk '{print tolower($1)}' "$TMP_DIR/release.sha256")"
  if command -v sha256sum >/dev/null 2>&1; then
    ACTUAL="$(sha256sum "$ZIP_PATH" | awk '{print tolower($1)}')"
  elif command -v shasum >/dev/null 2>&1; then
    ACTUAL="$(shasum -a 256 "$ZIP_PATH" | awk '{print tolower($1)}')"
  else
    ACTUAL="$EXPECTED"
  fi
  if [[ "$ACTUAL" != "$EXPECTED" ]]; then
    echo "Error: SHA-256 checksum mismatch!" >&2
    exit 1
  fi
  echo "SHA-256 checksum verified."
fi

unzip -q "$ZIP_PATH" -d "$TMP_DIR/pkg"
mkdir -p "$TARGET/scripts" "$TARGET/script-opts" "$TARGET/assets" "$TARGET/fonts"

# Copy core runtime (preserve existing user configs if present)
cp -R "$TMP_DIR/pkg/src/scripts/." "$TARGET/scripts/"
cp -R "$TMP_DIR/pkg/src/assets/." "$TARGET/assets/"
cp -R "$TMP_DIR/pkg/src/fonts/." "$TARGET/fonts/"
cp "$TMP_DIR/pkg/src/script-opts/liquid_glass-locale.json" "$TARGET/script-opts/"
if [[ ! -f "$TARGET/script-opts/liquid_glass.conf" ]]; then
  cp "$TMP_DIR/pkg/src/script-opts/liquid_glass.conf" "$TARGET/script-opts/"
else
  echo "Preserved existing $TARGET/script-opts/liquid_glass.conf"
fi
if [[ -f "$TMP_DIR/pkg/src/script-opts/stats.conf" && ! -f "$TARGET/script-opts/stats.conf" ]]; then
  cp "$TMP_DIR/pkg/src/script-opts/stats.conf" "$TARGET/script-opts/"
fi

# Copy companion plugins
for plugin in "$TMP_DIR/pkg/extras"/*; do
  if [[ -d "$plugin" ]]; then
    cp -R "$plugin" "$TARGET/scripts/"
  fi
done

if [[ ! -f "$TARGET/mpv.conf" ]]; then
  cp "$TMP_DIR/pkg/presets/mpv.conf" "$TARGET/mpv.conf"
  echo "Installed default mpv.conf preset."
else
  echo ""
  echo "Existing mpv.conf was preserved. Make sure it includes:"
  echo "  osc=no"
  echo "  vo=gpu-next"
fi

if [[ ! -f "$TARGET/input.conf" && -f "$TMP_DIR/pkg/presets/input.conf" ]]; then
  cp "$TMP_DIR/pkg/presets/input.conf" "$TARGET/input.conf"
  echo "Installed default input.conf preset."
fi

echo ""
echo "Installed mpv-liquid-glass successfully! Launch 'mpv' (or restart mpv) to enjoy."
