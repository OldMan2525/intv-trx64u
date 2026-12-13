#!/bin/sh
# System bench of the Intellivision core with Verilator 5 (a minute or two): tb_top.v around the register block, the machine, intv_mem and the
# frame writer, driven by tb_intv.cpp. The stand-in EXEC (test_exec.asm, no Mattel code) is assembled with openFPGA-Intellivision's
# tools/as1610.py when AS1610 names it; otherwise the checked-in exec_test.hex is used.
set -e
cd "$(dirname "$0")"
R=../rtl
L=$(grep -o '"rtl/[^"]*"' ../core.toml | tr -d '"' | sed 's#^rtl/#../rtl/#' | grep -v intv_pll)
python3 -c "import sys; d=bytes.fromhex(open('exec_test.hex').read().split()[0]); open('exec_test.bin','wb').write(d+bytes(8192-len(d)))"
rm -rf obj
nice -n 15 verilator --cc --exe --build -j 2 -O3 -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD --top-module tb_top \
    -Mdir obj $L tb_top.v tb_intv.cpp -CFLAGS -O2 >obj.log 2>&1 || { tail -30 obj.log; exit 1; }
./obj/Vtb_top exec_test.bin
