# Mattel Intellivision core (`intv`)

A large core for TRX64U MultiCore on the C64 Ultimate, built with the TRX64 SDK in a fork of TRX64U-MC-CoreExample
(request: [Jondalar/TRX64U-MultiCore#295](https://github.com/Jondalar/TRX64U-MultiCore/issues/295)). Experimental: not yet tested on a board.

The machine is [Miasmark/openFPGA-Intellivision](https://github.com/Miasmark/openFPGA-Intellivision) v1.0.10 (MIT, a clean-room design): CP1610,
STIC, PSG, ECS (with its PSG and RAM), Intellivoice, JLP, the cartridge formats .int/.bin (+ .cfg), .rom (Intellicart) and .luigi. Its Pocket glue is
replaced by this core's own (`rtl/trx/`): a 42.96 MHz PLL, the Pocket's 128K x 16 SRAM in the DDR2, the picture as an RGB565 frame buffer
(336 x 210: the 168 x 210 border window, each pixel twice, shown 3 x), the sound on both channels, the controllers, and a byte-at-a-time loader port
the app writes the files through.

## ROMs (not included)

Put them in the core's folder beside the `.cor`: `cores/intv/roms/` on the stick or SD card.

| File | Size | |
|---|---|---|
| `exec.bin` | 8,192 bytes | required |
| `grom.bin` | 2,048 bytes | required |
| `sp0256-012.bin` | 2,048 bytes | optional: the Intellivoice |
| `ecs.bin` | 24,576 bytes | optional: the ECS |

## Cartridges

`.int`, `.bin`, `.itv` (with `<name>.cfg` beside it, when there is one), `.rom`, `.luigi`: pick one in the Library (F3), "Run cartridge".
"Eject cartridge" goes back to the EXEC's title screen.

## Controls

| Intellivision | C64 | USB pad (default map, Xbox positions) |
|---|---|---|
| disc (8 of 16 directions) | joystick, port 2 = player 1 (left controller), port 1 = player 2 | d-pad |
| top side buttons | fire, SPACE | A |
| lower left / lower right | Z / X | X / B |
| keypad 1-9, 0 | 1-9, 0 | Back = 1, Start = 2, RB = 0; 3-6 by "Map buttons" |
| Clear / Enter | INST/DEL / RETURN | LB / Y |

The keyboard drives player 1; hold C= for player 2. "Joystick ports: Swapped" exchanges the two joysticks.

## Not in this version

Save states, the JLP flash and the ECS tape across power-off (both work while the core runs), the ECS keyboard and music synthesizer, the
TutorVision mode, the on-screen keypads.

## Build and check

- `python3 cores/intv/gen_rtl.py --check`: `rtl/gen/` is what the script makes from `rtl/upstream/`.
- `cores/intv/sim/run.sh`: the system bench (Verilator): ROM and cartridge load through the registers, the cartridge read from the DDR2 model,
  the border colour in the frame buffer, Freeze.
- `cores/intv/sim/l2/l2.sh`, `ci/lint.sh core:intv`: the layer2 bench and the lint.
- `tools/build_local.sh intv`: bitstream, app and `build/intv/intv.cor` (BUILD.md).
