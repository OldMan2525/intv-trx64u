# The example core

`cores/example/` is a large core (D10): one full bitstream of the XC7A50T with the MultiCore host top and the core's module. It shows a
test picture on HDMI and on the A/V port, has its own menu app with one page that picks the picture, uses the network and the files on the
USB stick and the SD card through the base, and returns to the host menu. It has no drive, no IEC bus, no cartridge port and no sound.

## Files

| File | What it is |
|---|---|
| `core.toml` | id, name, version, the blocks it reads, the host's build switches (`features`, `defs`), its RTL, its icon |
| `layer2_example.v` | the module with exactly the 247 ports of the contract (`blocks/contract/layer2_ports.txt`); the build renames it to `layer2` |
| `rtl/example_video.v` | the raster and the four test pictures (bars, grid, gradient, moving checkerboard), each with a running white square |
| `app/sdk.toml` | the app's TOML B: the TOML A, the blocks of the host it uses, the sizes, the library `example` |
| `app/gateware.toml` | the TOML A: the core's register blocks (`ident`, `irq`, `ddr_cal`, `geom`, `machine`, `video`) |
| `app/desc.toml` | the menu record: the core, the frame buffer (`[video]`), Freeze, the setting "Test picture", the tasks "Save picture to file" and "Reset" |
| `app/lib/example.cc` | the core hooks, the operation `example.save` (the picture as a BMP file in the core's folder), the state `example.frames` |
| `app/ue2emu.toml` | the emulator profile of the core lane's round |
| `logo/` | the icon of the host menu (`make_icon.py` writes `icon.rgb565`) |

## How the picture reaches the screens

`example_video.v` makes RGB565 pixels from the position, the pattern and the frame count. The frame writer of `blocks/ddt/` writes them
into the DDR2. The host's pixel layer reads that frame buffer and shows it on HDMI (`blocks/host/pix_layer.v`, `hdmi_out.v`); the host's
A/V port scans it out at 15 kHz (`av_rgb.v` with `PORT = 1`, `blocks/common/av_port.v`). The app's menu is an overlay over it.

## The way back

The menu entry "Return to host menu" writes the menu marker and starts the ICAP loader of the host top, which loads the host bitstream
(MultiCore's hand-over contract §7, [multicore/handover-contract.md](multicore/handover-contract.md)). The base app does this; the core
writes no code for it.

## Make it yours

`tools/new_core.py <id>` copies it ([fork.md](fork.md)). Then change:

1. `rtl/` and `layer2_<id>.v`: your machine. Keep the ports; `python3 tools/layer2_ports.py check <id>` checks them.
2. `core.toml` `blocks`: only the blocks your gateware reads (fewer blocks, fewer key moves).
3. `app/gateware.toml`: your register blocks. `app/desc.toml`: your menu. `app/lib/`: your code.
4. `logo/`: your icon.

What the base offers an app (settings, persistence, network, files, REST): MultiCore's core app guide and SDK guide
([multicore/core-app-guide.md](multicore/core-app-guide.md), [multicore/sdk-guide.md](multicore/sdk-guide.md)). The skill
`.claude/skills/multicore-core/` walks through the same with Claude Code.
