#!/usr/bin/env bash
# Launches Black (Europe) (PS2) in RetroArch with native-style Mouse & Keyboard support.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
iso="$HOME/Games/ROMs/ps2/Black (Europe) (En,Fr,De,Es,It).iso"
core="/usr/lib/libretro/pcsx2_libretro.so"

if [ ! -f "$iso" ]; then
  echo "error: Black ISO not found at $iso (run $here/install.sh first)." >&2
  exit 1
fi

if ! systemctl --user is-active --quiet retroarch-black-mkb.service 2>/dev/null; then
  systemctl --user start retroarch-black-mkb.service 2>/dev/null || {
    "$here/scripts/retroarch-mkb-bridge" --active --game "retroarch:black_europe" >/dev/null 2>&1 &
    bridge_pid=$!
    trap 'kill "$bridge_pid" 2>/dev/null || true' EXIT
  }
fi

exec retroarch -L "$core" "$iso" "$@"
