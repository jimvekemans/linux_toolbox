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

    __cleanup_step "Removing Rust target dirs under /opt and ~/Documents (incl. .claude worktrees)"
    __cleanup_rust_targets /opt $HOME/Documents

    __cleanup_step "Pruning stale .claude git worktrees"
    __cleanup_claude_worktrees /opt $HOME/Documents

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

    __cleanup_step "Checking for big folders under ~/*/ and /opt"
    __cleanup_big_dirs --limit 5G

    set -l after (__cleanup_free)
    set_color --bold green
    echo ":: Done. Freed "(numfmt --to=iec (math "max(0, $after - $before)"))
    set_color normal
    functions -e __cleanup_step __cleanup_free
end

# Clean Rust build dirs below the given roots. A dir counts as a Rust target
# only if cargo tagged it (CACHEDIR.TAG) and a Cargo.toml sits next to it, so
# dbt's `target/` and other same-named dirs are left alone. Descends into
# .claude/worktrees, where Claude Code's worktrees keep their own target dirs.
# Compiled release binaries (executables directly in target/release or
# target/<triple>/release) survive; everything else in the target dir goes.
# Pass --dry-run to only list what would be removed and kept.
function __cleanup_rust_targets
    argparse dry-run -- $argv; or return 1

    if not set -q _flag_dry_run; and pgrep -x 'cargo|rustc' >/dev/null
        set_color yellow
        echo "cargo/rustc is running, skipping (rerun when builds are done)."
        set_color normal
        return 0
    end

    set -l targets (find $argv \
        \( -name node_modules -o -name .git \) -prune \
        -o -type d -name target -prune \
        -exec test -f '{}/CACHEDIR.TAG' ';' \
        -exec test -f '{}/../Cargo.toml' ';' \
        -print0 2>/dev/null | string split0)

    if test (count $targets) -eq 0
        echo "No Rust target dirs found."
        return 0
    end

    set -l total 0
    for t in $targets
        set -l keep (__cleanup_release_bins $t)
        set -l bytes (du -sb $t 2>/dev/null | cut -f1)
        test -n "$bytes"; or set bytes 0
        set -l kept_bytes 0
        if test (count $keep) -gt 0
            set kept_bytes (du -cb $keep 2>/dev/null | tail -1 | cut -f1)
        end
        set -l freed (math "max(0, $bytes - $kept_bytes)")
        # skip already-cleaned dirs (only dir entries and binaries left)
        test $freed -gt 1048576; or continue
        set total (math $total + $freed)

        printf '  %8s  %s\n' (numfmt --to=iec $freed) $t
        for k in $keep
            printf '            keeping %s\n' (string replace -- "$t/" '' $k)
        end
        if not set -q _flag_dry_run
            __cleanup_prune_target $t; or echo "  (could not fully clean $t)"
        end
    end
    set -q _flag_dry_run; and set -l verb "Would free"; or set -l verb "Freed"
    echo "$verb "(numfmt --to=iec $total)" across "(count $targets)" target dirs."
end

# Print the release executables of one target dir (the files to keep)
function __cleanup_release_bins -a t
    set -l dirs
    for r in $t/release $t/*/release
        test -d $r; and not test -L $r; and set -a dirs $r
    end
    test (count $dirs) -gt 0; or return 0
    find $dirs -maxdepth 1 -type f -perm -u+x
end

# Empty a target dir except CACHEDIR.TAG and the release executables
function __cleanup_prune_target -a t
    set -l ok 0
    for e in $t/* $t/.*
        switch (path basename $e)
            case CACHEDIR.TAG
                continue
            case release
                __cleanup_prune_release $e; or set ok 1
            case '*'
                if test -d $e/release; and not test -L $e
                    # target/<triple>/: keep only its release binaries
                    for s in $e/* $e/.*
                        if test (path basename $s) = release
                            __cleanup_prune_release $s; or set ok 1
                        else
                            rm -rf $s; or set ok 1
                        end
                    end
                else
                    rm -rf $e; or set ok 1
                end
        end
    end
    return $ok
end

function __cleanup_prune_release -a r
    test -L $r; and return 0
    set -l ok 0
    for e in $r/* $r/.*
        if test -f $e; and test -x $e; and not test -L $e
            continue
        end
        rm -rf $e; or set ok 1
    end
    return $ok
end

# Flag top-level project folders that are still big after cleaning: every
# ~/<dir>/X and /opt/X (hidden dirs and symlinks skipped) over the limit
# (default 5G) is listed with its biggest subfolders, for a manual look.
function __cleanup_big_dirs
    argparse 'limit=' -- $argv; or return 1
    set -l limit (numfmt --from=iec (set -q _flag_limit; and echo $_flag_limit; or echo 5G))

    set -l dirs
    for d in $HOME/*/*/ /opt/*/
        set d (string trim --right --chars=/ $d)
        test -L $d; or test -L (path dirname $d); and continue
        set -a dirs $d
    end

    set -l big (du -s -B1 $dirs 2>/dev/null | awk -v l=$limit '$1 > l' | sort -rn)
    if test (count $big) -eq 0
        echo "Nothing over "(numfmt --to=iec $limit)"."
        return 0
    end

    set_color yellow
    echo "These folders are over "(numfmt --to=iec $limit)", worth investigating:"
    set_color normal
    for line in $big
        set -l parts (string split -m1 \t $line)
        printf '  %8s  %s\n' (numfmt --to=iec $parts[1]) $parts[2]
        du -d1 -B1 $parts[2] 2>/dev/null | sort -rn | sed -n '2,4p' | while read -l size sub
            printf '            %8s  %s\n' (numfmt --to=iec $size) (path basename $sub)
        end
    end
    if command -q ncdu
        echo "Explore one with: ncdu <folder>"
    else
        echo "Explore one with: du -h -d2 <folder> | sort -h | tail"
    end
end

# For every repo that has .claude/worktrees, drop git's records of worktrees
# whose dirs are gone, then list what remains so leftovers are visible.
# Worktrees themselves are never deleted: they may hold unpushed work.
function __cleanup_claude_worktrees
    set -l wt_dirs (find $argv \( -name node_modules -o -name .git \) -prune \
        -o -type d -path '*/.claude/worktrees' -print -prune 2>/dev/null)

    for wt in $wt_dirs
        set -l repo (path dirname (path dirname $wt))
        git -C $repo rev-parse --git-dir >/dev/null 2>&1; or continue
        git -C $repo worktree prune
        for w in $wt/*/
            set w (string trim --right --chars=/ $w)
            set -l size (du -sh $w 2>/dev/null | cut -f1)
            set -l dirty (git -C $w status --porcelain 2>/dev/null | count)
            set -l note clean
            test $dirty -gt 0; and set note "$dirty uncommitted changes"
            printf '  %6s  %s  (%s)\n' $size $w $note
        end
    end
    test (count $wt_dirs) -gt 0; or echo "No .claude worktrees found."
end
