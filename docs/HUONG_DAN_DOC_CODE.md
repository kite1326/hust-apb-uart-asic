# Hướng dẫn đọc code APB4-UART

Tài liệu này đi qua 12 file trong `rtl/` theo thứ tự nên đọc, kèm sơ đồ, bản đồ thanh ghi, bảng BAUD và cách các khối nói chuyện với nhau. Mọi số liệu lấy trực tiếp từ RTL hiện tại.

Hình vẽ sẵn để xem cùng: [giao diện](../Diagram/APB-UART-01-giao-dien.svg), [kiến trúc](../Diagram/APB-UART-02-kien-truc.svg), [kết nối RTL](../Diagram/APB-UART-03-ket-noi-RTL.svg). Đặc tả gốc của đề: `taiLieu/HD-APB-UART-tuong-tac.html` (chỉ có trên máy).

## 1. Bức tranh tổng thể

```mermaid
flowchart LR
  subgraph TT["tt_um_hust_apb_uart (Tiny Tapeout wrapper, 1 tile)"]
    direction LR
    SPI["spi2apb<br/>SPI mode 0 → APB master<br/>khung 56 bit"]
    subgraph CORE["apb_uart (lõi)"]
      direction LR
      SLV["apb_slave<br/>giải mã địa chỉ<br/>lỗi E1–E5"]
      REG["apb_regs<br/>7 thanh ghi<br/>RTS, IRQ"]
      BG["baud_gen<br/>tick = 16 × baud<br/>chia phân số"]
      subgraph TX["uart_tx"]
        TXC["tx_controller<br/>FSM 6 trạng thái"]
        TXD["tx_datapath<br/>đếm tick, dịch bit"]
      end
      subgraph RX["uart_rx"]
        RXC["rx_controller<br/>FSM 5 trạng thái"]
        RXD["rx_datapath<br/>đồng bộ, lấy mẫu"]
      end
    end
  end
  RP["RP2040<br/>(SPI master)"] -- "cs_n, sclk, mosi" --> SPI
  SPI -- miso --> RP
  SPI == "APB4: psel, penable, pwrite,<br/>paddr, pwdata, pstrb" ==> SLV
  SLV == "prdata, pready, pslverr" ==> SPI
  SLV -- "reg_sel, wr_en, rd_en" --> REG
  REG -- "div_int, div_frac, reload" --> BG
  BG -- tick --> TX
  BG -- tick --> RX
  REG -- "tx_data, cfg, start_tx" --> TX
  RX -- "rx_data, rx_valid, lỗi" --> REG
  TX -- tx --> PIN1(("tx"))
  PIN2(("rx")) --> RX
  PIN3(("cts_n")) --> TX
  REG --> PIN4(("rts_n, irq"))
```

- **Một clock domain**: `clk` của Tiny Tapeout chính là `pclk` (25 MHz, chu kỳ 40 ns). `rst_n` là `presetn`, reset bất đồng bộ mức thấp.
- **Tín hiệu từ ngoài vào** (`rx`, `cts_n`, `spi_cs_n`, `spi_sclk`, `spi_mosi`) đều qua **2 flip-flop đồng bộ** trước khi dùng.
- **Hai lớp giao diện**: lõi `apb_uart` có 16 cổng theo đặc tả (bộ test của thầy nối trực tiếp vào đây). Wrapper thêm cầu SPI vì tile Tiny Tapeout chỉ có 8 chân vào, 8 chân ra.
- **Controller/datapath tách riêng** cho cả TX và RX: controller là FSM, chỉ phát lệnh (`load_data`, `sample_data`…); datapath giữ bộ đếm và dữ liệu, báo trạng thái (`bit_done`, `last_data`…). Đây là cách chia trong slide môn học.

## 2. Thứ tự đọc

