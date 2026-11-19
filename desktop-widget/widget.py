#!/usr/bin/env python3
"""desktop-widget: a translucent system-stats card that lives on the desktop background.

It owns no data collection: it runs sysinfo.sh (next to this file) every few seconds and
draws whatever JSON it prints. Runs as a Wayland layer-shell surface (COSMIC, sway, ...).

  widget.py                    run the widget
  widget.py --snapshot out.png render one frame to a PNG (no compositor needed)

Config (optional): ~/.config/desktop-widget/config.json, e.g.
  {"anchor": "top-right", "margin_x": 24, "margin_y": 24, "monitor": null,
   "interval": 2.0, "width": 460, "opacity": 0.82, "font": "Sans"}
"""
import json
import math
import subprocess
import sys
import threading
import time
from collections import deque
from pathlib import Path

import cairo
import gi

gi.require_version("Pango", "1.0")
gi.require_version("PangoCairo", "1.0")
from gi.repository import GLib, Pango, PangoCairo  # noqa: E402

HERE = Path(__file__).resolve().parent
SYSINFO = HERE / "sysinfo.sh"
CONFIG = {
    "width": 460, "anchor": "top-right", "margin_x": 24, "margin_y": 24,
    "monitor": None, "interval": 2.0, "opacity": 0.82, "font": "Sans",
}
cfg_path = Path.home() / ".config/desktop-widget/config.json"
if cfg_path.exists():
    try:
        CONFIG.update(json.loads(cfg_path.read_text()))
    except Exception as e:  # keep running with defaults
        print(f"config ignored: {e}", file=sys.stderr)

# ---------------------------------------------------------------- palette (light grey card)
def hexc(h, a=1.0):
    h = h.lstrip("#")
    return (int(h[0:2], 16) / 255, int(h[2:4], 16) / 255, int(h[4:6], 16) / 255, a)

FG = hexc("#1f2328")
MUTED = hexc("#5b6168")
TRACK = (0, 0, 0, 0.10)
LINE = (0, 0, 0, 0.10)
BLUE, GREEN, PURPLE, TEAL = hexc("#2f6fd6"), hexc("#2e9e55"), hexc("#8250df"), hexc("#12908e")
AMBER, RED = hexc("#d98a00"), hexc("#d13a3a")
PAD, GAP = 18, 12


def level(frac, base, warn=0.75, crit=0.90):
    return RED if frac >= crit else AMBER if frac >= warn else base


# ---------------------------------------------------------------- drawing helpers
def rr(cr, x, y, w, h, r):
    r = max(0, min(r, w / 2, h / 2))
    cr.new_sub_path()
    cr.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    cr.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    cr.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    cr.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    cr.close_path()


def text(cr, s, x, y, size=9, bold=False, color=FG, align="l"):
    layout = PangoCairo.create_layout(cr)
    layout.set_font_description(Pango.FontDescription(f"{CONFIG['font']} {'Bold ' if bold else ''}{size}"))
    layout.set_text(str(s), -1)
    w, h = layout.get_pixel_size()
    if align == "r":
        x -= w
    elif align == "c":
        x -= w / 2
    cr.set_source_rgba(*color)
    cr.move_to(x, y)
    PangoCairo.show_layout(cr, layout)
    return w, h


def bar(cr, x, y, w, h, frac, color):
    frac = 0.0 if frac is None else max(0.0, min(1.0, frac))
    rr(cr, x, y, w, h, h / 2)
    cr.set_source_rgba(*TRACK)
    cr.fill()
    if frac > 0:
        cr.save()
        rr(cr, x, y, w, h, h / 2)
        cr.clip()
        cr.rectangle(x, y, max(h, w * frac), h)
        cr.set_source_rgba(*color)
        cr.fill()
        cr.restore()


