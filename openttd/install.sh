#!/usr/bin/env bash
set -euo pipefail

CDN="https://cdn.openttd.org"

latest_stable() {
    curl -fsSL "$CDN/$1-releases/latest.yaml" \
        | awk '/- version:/ { v = $3 } /name: stable/ { print v; exit }'
}

OPENTTD_VERSION="$(latest_stable openttd)"
OPENGFX_VERSION="$(latest_stable opengfx)"

INSTALL_DIR="$HOME/.local/opt/openttd"
rm -rf "$INSTALL_DIR"
mkdir -p "$INSTALL_DIR" "$HOME/.local/bin"
curl -fsSL "$CDN/openttd-releases/$OPENTTD_VERSION/openttd-$OPENTTD_VERSION-linux-generic-amd64.tar.xz" \
    | tar -xJ -C "$INSTALL_DIR" --strip-components=1
ln -sfn "$INSTALL_DIR/openttd" "$HOME/.local/bin/openttd"

USER_DIR="$HOME/.local/share/openttd"
BASESET_DIR="$USER_DIR/baseset"
mkdir -p "$BASESET_DIR"
rm -f "$BASESET_DIR"/opengfx-*.tar
OPENGFX_ZIP="$(mktemp --suffix=.zip)"
curl -fsSL "$CDN/opengfx-releases/$OPENGFX_VERSION/opengfx-$OPENGFX_VERSION-all.zip" -o "$OPENGFX_ZIP"
unzip -oq "$OPENGFX_ZIP" -d "$BASESET_DIR"
rm -f "$OPENGFX_ZIP"

SAVE_DIR="$USER_DIR/save"
REPO_SAVE_DIR="$(realpath "$(dirname "$0")")/saves"

if [ -d "$SAVE_DIR" ] && [ ! -L "$SAVE_DIR" ]; then
    if [ -d "$REPO_SAVE_DIR" ]; then
        mv "$SAVE_DIR" "$SAVE_DIR.bak.$(date +%Y%m%d%H%M%S)"
    else
        mv "$SAVE_DIR" "$REPO_SAVE_DIR"
    fi
fi

mkdir -p "$REPO_SAVE_DIR"
ln -sfn "$REPO_SAVE_DIR" "$SAVE_DIR"

"$(dirname "$0")/../pre-commit" --install
