# Slack setup chỉ của đường flop -> flop trên netlist + SPEF + SDC cuối của GDS #3
read_liberty $::env(LIBF)
read_verilog $::env(NL)
link_design tt_um_hust_apb_uart
read_spef $::env(SPEF)
read_sdc $::env(SDCF)
puts "WS_ALL [sta::worst_slack -max]"
report_checks -path_delay max -from [all_registers -clock_pins] -to [all_registers -data_pins] -digits 4
exit