def spark(cr, x, y, w, h, vals, color, n=60, maxv=100.0):
    rr(cr, x, y, w, h, 6)
    cr.set_source_rgba(0, 0, 0, 0.05)
    cr.fill()
    if len(vals) < 2:
        return
    step = w / (n - 1)
    pts = [(x + w - (len(vals) - 1 - i) * step, y + h - 2 - (min(v, maxv) / maxv) * (h - 4)) for i, v in enumerate(vals)]
    cr.save()
    rr(cr, x, y, w, h, 6)
    cr.clip()
    cr.move_to(pts[0][0], y + h)
    for px, py in pts:
        cr.line_to(px, py)
    cr.line_to(pts[-1][0], y + h)
    cr.close_path()
    cr.set_source_rgba(color[0], color[1], color[2], 0.22)
    cr.fill()
    cr.move_to(*pts[0])
    for px, py in pts[1:]:
        cr.line_to(px, py)
    cr.set_source_rgba(*color)
    cr.set_line_width(1.5)
    cr.set_line_join(cairo.LINE_JOIN_ROUND)
    cr.stroke()
    cr.restore()


def header(cr, title, right, x, y, cw):
    text(cr, title, x, y, 10.5, True, FG)
    if right:
        text(cr, right, x + cw, y + 2, 8.5, False, MUTED, "r")
    return y + 23


def separator(cr, x, y, cw):
    y += 5
    cr.set_source_rgba(*LINE)
    cr.set_line_width(1)
    cr.move_to(x, y + 0.5)
    cr.line_to(x + cw, y + 0.5)
    cr.stroke()
    return y + GAP


def barrow(cr, label, frac, value, color, x, y, cw, rowh=19):
    text(cr, label, x, y + 1, 8.5, False, MUTED)
    text(cr, value, x + cw, y + 1, 8.5, True, FG, "r")
    bar(cr, x + 62, y + 5, cw - 62 - 124, 8, frac, color)
    return y + rowh


# ---------------------------------------------------------------- formatting
def gib(kib=None, b=None):
    v = (kib * 1024) if kib is not None else b
    g = v / 2**30
    return f"{g:.1f}" if g < 100 else f"{g:.0f}"


def rate(bps):
    for unit, div in (("GB/s", 1e9), ("MB/s", 1e6), ("KB/s", 1e3)):
        if bps >= div:
            return f"{bps / div:.1f} {unit}"
    return f"{bps:.0f} B/s"


def ago(sec):
    sec = int(max(0, sec))
    if sec < 90:
        return "just now"
    m = sec // 60
    if m < 60:
        return f"{m} min ago"
    h = m // 60
    if h < 48:
        return f"{h} h {m % 60} min ago" if h < 6 else f"{h} h ago"
    d = h // 24
    return f"{d} d {h % 24} h ago"


