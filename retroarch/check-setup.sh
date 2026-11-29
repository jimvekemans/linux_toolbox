#!/usr/bin/env bash
# Verifies RetroArch, NDS/3DS cores, dependencies, symlinks, and 8BitDo Ultimate 2C setup.
set -euo pipefail

ra_dir="$HOME/.config/retroarch"
ok=0
warn=0
fail=0

pass() { printf '[OK]   %s\n' "$1"; ok=$((ok + 1)); }
note() { printf '[WARN] %s\n' "$1"; warn=$((warn + 1)); }
err()  { printf '[FAIL] %s\n' "$1"; fail=$((fail + 1)); }

echo "=== RetroArch Binary & Features ==="
if command -v retroarch >/dev/null 2>&1; then
  pass "retroarch installed: $(retroarch --version | head -n 1)"
  features=$(retroarch --features 2>&1 || true)
  for feat in Vulkan OpenGL PipeWire udev Wayland; do
    if printf '%s\n' "$features" | grep -qiE "$feat.*yes|$feat: yes"; then
      pass "Feature enabled: $feat"
    else
      note "Feature check inconclusive for $feat"
    fi
  done
  if command -v gamemoded >/dev/null 2>&1; then
    pass "GameMode daemon installed: $(command -v gamemoded)"
  else
    err "gamemoded not found"
  fi
else
  err "retroarch command not found"
fi

echo
echo "=== NDS, 3DS & PS2 Libretro Cores ==="
check_core() {
  local so_path=$1 info_name=$2 label=$3
  if [ -f "$so_path" ]; then
    pass "$label binary present: $so_path"
    missing_deps=$(ldd "$so_path" 2>/dev/null | grep "not found" || true)
    if [ -z "$missing_deps" ]; then
      pass "$label shared library dependencies resolved"
    else
      err "$label missing dependencies: $missing_deps"
    fi
  else
    err "$label binary missing: $so_path"
  fi

  if [ -f "$ra_dir/cores/$info_name" ]; then
    pass "$label info present: $ra_dir/cores/$info_name"
  else
    err "$label info missing: $ra_dir/cores/$info_name"
  fi
}

check_core "/usr/lib/libretro/melondsds_libretro.so" "melondsds_libretro.info" "melonDS DS (NDS/DSi)"
check_core "/usr/lib/libretro/azahar_libretro.so" "azahar_libretro.info" "Azahar (3DS)"
check_core "/usr/lib/libretro/pcsx2_libretro.so" "pcsx2_libretro.info" "LRPS2 / ParaLLEl PS2 (PS2)"
if [ -f /usr/lib/libretro/melonds_libretro.so ]; then
  pass "Fallback melonDS core present: /usr/lib/libretro/melonds_libretro.so"
fi
if [ -f /usr/lib/libretro/play_libretro.so ]; then
  pass "Fallback Play! PS2 core present: /usr/lib/libretro/play_libretro.so"
fi

echo
echo "=== Config Symlinks & Directories ==="
for path in \
  "$ra_dir/retroarch.cfg" \
  "$ra_dir/config/melonDS DS" \
  "$ra_dir/config/Azahar" \
  "$ra_dir/config/ParaLLEl PS2" \
  "$ra_dir/config/LRPS2" \
  "$ra_dir/config/melonDS DS/melonDS DS.cfg" \
  "$ra_dir/config/melonDS DS/melonDS DS.opt" \
  "$ra_dir/config/Azahar/Azahar.cfg" \
  "$ra_dir/config/Azahar/Azahar.opt" \
  "$ra_dir/config/ParaLLEl PS2/ParaLLEl PS2.cfg" \
  "$ra_dir/config/ParaLLEl PS2/ParaLLEl PS2.opt" \
  "$ra_dir/config/ParaLLEl PS2/Black (Europe) (En,Fr,De,Es,It).cfg" \
  "$ra_dir/config/ParaLLEl PS2/Black (Europe) (En,Fr,De,Es,It).opt" \
  "$ra_dir/playlists/Sony - PlayStation 2.lpl"; do
  if [ -e "$path" ]; then
    pass "Config present: $path"
  else
    err "Config missing: $path"
  fi
done

for dir in "$HOME/Games/ROMs/nds" "$HOME/Games/ROMs/3ds" "$HOME/Games/ROMs/ps2" "$ra_dir/system" "$ra_dir/saves"; do
  if [ -d "$dir" ]; then
    pass "Directory present: $dir"
  else
    err "Directory missing: $dir"
  fi
