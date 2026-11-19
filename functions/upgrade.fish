# paru: skip PKGBUILD/diff review and auto-confirm everything,
# then update any manually cloned git repos under /opt.
function upgrade --description "Full upgrade (no review/prompts), clean cache, remove orphans, update /opt git clones"
    paru -Syu --skipreview --noconfirm
    and sudo find /var/cache/pacman/pkg -maxdepth 1 -name 'download-*' -exec rm -rf {} +
    and paru -Sc --noconfirm
    and paru -c --noconfirm

    # Runs regardless of the paru result: /opt clones are independent of the package manager
    __upgrade_opt_repos
end

# Update git repos in /opt that aren't owned by any pacman/paru package
function __upgrade_opt_repos
    set -l failed

    for dir in /opt/*/
        set dir (string trim --right --chars=/ $dir)
        test -d $dir/.git; or continue
        # Owned by a package -> paru maintains it
        pacman -Qoq $dir >/dev/null 2>&1; and continue

        set_color --bold blue
        echo ":: Updating $dir"
        set_color normal

        if not git -C $dir rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1
            set_color yellow
            echo "No upstream branch set, skipping."
            set_color normal
            continue
        end

        # --autostash so local edits don't block the rebase
        git -C $dir fetch --prune --force
        and git -C $dir pull --rebase --autostash
        or set -a failed $dir

        __upgrade_branch_notice $dir
    end

    if set -q failed[1]
        set_color red
        echo ":: Failed to update: $failed"
        set_color normal
        return 1
    end
end

# Print a [notice] when the checked-out branch isn't the remote's default branch
function __upgrade_branch_notice --argument-names dir
    set -l branch (git -C $dir branch --show-current)
    test -n "$branch"; or set branch "(detached HEAD)"

    set -l remote (git -C $dir config branch.$branch.remote; or echo origin)
    set -l default_ref (git -C $dir symbolic-ref --quiet --short refs/remotes/$remote/HEAD 2>/dev/null)
    if test -z "$default_ref"
        # remote HEAD not recorded locally yet; ask the remote once and store it
        git -C $dir remote set-head $remote --auto >/dev/null 2>&1
        set default_ref (git -C $dir symbolic-ref --quiet --short refs/remotes/$remote/HEAD 2>/dev/null)
    end
    test -n "$default_ref"; or return 0

    set -l default (string replace -- "$remote/" "" $default_ref)
    if test "$branch" != "$default"
        set_color yellow
        echo "[notice] "(basename $dir)" is on '$branch', not the default branch '$default'"
        set_color normal
    end
end