# ---------------------------------------------------------------- state + drawing
class State:
    def __init__(self):
        self.data = None
        self.cpu_hist = deque(maxlen=60)
        self.prev_net = None
        self.rx = self.tx = 0.0

    def update(self, d):
        if not d:
            return
        self.data = d
        self.cpu_hist.append(d["cpu"]["total"])
        n, now = d["network"], time.monotonic()
        if self.prev_net and self.prev_net[0] == n["interface"] and now > self.prev_net[1]:
            dt = now - self.prev_net[1]
            self.rx = max(0, (n["rx_bytes"] - self.prev_net[2]) / dt)
            self.tx = max(0, (n["tx_bytes"] - self.prev_net[3]) / dt)
        self.prev_net = (n["interface"], now, n["rx_bytes"], n["tx_bytes"])

    # --- sections: each returns the new y
    def cpu(self, cr, c, x, y, cw):
        model = c.get("model", "").replace("(R)", "").replace("(TM)", "").replace("Intel ", "").replace("  ", " ")
        y = header(cr, "CPU", model, x, y, cw)
        tot = c["total"]
        text(cr, f"{tot:.0f}%", x, y - 2, 20, True, level(tot / 100, BLUE))
        freqs = [k["freq_mhz"] for k in c["cores"] if k["freq_mhz"]]
        if freqs:
            text(cr, f"avg {sum(freqs) / len(freqs) / 1000:.2f} GHz", x, y + 27, 8.5, False, MUTED)
        spark(cr, x + 104, y, cw - 104, 40, self.cpu_hist, BLUE)
        y += 50
        cores, counters = c["cores"], {}
        half = math.ceil(len(cores) / 2)
        colw = (cw - 16) / 2
        bw = colw - 112
        for i, k in enumerate(cores):
            col, row = divmod(i, half)[0], i % half
            cx, cy = x + col * (colw + 16), y + row * 17
            t = k["type"]
            idx = counters.get(t, 0)
            counters[t] = idx + 1
            label = f"{t}{idx}" if t else f"C{k['id']}"
            text(cr, label, cx, cy, 8.5, False, MUTED)
            bar(cr, cx + 26, cy + 4, bw, 7, k["usage"] / 100, level(k["usage"] / 100, BLUE if t != "E" else TEAL))
            text(cr, f"{k['usage']:.0f}%", cx + colw - 48, cy, 8.5, False, FG, "r")
            f = k["freq_mhz"]
            text(cr, f"{f / 1000:.2f}G" if f else "-", cx + colw, cy, 8.5, False, MUTED, "r")
        return y + half * 17

    def gpu(self, cr, g, x, y, cw):
        if not g:
            y = header(cr, "GPU", None, x, y, cw)
            text(cr, "No NVIDIA GPU detected", x, y, 9, False, MUTED)
            return y + 18
        y = header(cr, "GPU", g["name"].replace("NVIDIA ", ""), x, y, cw)
        u = g["usage_pct"] or 0
        y = barrow(cr, "Usage", u / 100, f"{u:.0f}%", level(u / 100, GREEN), x, y, cw)
        if g["clock_mhz"] is not None:
            mx = g["clock_max_mhz"] or g["clock_mhz"] or 1
            y = barrow(cr, "Clock", g["clock_mhz"] / mx, f"{g['clock_mhz']:.0f} MHz", GREEN, x, y, cw)
        if g["vram_total_mib"]:
            f = g["vram_used_mib"] / g["vram_total_mib"]
            y = barrow(cr, "VRAM", f, f"{g['vram_used_mib'] / 1024:.1f} / {g['vram_total_mib'] / 1024:.1f} GiB", level(f, GREEN), x, y, cw)
        if g["temp_c"] is not None:
            y = barrow(cr, "Temp", g["temp_c"] / 100, f"{g['temp_c']:.0f} °C", level(g["temp_c"] / 100, GREEN, 0.70, 0.85), x, y, cw)
        if g["power_w"] is not None:
            lim = g["power_limit_w"] or 0
            f = g["power_w"] / lim if lim else 0
            y = barrow(cr, "Power", f, f"{g['power_w']:.1f} / {lim:.0f} W" if lim else f"{g['power_w']:.1f} W", level(f, GREEN), x, y, cw)
        return y

    def memory(self, cr, m, x, y, cw):
        y = header(cr, "Memory", f"{gib(kib=m['total_kib'])} GiB", x, y, cw)
        f = m["used_kib"] / m["total_kib"]
        y = barrow(cr, "RAM", f, f"{gib(kib=m['used_kib'])} / {gib(kib=m['total_kib'])} GiB", level(f, PURPLE), x, y, cw)
        if m["swap_total_kib"]:
            f = m["swap_used_kib"] / m["swap_total_kib"]
            y = barrow(cr, "Swap", f, f"{gib(kib=m['swap_used_kib'])} / {gib(kib=m['swap_total_kib'])} GiB", level(f, PURPLE), x, y, cw)
        return y

    def disks(self, cr, ds, x, y, cw):
        y = header(cr, "Disks", None, x, y, cw)
        for d in ds:
            f = d["used_bytes"] / d["size_bytes"] if d["size_bytes"] else 0
            y = barrow(cr, d["mount"], f, f"{gib(b=d['used_bytes'])} / {gib(b=d['size_bytes'])} GiB", level(f, TEAL), x, y, cw)
        return y

    def network(self, cr, n, x, y, cw):
        kind = {"wifi": "Wi-Fi", "ethernet": "Ethernet", "none": "Offline"}.get(n["type"], n["type"])
        y = header(cr, "Network", n["interface"], x, y, cw)
        title = kind + (f"  ·  {n['ssid']}" if n.get("ssid") else "")
        text(cr, title, x, y, 9.5, True, FG)
        if n["type"] == "wifi":
            q = n["quality_pct"] or 0
            bx = x + cw - 28
            for i in range(4):
                bh = 4 + i * 3.4
                rr(cr, bx + i * 7, y + 14 - bh, 4.5, bh, 1.5)
                cr.set_source_rgba(*(level(1 - q / 100, GREEN, 0.5, 0.75) if q >= (i * 25 + 5) else TRACK))
                cr.fill()
            text(cr, f"{n['signal_dbm']} dBm  ·  {q:.0f}%", bx - 8, y + 1, 8.5, False, MUTED, "r")
        y += 21
        if n["type"] != "none":
            text(cr, f"↓ {rate(self.rx)}", x, y, 9, False, FG)
            text(cr, f"↑ {rate(self.tx)}", x + 110, y, 9, False, FG)
            if n.get("bitrate_mbps"):
                text(cr, f"link {n['bitrate_mbps']:.0f} Mbit/s", x + cw - (58 if n.get("vpn") else 0), y, 8.5, False, MUTED, "r")
            if n.get("vpn"):
                w, h = 38, 15
                rr(cr, x + cw - w, y - 1, w, h, 7.5)
                cr.set_source_rgba(*GREEN[:3], 0.18)
                cr.fill()
                text(cr, "VPN", x + cw - w / 2, y + 1, 8, True, GREEN, "c")
            y += 18
        return y

    def update_row(self, cr, u, x, y, cw):
        text(cr, "Last update", x, y + 1, 8.5, False, MUTED)
        if not u:
            text(cr, "unknown", x + cw, y + 1, 9, True, MUTED, "r")
            return y + 19
        age = time.time() - u["epoch"]
        col = RED if age > 30 * 86400 else AMBER if age > 14 * 86400 else FG
        text(cr, ago(age), x + 74, y, 9.5, True, col)
        text(cr, time.strftime("%a %d %b, %H:%M", time.localtime(u["epoch"])), x + cw, y + 1, 8.5, False, MUTED, "r")
        return y + 19

    def content(self, cr, W):
        d, x, cw, y = self.data, PAD, W - 2 * PAD, PAD
        if not d:
            text(cr, "Waiting for data…", x, y, 10, False, MUTED)
            return y + 22 + PAD
        for fn, arg in ((self.cpu, d["cpu"]), (self.gpu, d["gpu"]), (self.memory, d["memory"]),
                        (self.disks, d["disks"]), (self.network, d["network"])):
            y = separator(cr, x, fn(cr, arg, x, y, cw), cw)
        y = self.update_row(cr, d["last_update"], x, y, cw)
        return y + PAD - 4

    def height(self, W):
        surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, 10)
        return int(math.ceil(self.content(cairo.Context(surf), W)))

    def paint(self, cr, W, H):
        cr.set_operator(cairo.OPERATOR_SOURCE)
        cr.set_source_rgba(0, 0, 0, 0)
        cr.paint()
        cr.set_operator(cairo.OPERATOR_OVER)
        rr(cr, 0.5, 0.5, W - 1, H - 1, 18)
        cr.set_source_rgba(0.93, 0.93, 0.94, CONFIG["opacity"])
        cr.fill_preserve()
        cr.set_source_rgba(0, 0, 0, 0.14)
        cr.set_line_width(1)
        cr.stroke()
        self.content(cr, W)


