# fish-maintenance

Fish shell functions for keeping a CachyOS/Arch system up to date and tidy.

| Function | What it does |
|---|---|
| `upgrade` | `paru -Syu` without review/prompts, cleans package cache and orphans, then updates manually cloned git repos under `/opt` (any repo not owned by a pacman/paru package) with `git fetch --prune --force && git pull --rebase --autostash`. Repos without an upstream branch are skipped. |
| `cleanup` | Cleans pacman/paru cache + build dirs, orphans, cargo and go caches, trash, Zen browser cache (skipped while Zen runs) and docker build cache / dangling images. Reports freed space. |

## Usage

Source the files from `~/.config/fish/config.fish` (after the CachyOS config, so they
override its `cleanup` alias):

```fish
for f in ~/Documents/fish-maintenance/functions/*.fish
    source $f
end
```

## Other setups

- [`tmux/`](tmux/README.md): tmux config with mouse support, VS Code-style keys, status bar theme and git overview (`tmux/install.sh`).
- [`desktop-widget/`](desktop-widget/README.md): system stats card on the desktop background (CPU/GPU/RAM/disks/network/last update), fed by `sysinfo.sh` JSON.
- [`retroarch/`](retroarch/README.md): performance-tuned RetroArch setup for NDS (`melonDS DS`), 3DS (`Azahar`), PS2 (`LRPS2`), and 8BitDo Ultimate 2C 2.4G (`retroarch/install.sh`).

