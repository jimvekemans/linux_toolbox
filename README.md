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