# ---------------------------------------------------------------- data source: sysinfo.sh
def read_sysinfo():
    try:
        out = subprocess.run([str(SYSINFO)], capture_output=True, text=True, timeout=8).stdout
        return json.loads(out)
    except Exception as e:
        print(f"sysinfo failed: {e}", file=sys.stderr)
        return None


def snapshot(path):
    st = State()
    for _ in range(3):
        st.update(read_sysinfo())
        time.sleep(0.6)
    W = CONFIG["width"]
    H = st.height(W)
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, W + 80, H + 80)
    cr = cairo.Context(surf)
    grad = cairo.LinearGradient(0, 0, W + 80, H + 80)  # fake wallpaper to show translucency
    grad.add_color_stop_rgb(0, 0.20, 0.30, 0.45)
    grad.add_color_stop_rgb(1, 0.75, 0.80, 0.85)
    cr.set_source(grad)
    cr.paint()
    cr.translate(40, 40)
    cr.push_group()
    st.paint(cr, W, H)
    cr.pop_group_to_source()
    cr.paint()
    surf.write_to_png(path)
    print(f"wrote {path} ({W}x{H})")


# ---------------------------------------------------------------- Wayland layer-shell window
def run():
    gi.require_version("Gtk", "3.0")
    gi.require_version("Gdk", "3.0")
    gi.require_version("GtkLayerShell", "0.1")
    from gi.repository import Gdk, Gtk, GtkLayerShell as LS

    st = State()
    W = CONFIG["width"]
    win = Gtk.Window(title="desktop-widget")
    win.set_decorated(False)
    win.set_resizable(False)
    win.set_app_paintable(True)
    win.set_accept_focus(False)
    vis = win.get_screen().get_rgba_visual()
    if vis:
        win.set_visual(vis)

    LS.init_for_window(win)
    LS.set_namespace(win, "desktop-widget")
    LS.set_layer(win, LS.Layer.BACKGROUND)
    LS.set_keyboard_mode(win, LS.KeyboardMode.NONE)
    LS.set_exclusive_zone(win, -1)
    anchor = CONFIG["anchor"]
    for edge, name in ((LS.Edge.TOP, "top"), (LS.Edge.BOTTOM, "bottom"), (LS.Edge.LEFT, "left"), (LS.Edge.RIGHT, "right")):
        LS.set_anchor(win, edge, name in anchor)
    LS.set_margin(win, LS.Edge.TOP if "top" in anchor else LS.Edge.BOTTOM, CONFIG["margin_y"])
    LS.set_margin(win, LS.Edge.LEFT if "left" in anchor else LS.Edge.RIGHT, CONFIG["margin_x"])
    if CONFIG["monitor"] is not None:
        mon = Gdk.Display.get_default().get_monitor(int(CONFIG["monitor"]))
        if mon:
            LS.set_monitor(win, mon)

    area = Gtk.DrawingArea()
    area.set_size_request(W, 200)
    win.add(area)
    cur = {"h": 200}

    def on_draw(widget, cr):
        H = st.height(W)
        if H != cur["h"]:
            cur["h"] = H
            widget.set_size_request(W, H)
        st.paint(cr, W, H)
        return False

    area.connect("draw", on_draw)
    # click-through: the card never steals clicks from the desktop underneath
    win.connect("realize", lambda w: w.get_window().input_shape_combine_region(cairo.Region(), 0, 0))

    def on_data(d):
        st.update(d)
        area.queue_draw()
        return False

    def worker():
        while True:
            t0 = time.time()
            GLib.idle_add(on_data, read_sysinfo())
            time.sleep(max(0.2, CONFIG["interval"] - (time.time() - t0)))

    threading.Thread(target=worker, daemon=True).start()
    win.connect("destroy", Gtk.main_quit)
    win.show_all()
    Gtk.main()


if __name__ == "__main__":
    if len(sys.argv) >= 3 and sys.argv[1] == "--snapshot":
        snapshot(sys.argv[2])
    else:
        run()
