# Testplan APB-UART của đội

Bộ `doi` dùng giao diện 16 cổng của `apb_uart`, đọc trạng thái qua APB và quan sát `tx`, `rts_n`, `irq` ở cổng DUT. Bảng yêu cầu tham chiếu đặc tả 1.2 theo [hướng dẫn của thầy](../taiLieu/HD-testplan-testbench.html). Hai mươi test P do thầy cung cấp, mười test D do đội bổ sung. Test SPI tích hợp có top riêng `tb_tt_um_hust_apb_uart`.

## Yêu cầu và điểm kiểm

| ID | Mục | Điều kiện và kích thích | Quan sát và kết quả kỳ vọng | Test |
|---|---|---|---|---|
| R01 | 2 | Giữ `presetn=0` | `tx=1` trong reset | P1.1 |
| R02 | 2 | Giữ `presetn=0` | `rts_n=1` trong reset | P1.1 |
| R03 | 2 | Giữ `presetn=0` | `irq=0` trong reset | P1.1 |
| R04 | 2 | Giữ `presetn=0` và nhả reset | `pready=1`, `pslverr=0` | P1.1 |
| R05 | 4.5 | Đọc sau reset | TXDATA bằng `0` | P1.2 |
| R06 | 4.5 | Đọc sau reset | RXDATA bằng `0` | P1.2 |
| R07 | 4.5 | Đọc sau reset | CFG bằng `0` | P1.2 |
| R08 | 4.5 | Đọc sau reset | CTRL bằng `0` | P1.2 |
| R09 | 4.5 | Đọc sau reset | STAT bằng `0x01` | P1.2 |
| R10 | 4.5 | Đọc sau reset | BAUD bằng `0x900D` | P1.2 |
| R11 | 4.5 | Đọc sau reset | IER bằng `0` | P1.2 |
| R12 | 4.5 | Ghi `0xFFFF_FFA6` vào TXDATA | Chỉ byte thấp `0xA6` đọc lại được | D1.01 |
| R13 | 4.5 | Ghi `0xFFFF_FF80` vào CFG | Bit dự phòng đọc bằng `0` | D1.01 |
| R14 | 4.5 | Ghi `0xFFFF_FFF8` vào IER | Bit dự phòng đọc bằng `0` | D1.01 |
| R15 | 4.5 | Ghi `0xFFFF_1234` vào BAUD | Giữ 16 bit dưới, nửa cao đọc bằng `0` | D1.01 |
| R16 | 5.1 | Ghi TXDATA với byte cao được chọn | Byte thấp giữ nguyên | P1.3, D1.01 |
| R17 | 5.1 | Ghi CFG với byte thấp được chọn | Các bit hợp lệ của CFG đổi theo dữ liệu ghi | P1.3 |
| R18 | 5.1 | Ghi CFG với byte thấp không được chọn | CFG giữ nguyên | P1.3, D1.01 |
| R19 | 5.1 | Ghi IER lần lượt với byte thấp chọn và bỏ chọn | Chỉ byte thấp được phép đổi IER | P1.3, D1.01 |
| R20 | 5.1 | Ghi BAUD riêng byte 1, rồi riêng byte 0 | BAUD ghép đúng byte cũ và byte mới | P1.3, D1.01 |
| R21 | 5.1 | Ghi thanh ghi RW với strobe `0000` | Giá trị giữ nguyên, `pslverr=0` | P1.3 |
| R22 | 5.2 E1 | Đọc địa chỉ ngoài bảng | `pslverr=1` ở ACCESS | P2.1 |
| R23 | 5.2 E1 | Ghi địa chỉ ngoài bảng | `pslverr=1`, thanh ghi hợp lệ giữ nguyên | P2.1 |
| R24 | 5.2 E1 | Truy cập địa chỉ không căn 4 byte | `pslverr=1` ở ACCESS | P2.1 |
| R25 | 5.2 E2 | Ghi RXDATA với đủ byte lane | `pslverr=1`, đọc lại giá trị cũ | D2.01 |
| R26 | 5.2 E2 | Ghi STAT với đủ byte lane | `pslverr=1`, đọc lại giá trị cũ | D2.01 |
| R27 | 5.2 E3 | TX bận, ghi TXDATA chọn byte thấp | `pslverr=1`, TXDATA giữ nguyên | P2.2, D2.01 |
| R28 | 5.2 E3 | TX bận, ghi TXDATA bỏ byte thấp | `pslverr=0`, TXDATA giữ nguyên | D2.01 |
| R29 | 5.2 E3 | TX bận, ghi `CTRL.start_tx=1` | `pslverr=1`, chỉ khung ban đầu được phát | P2.2 |
| R30 | 5.2 E3 | TX bận, bỏ strobe byte 0 khi ghi start | `pslverr=0`, không phát thêm | P2.2 |
| R31 | 5.2 E4 | TX đợi CTS, ghi CFG chọn byte 0 | `pslverr=1` | D2.01 |
| R32 | 5.2 E4 | TX đợi CTS, ghi BAUD chọn byte 1 | `pslverr=1` | D2.01 |
| R33 | 5.2 E4 | RX bận, ghi CFG chọn byte 0 | `pslverr=1`, CFG giữ nguyên | D2.01 |
| R34 | 5.2 E4 | RX bận, ghi BAUD chọn byte 0 | `pslverr=1`, BAUD giữ nguyên | D2.01 |
| R35 | 5.2 E4 | RX bận, chỉ chọn byte dự phòng của CFG/BAUD | `pslverr=0`, CFG và BAUD giữ nguyên | D2.01 |
| R36 | 5.2 E5 | Ghi BAUD với phần nguyên sau ghép bằng `0` | `pslverr=1`, BAUD giữ giá trị trước ghi | P2.3 |
| R37 | 4.3, 6.1 | Phát `0x55` tại 7 baud bắt buộc | Độ rộng bit trung bình đúng dung sai của khung kiểm | D3.01 |
| R38 | 6.1 | Phát đủ 24 dạng khung | Start thấp, dữ liệu đúng thứ tự LSB trước và được cắt theo `data_bits` | D3.01 |
| R39 | 6.1 | Phát khung parity chẵn và lẻ | Bit parity trên `tx` đúng | P3.1, D3.01 |
| R40 | 6.1, 6.3 | Phát với 1 và 2 stop bit | Stop cao, `tx_done` lên đúng sau stop cuối | P3.2, D3.01 |
| R41 | 6.3 | `cts_n=1` trước `start_tx`, rồi hạ CTS | TX chờ, sau đó phát đúng byte | P3.3 |
| R42 | 6.3 | Nâng `cts_n` khi đang phát | Khung hiện tại vẫn phát đủ | P3.3 |
| R43 | 6.5 | Reset mềm giữa khung TX | TX về mức nghỉ và phát tiếp được sau cấu hình lại | P3.4 |
| R44 | 6.2 | Phát đủ 24 dạng khung ở 7 baud, lệch −2%, 0%, +2% | Giá trị RXDATA đúng và các cờ lỗi bằng `0` | D4.02 |
| R45 | 6.2 | Dữ liệu có bit cao trong dạng 5–7 data bit | RXDATA chỉ chứa các bit nhận được | P4.1, D4.02 |
| R46 | 6.2 | Tạo xung thấp 0,30 và 0,39 bit lúc RX rảnh | RX không báo hoàn tất khung | P4.2 |
| R47 | 6.2 | Đảo bit parity chẵn và lẻ | `parity_err=1` và dữ liệu vẫn được lưu | P4.3 |
| R48 | 6.2 | Kéo stop 1 hoặc stop 2 xuống thấp | `frame_err=1` | P4.4 |
| R49 | 6.2 | Poll liên tục STAT cuối khung 8N1/8E2 | `rx_done` lên trong cửa sổ, lần trước đó `rx_busy=1`, lần thấy done `rx_busy=0` | D4.01 |
| R50 | 4.5, 6.2 | Đọc RXDATA khi có các cờ nhận | `rx_done`, `parity_err`, `frame_err`, `overrun` được xóa | P4.5 |
| R51 | 6.2 | Gửi khung tiếp khi chưa đọc byte cũ | `overrun=1`, RXDATA giữ byte đầu | P5.1, D5.01 |
| R52 | 6.2 | Byte đầu sai parity, byte kế đúng và gây overrun | Giữ cả dữ liệu và cờ parity của byte đầu | D5.01 |
| R53 | 6.2 | Sau khi đọc RXDATA đã bị overrun, gửi byte mới | Byte mới nhận bình thường | P5.1, D5.01 |
| R54 | 6.4 | Bật rồi tắt `rx_dis` khi RX rảnh | `rts_n` lên rồi hạ theo `rx_dis` | P5.2 |
| R54b | 6.2, 6.4 | Bật `rx_dis` khi RX vừa thấy cạnh start, trước mốc kiểm giữa bit start | Khung bị bỏ: không `rx_done`, không cờ lỗi, `rts_n=1`; bật lại RX thì nhận đúng | D4.03 |
| R55 | 6.4 | Nhận một byte, rồi đọc RXDATA | `rts_n` lên khi byte chưa đọc, hạ sau khi đọc | P5.2, D5.01 |
| R56 | 7 | Bật ngắt TX, phát một khung | `irq` phản ánh `tx_done` theo IER | P6.1 |
| R57 | 7 | Có lỗi parity trong khi IER bằng `0`, sau đó bật IER lỗi | IRQ lên khi bật IER, hạ sau đọc RXDATA | D5.01 |
| R58 | 6.5 | Ghi `CTRL.soft_rst` khi đã sửa TXDATA, CFG, BAUD và IER | Thanh ghi về mặc định, `irq=0`, TX và RTS đúng mức trong hoặc sau reset | P6.2 |
| R59 | 6.5 | Ghi `soft_rst` cùng `start_tx` khi TX đợi CTS | Reset ưu tiên, khung cũ không phát, lệnh phát mới hoạt động | D6.01 |
| R59b | 6.5 | Ghi `soft_rst` khi TX đang phát (bit start, bit parity) và khi RX đang thu (bit dữ liệu, bit parity) | `tx=1`, thanh ghi về mặc định, khung cũ không phát tiếp, không `rx_done` hay cờ lỗi; cấu hình lại thì phát, nhận đúng | D6.02 |
| R60 | 1, 6 | Truyền song công 1000 byte mỗi chiều ở 8O2/115200 | Đủ byte mỗi chiều, đúng dữ liệu và cờ, không phát thừa | P7.1, D7.01 |

