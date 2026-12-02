#!/usr/bin/env bash
# Links black-metal-shell into ~/.config/quickshell/black-metal-shell
# and generates the default dusty-rose Layer 4 app palettes.
# Usage: ./install.sh [--no-apps]
set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)"
QS_DIR="$HOME/.config/quickshell"
LINK="$QS_DIR/black-metal-shell"

mkdir -p "$QS_DIR"
ln -sfn "$SRC" "$LINK"
echo "Linked $SRC -> $LINK"

if [[ "${1:-}" != "--no-apps" ]]; then
    python3 "$SRC/scripts/apply-theme.py" --static "$SRC/themes/black-metal.json"
fi

echo ""
echo "Launch live with:"
echo "  qs -c black-metal-shell -d"
echo ""
echo "Trigger modules from ~/.config/niri/config.kdl with:"
echo "  qs -c black-metal-shell ipc call launcher toggle"
echo "  qs -c black-metal-shell ipc call launcher clipboard"
echo "  qs -c black-metal-shell ipc call wallpaper toggle"
echo "  qs -c black-metal-shell ipc call wallpaper random"
echo "  qs -c black-metal-shell ipc call controlcenter toggle"
echo "  qs -c black-metal-shell ipc call notifications clear"
echo "  qs -c black-metal-shell ipc call dashboard toggle"
echo "  qs -c black-metal-shell ipc call settings toggle"
echo "  qs -c black-metal-shell ipc call power toggle"
