# Notes for Alex: building the Intellivision core with TRX64U-MC-CoreExample (SDK 0.6.3)

What went wrong or was unclear while making `cores/intv` in a fork of the CoreExample. Collected as we go; sent after a successful build.

1. **build_core.sh: Vivado's own log is never written.** `vivado -log "$bd/vivado.log"` runs before `build_core.tcl` makes `$bd`
   (`file mkdir $bdir`), so every build starts with
   `CRITICAL WARNING: [Common 17-183] Failed to open handle build_intv/vivado.log ... directory not writable`, and `out/vivado.log`
   (which the script's error messages point to) does not exist. Fix: `mkdir -p "$st/host/$bd"` before the `vivado` call.
2. **build_local.sh's `timeout 4h` killed the first build** (Ubuntu VM, 4 CPUs, 15 GB). The last console lines were the gt_hdmi IP's
   own synthesis report, which looked like the core's synthesis had finished; in fact the top's synth_design never reported anything.
   No message says the timeout fired. A line on exit 124 would help, and the 4 h limit should be an option for slow machines.
8. **No progress on the console during a build_local.sh run.** `docker run` without `-t` gives Vivado a pipe, which it block-buffers, and
   with item 1 there is no vivado.log either: after a kill the last few KB of output are lost and nothing shows where Vivado was.
   `docker run -t` (or the log fix of item 1) would show it.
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