done

echo
echo "=== 8BitDo Ultimate 2C 2.4G Controller ==="
if [ -f /etc/udev/rules.d/99-8bitdo-ultimate-2c.rules ]; then
  pass "udev rule installed: /etc/udev/rules.d/99-8bitdo-ultimate-2c.rules"
else
  err "udev rule missing: /etc/udev/rules.d/99-8bitdo-ultimate-2c.rules"
fi

usb_8bitdo=$(lsusb -d 2dc8: 2>/dev/null || true)
if [ -n "$usb_8bitdo" ]; then
  pass "8BitDo USB device detected: $usb_8bitdo"
  if printf '%s\n' "$usb_8bitdo" | grep -q "2dc8:301c"; then
    note "Dongle is currently idle (2dc8:301c); power on the controller to switch to active 2.4G XInput (2dc8:310a)."
  fi
else
  note "No 8BitDo USB dongle/controller currently attached (2dc8:*)."
fi

for prof in \
  8BitDo_Ultimate_2C_Wireless_Controller_USB.cfg \
  8BitDo_Ultimate_2C_Wireless_Controller_Alt.cfg \
  8BitDo_Ultimate_2C_Wireless_Controller_DInput.cfg \
  8BitDo_Ultimate_2C_Wireless_Controller_BT.cfg \
  RetroArch_Mouse_KB_Controller.cfg; do
  if [ -e "$ra_dir/autoconfig/udev/$prof" ]; then
    pass "Autoconfig profile present: $prof"
  else
    err "Autoconfig profile missing: $prof"
  fi
done

echo
echo "=== Black (PS2) & Mouse/Keyboard Bridge ==="
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
black_iso="$HOME/Games/ROMs/ps2/Black (Europe) (En,Fr,De,Es,It).iso"
if [ -f "$black_iso" ]; then
  pass "Black (PS2) ISO present: $black_iso"
else
  err "Black (PS2) ISO missing: $black_iso"
fi

if [ -f /etc/udev/rules.d/69-retroarch-input.rules ]; then
  pass "Input uaccess rule installed: /etc/udev/rules.d/69-retroarch-input.rules"
else
  err "Input uaccess rule missing: /etc/udev/rules.d/69-retroarch-input.rules"
fi

if "$here/scripts/retroarch-mkb-bridge" --self-test; then
  ok=$((ok + 1))
else
  err "retroarch-mkb-bridge --self-test failed"
fi

if systemctl --user is-active --quiet retroarch-black-mkb.service 2>/dev/null; then
  pass "systemd user service active: retroarch-black-mkb.service"
else
  err "systemd user service inactive: retroarch-black-mkb.service"
fi

echo
echo "=== System / BIOS Files ==="
if [ -f "$HOME/Games/BIOS/PS2_bios.zip" ]; then
  pass "PS2 BIOS archive present: $HOME/Games/BIOS/PS2_bios.zip"
else
  note "PS2 BIOS archive not found at $HOME/Games/BIOS/PS2_bios.zip"
fi

for f in SCPH-70012.bin SCPH-77008.bin SCPH-90006.bin; do
  if [ -f "$ra_dir/system/pcsx2/bios/$f" ]; then
    pass "Found PS2 BIOS: $ra_dir/system/pcsx2/bios/$f"
  else
    err "Missing PS2 BIOS: $ra_dir/system/pcsx2/bios/$f"
  fi
done

if [ -f "$ra_dir/system/pcsx2/resources/GameIndex.yaml" ]; then
  pass "Found PS2 GameIndex database: $ra_dir/system/pcsx2/resources/GameIndex.yaml"
else
  err "Missing PS2 GameIndex database: $ra_dir/system/pcsx2/resources/GameIndex.yaml"
fi

nds_bios_ok=true
for f in bios7.bin bios9.bin firmware.bin; do
  if [ -f "$ra_dir/system/$f" ]; then
    pass "Found NDS system file: $ra_dir/system/$f"
  else
    nds_bios_ok=false
  fi
done
if [ "$nds_bios_ok" = false ]; then
  note "Optional NDS BIOS/firmware files not found in $ra_dir/system/ (melonDS DS uses built-in FreeBIOS automatically; real dumps are only needed for DSi mode or BIOS boot)."
fi

echo
printf 'Summary: %d OK, %d warnings, %d failed\n' "$ok" "$warn" "$fail"
[ "$fail" -eq 0 ]