| # | File | Dòng | Đọc để hiểu |
|---|---|---:|---|
| 1 | `apb_uart.v` | 146 | Chỉ nối dây: xem danh sách tín hiệu giữa các khối |
| 2 | `apb_slave.v` | 82 | Giải mã địa chỉ, điều kiện ghi/đọc, 5 loại lỗi `pslverr` |
| 3 | `apb_regs.v` | 157 | Nội dung từng thanh ghi, `rx_done`/overrun, `rts_n`, `irq` |
| 4 | `baud_gen.v` | 40 | Bộ chia nguyên + phân số tạo `tick` |
| 5 | `uart_tx.v` → `tx_controller.v` → `tx_datapath.v` | 70 + 138 + 82 | Phát một khung: chờ CTS, start, data, parity, stop |
| 6 | `uart_rx.v` → `rx_controller.v` → `rx_datapath.v` | 84 + 88 + 109 | Nhận một khung: bắt cạnh start, lấy mẫu giữa bit, kiểm lỗi |
| 7 | `spi2apb.v` | 161 | Khung SPI 56 bit thành một giao dịch APB |
| 8 | `tt_um_hust_apb_uart.v` | 83 | Gán chân Tiny Tapeout |

## 3. Bản đồ thanh ghi (địa chỉ byte, `paddr[11:0]`)

| Địa chỉ | Tên | Quyền | Reset | Bit |
|---|---|---|---|---|
| `0x00` | TXDATA | RW | `0x00` | `[7:0]` byte sẽ phát |
| `0x04` | RXDATA | RO | `0x00` | `[7:0]` byte nhận được. **Đọc RXDATA xoá** `rx_done`, `parity_err`, `frame_err`, `overrun` |
| `0x08` | CFG | RW | `0x00` | `[1:0]` số bit dữ liệu (00 = 5 … 11 = 8) · `[2]` 2 stop bit · `[3]` bật parity · `[4]` parity chẵn (0 = lẻ) · `[5]` tắt TX · `[6]` tắt RX (đồng thời giữ `rts_n` = 1) |
| `0x0C` | CTRL | W, đọc ra 0 | `0x00` | `[0]` `start_tx` (byte lane 0) · `[8]` `soft_rst` (byte lane 1, ưu tiên hơn `start_tx`) |
| `0x10` | STAT | RO | `0x01` | `[0]` `tx_done` · `[1]` `rx_done` · `[2]` `parity_err` · `[3]` `rx_busy` · `[4]` CFG.tx_disable · `[5]` CFG.rx_disable · `[6]` `frame_err` · `[7]` `overrun` |
| `0x14` | BAUD | RW | `0x900D` | `[11:0]` `div_int` · `[15:12]` `div_frac` (đơn vị 1/16) |
| `0x18` | IER | RW | `0x0` | `[0]` ngắt khi `tx_done` · `[1]` khi `rx_done` · `[2]` khi có lỗi nhận (parity, frame, overrun) |

Địa chỉ khác (kể cả không chia hết cho 4) đều là lỗi E1. Byte lane 2, 3 (`pwdata[31:16]`) là dự phòng, ghi vào không có tác dụng.

**Lỗi `pslverr`** (`apb_slave.v`, chỉ báo ở pha ACCESS; khi có lỗi thì không ghi gì):

| Mã | Khi nào | Áp dụng |
|---|---|---|
| E1 | Địa chỉ không thuộc bảng | đọc và ghi |
| E2 | Ghi vào RXDATA hoặc STAT (chỉ đọc) | ghi |
| E3 | TX đang bận (`tx_done` = 0) mà ghi TXDATA có lane 0, hoặc ghi `start_tx` (không kèm `soft_rst`) | ghi |
| E4 | TX hoặc RX đang bận mà đổi CFG (lane 0) hoặc BAUD (lane 0/1) | ghi |
| E5 | Ghi BAUD làm `div_int` (sau khi ghép byte cũ và mới) bằng 0 | ghi |

## 4. Bộ tạo baud (`baud_gen.v`)

Mỗi bit UART dài **16 tick**. Khoảng cách giữa hai tick là `div_int` hoặc `div_int + 1` chu kỳ `pclk`: thanh ghi `acc` (4 bit) cộng dồn `div_frac` mỗi tick, khi tràn thì khoảng đó dài thêm 1 chu kỳ. Trung bình một tick dài `div_int + div_frac/16` chu kỳ, nên

> baud = f<sub>pclk</sub> / (16 × (div_int + div_frac / 16))

Bảng BAUD ở 25 MHz (đặc tả yêu cầu 7 tốc độ này):

