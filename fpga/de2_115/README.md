# Chạy APB4-UART trên kit DE2-115 (Cyclone IV E)

Thư mục này nạp **đúng RTL đã ra GDS #3** (`tt_um_hust_apb_uart`: cầu SPI và lõi `apb_uart`, không sửa dòng nào trong `rtl/`) lên kit Terasic DE2-115 (EP4CE115F29C7). Trên Tiny Tapeout, RP2040 đóng vai SPI master. Trên kit có hai cách điều khiển, dùng cách nào cũng được, không cần biên dịch lại:

- **Không cần thêm board nào:** SPI master viết bằng RTL trong FPGA nhận thao tác từ phím và công tắc rồi phát khung SPI 56 bit vào chip.
- **Dùng ESP32-S3 thay RP2040:** ESP32-S3 làm SPI master nối vào header GPIO, giống hệt cách chip được điều khiển trên board Tiny Tapeout. Firmware [`esp32s3_host`](esp32s3_host/esp32s3_host.ino) đồng thời làm cầu USB-UART, nên **không cần USB-TTL**.

UART của chip nối ra PC qua ESP32-S3, USB-TTL (cùng các chân header GPIO) hoặc cổng RS-232.

```mermaid
flowchart LR
  K["KEY / SW"] --> C["demo_ctrl<br/>+ spi_master56"]
  C -- "cs_n, sclk, mosi<br/>(2,5 MHz)" --> T["tt_um_hust_apb_uart<br/>(RTL GDS #3)"]
  T -- miso --> C
  C --> H["HEX, LEDG"]
  T -- "tx, rts_n" --> E["ESP32-S3<br/>(hoặc USB-TTL)"]
  E -- "rx" --> T
  E -. "SPI ngoài<br/>(1 MHz)" .-> T
  E <-- USB --> P(("PC"))
  PLL["PLL 50 → 25 MHz"] -.-> C & T
```

