# Free disk space: package caches, dev caches, trash, browser cache, docker layers.
# Overrides CachyOS's `cleanup` alias (orphan removal), which is included below.
functions -e cleanup; complete -e -c cleanup
function cleanup --description "Clean pacman/paru, cargo, go, trash, Zen cache and docker build layers"
    function __cleanup_step
        set_color --bold blue
        echo ":: $argv"
        set_color normal
    end

    # Sum free bytes across the distinct filesystems we touch
    function __cleanup_free
        df -B1 --output=source,avail / $HOME /var/cache/pacman/pkg /var/lib/docker 2>/dev/null \
            | tail -n +2 | sort -u | awk '{s += $2} END {print s}'
    end

    set -l before (__cleanup_free)
    # Run a real command rather than `sudo -v`: with verifypw=all (the default),
    # -v demands a password unless *every* sudoers entry is NOPASSWD
    sudo true; or return 1

    # --- pacman / paru ---
    __cleanup_step "Removing stale pacman download dirs"
    sudo find /var/cache/pacman/pkg -maxdepth 1 -name 'download-*' -exec rm -rf {} +

    __cleanup_step "Cleaning pacman cache and paru clone/build dirs"
    paru -Sc --noconfirm

    __cleanup_step "Removing orphaned packages"
    if test -n "$(pacman -Qtdq)"
        paru -c --noconfirm
    else
        echo "No orphans."
    end

    # --- cargo ---
    __cleanup_step "Cleaning cargo cache"
    set -l cargo_home (set -q CARGO_HOME; and echo $CARGO_HOME; or echo $HOME/.cargo)
    rm -rf $cargo_home/registry/cache $cargo_home/registry/src \
        $cargo_home/git/checkouts $cargo_home/git/db

    # --- go ---
    __cleanup_step "Cleaning go build/module cache"
    if command -q go
        go clean -cache -testcache -modcache
    else
        set -l gopath (set -q GOPATH; and echo $GOPATH; or echo $HOME/go)
        # module cache is read-only by design
        test -d $gopath/pkg/mod; and chmod -R u+w $gopath/pkg/mod; and rm -rf $gopath/pkg/mod
        rm -rf $HOME/.cache/go-build
    end
    rm -rf $HOME/.cache/golangci-lint

    # --- trash ---
    __cleanup_step "Emptying trash"
    gio trash --empty 2>/dev/null
    or rm -rf $HOME/.local/share/Trash/files/* $HOME/.local/share/Trash/info/*

    # --- zen browser ---
    __cleanup_step "Clearing Zen browser cache"
    if pgrep -x zen-bin >/dev/null
        set_color yellow
        echo "Zen is running, skipping (close it and rerun to clear its cache)."
        set_color normal
    else
        for dir in $HOME/.cache/zen/*/
            rm -rf $dir/cache2 $dir/startupCache $dir/thumbnails
        end
        for dir in $HOME/.zen/*/
            rm -rf $dir/storage/temporary $dir/startupCache $dir/shader-cache
        end
    end

    # --- docker ---
    __cleanup_step "Pruning docker build cache and dangling images"
    if docker info >/dev/null 2>&1
        docker builder prune -af
        docker image prune -f
    else
        echo "Docker daemon not reachable, skipping."
    end

    set -l after (__cleanup_free)
    set_color --bold green
    echo ":: Done. Freed "(numfmt --to=iec (math "max(0, $after - $before)"))
    set_color normal
    functions -e __cleanup_step __cleanup_free
end
