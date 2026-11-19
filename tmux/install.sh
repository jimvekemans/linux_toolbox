#!/usr/bin/env bash
# Installs the tmux setup: packages, config (symlinked so edits here are live) and fish auto-start.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ts=$(date +%Y%m%d-%H%M%S)

link() { # link <source> <target>
  local src=$1 dst=$2
  mkdir -p "$(dirname "$dst")"
  if [ -L "$dst" ]; then rm "$dst"
  elif [ -e "$dst" ]; then mv "$dst" "$dst.bak-$ts"; echo "backed up $dst -> $dst.bak-$ts"; fi
  ln -s "$src" "$dst"; echo "linked $dst -> $src"
}

if command -v pacman >/dev/null; then
  missing=(); for p in tmux wl-clipboard; do pacman -Qq "$p" >/dev/null 2>&1 || missing+=("$p"); done
  [ ${#missing[@]} -gt 0 ] && sudo pacman -S --needed --noconfirm "${missing[@]}"
else
  echo "pacman not found: install tmux (>= 3.4) and wl-clipboard yourself."
fi

chmod +x "$here"/config/scripts/*.sh
link "$here/config" "$HOME/.config/tmux"
link "$here/fish/tmux_autostart.fish" "$HOME/.config/fish/conf.d/tmux_autostart.fish"

tmux source-file "$HOME/.config/tmux/tmux.conf" 2>/dev/null && echo "reloaded running tmux" || true
echo "done. Open a new terminal."
