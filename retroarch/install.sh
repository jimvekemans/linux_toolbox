#!/usr/bin/env bash
# Installs RetroArch, NDS (melonDS DS), 3DS (Azahar), and PS2 (LRPS2 / ParaLLEl PS2) cores,
# 8BitDo Ultimate 2C udev rules/autoconfig, BIOS files, and symlinks the tuned config.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ts=$(date +%Y%m%d-%H%M%S)
ra_dir="$HOME/.config/retroarch"

link() { # link <source> <target>
  local src=$1 dst=$2
  mkdir -p "$(dirname "$dst")"
  if [ -L "$dst" ]; then
    rm "$dst"
  elif [ -e "$dst" ]; then
    mv "$dst" "$dst.bak-$ts"
    echo "backed up $dst -> $dst.bak-$ts"
  fi
  ln -s "$src" "$dst"
  echo "linked $dst -> $src"
}

if ! command -v pacman >/dev/null 2>&1; then
  echo "error: pacman not found (this installer targets CachyOS/Arch Linux)." >&2
  exit 1
fi

official_pkgs=(
  retroarch
  retroarch-assets-ozone
  retroarch-assets-xmb
  retroarch-assets-glui
  libretro-core-info
  libretro-shaders-slang
  librashader
  libretro-overlays
  libretro-melonds
  libretro-play
  gamemode
  libdecor
  unzip
)

missing_official=()
for p in "${official_pkgs[@]}"; do
  pacman -Qq "$p" >/dev/null 2>&1 || missing_official+=("$p")
