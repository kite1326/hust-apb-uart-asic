| G7 | EQY: rtl/ ≡ G7 Result/GDS_3/src (RTL của GDS #3) | PASS | 196 partition chứng minh |
| G7 | So file rtl/ với GDS_3/src | INFO | 10 file giống hệt; apb_uart.v (chỉ khoảng trắng), tt_um_hust_apb_uart.v (nội dung); khác nội dung đã được EQY ở trên chứng minh tương đương |
| G7 | Timing sau route, mọi corner, 25 MHz | PASS | setup WS 19.2976 ns (TNS 0.0), hold WS 0.1178 ns (TNS 0.0) |
| G7 | Diện tích, mật độ | INFO | die 17954.7 µm², 2124 instance, utilization 85.9 %, dây 32111 µm |
| G7 | Vi phạm ràng buộc điện (DRV) | INFO | max_slew 105, max_fanout 16, max_cap 0 |
| G7 | STA sau route chạy lại trên máy (OpenSTA, 9 corner, SPEF của GDS #3) | PASS | setup WS 19.2976 ns (max_ss_100C_1v60), hold WS 0.1178 ns (min_ff_n40C_1v95), TNS 0; lệch so với CI tối đa 0.0003 ns; max_slew ở max_ss: 105 (CI 105) |
| G9 | DRC Magic, DRC route, LVS, antenna của GDS #3 (số của CI; bước g9 chạy lại trên máy) | PASS | 0 / 0 / 0 / 0 |
