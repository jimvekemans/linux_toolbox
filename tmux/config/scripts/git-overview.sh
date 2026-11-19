#!/usr/bin/env bash
# Full git overview, shown in a tmux popup (Alt+G or click the git segment).
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "Not a git repository."; read -rn1; exit; }
{
  top=$(git rev-parse --show-toplevel)
  printf '\e[1;35m\ue0a0 %s\e[0m  \e[2m%s\e[0m\n\n' "$(basename "$top")" "$top"
  git -c color.status=always status -sb
  echo
  printf '\e[1;34m── Diff summary ─────────────────────────\e[0m\n'
  git -c color.ui=always diff HEAD --stat 2>/dev/null | tail -n 20
  s=$(git stash list); if [ -n "$s" ]; then printf '\n\e[1;35m── Stashes ──────────────────────────────\e[0m\n%s\n' "$s"; fi
  printf '\n\e[1;32m── Recent commits ───────────────────────\e[0m\n'
  git -c color.ui=always log --graph --decorate --oneline -n 20 2>/dev/null
  printf '\n\e[1;36m── Remotes ──────────────────────────────\e[0m\n'
  git remote -v | awk '!seen[$1$3]++'
} | less -RFX +Gg 2>/dev/null || true
read -rsn1 -p $'\n\e[2mpress any key to close\e[0m' 2>/dev/null
