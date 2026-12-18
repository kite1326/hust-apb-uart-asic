# ASIC APB4-UART trên Sky130

## Nhóm thực hiện

Nhóm 1, học phần ET4030. Giảng viên hướng dẫn: PGS.TS Nguyễn Đức Minh.

- Vũ Tuấn Kiệt
- Nguyễn Đức Hải Đăng
- Nguyễn Khánh Toàn

## Tổng quan dự án

Dự án triển khai ngoại vi UART song công với giao diện thanh ghi APB4, từ RTL đến layout GDSII sau routing trên Sky130A. Lõi `apb_uart` đưa giao diện APB4 ra trực tiếp để tích hợp và kiểm chứng. Top Tiny Tapeout `tt_um_hust_apb_uart` bổ sung cầu SPI-to-APB để thiết bị chủ truy cập ngoại vi qua một tile 1×1. **GDS #3** là ứng viên cuối của đồ án, triển khai ở **25 MHz**. [Workflow GDS #3](https://github.com/nktoan2309/hust-apb-uart-g7/actions/runs/46039405039)

## Tóm tắt kết quả

Thiết kế đi hết luồng RTL → GDSII và đạt 8/9 mốc (G5 DFT là mốc cộng điểm, chưa làm).

| Thông số | Giá trị | Ghi chú |
| --- | --- | --- |
| Max baudrate | **921 600 baud** (BAUD = `0xB001`, thực tế 925 926 baud, lệch +0,47 %) | Tốc độ cao nhất trong bảng BAUD của đề. Mô phỏng trọn khung UART mới chạy tới 115 200 baud; bộ chia đã kiểm ở D = 1 |
| Max frequency | **49,1 MHz** | 1 / (40 − WS setup ở nom_ss) = 1 / (40 − 19,63 ns); corner xấu nhất max_ss: 48,3 MHz |
| Power (RC danh định, 25 MHz) | **SS 0,318263 mW · FF 0,462059 mW · TT 0,396439 mW** | OpenSTA, vectorless, cả wrapper gồm cầu SPI. `power__total` (max_ff) = 0,467 mW |
| Area | **Die 17 954,7 µm²** · standard cell 14 164,8 µm² | Tile Tiny Tapeout 1×1 (161 × 111,52 µm), mật độ 85,9 %; netlist trước P&R (G6): 11 048,1 µm² |
| Timing sau route | Setup +19,30 ns, hold +0,118 ns, TNS = 0 | Cả 9 corner (3 thư viện × 3 RC) |
| Sign-off | DRC 0 · LVS khớp · antenna 0 | Precheck Tiny Tapeout 17/17 mục, trên CI và chạy lại trên máy |

Nguồn: [`metrics.json`](<G7 Result/GDS_3/runs/wokwi/final/metrics.json>), công suất từng corner trong [`55-openroad-stapostpnr/<corner>/power.rpt`](<G7 Result/GDS_3/runs/wokwi/55-openroad-stapostpnr/>), bảng BAUD trong khung test của thầy (spec 4.3).

### Kiểm chứng 3 tầng

| Tầng | Phạm vi | Kết quả |
| --- | --- | --- |
| 1 · Khối | 6 testbench tự kiểm của nhóm: `baud_gen`, `uart_tx`, `uart_rx`, `apb_regs`, `spi2apb`, `apb_uart` ([`sim/tb/`](sim/tb/)) | 6/6 PASS: 45 khung RX, 87 giao dịch APB, 194 phép kiểm trên lõi |
| 2 · Lõi | Khung test của thầy trên `apb_uart`: 20 test P, 10 test D của nhóm, 108 test H mã hoá, mỗi bộ 3 seed | 60/60, 90/90, 324/324; statement 99,03 %, branch 98,70 %, FSM 100 % |
| 3 · Hệ thống | Chỉ qua chân Tiny Tapeout: SPI → APB → UART ([`tb_tt_um_hust_apb_uart.v`](sim/tb/tb_tt_um_hust_apb_uart.v), [cocotb](tt/test/test.py)) | 56/56 trên RTL; 168/168 trên netlist GDS #3 kèm SDF 3 corner; cocotb 2/2 trên RTL và netlist |

Mutation test: 8 lỗi cài cố ý vào bản sao RTL đều làm ít nhất một test FAIL.

