# Provenance of the Intellivision core

Where the files of [OldMan2525/intellivision-trx64u-dev](https://github.com/OldMan2525/intellivision-trx64u-dev) come from.

| Path | Source |
|---|---|
| `cores/intv/` | this repository, started from `cores/example/` of [Jondalar/TRX64U-MC-CoreExample](https://github.com/Jondalar/TRX64U-MC-CoreExample) by its former `tools/new_core.py` |
| `host/`, `cores/common/`, `vendor/`, `contract/`, `tools/vivado_lib.tcl` | copies of gateware blocks of [trx64-mc/sdk-foundation](https://github.com/trx64-mc/sdk-foundation) (kit-0.1.0), taken with core-example 4dd31ce; `trx64.sources.toml` and `cores/intv/trx64.sources.toml` name block, original path and SHA-256 of every file. Byte for byte the files of `blocks/` in v0.3.1 (MultiCore 5e6bd9df) but for `vendor/gideon/VENDOR.md` (a document) |
| `ci/`, `tools/`, `tests/`, `docs/upstream/`, `runners/`, `vivado/`, `.claude/`, `cores/example/` | [trx64-mc/core-example](https://github.com/trx64-mc/core-example) 4dd31ce (tag `example-4dd31ce2`); a folder's `FROM` names its own source, commit and edits |
| the SDK | not in git: `sdk.pin` names the release of TRX64U MultiCore and its SHA-256 |
| the build, simulation and emulator images | not in git: `ci/images.env` names them by digest |

| `cores/intv/rtl/upstream/` | [Miasmark/openFPGA-Intellivision](https://github.com/Miasmark/openFPGA-Intellivision) commit `52c2f0f1` (v1.0.10, 2026-11-22), `src/fpga/core/`, MIT, unchanged (sha256 in `NOTICE`) |
| `cores/intv/rtl/gen/` | made by `cores/intv/gen_rtl.py` from the files above: `intv_media.sv` (SRAM pins -> a memory port), `sp0256.sv` (include inlined), `intv_core_trx.sv` (from `intv_core.sv`: no save states, no nonvolatile slots, run from outside) |
| `cores/intv/app/lib/intv.cc`, `desc.toml`, `sdk.toml` | written for this core on the pattern of TRX64U MultiCore's ColecoVision app (`cores/coleco/app/`, GPL-3.0) |
| `cores/intv/app/lib/hk_defaults.h` | copy of TRX64U MultiCore's `cores/coleco/app/lib/hk_defaults.h` (GPL-3.0) |
| `cores/intv/rtl/trx/intv_mem.v` | written for this core; its DDR2 side is the circuit of TRX64U MultiCore's `cores/nes/trx/nes_mem.v` (GPL-3.0) |
| `cores/intv/sim/test_exec.asm`, `exec_test.hex` | a stand-in EXEC written for the bench (no Mattel code), assembled with openFPGA-Intellivision's `tools/as1610.py` |

No ROM, disk image or firmware image is in this repository or in a `.cor` it publishes.
