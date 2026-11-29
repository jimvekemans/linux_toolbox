# RetroArch (NDS, 3DS, PS2 & 8BitDo Ultimate 2C 2.4G)

Performance-tuned RetroArch setup for CachyOS Linux (Wayland, PipeWire, NVIDIA RTX 5070, 3440x1440 @ 180 Hz) using the modern **MaterialUI (`glui`)** mobile/tablet-style interface and the 2026 core stack:

- **Nintendo DS / DSi**: `melonDS DS` (`melondsds_libretro`) using OpenGL Core (`glcore`) at **8x internal resolution** (`2048x1536` per screen), JIT recompiler with fastmem, improved polygon splitting, linear supersampled screen filtering, and hybrid widescreen layout tailored for 21:9.
- **Nintendo 3DS**: `Azahar` (`azahar_libretro`) using **Vulkan** at **10x internal resolution** (`4000x2400`), CPU & Shader JIT, disk shader cache, New 3DS mode, and Large/Small screen layout.
- **PlayStation 2**: `LRPS2 / ParaLLEl PS2` (`pcsx2_libretro`) using **Vulkan** + ParaLLEl-GS (`32x SSAA (ordered, can high-res 4x full)`, `4x` anti-aliased full-field-height high-res scanout, supersampled textures, deblur, forced trilinear filtering, MTVU, Instant VU1, fastmem, `21:9` widescreen hints, DualShock 2 rumble, and `GameIndex.yaml`), with `Play!` (`play_libretro`) installed as a fallback.
- **Controller**: `8BitDo Ultimate 2C Wireless 2.4G` with Linux `udev` `xpad` binding rules and dedicated `udev` autoconfig profiles for 2.4G XInput (`2dc8:310a`), 2.4G D-Input (`2dc8:301b`), and Bluetooth (`2dc8:310b`).

## Install

```sh
./install.sh
./check-setup.sh
```

`install.sh` installs official packages via `pacman` and AUR cores (`libretro-melondsds-bin`, `libretro-azahar-bin`, `retroarch-autoconfig-udev-git`) via `paru`, fetches `pcsx2_libretro.so` and `GameIndex.yaml` from the Libretro buildbot, installs `/etc/udev/rules.d/99-8bitdo-ultimate-2c.rules`, moves `PS2_bios.zip` to `~/Games/BIOS/` and extracts the PS2 BIOS dumps into `~/.config/retroarch/system/pcsx2/bios/`, creates `~/Games/ROMs/{nds,3ds,ps2}` and `~/.config/retroarch/*`, and symlinks the configs so edits here are live. Existing user configs are backed up to `*.bak-<timestamp>`.

## Key 2026 Performance Tuning

- **Native `3440x1440` Resolution & Modern Mobile UI (`glui` / MaterialUI)**: Explicit `3440x1440` fullscreen/window sizing (`video_fullscreen_x/y`, `video_window_width/height`) paired with MaterialUI (`Ozone Dark` palette, `1.25x` UI scale, slide transitions, persistent tablet/landscape nav bar, large thumbnail cards, and mouse/pointer touch navigation).
- **VRR / High-Refresh Sync**: `vrr_runloop_enable = "true"` syncs RetroArch's runloop to exact emulated hardware frame rates, preventing 60 Hz-on-180 Hz micro-stutter.
- **Low-Latency Frame Pacing**: `video_hard_sync = "true"`, `video_hard_sync_frames = "0"`, `video_max_swapchain_images = "2"`, `video_frame_delay_auto = "true"`, `audio_driver = "pipewire"` (`32 ms` latency), and `gamemode_enable = "true"`.
- **Automatic Per-Core Video Driver Switching**: `driver_switch_enable = "true"` keeps **Vulkan** globally and for **Azahar**, while automatically switching to **glcore** when loading **melonDS DS**.

## Controls & Hotkeys (8BitDo Ultimate 2C 2.4G)

All standard controller face/shoulder/trigger buttons pass directly to NDS/3DS without hotkey delay:

| Input | Action |
|---|---|
| **Home** or **Start + Select** | Open RetroArch Quick Menu (Save/Load State, Core Options, Quit) |
| **L3** (press left stick) | Cycle screen layout (`melonDS DS`) / Swap main screen (`Azahar`) |
| **Right Stick** or **Mouse** | Move DS/3DS touch stylus cursor |
| **R3** (press right stick) / **Left Click** | Tap bottom touch screen |
| **R2** (in `melonDS DS`) | Hold/toggle microphone blow input |