| Baud | `div_int` | `div_frac` | Giá trị ghi BAUD | Baud thực | Sai số |
|---:|---:|---:|---|---:|---:|
| 2 400 | 651 | 1 | `0x128B` | 2 399,9 | −0,003 % |
| 4 800 | 325 | 8 | `0x8145` | 4 800,3 | +0,006 % |
| 9 600 | 162 | 12 | `0xC0A2` | 9 600,6 | +0,006 % |
| 19 200 | 81 | 6 | `0x6051` | 19 201,2 | +0,006 % |
| 38 400 | 40 | 11 | `0xB028` | 38 402,5 | +0,006 % |
| 57 600 | 27 | 2 | `0x201B` | 57 603,7 | +0,006 % |
| 115 200 | 13 | 9 | `0x900D` (mặc định) | 115 207,4 | +0,006 % |

Nếu chỉ dùng bộ chia nguyên, 115 200 baud phải chọn 13 hoặc 14 → sai số +4,3 % hoặc −3,1 %, vượt dung sai UART. Phần phân số là lý do sai số còn 0,006 %.

Ghi BAUD hợp lệ hoặc `soft_rst` sinh `baud_reload`: xoá `cnt`, `acc`, `tick` để đếm lại ngay theo bộ chia mới.

## 5. Bộ phát (`uart_tx`, `tx_controller`, `tx_datapath`)

```mermaid
stateDiagram-v2
  [*] --> IDLE
  IDLE --> WAIT_CTS: load_data = start_tx ∧ ¬tx_disable
  WAIT_CTS --> START: tick ∧ cts_n đồng bộ = 0 (tx ← 0)
  START --> DATA: bit_done (tx ← bit 0)
  DATA --> DATA: bit_done ∧ ¬last_data (tx ← bit kế)
  DATA --> PARITY: bit_done ∧ last_data ∧ parity_en
  DATA --> STOP: bit_done ∧ last_data ∧ ¬parity_en (tx ← 1)
  PARITY --> STOP: bit_done (tx ← 1)
  STOP --> IDLE: bit_done ∧ last_stop
```

- `tx_done = (state == IDLE)`. Đây cũng là bit STAT[0] và chân `uo_out[3]`.
- `bit_done = tick ∧ tick_cnt == 15`: kết thúc một bit sau 16 tick. `tick_cnt` bị xoá ở IDLE và WAIT_CTS nên mọi bit dài đúng 16 tick tính từ lúc hạ start.
- Datapath chốt `tx_data` và tính `parity_bit = ^(data & mask) ^ ¬even` ngay lúc `load_data`, nên ghi TXDATA mới trong lúc phát (bị chặn bởi E3) không làm hỏng khung đang chạy.
- `tx` là **đầu ra của flip-flop** (`tx <= next_tx`), không có glitch. Controller tính `next_tx` theo trạng thái (logic ra kiểu Mealy theo `bit_done`).
- CTS chỉ được xét ở WAIT_CTS: nâng `cts_n` giữa khung không cắt khung hiện tại (đúng yêu cầu R42).
- Hai stop bit: `first_stop_done` đánh dấu đã xong stop đầu, `last_stop = ¬two_stop ∨ first_stop_done`.

## 6. Bộ nhận (`uart_rx`, `rx_controller`, `rx_datapath`)

```mermaid
stateDiagram-v2
  [*] --> IDLE
  IDLE --> START_CHECK: start_edge ∧ ¬rx_disable
  START_CHECK --> IDLE: rx_disable, hoặc start_sample ∧ rx = 1 (nhiễu)
  START_CHECK --> DATA: start_sample ∧ rx = 0 (clear_frame)
  DATA --> PARITY: sample_data ∧ last_data ∧ parity_en
  DATA --> STOP: sample_data ∧ last_data ∧ ¬parity_en
  PARITY --> STOP: sample_parity
  STOP --> IDLE: sample_stop ∧ last_stop (rx_valid = 1 trong 1 chu kỳ)
```

**Thời điểm lấy mẫu** — phần tinh tế nhất của thiết kế:

1. `rx` qua 2 FF đồng bộ (`rx_sync`).
2. `rx_previous_tick` lưu mức `rx` ở tick trước. `start_edge = tick ∧ rx_previous_tick = 1 ∧ rx = 0`: cạnh xuống được phát hiện ở tick đầu tiên sau khi `rx` xuống, tức trễ 0–1 tick so với cạnh thật.
3. Ở START_CHECK, `start_sample` bật tại `tick_cnt == 6`, nghĩa là 7 tick sau tick phát hiện, tức **7–8 tick sau cạnh thật ≈ giữa bit start**. Nếu lúc đó `rx` đã lên lại 1 thì coi là nhiễu, quay về IDLE (lọc xung ngắn hơn ~0,4 bit, yêu cầu R46).
4. Từ đó `bit_sample` bật mỗi 16 tick (`tick_cnt == 15`) để lấy mẫu giữa mỗi bit data, parity, stop.