## Test của đội

| Mã | Nhóm | Cấu hình và điểm kiểm chính |
|---|---|---|
| D1.01 | G1 | RFU, mặt nạ thanh ghi, ghi riêng byte BAUD. |
| D2.01 | G2 | E2, E3, E4 với strobe khác nhau, TX đợi CTS và RX đang thu 8N1/115200. |
| D3.01 | G3 | TX 24 × 7 tổ hợp, mẫu `0x55`, kiểm cả thời gian bit. |
| D4.01 | G4 | RX 8N1/9600 và 8E2/115200, kiểm chuyển `rx_busy`/`rx_done` và cửa sổ thời gian. |
| D4.02 | G4 | RX 24 × 7 × 3 tổ hợp, một byte ngẫu nhiên mỗi tổ hợp theo seed. |
| D4.03 | G4 | 8N1/115200, tắt RX giữa bit start (nhánh START_CHECK → IDLE của `rx_controller`), rồi nhận lại. Thêm ngày 13/12/2026 sau khi đọc báo cáo độ phủ. |
| D5.01 | G5 | 8E1/115200, lỗi parity cũ, overrun, phản hồi RTS và IRQ. |
| D6.01 | G6 | 8N1/115200, reset ưu tiên khi TX đợi CTS, kiểm tra phục hồi. |
| D6.02 | G6 | 8E1/115200, `soft_rst` giữa khung: TX ở bit start và bit parity, RX ở bit dữ liệu và bit parity (4 chuyển trạng thái FSM về IDLE). Thêm ngày 13/12/2026 sau khi đọc báo cáo độ phủ. |
| D7.01 | G7 | 8O2/115200, 1000 byte mỗi chiều, CTS thay đổi và tuân RTS. |

