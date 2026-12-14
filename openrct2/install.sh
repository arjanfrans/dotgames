#!/usr/bin/env bash
set -euo pipefail

mkdir -p "$HOME/.local/bin"
curl -fsSL https://github.com/OpenRCT2/OpenLauncher/releases/latest/download/openlauncher -o "$HOME/.local/bin/openlauncher"
chmod +x "$HOME/.local/bin/openlauncher"

USER_DIR="$HOME/.config/OpenRCT2"
SAVE_DIR="$USER_DIR/save"
REPO_SAVE_DIR="$(realpath "$(dirname "$0")")/saves"

mkdir -p "$USER_DIR"

if [ -d "$SAVE_DIR" ] && [ ! -L "$SAVE_DIR" ]; then
    if [ -d "$REPO_SAVE_DIR" ]; then
        mv "$SAVE_DIR" "$SAVE_DIR.bak.$(date +%Y%m%d%H%M%S)"
    else
        mv "$SAVE_DIR" "$REPO_SAVE_DIR"
    fi
fi

mkdir -p "$REPO_SAVE_DIR"
ln -sfn "$REPO_SAVE_DIR" "$SAVE_DIR"

STEAM_GAMES="$HOME/snap/steam/common/.local/share/Steam/steamapps/common"
CONFIG="$USER_DIR/config.ini"

set_config() {
    local key="$1" value="$2"
    if grep -q "^$key = " "$CONFIG"; then
        sed -i "s|^$key = .*|$key = \"$value\"|" "$CONFIG"
    else
        sed -i "/^\[general\]/a $key = \"$value\"" "$CONFIG"
    fi
}

[ -f "$CONFIG" ] || echo "[general]" > "$CONFIG"

set_config rct1_path "$STEAM_GAMES/RollerCoaster Tycoon Deluxe"
set_config game_path "$STEAM_GAMES/Rollercoaster Tycoon 2"

"$(dirname "$0")/../pre-commit" --install
