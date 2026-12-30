# Out-of-context synthesis of the Intellivision core alone (layer2_intv and its rtl list from core.toml), without the host: to see how long the
# core's synthesis takes and what it uses. Run from the repository's build/ folder (the core's $readmemh tables are named ../cores/intv/...):
#   cd ~/intellivision-trx64u-dev && mkdir -p build/intv-ooc && cd build && docker run --rm -t -u "$(id -u):$(id -g)" -e HOME=/tmp \
#     -v "$PWD/..:$PWD/.." -w "$PWD" vivado-env:2024.1 vivado -mode batch -nojournal -log intv-ooc/vivado.log -source ../cores/intv/synth_check.tcl
# Writes intv-ooc/utilization.rpt (flat) and intv-ooc/utilization_hier.rpt (by module).
set_param general.maxThreads 4
set c ../cores/intv
set fh [open $c/core.toml]; set toml [read $fh]; close $fh
regexp {rtl\s*=\s*\[([^\]]*)\]} $toml -> lst
set files [regexp -all -inline {"[^"]+"} $lst]
set part xc7a50tfgg484-1
create_project -in_memory -part $part
foreach f $files {
  set f [string trim $f {"}]
  if {[string match *.sv $f]} { read_verilog -sv $c/$f } else { read_verilog $c/$f }
}
read_verilog $c/layer2_intv.v
puts "=== intv OOC: [llength $files] rtl files read, synthesis starts [clock format [clock seconds] -format %H:%M:%S]"
synth_design -mode out_of_context -top layer2_intv -part $part
puts "=== intv OOC: synthesis done [clock format [clock seconds] -format %H:%M:%S]"
report_utilization -file intv-ooc/utilization.rpt
report_utilization -hierarchical -hierarchical_depth 6 -file intv-ooc/utilization_hier.rpt
puts "=== intv OOC: reports in build/intv-ooc/"