Keyboard shortcuts: `F1` Quick Menu, `F2` Save State, `F4` Load State, `F6`/`F7` Slot -/+, `Space` Fast-Forward (hold), `L` Fast-Forward (toggle), `F8` Screenshot, `Esc` Quit.

### Per-Game Mouse & Keyboard Bridge (`retroarch-mkb-bridge`) & SaveVault Integration

`install.sh` extracts `Black (Europe) (En,Fr,De,Es,It).iso` to `~/Games/ROMs/ps2/`, adds it to the PS2 playlist (`Sony - PlayStation 2`), applies per-game overrides (`SCPH-77008.bin` PAL BIOS, `60fps PAL-to-NTSC`, `0%` stick deadzone, auto mouse grab, single-letter hotkeys disabled), and enables the `retroarch-black-mkb.service` background Rust bridge (`scripts/retroarch-mkb-bridge`, built from `save_game_manager`). The Rust bridge reads per-game keybindings and mouse sensitivity profiles from `~/.config/save_game_manager/retroarch_kbm_profiles.json`, detects whichever RetroArch game is running, and hot-reloads changes live (~200 ms) during gameplay when edited in **SaveVault**. When the active game closes or has KBM overrides disabled, the virtual controller unloads cleanly so your 8BitDo remains primary. Launch any RetroArch game directly from **SaveVault** or launch *Black* via `./play-black.sh`.

| Input | Action in *Black* |
|---|---|
| **Mouse Move** | Look / Aim (Right Analog Stick) |
| **Left Click** / **Right Click** | Fire (`R1`) / Aim Down Sights (`L1`) |
| **Middle Click** or **G** | Throw Grenade (`R2`) |
| **W A S D** | Move / Strafe (Left Analog Stick) |
| **LCtrl** or **C** | Crouch (`L2`) |
| **R** / **F** or **Wheel Up** | Reload (`Cross`) / Action & Switch Weapon (`Square`) |
| **E** / **Q** or **Wheel Down** | Fire Mode (`Triangle`) / Melee (`Circle`) |
| **LShift** / **Space** | Sprint (`L3`) / Alt Zoom (`R3`) |
| **Tab** / **Enter** / **Arrows** or **1–4** | Objectives (`Select`) / Pause (`Start`) / D-Pad |
| **` (Grave/Tilde)** / **LAlt+F** | Hold Fast-Forward / Toggle Fast-Forward (customizable + live hot-reload in SaveVault) |
| **LAlt+S** / **LAlt+P** / **F1** / **F2** / **F4** | Slow-Motion / Pause / Quick Menu / Save State / Load State |
| **F11** / **Escape** | Toggle Mouse Grab / Quit RetroArch |

## ROMs & System / BIOS Files

- **NDS ROMs** (`.nds`, `.dsi`, `.ids`): place in `~/Games/ROMs/nds/`. Works out of the box using built-in FreeBIOS (`melonds_sysfile_mode = "builtin"`; switch **BIOS/Firmware Mode** to `Native` in Quick Menu -> Options if you add real BIOS/firmware dumps).
- **3DS ROMs** (`.3ds`, `.cci`, `.cxi`, `.3dsx`): place **decrypted** ROMs in `~/Games/ROMs/3ds/`. Encrypted `.3ds`/`.cia` images are rejected by Azahar.
- **PS2 ROMs** (`.chd`, `.iso`, `.cso`, `.zso`, `.m3u`): place in `~/Games/ROMs/ps2/`.
- **PS2 BIOS & Database** (required): archive moved to `~/Games/BIOS/PS2_bios.zip` and extracted to `~/.config/retroarch/system/pcsx2/bios/` (`SCPH-70012.bin` USA default, `SCPH-77008.bin` PAL, `SCPH-90006.bin` NTSC-J), alongside `~/.config/retroarch/system/pcsx2/resources/GameIndex.yaml`.
- **Optional NDS/3DS BIOS & Firmware** (`~/.config/retroarch/system/`):
  - NDS/DSi: `bios7.bin`, `bios9.bin`, `firmware.bin` (plus `dsi_bios7.bin`, `dsi_bios9.bin`, `dsi_firmware.bin`, `dsi_nand.bin` for DSi mode).
  - 3DS optional `sysdata`/`nand` (Mii / Home Menu / extra archives): `~/.config/retroarch/saves/Azahar/`.
