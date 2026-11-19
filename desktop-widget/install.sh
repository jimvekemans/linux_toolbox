#!/usr/bin/env bash
# Installs deps, registers the widget for autostart on login, and (re)starts it.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

if command -v pacman >/dev/null; then
  missing=(); for p in gtk-layer-shell python-gobject python-cairo jq iw; do pacman -Qq "$p" >/dev/null 2>&1 || missing+=("$p"); done
  [ ${#missing[@]} -gt 0 ] && sudo pacman -S --needed --noconfirm "${missing[@]}"
fi
chmod +x "$here/sysinfo.sh" "$here/widget.py"

mkdir -p "$HOME/.config/autostart"
cat > "$HOME/.config/autostart/desktop-widget.desktop" <<DESK
[Desktop Entry]
Type=Application
Name=Desktop Widget
Comment=System stats card on the desktop background
Exec=$here/widget.py
X-GNOME-Autostart-enabled=true
DESK
echo "autostart entry written"

pkill -f "$here/widget.py" 2>/dev/null || true
sleep 0.3
setsid "$here/widget.py" >/dev/null 2>&1 &
echo "widget started"