done
if [ ${#missing_official[@]} -gt 0 ]; then
  echo "Installing official packages: ${missing_official[*]}"
  sudo pacman -S --needed --noconfirm "${missing_official[@]}"
else
  echo "All official packages already installed."
fi

if ! command -v paru >/dev/null 2>&1; then
  echo "error: paru not found; install AUR packages manually: libretro-melondsds-bin libretro-azahar-bin retroarch-autoconfig-udev-git" >&2
  exit 1
fi

aur_pkgs=(
  libretro-melondsds-bin
  libretro-azahar-bin
  retroarch-autoconfig-udev-git
)

missing_aur=()
for p in "${aur_pkgs[@]}"; do
  pacman -Qq "$p" >/dev/null 2>&1 || missing_aur+=("$p")
done
if [ ${#missing_aur[@]} -gt 0 ]; then
  echo "Installing AUR packages: ${missing_aur[*]}"
  paru -S --needed --noconfirm --skipreview "${missing_aur[@]}"
else
  echo "All AUR packages already installed."
fi

echo "Installing 8BitDo Ultimate 2C & RetroArch input udev rules..."
sudo install -Dm644 "$here/udev/69-retroarch-input.rules" /etc/udev/rules.d/69-retroarch-input.rules
sudo install -Dm644 "$here/udev/99-8bitdo-ultimate-2c.rules" /etc/udev/rules.d/99-8bitdo-ultimate-2c.rules
sudo udevadm control --reload
sudo udevadm trigger --subsystem-match=input --subsystem-match=misc --subsystem-match=usb

mkdir -p \
  "$ra_dir"/{cores,system,saves,states,screenshots,thumbnails,playlists,autoconfig/udev,config} \
  "$ra_dir/system/pcsx2/"{bios,resources} \
  "$HOME/Games/ROMs/"{nds,3ds,ps2} \
  "$HOME/Games/BIOS"

# Install official Libretro LRPS2 (ParaLLEl PS2) core and GameIndex.yaml
if [ ! -f /usr/lib/libretro/pcsx2_libretro.so ]; then
  echo "Installing LRPS2 (ParaLLEl PS2) core from Libretro buildbot..."
  tmp_ps2=$(mktemp -d)
  curl -fsSL "https://buildbot.libretro.com/nightly/linux/x86_64/latest/pcsx2_libretro.so.zip" -o "$tmp_ps2/pcsx2_libretro.so.zip"
  bsdtar -xf "$tmp_ps2/pcsx2_libretro.so.zip" -C "$tmp_ps2"
  sudo install -Dm755 "$tmp_ps2/pcsx2_libretro.so" /usr/lib/libretro/pcsx2_libretro.so
  rm -rf "$tmp_ps2"
fi

if [ ! -f "$ra_dir/system/pcsx2/resources/GameIndex.yaml" ]; then
  echo "Installing LRPS2 GameIndex.yaml database..."
  tmp_lrps2=$(mktemp -d)
  curl -fsSL "https://buildbot.libretro.com/assets/system/LRPS2.zip" -o "$tmp_lrps2/LRPS2.zip"
  bsdtar -xf "$tmp_lrps2/LRPS2.zip" -C "$ra_dir/system"
  rm -rf "$tmp_lrps2"
fi

# Relocate PS2_bios.zip from ~/Downloads to ~/Games/BIOS and extract into ~/.config/retroarch/system/pcsx2/bios/
if [ -f "$HOME/Downloads/PS2_bios.zip" ]; then
  mv -f "$HOME/Downloads/PS2_bios.zip" "$HOME/Games/BIOS/PS2_bios.zip"
  echo "moved $HOME/Downloads/PS2_bios.zip -> $HOME/Games/BIOS/PS2_bios.zip"
fi
if [ -f "$HOME/Games/BIOS/PS2_bios.zip" ]; then
  bsdtar -xf "$HOME/Games/BIOS/PS2_bios.zip" -C "$ra_dir/system/pcsx2/bios/"
  echo "extracted PS2 BIOS files -> $ra_dir/system/pcsx2/bios/"
fi

# Extract Black (PS2) ISO from ~/Downloads/Black.7z if not already extracted
black_iso="$HOME/Games/ROMs/ps2/Black (Europe) (En,Fr,De,Es,It).iso"
if [ ! -f "$black_iso" ] && [ -f "$HOME/Downloads/Black.7z" ]; then
  echo "Extracting Black (Europe) ISO from $HOME/Downloads/Black.7z..."
  bsdtar -xf "$HOME/Downloads/Black.7z" -C "$HOME/Games/ROMs/ps2" "Black (Europe) (En,Fr,De,Es,It).iso"
  echo "extracted $black_iso"
fi

# Build or verify the Rust Mouse & Keyboard bridge / playlist helper
bridge_bin="$here/scripts/retroarch-mkb-bridge"
sgm_repo="$HOME/Documents/save_game_manager"
if [ -d "$sgm_repo" ] && command -v cargo >/dev/null 2>&1; then
  cargo build --release --manifest-path "$sgm_repo/Cargo.toml" --bin retroarch-mkb-bridge
  install -Dm755 "$sgm_repo/target/release/retroarch-mkb-bridge" "$bridge_bin"
  install -Dm755 "$sgm_repo/target/release/retroarch-mkb-bridge" "$HOME/.local/bin/retroarch-mkb-bridge"
fi

# Register Black in RetroArch PS2 playlist
ps2_lpl="$ra_dir/playlists/Sony - PlayStation 2.lpl"
if [ -f "$black_iso" ] && [ -x "$bridge_bin" ]; then
  "$bridge_bin" --ensure-playlist \
    "$ps2_lpl" \
    "$black_iso" \
    "Black (Europe)" \
    "/usr/lib/libretro/pcsx2_libretro.so" \
    "Sony - PlayStation 2 (LRPS2)" \
    "Sony - PlayStation 2.lpl"
  echo "updated PS2 playlist -> $ps2_lpl"
fi

# Populate core .info files in ~/.config/retroarch/cores
if [ -d /usr/share/libretro/info ]; then
  for info in /usr/share/libretro/info/*.info; do
    [ -e "$info" ] || continue
    ln -sf "$info" "$ra_dir/cores/$(basename "$info")"
  done
fi

ensure_info() {
  local name=$1
  local target="$ra_dir/cores/$name"
  if [ ! -e "$target" ]; then
    echo "Fetching missing $name..."
    if ! curl -fsSL "https://raw.githubusercontent.com/libretro/libretro-core-info/master/$name" -o "$target"; then
      echo "warning: could not fetch $name from libretro-core-info" >&2
    fi
  fi
}

ensure_info "melondsds_libretro.info"
ensure_info "azahar_libretro.info"
ensure_info "pcsx2_libretro.info"

# Populate udev joypad autoconfig profiles and layer custom 8BitDo Ultimate 2C profiles on top
for dir in /usr/share/libretro/autoconfig/udev /usr/share/retroarch/autoconfig/udev; do
  if [ -d "$dir" ]; then
    for cfg in "$dir"/*.cfg; do
      [ -e "$cfg" ] || continue
      ln -sf "$cfg" "$ra_dir/autoconfig/udev/$(basename "$cfg")"
    done
  fi
done

for cfg in "$here/config/autoconfig/udev"/*.cfg; do
  [ -e "$cfg" ] || continue
  ln -sf "$cfg" "$ra_dir/autoconfig/udev/$(basename "$cfg")"
done
echo "linked custom 8BitDo Ultimate 2C autoconfig profiles -> $ra_dir/autoconfig/udev/"

link "$here/config/retroarch.cfg" "$ra_dir/retroarch.cfg"
link "$here/config/melonDS DS" "$ra_dir/config/melonDS DS"
link "$here/config/Azahar" "$ra_dir/config/Azahar"
link "$here/config/ParaLLEl PS2" "$ra_dir/config/ParaLLEl PS2"
link "$here/config/ParaLLEl PS2" "$ra_dir/config/LRPS2"

# Seed global retroarch-core-options.cfg if missing (or append missing PS2 options)
core_opts="$ra_dir/retroarch-core-options.cfg"
if [ ! -e "$core_opts" ]; then
  cat \
    "$here/config/melonDS DS/melonDS DS.opt" \
    "$here/config/Azahar/Azahar.opt" \
    "$here/config/ParaLLEl PS2/ParaLLEl PS2.opt" > "$core_opts"
  echo "seeded $core_opts"
elif ! grep -q '^pcsx2_' "$core_opts"; then
  cat "$here/config/ParaLLEl PS2/ParaLLEl PS2.opt" >> "$core_opts"
  echo "appended PS2 options to $core_opts"
fi

# Install and enable the multi-game Rust RetroArch Mouse & Keyboard bridge user service
chmod +x "$bridge_bin" "$here/play-black.sh"
mkdir -p "$HOME/.config/systemd/user"
cat > "$HOME/.config/systemd/user/retroarch-black-mkb.service" <<UNIT
[Unit]
Description=RetroArch Multi-Game Mouse & Keyboard Bridge (Rust)
After=graphical-session.target

[Service]
Type=simple
ExecStart=$bridge_bin --watch
Restart=on-failure
RestartSec=2

[Install]
WantedBy=default.target
UNIT
systemctl --user daemon-reload
systemctl --user enable --now retroarch-black-mkb.service
systemctl --user restart retroarch-black-mkb.service
echo "enabled and started retroarch-black-mkb.service"

echo
echo "RetroArch setup complete."
echo "Run $here/check-setup.sh to verify the installation."
