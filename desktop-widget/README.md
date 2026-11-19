# desktop-widget

System stats card pinned to the desktop background (Wayland layer-shell; made for COSMIC).

Two parts, deliberately separate:

| File | Role |
|---|---|
| `sysinfo.sh` | Collects everything and prints **one JSON snapshot**. Useful on its own (`./sysinfo.sh \| jq`). |
| `widget.py` | Runs `sysinfo.sh` every 2 s and draws the JSON. No data collection of its own. |

## Shows

- **CPU**: total usage (+ history graph), per-core usage and frequency (P/E cores labelled)
- **GPU** (NVIDIA): usage, core clock, VRAM, temperature, power draw / limit
- **Memory**: RAM and swap
- **Disks**: `/` and `/home` (`SYSINFO_MOUNTS="/ /home /mnt/x"` to change)
- **Network**: interface, SSID, signal (dBm, %, bars), live ↓/↑ rate, link speed, VPN badge
- **Last update**: when pacman/paru last ran a full upgrade (`-Syu`, from `/var/log/pacman.log`), as "x ago" + date

## Install

```sh
./install.sh      # deps, ~/.config/autostart entry, starts the widget
```

Needs `gtk-layer-shell python-gobject python-cairo jq iw` and `nvidia-smi` (GPU part is skipped without it).

## Usage

```sh
./widget.py                       # run
./widget.py --snapshot out.png    # render one frame to a PNG (no compositor needed)
./sysinfo.sh                      # raw JSON
pkill -f desktop-widget/widget.py # stop
```

The card is click-through and sits below all windows, so it is visible on an empty desktop.

Optional `~/.config/desktop-widget/config.json`:

```json
{"anchor": "top-right", "margin_x": 24, "margin_y": 24, "monitor": null,
 "interval": 2.0, "width": 460, "opacity": 0.82, "font": "Sans"}
```

`anchor` can be any combo of `top`/`bottom`/`left`/`right`; `monitor` is a monitor index.

## JSON shape

```
{ timestamp, cpu:{model,total,cores:[{id,type,usage,freq_mhz,max_mhz}]},
  gpu:{name,usage_pct,clock_mhz,clock_max_mhz,vram_used_mib,vram_total_mib,temp_c,power_w,power_limit_w}|null,
  memory:{total_kib,available_kib,used_kib,swap_total_kib,swap_used_kib},
  disks:[{mount,device,size_bytes,used_bytes,avail_bytes,used_pct}],
  network:{interface,type,ssid,signal_dbm,quality_pct,bitrate_mbps,rx_bytes,tx_bytes,vpn},
  last_update:{epoch,time,age_seconds,source}|null }
```
