# Start tmux automatically in every new interactive terminal.
#
# - Reuses a detached session if one exists (e.g. after closing a terminal window),
#   otherwise creates a new one. Two terminals open at once get two separate sessions.
# - Skipped when: already inside tmux, non-interactive shell, IDE-integrated terminals
#   (VS Code / Antigravity), SSH sessions, or when disabled.
#
# Disable temporarily:  set -x TMUX_AUTOSTART 0   (or run:  env TMUX_AUTOSTART=0 fish)
# Disable permanently:  touch ~/.config/tmux/no-autostart   (delete the file to re-enable)

if status is-interactive
    and not set -q TMUX
    and not set -q INSIDE_EMACS
    and not set -q SSH_CONNECTION
    and test "$TERM_PROGRAM" != vscode
    and test "$TMUX_AUTOSTART" != 0
    and not test -e ~/.config/tmux/no-autostart
    and command -sq tmux

    set -l detached (tmux list-sessions -F '#{session_attached} #{session_name}' 2>/dev/null | string match -r '^0 .*' | string replace -r '^0 ' '' | head -n 1)
    if test -n "$detached"
        exec tmux attach-session -t "$detached"
    else
        exec tmux new-session
    end
end
