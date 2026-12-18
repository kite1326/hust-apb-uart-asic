# netgen_lvs.tcl: LVS giữa SPICE trích từ GDS (Magic) và netlist có nguồn (pnl.v) của GDS #3, giống bước 66-netgen-lvs của CI.
# Gọi: netgen -batch source netgen_lvs.tcl. Biến môi trường: LAYOUT (.spice trích từ GDS), NETLIST (pnl.v), TOP,
#      CELLDIR (<PDK>/libs.ref/sky130_fd_sc_hd/spice), SETUP (<PDK>/libs.tech/netgen/sky130A_setup.tcl), REPORT (file báo cáo).
set circuit1 [readnet spice $::env(LAYOUT)]
set circuit2 [readnet verilog /dev/null]
foreach f [lsort [glob $::env(CELLDIR)/sky130_ef_sc_hd__*.spice]] { readnet spice $f $circuit2 }
readnet spice $::env(CELLDIR)/sky130_fd_sc_hd.spice $circuit2
readnet verilog $::env(NETLIST) $circuit2
lvs "$circuit1 $::env(TOP)" "$circuit2 $::env(TOP)" $::env(SETUP) $::env(REPORT) -json
quit
