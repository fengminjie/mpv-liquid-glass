#!/usr/bin/env bash
# One-line macOS / Linux installer and updater for mpv-liquid-glass (uosc-style).
# Usage:
#   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/fengminjie/mpv-liquid-glass/main/installers/unix.sh)"
set -euo pipefail

REPO="${MPV_LIQUID_GLASS_REPO:-fengminjie/mpv-liquid-glass}"
TAG="${MPV_LIQUID_GLASS_TAG:-latest}"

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

# Auto-detect mpv config directory (Homebrew ~/.config/mpv, Flatpak, or macOS .app Application Support)
if [[ -n "${MPV_CONFIG_DIR:-}" ]]; then
  TARGET="$MPV_CONFIG_DIR"
elif [[ -d "./portable_config" ]]; then
  TARGET="$(pwd)/portable_config"
elif [[ "$(uname -s)" == "Darwin" && -d "$HOME/Library/Application Support/mpv" && ! -d "${XDG_CONFIG_HOME:-$HOME/.config}/mpv" ]]; then
  TARGET="$HOME/Library/Application Support/mpv"
elif [[ -d "$HOME/.var/app/io.mpv.Mpv/config/mpv" && ! -d "$HOME/.config/mpv" ]]; then
  TARGET="$HOME/.var/app/io.mpv.Mpv/config/mpv"
else
  TARGET="${XDG_CONFIG_HOME:-$HOME/.config}/mpv"
fi

echo "==> mpv-liquid-glass Unix Installer"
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
echo "Installed mpv-liquid-glass successfully! Restart mpv to enjoy."
