# G6 — STA và tương đương logic của wrapper APB-UART

## Phạm vi

- Top `tt_um_hust_apb_uart`, clock `clk` 40 ns, SDC `sim/public-tests/sta/tt_wrapper.sdc` tính từ thư mục gốc dự án.
- Sky130A `sky130_fd_sc_hd`, bản Open PDKs `8afc8346a57fe1ab7934ba5a6056ea8b43078e71`.
- Yosys 0.52, ánh xạ ở `tt` với danh sách 236 ô không dùng trong PDK. OpenSTA 2.7.0 chạy phân tích trước đặt và đi dây, clock lý tưởng.
- Netlist có 807 ô Sky130, trong đó 202 flip-flop. Diện tích cell 11.038,0864 µm². Yosys đếm thêm 11 đối tượng metadata `$scopeinfo` trong thống kê RTLIL.

## Timing tại 25 MHz

| Corner | Setup WS (ns) | Setup TNS (ns) | Hold WS (ns) | Hold TNS (ns) | Vi phạm slew | Vi phạm cap | Vi phạm fanout |
|---|---:|---:|---:|---:|---:|---:|---:|
| tt | +23,2461 | 0 | +0,0958 | 0 | 204 | 1 | 17 |
| ss | +22,0693 | 0 | +0,4235 | 0 | 339 | 2 | 17 |
| ff | +23,4001 | 0 | −0,0207 | −0,0891 | 204 | 1 | 17 |

`check_setup.rpt` rỗng ở cả ba corner. Các số trên lấy từ `teacher_sta/out/<corner>/summary.txt`.

## Đường găng và hold

- **Setup tại ss, nhóm clk.** Từ cổng `rst_n` đến `_1323_/D` của flip-flop chốt `u_apb_uart.u_uart_tx.u_datapath.tx`. Đường có 7 tầng tổ hợp. Trễ đến nút reset là 11,4516 ns tính cả input delay. Cổng tổ hợp chậm nhất là `_1046_` (`or4b_2`, 1,5464 ns). Dữ liệu đến ở 17,5336 ns, hạn là 39,6029 ns, slack +22,0693 ns.
- **Hold tại ff, nhóm clk.** Năm đường ngắn giữa hai tầng đồng bộ RX, CTS và SPI CS, SCLK, MOSI có slack âm. Ví dụ `_1230_/Q` nối thẳng `_1231_/D` trong `u_spi2apb.cs_n_sync`. Dữ liệu đến ở 0,2345 ns, trong khi yêu cầu giữ đến 0,2552 ns do uncertainty 0,25 ns và hold 0,0052 ns.
- **Phải kiểm lại sau route.** Xem năm đường hold và các vi phạm slew, capacitance, fanout. Hướng dẫn của thầy lấy chỉ tiêu timing cuối từ luồng LibreLane sau CTS và route.

Báo cáo gốc nằm trong `teacher_sta/out/ss/setup.rpt`, `teacher_sta/out/ff/hold.rpt` và `teacher_sta/out/<corner>/checks.rpt`.

## LEC

EQY v0.54 chứng minh tương đương giữa RTL wrapper và đúng netlist Sky130 phân tích ở trên. Kết quả `DONE (PASS, rc=0)` cho 33 phân vùng. Cấu hình `wrapper_final.eqy` dùng SAT trước và SBY/ABC PDR cho phân vùng chứa `div_frac`. Đối chiếu đầu vào bằng `rtl_sha256.csv` và `wrapper_netlist.sha256`.

- Log chứng minh ở `eqy.log` và dấu xác nhận ở `eqy/PASS`.
- Để tổng hợp, chạy STA và LEC từ RTL hiện tại, mở Docker Desktop và chạy `.\sim\run_g6.ps1` trong PowerShell tại thư mục gốc dự án. Lệnh cập nhật kết quả trong `build/sta/`.

Mô phỏng chức năng netlist Sky130 trên Questa Starter 2025.2 cũng PASS 56 lượt kiểm tra của `tb_tt_um_hust_apb_uart`. Mô hình cell được biên dịch ở chế độ FUNCTIONAL với UNIT_DELAY bằng 0. Log nằm ở `mapped_wrapper_sim/mapped.log`.