[Bảng 20 test công khai](../taiLieu/HD-testplan-testbench.html#b2) mô tả các mã P. Chín assertion cấp cổng trong [checker.sv](public-tests/tb/checker.sv) chạy với cả hai nhóm, gồm kiểm `pready`, `pslverr`, dữ liệu APB, mức chân reset, RTS và trình tự giao dịch APB. RTL của wrapper được kiểm riêng qua chân SPI/UART.

## Chạy và lưu bằng chứng

Chạy từ `sim/public-tests` trong môi trường Bash có Questa trong `PATH`.

```bash
make regress SUITE=doi SEED=1 COV=1
make cov SUITE=doi
```

Đo D1 trên phân cấp `apb_uart`. Lấy các bin statement, branch và FSM state của RTL, bỏ bin của testbench và chỉ lấy FSM được công cụ nhận diện. Ghi lại phiên bản Questa, seed và các dòng chưa phủ. Với D2, chạy thử trên các bản sao RTL chỉ thay một hành vi và lưu test phát hiện lỗi cùng log. Điểm D2 chính thức cần các mutant của ban tổ chức.

## Kết quả lần chạy ngày 13/12/2026

Chạy bằng `bash scripts/run_all.sh g3` trên RTL cuối (SHA-256 trong `build/run_all/rtl_sha256.txt`), Questa Altera Starter 2025.2 với `-nocvg`, seed 1, 7 và 2026. Bộ doi có thêm D4.03 và D6.02, viết để phủ các bin có thể tới mà lượt 27/11 còn thiếu. [Kết quả và log](../build/run_all/g3/) · [Tổng hợp](../build/run_all/SUMMARY.md)

| Bộ | Kết quả |
|---|---|
| 20 test P × 3 seed | 60/60 PASS |
| Bộ doi (20 P + 10 D) × 3 seed | 90/90 PASS |
| 108 test H mã hoá × 3 seed | 324/324 PASS |
| 7 testbench khối của nhóm (`sim/tb/`) | 7/7 PASS |

| Chỉ số của lõi `apb_uart` (bộ doi) | Bin đã phủ | Độ phủ |
|---|---:|---:|
| Statement | 205/207 | 99,03% |
| Branch | 152/154 | 98,70% |
| FSM state | 11/11 | 100% |
| FSM transition | 20/20 | 100% |

Hai statement và hai branch còn lại là nhánh `default` của [TX controller](../rtl/tx_controller.v#L133) và [RX controller](../rtl/rx_controller.v#L76): thanh ghi trạng thái chỉ nhận mã hợp lệ nên không thể tới. D4.03 phủ nhánh `rx_dis` khi RX đang xác nhận start; D6.02 phủ 4 chuyển trạng thái về IDLE do `soft_rst` (TX ở START, PARITY; RX ở DATA, PARITY). Lượt này cũng sửa [tb_uart_rx](tb/tb_uart_rx.v) cho khớp mốc xác nhận start ở tick thứ 7 sau khi sửa H4.28.

## Kết quả lần chạy ngày 27/11/2026

Questa Altera Starter FPGA Edition 2025.2, seed 1. Cả 28 ca PASS sau khi chạy lại `D2.01` và `D4.02` với testbench đã hiệu chỉnh. [Kết quả và log suite doi](../build/sim/doi/)

| Chỉ số của lõi `apb_uart` | Bin đã phủ | Độ phủ |
|---|---:|---:|
| Statement | 204/207 | 98,55% |
| Branch | 151/154 | 98,05% |
| FSM state | 11/11 | 100% |
| Trung bình | | 98,87% |

Các dòng chưa phủ trong `coverage_details_final.txt` gồm nhánh `default` của [TX controller](../rtl/tx_controller.v#L133) và [RX controller](../rtl/rx_controller.v#L76) khi trạng thái nằm ngoài các mã hợp lệ, cùng trường hợp bật `rx_dis` trong lúc RX đang xác nhận start ở [RX controller](../rtl/rx_controller.v#L55).

| Mutant thử tại chỗ | Mục | Thay đổi trên bản sao | Ca phát hiện |
|---|---|---|---|
| M01 | 4.3 | Bỏ bit nhớ của bộ chia BAUD phần lẻ | P3.1 |
| M02 | 4.5 | Đổi giá trị reset cứng của TXDATA | P1.2 |
| M03 | 5.1 | Cho CFG ghi khi byte strobe thấp bằng 0 | D1.01 |
| M04 | 5.2 | Báo E3 khi TX bận dù chỉ chọn byte cao của TXDATA | D2.01 |
| M05 | 6.1 | Đảo quy ước parity của TX | P3.1 |
| M06 | 6.2 | Bỏ kiểm tra stop bit thứ hai của RX | P4.4 |
| M07 | 6.4 | Bỏ ảnh hưởng của `rx_done` lên RTS | P5.2 |
| M08 | 7 | Cho TX bật IRQ mà bỏ qua mặt nạ IER | P6.1 |

Mỗi bản sao gây FAIL ở ca chỉ định trong bảng. `mutations/summary.csv` lưu số lỗi và dòng lỗi đầu tiên của từng ca.
