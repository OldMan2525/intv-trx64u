# Notes for Alex: building the Intellivision core with TRX64U-MC-CoreExample (SDK 0.6.3)

What went wrong or was unclear while making `cores/intv` in a fork of the CoreExample. Collected as we go; sent after a successful build.

1. **build_core.sh: Vivado's own log is never written.** `vivado -log "$bd/vivado.log"` runs before `build_core.tcl` makes `$bd`
   (`file mkdir $bdir`), so every build starts with
   `CRITICAL WARNING: [Common 17-183] Failed to open handle build_intv/vivado.log ... directory not writable`, and `out/vivado.log`
   (which the script's error messages point to) does not exist. Fix: `mkdir -p "$st/host/$bd"` before the `vivado` call.
2. **build_local.sh hangs Vivado for ever at the end of synthesis (no `docker run --init`).** Twice on a home Ubuntu VM (4 CPUs, 15 GB):
   the top's synth_design printed "Synthesis finished with 0 errors" and then nothing, with 0 % CPU and zombie processes, until the
   `timeout 4h` killed it (no message says the timeout fired). In the container `nice` execs `timeout`, which becomes PID 1 and never
   reaps orphaned children; Vivado's helper processes end as zombies and Vivado waits on them. The out-of-context synthesis of the same
   core, with `vivado` itself as PID 1, finished in 7 minutes. Fix: `docker run --init ...` in tools/build_local.sh (and anywhere else
   the scripts run Vivado under a wrapper in docker). A line on exit 124 would also help.
3. **No RISC-V toolchain outside docker.** Checking the app without the build image (e.g. a session without a docker daemon): xPack
   riscv-none-elf-gcc 14 needs `MARCH=rv32im_zicsr_zifencei` (GCC >= 12 split zicsr out of the base ISA), otherwise
   `appsvc.cc: csrc mstatus: extension zicsr required`. appflags.mk could add `_zicsr` when the compiler needs it.
4. **No hooks-style example with ROMs, media and pads.** Every core in MultiCore with a cartridge slot uses the C++ CoreDesc
   (`desc = "<id>_desc"`) plus the record; the example core shows only the hooks style without ROMs or media. We followed
   `cores/coleco/app` and copied `hk_defaults.h`. A cartridge-console example in the SDK guide would help.
5. **l2 bench and `$readmemh`:** the bench runs the model from the build cache, Vivado runs from `stage/host`; a core that names hex
   tables relative to `stage/host` needs `l2.sh` to run from there (we changed our copy of l2.sh). Worth doing upstream.
6. **l2 bench checks are the example's** (colour bars, frame counter while frozen): a new core must rewrite `tb_l2.cpp`'s picture check;
   saying so in the generated file's header would save a lint round.
7. **PLLE2_BASE missing from `sim/l2/unisim.v`** (only MMCME2_ADV and BUFG are modelled); the host top leaves PLLs free, so a core is
   likely to use one.
9. **pack_core.sh refuses a relative `--bit`** (`tools/build_local.sh intv --bit build/intv/out/intv.bit` -> "--bit must lie inside
   <repo> for the container"): line 37 tests the raw `$bit` against `$ROOT/*`, although line 34 has just made the absolute path for
   the container. Test the absolute path instead. Workaround: `--bit "$PWD/build/intv/out/intv.bit"`.

**Confirmed:** with `docker run --init` (item 2) the same tree built in 19 min 38 s, WNS +0.212 ns.
