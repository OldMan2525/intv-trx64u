# Licensing of the Intellivision core

This repository is licensed under the GNU General Public License version 3 ([LICENSE](LICENSE)), as TRX64U MultiCore and
[trx64-mc/core-example](https://github.com/trx64-mc/core-example) are.

Files copied from elsewhere keep their own notices:

| Files | Licence |
|---|---|
| `vendor/gideon/` | Gideon Zweijtzer's 1541ultimate: GPL-3.0 |
| `host/mem/ovl_font8.mem`, `ovl_font12.mem` (the host overlay's fonts) | made from Gideon Zweijtzer's `char_generator_rom_pkg.vhd` and `font_pkg.vhd` (1541ultimate): GPL-3.0 (`vendor/gideon/LICENSE.txt`); `ovl_font8.mem` holds the glyphs of the C64 character set as hex text |
| `host/hdmi_enc/`, `vendor/icepi/` | hdl-util/hdmi: MIT or Apache-2.0 (the licence files beside them) |
| the other files of `host/`, `cores/common/`, `contract/`, `ci/`, `tools/`, `tests/` | TRX64U MultiCore and [trx64-mc/core-example](https://github.com/trx64-mc/core-example): GPL-3.0 |
| `cores/intv/` | GPL-3.0 unless a file says otherwise |

| `cores/intv/rtl/upstream/` | [Miasmark/openFPGA-Intellivision](https://github.com/Miasmark/openFPGA-Intellivision) v1.0.10: MIT (`cores/intv/rtl/upstream/LICENSE`, `NOTICE`) |
| `cores/intv/rtl/gen/`, `cores/intv/gen_rtl.py` | made from the MIT files above by `gen_rtl.py`: MIT |
| `cores/intv/rtl/trx/intv_input.v` | GPL-3.0; its controller codes are openFPGA-Intellivision's (MIT) |

No Mattel ROM (EXEC, GROM, ECS, Intellivoice) is in this repository, its pipeline or a `.cor`: the user puts them beside the core on the stick.

A `.cor` holds a bitstream made with AMD Vivado from these sources and an app linked from the SDK of TRX64U MultiCore.
