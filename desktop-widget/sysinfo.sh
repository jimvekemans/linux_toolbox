#!/usr/bin/env bash
# sysinfo.sh - print a one-shot snapshot of system stats as JSON.
#
#   sysinfo.sh [sample_seconds]      default sample window: 0.4s (used for CPU usage deltas)
#
# Sections: cpu (total + per core usage/freq), gpu (NVIDIA via nvidia-smi), memory,
#           disks, network (active interface, wifi signal), last_update (last pacman -Syu).
# Output is pretty-printed on a terminal and compact when piped.
# Env: SYSINFO_MOUNTS="/ /home"   mount points to report.
set -u
export LC_ALL=C
sample=${1:-0.4}
mounts=${SYSINFO_MOUNTS:-"/ /home"}
jqopt=(); [ -t 1 ] || jqopt=(-c)

# ---------- CPU: first sample ----------
s1=$(grep '^cpu' /proc/stat)

# ---------- GPU (collected while the CPU sample window is open) ----------
gpu_json=null
if command -v nvidia-smi >/dev/null 2>&1; then
  raw=$(timeout 3 nvidia-smi --query-gpu=name,utilization.gpu,clocks.gr,clocks.max.gr,memory.used,memory.total,temperature.gpu,power.draw,power.limit \
        --format=csv,noheader,nounits 2>/dev/null | head -n1)
  if [ -n "$raw" ]; then
    IFS=, read -r g_name g_util g_clk g_clkmax g_used g_total g_temp g_pwr g_plim <<<"$raw"
    gpu_json=$(jq -n --arg name "$g_name" --arg util "$g_util" --arg clk "$g_clk" --arg clkmax "$g_clkmax" \
      --arg used "$g_used" --arg total "$g_total" --arg temp "$g_temp" --arg pwr "$g_pwr" --arg plim "$g_plim" '
      def n: (gsub("^\\s+|\\s+$";"") | tonumber? // null);
      { name: ($name|gsub("^\\s+|\\s+$";"")), usage_pct: ($util|n), clock_mhz: ($clk|n), clock_max_mhz: ($clkmax|n),
        vram_used_mib: ($used|n), vram_total_mib: ($total|n), temp_c: ($temp|n),
        power_w: ($pwr|n), power_limit_w: ($plim|n) }')
  fi
fi

# ---------- Memory ----------
mem_json=$(awk '
  /^MemTotal:/ {mt=$2} /^MemAvailable:/ {ma=$2} /^SwapTotal:/ {st=$2} /^SwapFree:/ {sf=$2}
  END { printf "{\"total_kib\":%d,\"available_kib\":%d,\"used_kib\":%d,\"swap_total_kib\":%d,\"swap_used_kib\":%d}", mt, ma, mt-ma, st, st-sf }' /proc/meminfo)

# ---------- Disks ----------
disks_json=$(for m in $mounts; do
  df -B1 -P "$m" 2>/dev/null | awk -v m="$m" 'NR==2 {gsub("%","",$5); printf "%s\t%s\t%s\t%s\t%s\t%s\n", m, $1, $2, $3, $4, $5}'
done | jq -R -s -c '
  split("\n") | map(select(length>0) | split("\t") |
    {mount: .[0], device: .[1], size_bytes: (.[2]|tonumber), used_bytes: (.[3]|tonumber), avail_bytes: (.[4]|tonumber), used_pct: (.[5]|tonumber)})')
[ -n "$disks_json" ] || disks_json='[]'

# ---------- Network ----------
iface=$(ip -o route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')
vpn=false
for d in /sys/class/net/tun* /sys/class/net/wg* /sys/class/net/tailscale*; do
  [ -e "$d" ] && [ "$(cat "$d/operstate" 2>/dev/null)" != down ] && vpn=true
done
if [ -z "$iface" ]; then
  net_json=$(jq -n --argjson vpn "$vpn" '{interface:null, type:"none", ssid:null, signal_dbm:null, quality_pct:null, bitrate_mbps:null, rx_bytes:0, tx_bytes:0, vpn:$vpn}')
else
  type=ethernet; ssid=; dbm=; rate=
  if [ -d "/sys/class/net/$iface/wireless" ]; then
    type=wifi
    link=$(iw dev "$iface" link 2>/dev/null)
    ssid=$(sed -n 's/^[[:space:]]*SSID: //p' <<<"$link" | head -n1)
    dbm=$(sed -n 's/^[[:space:]]*signal: \(-\?[0-9]\+\).*/\1/p' <<<"$link" | head -n1)
    rate=$(sed -n 's/^[[:space:]]*rx bitrate: \([0-9.]\+\).*/\1/p' <<<"$link" | head -n1)
  fi
  rx=$(cat "/sys/class/net/$iface/statistics/rx_bytes" 2>/dev/null || echo 0)
  tx=$(cat "/sys/class/net/$iface/statistics/tx_bytes" 2>/dev/null || echo 0)
  net_json=$(jq -n --arg iface "$iface" --arg type "$type" --arg ssid "$ssid" --arg dbm "$dbm" --arg rate "$rate" \
    --argjson rx "$rx" --argjson tx "$tx" --argjson vpn "$vpn" '
    ($dbm | tonumber? // null) as $d |
    { interface: $iface, type: $type, ssid: (if $ssid=="" then null else $ssid end),
      signal_dbm: $d,
      quality_pct: (if $d==null then null else ([0, ([100, 2*($d+100)] | min)] | max) end),
      bitrate_mbps: ($rate | tonumber? // null), rx_bytes: $rx, tx_bytes: $tx, vpn: $vpn }')
fi

# ---------- Last system update (last time pacman/paru ran a full upgrade, -Syu) ----------
upd_json=null
log=/var/log/pacman.log
if [ -r "$log" ]; then
  line=$(tac "$log" | grep -m1 'starting full system upgrade')
  ts=$(sed -n 's/^\[\([^]]*\)\].*/\1/p' <<<"$line")
  if [ -n "$ts" ] && epoch=$(date -d "$ts" +%s 2>/dev/null); then
    upd_json=$(jq -n --argjson e "$epoch" --arg ts "$ts" --argjson now "$(date +%s)" \
      '{epoch:$e, time:$ts, age_seconds:($now-$e), source:"pacman.log (last full system upgrade)"}')
  fi
fi

# ---------- CPU: second sample, compute usage ----------
rem=$(awk -v s="$sample" 'BEGIN{print s}')
sleep "$rem"
s2=$(grep '^cpu' /proc/stat)

model=$(sed -n 's/^model name[[:space:]]*:[[:space:]]*//p' /proc/cpuinfo | head -n1)
pcores=$(cat /sys/devices/cpu_core/cpus 2>/dev/null || true)
ecores=$(cat /sys/devices/cpu_atom/cpus 2>/dev/null || true)

cpu_json=$(awk -v pr="$pcores" -v er="$ecores" '
  function inr(id, r,   n,a,i,b) {
    n=split(r,a,",")
    for(i=1;i<=n;i++){
      if (a[i]=="") continue
      if (index(a[i],"-")) { split(a[i],b,"-"); if (id>=b[1]+0 && id<=b[2]+0) return 1 }
      else if (id==a[i]+0) return 1
    }
    return 0
  }
  function rd(path,   v) { v=""; if ((getline v < path) > 0) { close(path); return v+0 } close(path); return -1 }
  FILENAME==ARGV[1] { t=0; for(i=2;i<=9;i++) t+=$i; tot1[$1]=t; idl1[$1]=$5+$6; order[++n]=$1; next }
  { t=0; for(i=2;i<=9;i++) t+=$i; dt=t-tot1[$1]; di=($5+$6)-idl1[$1]; u[$1]=(dt>0)? 100*(1-di/dt) : 0 }
  END {
    printf "{\"total\":%.1f,\"cores\":[", u["cpu"]
    first=1
    for(k=1;k<=n;k++) {
      nm=order[k]; if (nm=="cpu") continue
      id=substr(nm,4)+0
      ty=""; if (inr(id,pr)) ty="P"; else if (inr(id,er)) ty="E"
      base="/sys/devices/system/cpu/cpu" id "/cpufreq/"
      f=rd(base "scaling_cur_freq"); m=rd(base "cpuinfo_max_freq")
      printf "%s{\"id\":%d,\"type\":\"%s\",\"usage\":%.1f,\"freq_mhz\":%s,\"max_mhz\":%s}", (first?"":","), id, ty, u[nm], (f<0?"null":sprintf("%.0f",f/1000)), (m<0?"null":sprintf("%.0f",m/1000))
      first=0
    }
    printf "]}"
  }' <(echo "$s1") <(echo "$s2"))
cpu_json=$(jq -c --arg model "$model" '. + {model:$model}' <<<"$cpu_json")

# ---------- Assemble ----------
jq "${jqopt[@]}" -n \
  --argjson ts "$(date +%s)" --argjson cpu "$cpu_json" --argjson gpu "$gpu_json" --argjson memory "$mem_json" \
  --argjson disks "$disks_json" --argjson network "$net_json" --argjson last_update "$upd_json" \
  '{timestamp:$ts, cpu:$cpu, gpu:$gpu, memory:$memory, disks:$disks, network:$network, last_update:$last_update}'