PLL hạ CLOCK_50 xuống **25 MHz**, bằng clock của ASIC, nên bảng BAUD trong [hướng dẫn đọc code](../../docs/HUONG_DAN_DOC_CODE.md#4-bộ-tạo-baud-baud_genv) dùng được nguyên văn.

| File | Nội dung |
| --- | --- |
| [`rtl/de2_115_top.v`](rtl/de2_115_top.v) | Top của kit: PLL, reset, chọn chế độ, nối chip, LED, HEX |
| [`rtl/demo_ctrl.v`](rtl/demo_ctrl.v) | Phím → giao dịch đọc/ghi thanh ghi, chế độ echo, chống dội phím |
| [`rtl/spi_master56.v`](rtl/spi_master56.v) | SPI master mode 0, khung 56 bit đúng định dạng của `spi2apb` |
| [`rtl/de2_pll.v`](rtl/de2_pll.v), [`rtl/hex7seg.v`](rtl/hex7seg.v) | PLL `altpll` 50 → 25 MHz, giải mã LED 7 đoạn |
| [`de2_115.qsf`](de2_115.qsf), [`de2_115.sdc`](de2_115.sdc) | Project Quartus, gán chân theo bảng chân chính thức của Terasic, ràng buộc thời gian |
| [`tb/tb_de2_115_top.sv`](tb/tb_de2_115_top.sv) | Mô phỏng cả top như trên kit: bấm phím, gạt công tắc, PC gửi/nhận UART |
| [`esp32s3_host/esp32s3_host.ino`](esp32s3_host/esp32s3_host.ino) | Firmware Arduino cho ESP32-S3: cầu USB-UART và lệnh đọc/ghi thanh ghi qua SPI |
| [`run.sh`](run.sh) | `sim`, `build`, `prog` (JTAG), `flash` (EPCS64) |

## 1. Chuẩn bị phần cứng

- Cắm nguồn 12 V, cáp USB vào cổng **USB Blaster** của kit, công tắc **SW19 để RUN**.
- Jumper **JP6 = 3,3 V** (chọn điện áp cho header GPIO JP5). ESP32-S3 chỉ chịu 3,3 V.
- Header JP5 có 2 hàng × 20 chân: chân lẻ một hàng, chân chẵn hàng kia, chân 1 có đánh dấu trên mạch. **Chân 11 là 5 V và chân 29 là 3,3 V: không cắm dây ESP32 vào hai chân này.** GND ở chân 12 và 30.

### Cách A: ESP32-S3 N16R8 và dây cái-cái (không cần USB-TTL)

ESP32-S3 cắm USB vào PC để lấy nguồn và làm cổng nối tiếp. Dây cái-cái nối thẳng từ chân header của ESP32-S3 sang chân header JP5:

| ESP32-S3 | JP5 | Tín hiệu FPGA | Dùng cho |
| --- | --- | --- | --- |
| GND | 12 | GND | bắt buộc |
| GPIO17 | 1 | GPIO[0], `rx` của chip | cầu UART (bắt buộc) |
| GPIO18 | 2 | GPIO[1], `tx` của chip | cầu UART (bắt buộc) |
| GPIO10 | 13 | GPIO[10], `EXT_SPI_CS_N` | SPI, thay RP2040 |
| GPIO12 | 14 | GPIO[11], `EXT_SPI_SCLK` | SPI |
| GPIO11 | 15 | GPIO[12], `EXT_SPI_MOSI` | SPI |
| GPIO13 | 16 | GPIO[13], `EXT_SPI_MISO` | SPI |

Chỉ nối 3 dây đầu là đủ để xem UART trên PC và làm mọi demo bằng phím ở mục 5. Nối thêm 4 dây SPI thì ESP32-S3 điều khiển chip bằng lệnh gõ trên PC (mục 5.2). Dây cái-cái càng ngắn càng tốt, firmware chạy SPI 1 MHz để dư biên.

### Cách B: USB-TTL 3,3 V hoặc cáp RS-232

| Chân JP5 | Tín hiệu FPGA | Nối với USB-TTL |
| --- | --- | --- |
| 1 | GPIO[0], `rx` | TXD |
| 2 | GPIO[1], `tx` | RXD |
| 3 | GPIO[2], `cts_n` (chỉ dùng ở chế độ 01) | RTS (không bắt buộc) |
| 4 | GPIO[3], `rts_n` | CTS (không bắt buộc) |
| 12 | GND | GND |

Hoặc cắm cáp RS-232 vào cổng DB9 của kit (qua MAX3232 sẵn trên kit), PC dùng cáp USB-RS232.

Chân 5..10 (GPIO[4..9]) là **đầu ra** `cs_n`, `sclk`, `mosi`, `miso`, `irq`, `tx` để gắn logic analyzer. Không nối ESP32 hay thứ gì khác có lái tín hiệu vào các chân này.

## 2. Biên dịch và nạp

Dòng lệnh (đường dẫn Quartus lấy từ `scripts/env.sh`):

```bash
bash fpga/de2_115/run.sh build
```

```bash
bash fpga/de2_115/run.sh prog
```

Hoặc dùng giao diện: mở `fpga/de2_115/de2_115.qpf` trong Quartus, **Processing → Start Compilation**, rồi **Tools → Programmer**, Hardware Setup chọn *USB-Blaster*, Mode *JTAG*, thêm `output_files/de2_115.sof`, bấm **Start**.

Nạp kiểu JTAG chỉ ghi vào SRAM của FPGA nên mất khi tắt nguồn kit. Muốn kit tự chạy thiết kế mỗi lần bật nguồn: gạt SW19 sang PROG, chạy `bash fpga/de2_115/run.sh flash` (nạp `output_files/de2_115.pof` vào EPCS64 ở chế độ Active Serial, hoặc trong Programmer chọn Mode *Active Serial Programming*), xong gạt SW19 về RUN rồi tắt/bật nguồn.

Kiểm tra nhanh sau khi nạp: **LEDG8 nhấp nháy** (PLL đã khoá, hết reset), **LEDG0 sáng** (`tx_done` = 1, TX rảnh), HEX7..6 hiện `00`.

## 3. Nạp firmware ESP32-S3 và mở terminal

Bỏ qua phần ESP32-S3 nếu dùng USB-TTL.

1. Arduino IDE 2: **Boards Manager** → cài *esp32* của Espressif Systems.
2. Mở `fpga/de2_115/esp32s3_host/esp32s3_host.ino`. **Tools → Board → ESP32S3 Dev Module**.
3. Board N16R8 thường có hai cổng USB-C. Cắm vào cổng ghi **COM** (hoặc UART) và để **Tools → USB CDC On Boot: Disabled**. Nếu chỉ dùng được cổng ghi **USB** thì chọn *Enabled*.
4. Chọn đúng Port rồi **Upload**. Nếu không nạp được: giữ nút BOOT, nhấn rồi nhả RST, nhả BOOT, Upload lại.

Terminal trên PC: **115200 baud, 8N1, không flow control**. Quyền mở cổng nối tiếp trên Linux (chạy một lần, rồi đăng xuất và đăng nhập lại):

```bash
sudo usermod -aG dialout $USER
```

```bash
minicom -D /dev/ttyACM0 -b 115200
```

Cổng có thể là `/dev/ttyACM0` hoặc `/dev/ttyUSB0` tuỳ chip USB trên board; `ls /dev/tty{ACM,USB}*` trước và sau khi cắm để biết. Trong minicom: `Ctrl-A O` → *Serial port setup* để tắt *Hardware Flow Control*; `Ctrl-A X` để thoát. Dùng Serial Monitor của Arduino IDE cũng được (115200, *New Line*). Trên Windows dùng PuTTY hoặc Tera Term.

Với ESP32-S3, terminal luôn để 115200; khi đổi baud của chip thì đổi phía ESP32 bằng lệnh `!b` (mục 5.2), không phải đổi terminal.

## 4. Phím, công tắc, đèn

| Điều khiển | Chức năng |
| --- | --- |
| KEY0 | Reset (giữ = reset) |
| KEY3 | Chọn thanh ghi kế tiếp. HEX7..6 hiện địa chỉ: `00` TXDATA, `04` RXDATA, `08` CFG, `0C` CTRL, `10` STAT, `14` BAUD, `18` IER, `1C` địa chỉ không tồn tại (để thử E1) |
| KEY2 | Đọc thanh ghi đang chọn → HEX3..0. Đọc RXDATA thì byte nhận hiện thêm ở HEX5..4 |
| KEY1 | Ghi `SW[15:0]` vào thanh ghi đang chọn. Riêng **TXDATA**: ghi xong tự ghi tiếp CTRL = 1, một lần nhấn là phát một byte |
| SW[15:0] | Dữ liệu ghi (LEDR phía trên hiện lại giá trị) |
| SW[17:16] | Chế độ: `00` thường · `01` CTS lấy từ GPIO[2] · `10` echo (nhận byte nào phát lại byte đó) · `11` loopback trong FPGA (`rx` ← `tx`) |

| LED xanh | Ý nghĩa | LED xanh | Ý nghĩa |
| --- | --- | --- | --- |
| LEDG0 | `tx_done` (TX rảnh) | LEDG5 | `pslverr` (hoặc `cmd_err`) của thao tác cuối |
| LEDG1 | `rx_done` (có byte chưa đọc) | LEDG6 | đang phát (TX) |
| LEDG2 | `parity_err` | LEDG7 | đang nhận (RX) |
| LEDG3 | `irq` | LEDG8 | nhịp tim: nhấp nháy là clock và reset ổn |
| LEDG4 | `rts_n` | | |

Ở chế độ khác `01`, `cts_n` của chip được giữ ở 0 (luôn cho phép phát). `rts_n` luôn ra GPIO[3] và chân CTS của cổng RS-232.

## 5. Kịch bản demo

### 5.1. Bằng phím và công tắc

Ghi một thanh ghi luôn gồm 3 bước: **KEY3** tới khi HEX7..6 hiện đúng địa chỉ, gạt **SW[15:0]** thành giá trị (LEDR sáng theo), nhấn **KEY1**. Nếu LEDG5 sáng thì lần ghi bị `pslverr`.

**Bước 0, bắt buộc sau mỗi lần reset:** CFG reset về `0x00`, tức khung **5N1** (5 bit dữ liệu). Ghi **CFG (`08`) = `0003`** để thành 8N1 như terminal. Nếu bỏ bước này, PC chỉ nhận được ký tự sai.

| Demo | Thao tác | Kết quả |
| --- | --- | --- |
| Phát một ký tự | TXDATA (`00`) = `0041`, KEY1 | Terminal hiện `A`, LEDG6 chớp |
| Nhận một ký tự | Gõ `z` trên terminal | LEDG1 (`rx_done`) và LEDG4 (`rts_n`) sáng. Chọn `04`, KEY2 → HEX5..4 = `7A`, LEDG1 và LEDG4 tắt |
| Echo | SW17 = 1, SW16 = 0, gõ trên terminal | Ký tự gõ được phát lại, HEX5..4 hiện byte cuối |
| Loopback, không cần PC | SW17..16 = `11`, TXDATA = `003C`, KEY1 | LEDG1 sáng, đọc `04` → `3C` |
| Đổi baud | BAUD (`14`) = `C0A2`, KEY1, rồi đổi terminal sang 9600 (dùng ESP32-S3 thì gõ `!b 9600`) | Phát/nhận ở 9600. Bảng giá trị bên dưới |
| Parity | CFG = `001B` (8E1), terminal để 8O1, gõ một ký tự | LEDG2 (`parity_err`) sáng; đọc STAT (`10`) thấy bit 2 |
| CTS | SW17..16 = `01`, GPIO[2] để hở (có điện trở kéo lên → `cts_n` = 1), gửi một byte | Không có gì ra terminal, LEDG0 tắt (TX chờ CTS). Nối chân 3 xuống GND (chân 12) → byte được phát |
| Lỗi E1 | Chọn `1C`, KEY2 | LEDG5 sáng |
| Lỗi E2 | Chọn STAT (`10`), KEY1 | LEDG5 sáng |
| Lỗi E3 | Đang ở demo CTS (TX chờ), ghi TXDATA lần nữa | LEDG5 sáng |
| Lỗi E5 | BAUD = `0000` | LEDG5 sáng, BAUD giữ giá trị cũ |
| Ngắt | IER (`18`) = `0002`, gõ một ký tự | LEDG3 (`irq`) sáng tới khi đọc RXDATA |
| Overrun | Chế độ thường, gõ 2 ký tự mà không đọc RXDATA, rồi đọc STAT | Bit 7 (`overrun`) = 1 |
| Reset mềm | CTRL (`0C`) = `0100` | Mọi thanh ghi về giá trị reset (lại phải ghi CFG = `0003`) |

Bảng BAUD ở 25 MHz (ghi vào `14`):

| Baud | 2 400 | 4 800 | 9 600 | 19 200 | 38 400 | 57 600 | 115 200 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| SW[15:0] | `128B` | `8145` | `C0A2` | `6051` | `B028` | `201B` | `900D` (mặc định) |

Ở chế độ thường, chip không tự phát lại ký tự nhận được nên gõ trên terminal sẽ không thấy chữ hiện ra; xem bằng LEDG1 và đọc RXDATA, hoặc bật chế độ echo.

**Giới hạn của chế độ echo:** chip chỉ có một byte đệm mỗi chiều, mỗi lần phát lại tốn thêm 3 khung SPI (khoảng 70 µs). Gõ tay không sao, nhưng dán một chuỗi dài ở 115 200 baud sẽ làm đầy bộ đệm nhận và bật cờ `overrun`. Đây là đúng hành vi của thiết kế.

### 5.2. Bằng ESP32-S3 qua SPI (thay RP2040)

Cần đủ 7 dây ở mục 1. Để SW17..16 = `00` và không bấm KEY1/KEY2 trong lúc ESP32 gửi lệnh: hai SPI master cùng chạy một lúc sẽ làm hỏng khung. Dòng gõ trên terminal bắt đầu bằng `!` là lệnh cho ESP32; mọi ký tự khác được gửi thẳng vào `rx` của chip.

| Lệnh | Việc ESP32 làm qua SPI |
| --- | --- |
| `!h` | In danh sách lệnh |
| `!init` | Ghi CFG = `03` (8N1). Cần sau mỗi lần reset |
| `!r <reg>` | Đọc thanh ghi theo tên (`TXDATA`, `RXDATA`, `CFG`, `CTRL`, `STAT`, `BAUD`, `IER`) hoặc địa chỉ hex (`1C` là địa chỉ sai) |
| `!w <reg> <hex>` | Ghi thanh ghi, in `ok`, `pslverr` hoặc `cmd_err` lấy từ byte B6 của khung |
| `!s` | Đọc CFG, STAT, BAUD, IER |
| `!t <chuỗi>` | Phát từng byte như firmware RP2040: chờ `STAT.tx_done`, ghi TXDATA, ghi CTRL = 1 |
| `!b <baud>` | Đổi baud phía ESP32 và in giá trị BAUD tương ứng ở 25 MHz |

Một lượt demo:

```text
!init                  CFG (0x08) <- 0x00000003  ok
!t Hello DE2-115       chip phát, chuỗi quay về terminal qua cầu UART
z                      gõ một ký tự: LEDG1 (rx_done) sáng
!r RXDATA              RXDATA (0x04) = 0x0000007A  'z'  ok, LEDG1 tắt
!r 1C                  pslverr (E1)
!w BAUD C0A2           đổi chip sang 9600
!b 9600                đổi ESP32 sang 9600, rồi !t để thử
```

## 6. Mô phỏng trước khi nạp

```bash
bash fpga/de2_115/run.sh sim
```

Testbench mô phỏng nguyên top (cả mô hình `altpll`) và đóng vai người dùng, PC và ESP32-S3: ghi CFG = 8N1, đọc STAT/BAUD, phát 0x55, nhận 0xA7, lỗi E1/E2/E3, echo "Hi", loopback, CTS, đổi sang 9600 baud, SPI master ngoài 1 MHz (đọc BAUD, lỗi E1, phát 'E'), reset mềm. Kết quả hiện tại: **PASS 30/30 phép kiểm** (Questa Starter 2025.2, khoảng 50 giây).

Firmware ESP32-S3 mới được biên dịch với `-Wall -Wextra` trên một bản giả lập API Arduino/SPI và chạy thử phân tích lệnh: khung `!init` đúng `82 00 00 00 00 03 00` như ví dụ trong tài liệu, `!b 9600` cho `C0A2`. Chưa biên dịch bằng core ESP32 thật và chưa chạy trên board.

## 7. Kết quả biên dịch

Quartus Prime Lite 25.1, EP4CE115F29C7: **875 LE (< 1 %)**, 542 thanh ghi, 1 PLL, 123 chân. Clock 25 MHz đạt timing ở cả 3 corner (Slow 85 °C, Slow 0 °C, Fast 0 °C), không còn đường nào chưa ràng buộc: setup slack xấu nhất **+30,68 ns**, hold slack xấu nhất **+0,181 ns**, F<sub>max</sub> 103,8 MHz ở Slow 1200 mV 85 °C. Ngoài `.sof`, Quartus sinh thêm `de2_115.pof` cho flash EPCS64.

Cảnh báo còn lại đều đã xét: vài đoạn của HEX7/HEX6 cố định (địa chỉ chỉ nằm trong `00`..`1C`), LED dùng dòng ra mặc định, lưu ý chuẩn 3,3 V cho 4 chân vào (AN 447).

## 8. Gỡ lỗi

| Hiện tượng | Kiểm tra |
| --- | --- |
| LEDG8 không nhấp nháy | Chưa nạp được hoặc đang giữ KEY0. Chạy `jtagconfig`, phải thấy *USB-Blaster* và thiết bị `020F70DD` |
| Terminal ra ký tự rác | Chưa ghi CFG = `0003` sau reset, hoặc baud của terminal khác thanh ghi BAUD |
| Terminal không nhận gì | Đảo TXD/RXD, thiếu GND chung, JP6 không ở 3,3 V, SW17..16 đang là `01` hoặc `11` |
| ESP32: lệnh `!` báo lỗi hoặc đọc toàn `0` | Thiếu một trong 4 dây SPI hoặc cắm lệch hàng; `!r STAT` sau reset phải ra `0x00000001` |
| ESP32: `!t` chạy nhưng terminal không hiện chữ | Dây GPIO18 ← chân 2, chưa `!init`, hoặc baud ESP32 (`!b`) khác thanh ghi BAUD |
| Ghi luôn bật LEDG5 | Xem bảng lỗi E1–E5. Ví dụ đổi CFG/BAUD khi TX đang chờ CTS là E4 |
| Mất thiết kế sau khi tắt nguồn | Bình thường với nạp JTAG; nạp lại hoặc dùng `.pof` (mục 2) |
