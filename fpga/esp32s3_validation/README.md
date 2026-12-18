# Kiểm thử APB4-UART trên DE2-115 bằng ESP32-S3

**17/12/2026 · Hai lượt liên tiếp đạt 183/183, 0 FAIL mỗi lượt.** ESP32-S3 N16R8 điều khiển IP qua SPI và trao đổi dữ liệu UART hai chiều với DE2-115. [Log phần cứng](hardware.txt) ghi kết quả từng ca. [Mã kiểm thử](firmware/main/task12_suite.c#L387) quy định điều kiện PASS.

| Lượt trong log | Kiểm tra chức năng | Cấu hình UART | Tổng kết |
|---|---:|---:|---|
| Khởi động ban đầu | Chữ ký reset sai | Chưa chạy | [Dừng trước khi ghi APB](hardware.txt#L67-L71) |
| Hoàn chỉnh 1 | 15/15 | 168/168 | [183/183 PASS](hardware.txt#L321-L322) |
| Hoàn chỉnh 2 | 15/15 | 168/168 | [183/183 PASS](hardware.txt#L572-L573) |

- **15 ca chức năng** kiểm tra reset, lệnh SPI và địa chỉ sai, thanh ghi chỉ đọc, mask, BAUD, CTS/RTS, IRQ, parity, framing, overrun, bật/tắt TX/RX, soft reset và trao đổi hai chiều. Xem [từng ca](hardware.txt#L138-L152).
- **168 cấu hình** gồm 7 tốc độ (2 400, 4 800, 9 600, 19 200, 38 400, 57 600, 115 200 baud) × 4 độ dài dữ liệu (5–8 bit) × 3 chế độ parity (N/E/O) × 2 lựa chọn stop bit (1/2). Mỗi cấu hình kiểm tra cả TX và RX. Xem [ma trận](hardware.txt#L153-L320).

## Phạm vi phần cứng

FPGA dùng Cyclone IV E `EP4CE115F29C7`, project `fpga_uart`, top `fpga_top` cấu hình B. ALTPLL chia CLOCK_50 xuống 25 MHz cho `tt_um_hust_apb_uart` (`spi2apb` và `apb_uart`). ESP32-S3 dùng firmware ESP-IDF `TASK12_FPGA v2`, SPI Mode 0 ở 500 kHz, MSB first, 56 bit mỗi frame.

Kết quả áp dụng cho cấu hình trên. Demo `de2_115_top` và sketch Arduino trong thư mục khác của repository có quy trình kiểm thử riêng. Các lượt chạy này chưa xác nhận SPI 2,5 MHz trên dây, baud tối đa, timing điện tại chân hoặc hoạt động trên silicon ASIC.

### Kết nối đã dùng

Bảng dưới ghi lại cấu hình B. Khi tắt nguồn, kiểm tra JP6 7–8 (3,3 V cho Bank 4), JP7 5–6 (2,5 V cho Bank 5/6) và tháo jumper loopback. Hai board dùng nguồn riêng và nối chung GND. Đối chiếu [GPIO của firmware](firmware/main/board_config.h) và pinout FPGA trước khi nối.

| ESP32-S3 | Hướng | JP5 DE2-115 | FPGA pin và cổng |
| --- | :---: | --- | --- |
| GPIO10 CS_n | → | 1 / GPIO[0] | AB22 `spi_cs_n` |
| GPIO12 SCLK | → | 2 / GPIO[1] | AC15 `spi_sclk` |
| GPIO11 MOSI | → | 3 / GPIO[2] | AB21 `spi_mosi` |
| GPIO13 MISO | ← | 4 / GPIO[3] | Y17 `spi_miso` |
| GPIO17 UART1 TX | → | 5 / GPIO[4] | AC21 `uart_rx` |
| GPIO18 UART1 RX | ← | 6 / GPIO[5] | Y16 `uart_tx` |
| GPIO16 RTS_n | → | 7 / GPIO[6] | AD21 `cts_n` |
| GPIO15 CTS_n | ← | 8 / GPIO[7] | AE16 `rts_n` |
| GPIO14 IRQ | ← | 9 / GPIO[8] | AD15 `irq` |
| GND | ↔ | 12 hoặc 30 | GND chung |

### Firmware và trình tự reset

Thư mục [firmware](firmware/) chỉ chứa phần ESP-IDF cần cho `TASK12_FPGA`. Các file C, header, `sdkconfig` và CMake cấp project được giữ nguyên. [CMake của component](firmware/main/CMakeLists.txt) chỉ đăng ký 5 file C và các dependency của chế độ này. Firmware tự kiểm thử khi boot, có reset IP và ghi thanh ghi APB.

Từ thư mục `firmware/` trong môi trường ESP-IDF v6.1.1, build cho ESP32-S3 bằng lệnh sau.

```sh
idf.py -D IDF_TARGET=esp32s3 build
```

Điều kiện chạy là FPGA đã nạp đúng cấu hình B. Gói minh chứng chỉ kèm mã nguồn phía ESP32 và mã định danh bitstream. Sau khi ESP32 reset và UART1 đã idle HIGH, nhấn rồi thả KEY0 trong 10 giây khi console yêu cầu. Kiểm tra LEDG4 báo PLL lock. Firmware chỉ đi tiếp khi chữ ký reset hợp lệ (`BAUD=0x900D`, `STAT=0x01`). Lần đầu đọc được `STAT=0xC3` nên firmware dừng. Hai lượt tiếp theo đều qua bước này. Log không đủ để kết luận nguyên nhân điện của lần dừng.

## Truy vết

[hardware.txt](hardware.txt) trích dòng 1–574 của `idf_py_stdout_output_24664` đến hết lượt PASS thứ hai. Dòng lệnh ở đầu chứa đường dẫn máy cá nhân đã được thay bằng ghi chú. Mã màu, byte NUL và ký tự CR được loại bỏ. Số dòng và kết quả từng ca được giữ nguyên. Các SHA-256 sau nhận diện bản gốc lưu trữ ngày 17/12/2026.

| Artifact gốc | SHA-256 |
|---|---|
| Capture gốc toàn bộ | `FAE4D6A5918992D5C7B98230741B59A9848E9967707D1FA239606182B9B586D8` |
| FPGA `fpga_top_lvcmos_jp7_25.sof` | `F274A75BC477F0869822FC045C4D19A103C086B6F2341522E4334EA863B59644` |
| ESP32 `fpga_uart_test.bin` | `61A23A374D5D965AB97ADFB9B19444A1C7000BF5A50BC12703AE14B77D68FE9A` |
| ESP32 `fpga_uart_test.elf` | `B51D72FB23C0781D502D15AA1180F3D9526FDAF73E885471B0C7604446F76DF6` |

Tiền tố SHA-256 của ELF xuất hiện trong log khởi động. Hash SOF lấy từ gói lưu trữ FPGA, firmware không đọc lại hash này từ chip.
