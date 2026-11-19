# tmux

Mouse-first tmux with VS Code-style keybindings, a light grey powerline-style status bar and a git overview. Starts automatically in new fish terminals.

Needs tmux ≥ 3.4 (written for 3.8), `wl-clipboard` (Wayland copy/paste) and a Nerd Font in the terminal.

## Install

```sh
./install.sh
```

Installs missing packages with pacman, symlinks `config/` → `~/.config/tmux` and `fish/tmux_autostart.fish` → `~/.config/fish/conf.d/`, and reloads a running tmux. Existing files are moved to `*.bak-<timestamp>`. Because they are symlinks, editing files here changes the live setup (reload with `Ctrl+B r`).

## Layout

| Path | Purpose |
|---|---|
| `config/tmux.conf` | Core settings, mouse, keybindings, pane/menu colours |
| `config/theme.conf` | Status bar layout (segments, slanted dividers, arrow tips) |
| `config/palette.conf` | Grey neutrals for the bar (accents use the terminal's ANSI colours) |
| `config/scripts/git-status.sh` | Git segment in the bar (branch, ahead/behind, staged, modified, untracked, conflicts, stash) |
| `config/scripts/git-overview.sh` | Popup with status, diff summary, stashes, log graph, remotes |
| `fish/tmux_autostart.fish` | Starts/reattaches tmux in new interactive terminals |

## Keys (no prefix needed)

| Key | Action |
|---|---|
| `Alt+T` / `Alt+N` | new window |
| `Alt+\` / `Alt+-` | split right / down |
| `Alt+W` / `Alt+Shift+W` | close pane / window |
| `Alt+←↑→↓` | focus pane (`Alt+Shift+` to resize) |
| `Ctrl+PgUp/PgDn`, `Alt+[`/`]`, `Alt+1..9` | switch windows |
| `Alt+Z` | maximize pane |
| `Alt+P` / `Alt+Shift+P` | session switcher / command prompt |
| `Alt+F` | search scrollback |
| `Alt+G` | git overview popup (also: click the git segment) |
| `Alt+B` | toggle status bar |
| `F2` | rename window |

Prefix is `Ctrl+B` or `Ctrl+Space`. Mouse: click/drag panes and borders, click tabs, `+` for a new window, middle-click a tab to close, right-click for menus, drag to copy.

## Auto-start

Skipped inside tmux, over SSH and in VS Code/Antigravity terminals.

- Disable temporarily: `set -x TMUX_AUTOSTART 0`
- Disable permanently: `touch ~/.config/tmux/no-autostart`
