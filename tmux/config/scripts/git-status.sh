#!/usr/bin/env bash
# Git segment(s) for the right side of the status bar. Draws slanted dividers between the
# directory segment and the clock; prints just one divider when not inside a repo.
# usage: git-status.sh <path>
dir=${1:-$PWD}
opt() { tmux show -gv "$1" 2>/dev/null; }
TAB=$(opt @tab); TXT=$(opt @txt); ACCTXT=$(opt @acctxt)
D=$''
no_repo() { printf '#[fg=%s,bg=blue,nobold]%s' "$TAB" "$D"; exit 0; }

[ -d "$dir" ] || no_repo
out=$(GIT_OPTIONAL_LOCKS=0 timeout 2 git -C "$dir" status --porcelain=v2 --branch --show-stash 2>/dev/null) || no_repo
[ -n "$out" ] || no_repo

IFS=$'\t' read -r head oid up a b stash st mo un cf <<<"$(awk '
  /^# branch.head/     {head=$3}
  /^# branch.oid/      {oid=$3}
  /^# branch.upstream/ {up=$3}
  /^# branch.ab/       {a=substr($3,2); b=substr($4,2)}
  /^# stash/           {stash=$3}
  /^[12] /             {if (substr($2,1,1)!=".") st++; if (substr($2,2,1)!=".") mo++}
  /^u /                {cf++}
  /^\? /               {un++}
  END {printf "%s\t%s\t%s\t%s\t%s\t%s\t%d\t%d\t%d\t%d\n", head?head:"-", oid?oid:"-", up?up:"-", a==""?0:a, b==""?0:b, stash==""?0:stash, st, mo, un, cf}
' <<<"$out")"

if [ "$head" = "(detached)" ]; then name="@${oid:0:7}"; else name=$head; fi
[ ${#name} -gt 28 ] && name="${name:0:27}…"
name=${name//#/##}

if   [ "$cf" -gt 0 ]; then c=red; fg=$ACCTXT
elif [ $((st+mo+un)) -gt 0 ]; then c=yellow; fg=$TXT
else c=green; fg=$ACCTXT; fi

# dir -> branch (state colour) -> counts (neutral) -> clock
s="#[range=user|git]#[fg=$TAB,bg=$c,nobold]$D#[fg=$fg,bg=$c,bold] \ue0a0 ${name} #[fg=$c,bg=$TAB,nobold]$D#[fg=$TXT,bg=$TAB]"
[ "$a" -gt 0 ]     && s+=" #[fg=green]⇡$a"
[ "$b" -gt 0 ]     && s+=" #[fg=red]⇣$b"
[ "$st" -gt 0 ]    && s+=" #[fg=green]●$st"
[ "$mo" -gt 0 ]    && s+=" #[fg=yellow]✚$mo"
[ "$un" -gt 0 ]    && s+=" #[fg=blue]?$un"
[ "$cf" -gt 0 ]    && s+=" #[fg=red]✖$cf"
[ "$stash" -gt 0 ] && s+=" #[fg=magenta]\uf187 $stash"
[ $((st+mo+un+cf+a+b)) -eq 0 ] && s+=" #[fg=green]✔"
s+=" #[norange]#[fg=$TAB,bg=blue]$D"
printf '%b' "$s"