Chọn 6 thay cho 7 là để bù trễ phát hiện cạnh theo tick. Nhờ vậy `rx_done` lên trong cửa sổ thời gian mà test H4.28 của thầy đòi hỏi. Bản `rtl-20261118…` dùng cách khác (bắt cạnh ở từng chu kỳ `pclk`, lấy mẫu ở `tick_cnt == 7`); cả hai đều PASS 108 test H.

**Lỗi và cờ** (`apb_regs.v`):

- `parity_err`: so XOR của dữ liệu và bit parity với cấu hình chẵn/lẻ.
- `frame_err`: giữ 1 nếu bất kỳ stop bit nào lấy mẫu được mức 0.
- `rx_valid` → `rx_done = 1`, chốt `rxdata_reg`. Nếu `rx_done` đang là 1 (byte cũ chưa đọc) thì **không ghi đè**: giữ byte cũ, bật `overrun`. Đọc RXDATA cùng chu kỳ với `rx_valid` được tính là đã giải phóng chỗ.
- `rx_busy = frame_busy ∨ rx_valid`: giữ thêm đúng 1 chu kỳ để STAT không bao giờ cho thấy `rx_busy = 0` và `rx_done = 0` cùng lúc ở cuối khung (yêu cầu R49).
- `rts_n = rts_reset_hold ∨ rx_disable ∨ rx_done`: báo bên kia ngừng gửi khi bộ đệm 1 byte đang đầy.
- `irq` là thanh ghi (trễ 1 chu kỳ), OR của 3 nguồn theo IER.

## 7. Cầu SPI → APB (`spi2apb.v`)

Một lần `spi_cs_n` xuống thấp là một khung 56 bit (7 byte, MSB trước, SPI mode 0: MOSI lấy mẫu ở cạnh lên SCLK, MISO đổi ở cạnh xuống).

| Byte | MOSI (RP2040 → chip) | MISO (chip → RP2040) |
|---|---|---|
| B0 | Lệnh: `[7]` 1 = ghi, 0 = đọc · `[6:4]` phải bằng `000` · `[3:0]` chỉ số thanh ghi (= `paddr[5:2]`) | 0 |
| B1 | Byte đệm (cho APB đọc kịp chạy) | 0 |
| B2–B5 | Dữ liệu ghi `pwdata[31:0]` | Dữ liệu đọc `prdata[31:0]` |
| B6 | 0 | `[1]` `cmd_err` (B0 sai định dạng) · `[0]` `pslverr` của giao dịch APB |

- **Đọc**: giao dịch APB bắt đầu ngay khi nhận đủ B0 (cạnh lên thứ 8), xong trước khi tới B2.
- **Ghi**: giao dịch APB bắt đầu khi nhận đủ B5 (cạnh lên thứ 48), `pstrb = 1111`.
- FSM APB 3 trạng thái: IDLE → SETUP (`psel`) → ACCESS (`psel`, `penable`) → IDLE. Đã bắt đầu thì chạy hết dù CS lên giữa chừng.
- SCLK được lấy mẫu bằng `pclk` qua 2 FF, nên SCLK phải chậm: tối đa 2,5 MHz (`clk/10`).

Ví dụ (RP2040): ghi CFG = `0x03` (8N1) là gửi `82 00 00 00 00 03 00`; đọc RXDATA là gửi `01 00 00 00 00 00 00` rồi lấy byte nhận ở B5.

## 8. Wrapper Tiny Tapeout (`tt_um_hust_apb_uart.v`)

| Chân vào | Tín hiệu | Chân ra | Tín hiệu |
|---|---|---|---|
| `ui_in[0]` | `rx` | `uo_out[0]` | `tx` |
| `ui_in[1]` | `cts_n` | `uo_out[1]` | `rts_n` |
| `ui_in[2]` | `spi_cs_n` | `uo_out[2]` | `spi_miso` |
| `ui_in[3]` | `spi_sclk` | `uo_out[3]` | `tx_done` |
| `ui_in[4]` | `spi_mosi` | `uo_out[4]` | `rx_done` |
| `ui_in[7:5]` | không dùng | `uo_out[5]` | `parity_err` |
| | | `uo_out[6]` | `irq` |
| | | `uo_out[7]` | 0 (không có DFT) |