**Kiểm thử phần cứng trên DE2-115 và ESP32-S3.** Hai lượt liên tiếp đều đạt **183/183 PASS** mỗi lượt, gồm 168 cấu hình UART (2 400–115 200 baud) và 15 bài chức năng. FPGA chạy ở 25 MHz, SPI ở 500 kHz. [Cấu hình và firmware ESP-IDF](fpga/esp32s3_validation/README.md) · [Log lượt 1](fpga/esp32s3_validation/hardware.txt#L321-L322) · [Log lượt 2](fpga/esp32s3_validation/hardware.txt#L572-L573)

### So với thị trường

| Hạng mục | Thiết kế của nhóm | Mốc so sánh |
| --- | --- | --- |
| Baud tối đa (lấy mẫu 16×) | 1,56 Mbaud ở 25 MHz; 3,07 Mbaud ở 49 MHz | TI TL16C550D: 1,5 Mbaud ở 24 MHz, 3 Mbaud ở 48 MHz |
| Cỡ logic trên FPGA | 298 LE (LUT4), 118 thanh ghi | AMD AXI UART16550: 244–364 LUT6; AXI UART Lite: 86–96 LUT6; Lattice UART16550: 841–1 281 LUT4 |
| Dòng điện mỗi MHz | 8,8 µA/MHz (ước lượng) | STM32L476 USART1: 6,4 µA/MHz (datasheet DS10198, bảng 51) |
| Dải nhiệt độ đã kiểm timing | −40…100 °C | TI TL16C550DI: −40…85 °C |
| Slew xấu nhất | 1,41 ns | Giới hạn thư viện `sky130_fd_sc_hd`: 1,5 ns |

## Tính năng

- Giao dịch APB4 không có wait state, hỗ trợ ghi theo byte strobe và kiểm tra địa chỉ, quyền truy cập
- Hai đường TX và RX độc lập, mỗi đường có một thanh ghi đệm 1 byte
- Bộ tạo baud phân số với nhịp 16×, hỗ trợ cấu hình số bit dữ liệu, parity và số stop bit
- Điều khiển luồng CTS/RTS, trạng thái TX/RX, cờ lỗi RX và ngắt có thể bật hoặc tắt theo từng nhóm
- Cầu SPI mode 0 để truy cập thanh ghi qua Tiny Tapeout wrapper

## Kiến trúc

Cầu SPI và UART dùng chung một clock domain. Cầu đồng bộ các tín hiệu SPI đầu vào, giải mã khung và phát giao dịch trên bus APB nội bộ. Trong lõi, bộ giải mã APB và khối thanh ghi điều khiển bộ tạo baud, TX datapath và RX datapath. Wrapper đưa các tín hiệu UART, điều khiển luồng, trạng thái và ngắt ra chân của tile. [RTL lõi](rtl/apb_uart.v) · [Cầu SPI](rtl/spi2apb.v) · [Tiny Tapeout wrapper](rtl/tt_um_hust_apb_uart.v)

### Sơ đồ kiến trúc hệ thống

```mermaid
flowchart LR
  RP["RP2040<br/>SPI master"] -- "cs_n, sclk, mosi" --> SPI["spi2apb<br/>khung SPI 56 bit"]
  SPI -- miso --> RP
  SPI == APB4 ==> SLV
  subgraph CORE["apb_uart"]
    SLV["apb_slave<br/>giải mã, lỗi E1–E5"] --> REG["apb_regs<br/>7 thanh ghi, RTS, IRQ"]
    REG --> BG["baud_gen<br/>tick = 16 × baud"]
    BG --> TX["uart_tx<br/>controller + datapath"]
    BG --> RX["uart_rx<br/>controller + datapath"]
    REG --> TX
    RX --> REG
  end
  TX -- tx --> O(("UART"))
  O -- "rx, cts_n" --> RX
  REG -- "rts_n, irq" --> O
```

Giải thích từng khối, bản đồ thanh ghi, bảng BAUD ở 25 MHz, FSM TX/RX và khung SPI: [Hướng dẫn đọc code](docs/HUONG_DAN_DOC_CODE.md).

## Thông số kỹ thuật

| Hạng mục | Cấu hình |
| --- | --- |
| Công nghệ | Sky130A, thư viện standard-cell `sky130_fd_sc_hd` |
| Clock hệ thống | 25 MHz, chu kỳ 40 ns |
| Giao diện lõi | APB4, địa chỉ byte 12 bit, dữ liệu 32 bit và 4 bit write strobe |
| Bản đồ thanh ghi | TXDATA, RXDATA, CFG, CTRL, STAT, BAUD và IER |
| Khung UART | 5–8 bit dữ liệu, 1 hoặc 2 stop bit, tùy chọn không parity, parity chẵn hoặc parity lẻ |
| Các tốc độ bắt buộc | 2.400, 4.800, 9.600, 19.200, 38.400, 57.600 và 115.200 baud |
| SPI trên wrapper | Mode 0, MSB trước, khung 56 bit gồm lệnh, dữ liệu và trạng thái. Testbench chạy SCLK ở 2,5 MHz. |
| Top cho Physical Design | `tt_um_hust_apb_uart` trên tile Tiny Tapeout 1×1 |

[RTL thanh ghi](rtl/apb_regs.v) · [Bộ tạo baud](rtl/baud_gen.v) · [Testbench tích hợp SPI](sim/tb/tb_tt_um_hust_apb_uart.v) · [Cấu hình Physical Design](<G7 Result/GDS_3/runs/wokwi/resolved.json>)

## Cấu trúc repository

| Đường dẫn | Nội dung |
| --- | --- |
| [`rtl/`](rtl/) | RTL có thể tổng hợp của lõi UART, cầu SPI và Tiny Tapeout wrapper |
| [`scripts/`](scripts/) | `run_all.sh`: chạy lại G2–G8, test cocotb của Tiny Tapeout và FPGA trên Linux bằng một lệnh, `env.sh`: đường dẫn công cụ |
| [`fpga/de2_115/`](fpga/de2_115/) | Chạy `tt_um_hust_apb_uart` trên kit DE2-115 (Cyclone IV E): top cho kit, project Quartus, testbench cả top, [hướng dẫn nạp và demo](fpga/de2_115/README.md) |
| [`fpga/esp32s3_validation/`](fpga/esp32s3_validation/) | Kiểm thử `fpga_top` cấu hình B bằng ESP32-S3, gồm sơ đồ đấu nối, firmware ESP-IDF và log phần cứng |
| [`formal/`](formal/) | Cấu hình EQY: RTL ≡ netlist wrapper (G6), RTL hiện tại ≡ RTL của GDS #3 (G7) |
| [`tt/`](tt/) | Repo Tiny Tapeout G7 đã dùng ra GDS #3: `info.yaml`, datasheet, test cocotb (RTL và gate-level), workflow |
| [`docs/`](docs/) | [Hướng dẫn đọc code](docs/HUONG_DAN_DOC_CODE.md): từng khối, bản đồ thanh ghi, bảng BAUD ở 25 MHz, FSM TX/RX, khung SPI |
| [`sim/tb/`](sim/tb/) | Testbench RTL do nhóm viết để kiểm chứng từng khối và hệ thống tích hợp |
| [`sim/testplan.md`](sim/testplan.md) | Kế hoạch kiểm chứng và phương pháp đo coverage |
| [`Diagram/`](Diagram/) | Sơ đồ draw.io có thể chỉnh sửa: TX controller và TX datapath (`APB_UART.drawio`), giao diện, kiến trúc và kết nối RTL của `apb_uart` (`APB-UART-kien-truc.drawio`, kèm 3 ảnh SVG) |
| [`build/`](build/) | Các bằng chứng được lưu từ Synthesis, STA, kiểm tra tương đương, GLS và Sign-off |
| [`G7 Result/`](<G7 Result/>) | Artifact GDS #3 và các báo cáo kiểm chứng vật lý |
| [`BAO_CAO_KY_THUAT_G1-G9.md`](BAO_CAO_KY_THUAT_G1-G9.md) | Báo cáo kỹ thuật G1–G9 |
| `taiLieu/` | Đề bài và hướng dẫn của học phần (đặc tả APB-UART, HD-STA, HD-testplan-testbench, slide tuần 11A, 13A). Chỉ có trên máy, `.gitignore` chặn |

## Chạy toàn bộ trên Linux

Cần Questa (bản Altera Starter miễn phí là đủ), oss-cad-suite (Yosys, EQY, Verilator), OpenSTA, PDK Sky130A cài bằng `ciel` và Quartus Lite (chỉ cho bước FPGA). Bước `g9` (DRC, LVS, antenna, precheck Tiny Tapeout) cần thêm Magic, Netgen, KLayout có Ruby và `tt-support-tools`: cài một lần bằng `bash scripts/install_signoff_tools.sh` (không cần root, khoảng 4,6 GB, chỉ cho Ubuntu 24.04). Đường dẫn mặc định nằm trong [`scripts/env.sh`](scripts/env.sh); đặt lại bằng biến môi trường nếu máy khác. Bộ test của thầy phải có trong `sim/public-tests/` (không đưa lên GitHub). Trên máy mới: giải nén `public-tests` của gói đề vào đó rồi chạy `patch -p1 -d sim/public-tests < scripts/public-tests-nhom.patch` để thêm các sửa của nhóm (Makefile, đăng ký test D).

```bash
bash scripts/install_signoff_tools.sh   # một lần, cho bước g9
bash scripts/run_all.sh            # mọi bước, khoảng 60 phút (test ẩn × 3 seed chiếm khoảng 40 phút)
bash scripts/run_all.sh g2 g7      # vài bước: g2 g3 g4 g6 g7 g8 g9 tt fpga
HIDDEN=0 bash scripts/run_all.sh g3
```

Kết quả gộp ở [`build/run_all/SUMMARY.md`](build/run_all/SUMMARY.md), log từng bước ở `build/run_all/<bước>/`. Chạy một test của thầy và xem dạng sóng:

```bash
source scripts/env.sh && cd sim/public-tests
make sim TEST=P3.1 SEED=7 REGRESS_DIR=/tmp/uart && vsim -view /tmp/uart/P3.1.7.wlf
```

Questa Starter không có license `svverification` nên Makefile tự thêm `-nocvg` (tắt covergroup của `tb/coverage.sv`). PASS/FAIL và độ phủ code không đổi, chỉ thiếu độ phủ chức năng. Có Questa đầy đủ thì đặt `NOCVG=0`.

## Quy trình RTL-to-GDSII

1. **Thiết kế và kiểm chứng RTL.** Phát triển và kiểm chứng lõi APB4, sau đó chạy testbench tích hợp cho SPI wrapper. [Kế hoạch kiểm chứng](sim/testplan.md)
2. **Synthesis và kiểm tra tương đương.** G4 dùng netlist lõi do Yosys tổng hợp. G6 dùng netlist wrapper ánh xạ sang Sky130 để chạy STA trước routing và kiểm tra tương đương bằng EQY. [Netlist G4](build/sim/netlist/apb_uart_netlist.v) · [Báo cáo G6](build/sta/summary.md)
3. **Physical Design.** Workflow Tiny Tapeout thực hiện Synthesis, Floorplanning, Placement, Clock Tree Synthesis (CTS), Routing, Timing Repair và trích xuất ký sinh cho wrapper. [Workflow GDS #3](https://github.com/nktoan2309/hust-apb-uart-g7/actions/runs/46039405039) · [GDS sau routing](<G7 Result/GDS_3/runs/wokwi/final/gds/tt_um_hust_apb_uart.gds>)
4. **Kiểm chứng sau routing.** Lượt `core_min0` cung cấp netlist và SDF để chạy hồi quy APB trên lõi. GDS #3 cung cấp artifact cho Gate-Level Simulation (GLS) của wrapper, STA sau routing, thí nghiệm E8 và Physical Sign-off. [Tổng hợp GLS lõi](build/sim/gls-core/summary_min0.csv) · [Chẩn đoán GLS wrapper tại FF](build/sim/gls-wrapper/diagnostic-ff/ff-transcript.log) · [E8](build/sta/e8-sensitivity/summary.md) · [Sign-off G9](<G7 Result/summary.md#g9--physical-sign-off>)

## Xem layout ASIC (2D / 3D)

Hai viewer tải cùng bản OASIS của `tt_um_hust_apb_uart` trên Sky130A. Bản này được xuất bản từ commit `f2e74e0`. [Job viewer của GDS #3](https://github.com/nktoan2309/hust-apb-uart-g7/actions/runs/46039405039/job/140645194110)

- [2D tương tác trên Tiny Tapeout Explorer](https://gds-explorer.tinytapeout.com/viewer?file=https%3A%2F%2Fnktoan2309.github.io%2Fhust-apb-uart-g7%2Ftinytapeout.oas&pdk=sky130A) · [Ảnh 2D trên GitHub Pages](https://nktoan2309.github.io/hust-apb-uart-g7/gds_render.png)
- [Mô hình 3D trên Tiny Tapeout GDS Viewer](https://gds-viewer.tinytapeout.com/?model=https%3A%2F%2Fnktoan2309.github.io%2Fhust-apb-uart-g7%2Ftinytapeout.oas&pdk=sky130A)
- File GDSII chính thức có cùng SHA-256 ở cả hai địa chỉ. [GDSII trong repository](<G7 Result/GDS_3/runs/wokwi/final/gds/tt_um_hust_apb_uart.gds>) · [Tải GDSII từ GitHub Pages](https://nktoan2309.github.io/hust-apb-uart-g7/tinytapeout.gds)

![Ảnh render layout của APB4-UART Tiny Tapeout wrapper từ GDS #3](<G7 Result/GDS_3/runs/wokwi/final/render/tt_um_hust_apb_uart.png>)

## Kết quả

<a id="chỉ-mục-báo-cáo-g1g9"></a>
<a id="provenance-g3g4"></a>
<a id="setuphold-slew-và-fanout-sau-route"></a>
<a id="g8--mô-phỏng-gate-level-với-sdf"></a>
<a id="bằng-chứng-và-phạm-vi-annotation"></a>

Kết quả chạy lại toàn bộ trên RTL cuối (`bash scripts/run_all.sh`) ghi ở [`build/run_all/SUMMARY.md`](build/run_all/SUMMARY.md); phân tích chi tiết trong [báo cáo kỹ thuật](BAO_CAO_KY_THUAT_G1-G9.md).

| Mốc | Phạm vi và kết quả |
| --- | --- |
| G1–G2 | Đặc tả APB4-UART và RTL 12 file: bản đồ 7 thanh ghi, bộ tạo baud phân số, TX/RX tách controller và datapath, cầu SPI → APB. Verilator `-Wall` 0 cảnh báo ở cả 3 top, Yosys không sinh latch, Questa `vlog -lint` 0 cảnh báo. [Kết quả G2](build/run_all/g2/) |
| G3 | Trên RTL cuối, 3 seed 1, 7 và 2026: 20 test P đạt 60/60, bộ doi (20 P + 10 D) đạt 90/90, 108 test H đạt 324/324, 7/7 testbench của nhóm PASS. Độ phủ lõi 99,03 % statement, 98,70 % branch, 100 % FSM state và transition; 2 statement còn lại là nhánh `default` không thể tới của hai FSM. [Kết quả G3](build/run_all/g3/) · [Tổng hợp coverage](build/run_all/g3/doi/coverage_rtl_totals.csv) |
| G4 | Tổng hợp lõi bằng `synth.tcl` của gói đề, ánh xạ sang Sky130 và bỏ 236 ô dont_use: 640 ô, 120 flip-flop, 7 831,26 µm². 20 test P đạt 20/20 trên netlist. [Kết quả G4](build/run_all/g4/) |
| G5 | DFT là mốc tùy chọn, ngoài phạm vi triển khai của đồ án. |
| G6 | EQY chứng minh RTL wrapper tương đương netlist đã ánh xạ sang Sky130. STA trước P&R ở 25 MHz: setup dương ở cả 3 corner; hold xấu nhất ở FF là −0,0207 ns, được sửa ở bước CTS và route (G7). [Báo cáo STA và EQY](build/sta/summary.md) |
| G7 | GDS #3 đạt setup và hold sau route ở 25 MHz: worst setup slack +19,2976 ns, worst hold slack +0,1178 ns, TNS bằng 0. OpenSTA chạy lại trên máy với netlist, SPEF và SDC cuối của GDS #3 ở cả 9 corner cho cùng kết quả (lệch so với CI tối đa 0,0003 ns). [Metrics sau route](<G7 Result/GDS_3/runs/wokwi/final/metrics.json>) · [STA sau route trên máy](build/run_all/g7/sta_post/summary.csv) |
| G8 | Netlist `core_min0` của lõi kèm SDF: 20 test P đạt 60/60 lượt ở TT, SS và FF. Wrapper GDS #3 kèm SDF: 56/56 phép kiểm ở mỗi corner. Test cocotb của repo Tiny Tapeout PASS trên RTL và trên netlist GDS #3. [Kết quả G8](build/run_all/g8/) · [Tổng hợp GLS lõi](build/sim/gls-core/summary_min0.csv) |
| G9 | GDS #3 đạt 5/5 tiêu chí sign-off: Magic DRC và KLayout DRC 0 vi phạm, LVS khớp, antenna 0, 4/4 job GitHub Actions thành công. Chạy lại trên máy: precheck Tiny Tapeout 17/17 mục; LVS với SPICE trích từ GDS khớp (1 105 device, 1 127 net); antenna Magic 0. Tự kiểm: GDS chèn lỗi met1 bị Magic và KLayout bắt, netlist đổi một ô bị LVS bắt. [Báo cáo sign-off](<G7 Result/summary.md#g9--physical-sign-off>) · [Kết quả g9](build/run_all/g9/) |
| FPGA | Tham khảo, không thuộc mốc chấm: Quartus Lite, Cyclone IV E EP4CE6F17C6, 298 LE (5 %), 118 thanh ghi, F<sub>max</sub> 150 MHz ở slow 85 °C. [Báo cáo Quartus](build/run_all/fpga/) |

Thí nghiệm E8 đo ảnh hưởng của việc tăng setup uncertainty và output load trên cùng wrapper sau route. STA baseline ghi nhận 105 điểm vượt giới hạn max-slew ở corner xấu nhất và 16 điểm vượt giới hạn max-fanout ở mỗi corner, theo SDC của thiết kế (chặt hơn giới hạn thư viện). Các số này thuộc nhóm ràng buộc điện, tách biệt với setup/hold và DRC vật lý. [Thí nghiệm E8](build/sta/e8-sensitivity/summary.md) · [Báo cáo kỹ thuật, chương 11–12](BAO_CAO_KY_THUAT_G1-G9.md)

## Tài liệu

- [Báo cáo kỹ thuật G1–G9](BAO_CAO_KY_THUAT_G1-G9.md)
- [Kế hoạch kiểm chứng](sim/testplan.md)
- [Phân tích độ nhạy timing E8](build/sta/e8-sensitivity/summary.md)
- [Layout GDS #3 và bằng chứng Sign-off](<G7 Result/summary.md#g9--physical-sign-off>) · [Workflow GDS #3](https://github.com/nktoan2309/hust-apb-uart-g7/actions/runs/46039405039)

Một số liên kết trong báo cáo kỹ thuật trỏ tới tài liệu học phần, bộ test giới hạn quyền truy cập hoặc PDK cục bộ; các file này không đưa lên repo.

## Giới hạn

- Bộ hidden tests đã chạy lại trên RTL cuối ngày 13/12/2026 với seed 1, 7 và 2026 (324/324 lượt PASS). Ban chấm dùng seed riêng nên kết quả với seed khác chưa được kiểm. Kết quả chỉ lưu trên máy (`build/run_all/g3/hidden/`, bị `.gitignore` chặn) vì bộ test giới hạn quyền.
- Questa Altera Starter không có license `svverification` nên mọi lượt mô phỏng dùng `-nocvg`: không có số functional coverage (covergroup). Độ phủ code (statement, branch, FSM) vẫn đo được.
- 2 statement chưa phủ là nhánh `default` không thể tới của FSM TX và RX. Độ phủ FSM chỉ đo trên lõi `apb_uart`; cầu `spi2apb` được kiểm bằng testbench riêng.
- Kết quả STA và GLS áp dụng cho clock, I/O delay, tải, timing model và process corner đã ghi trong báo cáo. Timing trên board và các thông số đo trên silicon chưa được xác minh.
- Luồng LibreLane (floorplan → route → GDS) chỉ chạy trên GitHub Actions. Trên máy, `run_all.sh` kiểm lại sản phẩm của nó: STA sau route (g7) và DRC, LVS, antenna, precheck (g9) trên chính GDS #3. Antenna trên máy dùng Magic, khác OpenROAD `check_antennas` của CI; LVS trên máy trích từ GDS, CI trích từ DEF.
- GDS #3 là ứng viên cuối của đồ án. Việc đánh giá điều kiện tapeout và bring-up trên board cần bằng chứng riêng.
