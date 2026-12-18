| G6 | Tổng hợp tt_um_hust_apb_uart | PASS | 837 ô, 202 flip-flop, 11048.10 µm² |
| G6 | Một net clock trong netlist | PASS | mọi chân CLK nối clk (202 .CLK(clk)) |
| G6 | STA tt trước P&R, 25 MHz | PASS | CORNER=tt setup_ws=23.4183 setup_tns=0.0000 hold_ws=0.0958 hold_tns=0.0000 max_slew=204 max_cap=1 max_fanout=19 |
| G6 | STA ss trước P&R, 25 MHz | PASS | CORNER=ss setup_ws=22.1535 setup_tns=0.0000 hold_ws=0.4235 hold_tns=0.0000 max_slew=297 max_cap=1 max_fanout=19 |
| G6 | STA ff trước P&R, 25 MHz | INFO | CORNER=ff setup_ws=23.5337 setup_tns=0.0000 hold_ws=-0.0207 hold_tns=-0.0891 max_slew=204 max_cap=1 max_fanout=19 (hold âm trước CTS, đã sửa sau route: xem G7) |
| G6 | EQY: RTL wrapper ≡ netlist Yosys | PASS | 33 partition chứng minh |
