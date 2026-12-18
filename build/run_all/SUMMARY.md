# Kết quả chạy lại G2–G9, test Tiny Tapeout và FPGA trên Linux (scripts/run_all.sh)

Sinh tự động, không sửa tay. Ngày chạy từng bước nằm ở cột cuối. Mọi đường dẫn tính từ thư mục gốc repo.

- Questa: Questa Altera Starter FPGA Edition-64 vsim 2025.2 Simulator 2025.05 May 31 2025
- Yosys: Yosys 0.71+50 (git sha1 583f380c6, Release, Clang /usr/bin/clang++ 21.1.8) · EQY: EQY v0.71 · Verilator: Verilator 5.055 devel rev v5.054-312-g4c8586326 (mod)
- OpenSTA: 3.2.0 · PDK: `/home/tuan-kiet/.ciel/sky130A` (open_pdks 8afc8346a57fe1ab7934ba5a6056ea8b43078e71, cùng revision với CI của GDS #3)
- SHA-256 của RTL: `build/run_all/rtl_sha256.txt`

| Mốc | Kiểm tra | Kết quả | Chi tiết | Ngày chạy |
|---|---|---|---|---|
| G2 | Verilator --lint-only -Wall (apb_uart) | PASS | 0 cảnh báo | 2026-12-16 23:35 |
| G2 | Verilator --lint-only -Wall (spi2apb) | PASS | 0 cảnh báo | 2026-12-16 23:35 |
| G2 | Verilator --lint-only -Wall (tt_um_hust_apb_uart) | PASS | 0 cảnh báo | 2026-12-16 23:35 |
| G2 | Yosys proc: không có latch | PASS | 0 latch, 0 ô $dlatch/$sr | 2026-12-16 23:35 |
| G2 | Questa vlog -lint | PASS | 0 Warning/Error | 2026-12-16 23:35 |
| G2 | Không initial, #delay, $display, ô sky130_ trong rtl/ | PASS | grep rỗng | 2026-12-16 23:35 |
| G2 | Thư mục rtl/ chỉ chứa .v | PASS | 12 file | 2026-12-16 23:35 |
| G3 | Bản Questa | INFO | Questa Altera Starter FPGA Edition-64 vsim 2025.2 Simulator 2025.05 May 31 2025 → chạy với -nocvg (không có covergroup) | 2026-12-13 19:28 |
| G3 | 20 test P trên RTL, seed 1 7 2026 | PASS | 60/60 lượt PASS | 2026-12-13 19:28 |
| G3 | Bộ doi: 20 P + 10 D của nhóm, seed 1 7 2026 | PASS | 90/90 lượt PASS (30 lượt D) | 2026-12-13 19:28 |
| G3 | Độ phủ code của bộ doi ≥ 90 % | PASS | statement 205/207 = 99.03 %, branch 152/154 = 98.70 %, FSM state 11/11 = 100.00 %, FSM transition 20/20 = 100.00 % | 2026-12-13 19:28 |
| G3 | 108 test H mã hoá trên RTL cuối, seed 1 7 2026 | PASS | 324/324 lượt PASS | 2026-12-13 19:28 |
| G3 | Tự kiểm khung: P1.1 trên stub rỗng phải FAIL | PASS | FAIL đúng như mong đợi | 2026-12-13 19:28 |
| G3 | Khung tb chỉ truy cập DUT qua cổng | PASS | grep 'dut\.' rỗng trong sim/public-tests/tb (gồm test D) | 2026-12-13 19:28 |
| G3 | Testbench nhóm tb_apb_regs | PASS | PASS: tb_apb_regs | 2026-12-13 19:28 |
| G3 | Testbench nhóm tb_apb_uart | PASS | PASS: tb_apb_uart (194 checks) | 2026-12-13 19:28 |
| G3 | Testbench nhóm tb_baud_gen | PASS | PASS: tb_baud_gen | 2026-12-13 19:28 |
| G3 | Testbench nhóm tb_spi2apb | PASS | PASS: tb_spi2apb (87 APB completions) | 2026-12-13 19:28 |
| G3 | Testbench nhóm tb_tt_um_hust_apb_uart | PASS | PASS: tb_tt_um_hust_apb_uart (56 checks) | 2026-12-13 19:28 |
| G3 | Testbench nhóm tb_uart_rx | PASS | PASS: tb_uart_rx (45 frames) | 2026-12-13 19:28 |
| G3 | Testbench nhóm tb_uart_tx | PASS | PASS: tb_uart_tx | 2026-12-13 19:28 |
| G4 | Tổng hợp apb_uart (synth.tcl của gói đề, 236 ô dont_use) | PASS | 640 ô, 120 flip-flop, 7831.26 µm² | 2026-12-13 17:45 |
| G4 | 20 test P trên netlist (ô FUNCTIONAL, UNIT_DELAY #1) | PASS | 20/20 PASS | 2026-12-13 17:45 |
| G6 | Tổng hợp tt_um_hust_apb_uart | PASS | 837 ô, 202 flip-flop, 11048.10 µm² | 2026-12-13 17:46 |
| G6 | Một net clock trong netlist | PASS | mọi chân CLK nối clk (202 .CLK(clk)) | 2026-12-13 17:46 |
| G6 | STA tt trước P&R, 25 MHz | PASS | CORNER=tt setup_ws=23.4183 setup_tns=0.0000 hold_ws=0.0958 hold_tns=0.0000 max_slew=204 max_cap=1 max_fanout=19 | 2026-12-13 17:46 |
| G6 | STA ss trước P&R, 25 MHz | PASS | CORNER=ss setup_ws=22.1535 setup_tns=0.0000 hold_ws=0.4235 hold_tns=0.0000 max_slew=297 max_cap=1 max_fanout=19 | 2026-12-13 17:46 |
| G6 | STA ff trước P&R, 25 MHz | INFO | CORNER=ff setup_ws=23.5337 setup_tns=0.0000 hold_ws=-0.0207 hold_tns=-0.0891 max_slew=204 max_cap=1 max_fanout=19 (hold âm trước CTS, đã sửa sau route: xem G7) | 2026-12-13 17:46 |
| G6 | EQY: RTL wrapper ≡ netlist Yosys | PASS | 33 partition chứng minh | 2026-12-13 17:46 |
| G7 | EQY: rtl/ ≡ G7 Result/GDS_3/src (RTL của GDS #3) | PASS | 196 partition chứng minh | 2026-12-13 22:40 |
| G7 | So file rtl/ với GDS_3/src | INFO | 10 file giống hệt; apb_uart.v (chỉ khoảng trắng), tt_um_hust_apb_uart.v (nội dung); khác nội dung đã được EQY ở trên chứng minh tương đương | 2026-12-13 22:40 |
| G7 | Timing sau route, mọi corner, 25 MHz | PASS | setup WS 19.2976 ns (TNS 0.0), hold WS 0.1178 ns (TNS 0.0) | 2026-12-13 22:40 |
| G7 | Diện tích, mật độ | INFO | die 17954.7 µm², 2124 instance, utilization 85.9 %, dây 32111 µm | 2026-12-13 22:40 |
| G7 | Vi phạm ràng buộc điện (DRV) | INFO | max_slew 105, max_fanout 16, max_cap 0 | 2026-12-13 22:40 |
| G7 | STA sau route chạy lại trên máy (OpenSTA, 9 corner, SPEF của GDS #3) | PASS | setup WS 19.2976 ns (max_ss_100C_1v60), hold WS 0.1178 ns (min_ff_n40C_1v95), TNS 0; lệch so với CI tối đa 0.0003 ns; max_slew ở max_ss: 105 (CI 105) | 2026-12-13 22:40 |
| G9 | DRC Magic, DRC route, LVS, antenna của GDS #3 (số của CI; bước g9 chạy lại trên máy) | PASS | 0 / 0 / 0 / 0 | 2026-12-13 22:40 |
| G8 | Lõi core_min0 + SDF nom_tt_025C_1v80: 20 test P | PASS | 20/20 PASS, 0 vi phạm timing | 2026-12-16 23:01 |
| G8 | Wrapper GDS #3 + SDF nom_tt_025C_1v80 (SPI → APB → UART) | PASS | PASS: tb_tt_um_hust_apb_uart (56 checks), 0 vi phạm timing | 2026-12-16 23:01 |
| G8 | Lõi core_min0 + SDF max_ss_100C_1v60: 20 test P | PASS | 20/20 PASS, 0 vi phạm timing | 2026-12-16 23:01 |
| G8 | Wrapper GDS #3 + SDF max_ss_100C_1v60 (SPI → APB → UART) | PASS | PASS: tb_tt_um_hust_apb_uart (56 checks), 0 vi phạm timing | 2026-12-16 23:01 |
| G8 | Lõi core_min0 + SDF min_ff_n40C_1v95: 20 test P | PASS | 20/20 PASS, 0 vi phạm timing | 2026-12-16 23:01 |
| G8 | Wrapper GDS #3 + SDF min_ff_n40C_1v95 (SPI → APB → UART) | PASS | PASS: tb_tt_um_hust_apb_uart (56 checks), 0 vi phạm timing | 2026-12-16 23:01 |
| G9 | Công cụ sign-off trên máy | INFO | Magic 8.3.678, KLayout 0.30.4 (có Ruby), Netgen 1.5.336, tt-support-tools 21568ef, PDK precheck 0536d02d; GDS sha256 1b20f64e5d860e9d | 2026-12-13 22:38 |
| G9 | Precheck Tiny Tapeout trên máy (Magic DRC + KLayout DRC) | PASS | 17/17 mục đạt; Magic DRC COUNT 0; 8 report KLayout, tổng 0 marker | 2026-12-13 22:38 |
| G9 | Tự kiểm DRC: GDS chèn met1 0,05 µm phải FAIL | PASS | FAIL đúng như mong đợi: Magic DRC 5 lỗi, KLayout BEOL 3 marker | 2026-12-13 22:38 |
| G9 | LVS trên máy: SPICE trích từ GDS ≡ pnl.v (Magic + Netgen) | PASS | Circuits match uniquely; 1105 device, 1127 net mỗi bên | 2026-12-13 22:38 |
| G9 | Tự kiểm LVS: pnl.v đổi một ô and2 thành or2 phải FAIL | PASS | FAIL đúng như mong đợi: Netlists do not match (ô _0658_) | 2026-12-13 22:38 |
| G9 | Antenna trên máy (Magic antennacheck trên GDS) | PASS | 0 vi phạm; hơn 3500 cổng được phân tích (Magic in tiến độ theo bước 100) | 2026-12-13 22:38 |
| TT | cocotb tt/test trên RTL (Icarus) | PASS | TESTS=2 PASS=2 FAIL=0 (reset_idle, spi_apb_uart_flow) | 2026-12-16 23:35 |
| TT | cocotb tt/test trên netlist GDS #3 (pnl, ô chức năng, như job gl_test của CI) | PASS | TESTS=2 PASS=2 FAIL=0 (reset_idle, spi_apb_uart_flow) | 2026-12-16 23:35 |
| FPGA | Quartus compile apb_uart (EP4CE6F17C6) | PASS | 298 / 6,272 ( 5 % ) LE, 118 thanh ghi, Fmax slow 85C = 150.26 MHz | 2026-12-13 17:23 |
