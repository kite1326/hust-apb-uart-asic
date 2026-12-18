# sta_postroute.tcl: STA sau route của GDS #3 cho một corner, chạy bằng OpenSTA trên máy.
# Đọc netlist, SPEF và SDC cuối của LibreLane (G7 Result/GDS_3/runs/wokwi/final/), giống bước 55-openroad-stapostpnr của CI.
# Biến môi trường: LIBF (Liberty theo PVT tt/ss/ff), NL (final/nl/*.nl.v), SPEF (final/spef/<nom|min|max>/*.spef),
#                  SDCF (final/sdc/*.sdc, có set_propagated_clock và derate ±5 %), OUTD (thư mục ghi báo cáo).
# Gọi từ run_all.sh bước g7. Ô tap và fill không có trong Liberty nên OpenSTA tạo hộp đen (cảnh báo 198), không ảnh hưởng timing.
read_liberty $::env(LIBF)
read_verilog $::env(NL)
link_design tt_um_hust_apb_uart
read_spef $::env(SPEF)
read_sdc $::env(SDCF)
report_worst_slack -max -digits 4
report_worst_slack -min -digits 4
report_tns -max -digits 4
report_tns -min -digits 4
report_check_types -max_slew -max_capacitance -max_fanout -violators > $::env(OUTD)/checks.rpt
report_checks -path_delay max -digits 4 > $::env(OUTD)/setup.rpt
report_checks -path_delay min -digits 4 > $::env(OUTD)/hold.rpt
exit