`uio` không dùng (`uio_oe = 0`). `wire _unused` gom các đầu vào không dùng để lint sạch.

## 9. Kiểm chứng: test nào kiểm cái gì

| Bộ test | Ở đâu | Số ca | Kiểm |
|---|---|---:|---|
| P (của thầy) | `sim/public-tests/tb/tests/t_p*.sv` | 20 | Reset, thanh ghi, lỗi E1–E5, TX, RX, overrun, ngắt, reset mềm |
| D (của nhóm) | `sim/public-tests/tb/tests/t_d*.sv` | 10 | Bổ sung chỗ P chưa phủ: byte lane, E2/E3/E4, 7 baud × 24 dạng khung, RX lệch ±2 %, cửa sổ `rx_done`, overrun kèm lỗi, IRQ, reset mềm; D4.03 (tắt RX giữa bit start) và D6.02 (`soft_rst` giữa khung) thêm ngày 13/12 để phủ các nhánh độ phủ còn thiếu ([testplan](../sim/testplan.md)) |
| H (của thầy, mã hoá) | `sim/public-tests/hidden-enc/` | 108 | Bộ chấm ẩn |
| Testbench nhóm | `sim/tb/tb_*.v` | 7 | Từng khối (`baud_gen`, `uart_tx`, `uart_rx`, `apb_regs`, `spi2apb`), lõi và wrapper qua SPI |
| cocotb (Tiny Tapeout) | `tt/test/test.py` | 2 | `reset_idle` (mức chân sau reset) và `spi_apb_uart_flow` (SPI → APB → UART), chạy trên RTL và netlist GDS #3 |

Khung test của thầy (`sim/public-tests/tb/`) có `apb_master` (phát giao dịch), `reg_model` (dự đoán giá trị và `pslverr`), `uart_ext_tx/rx` (UART bên ngoài), `scoreboard`, `checker` (giám sát giao thức), `coverage` (covergroup, cần license đầy đủ nên bị tắt bằng `-nocvg` trên Questa Starter).

## 10. Luồng RTL → GDS và chỗ để kết quả

```mermaid
flowchart LR
  A["RTL<br/>rtl/*.v"] --> B["G2 lint<br/>Verilator, Yosys"]
  B --> C["G3 mô phỏng RTL<br/>Questa: P, D, H, tb nhóm"]
  C --> D["G4 netlist Yosys<br/>20 test P trên cổng"]
  D --> E["G6 STA trước P&R<br/>OpenSTA tt/ss/ff + EQY"]
  E --> F["G7 LibreLane<br/>GitHub Actions → GDS #3"]
  F --> G["G8 GLS + SDF<br/>lõi và wrapper"]
  F --> H["G9 sign-off<br/>DRC, LVS, antenna"]
```

| Mốc | Lệnh chạy lại | Kết quả mới | Kết quả nhóm đã lưu |
|---|---|---|---|
| G2 | `bash scripts/run_all.sh g2` | `build/run_all/g2/` | `build/lint/` |
| G3 | `bash scripts/run_all.sh g3` | `build/run_all/g3/` | `build/sim/doi/`, `build/sim/coverage/` |
| G4 | `bash scripts/run_all.sh g4` | `build/run_all/g4/` | `build/sim/netlist/` |
| G6 | `bash scripts/run_all.sh g6` | `build/run_all/g6/` | `build/sta/` |
| G7 | `bash scripts/run_all.sh g7` (đọc GDS #3, STA sau route 9 corner bằng OpenSTA, không chạy lại LibreLane) | `build/run_all/g7/` | `G7 Result/` |
| G9 | `bash scripts/run_all.sh g9` (precheck Tiny Tapeout, LVS, antenna trên GDS #3; cài công cụ trước bằng `bash scripts/install_signoff_tools.sh`) | `build/run_all/g9/` | `G7 Result/G9_precheck_reports/` |
| G8 | `bash scripts/run_all.sh g8` | `build/run_all/g8/` | `build/sim/gls-core/`, `build/sim/gls-wrapper/` |
| Test Tiny Tapeout | `bash scripts/run_all.sh tt` (cocotb, RTL và netlist GDS #3) | `build/run_all/tt/` | GitHub Actions của repo G7 |
