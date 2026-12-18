# G7 — Layout Tiny Tapeout của APB-UART

**Trạng thái G7 đạt.** Workflow GDS #3 đã hoàn tất, tạo GDS cho một tile 1×1 và đạt timing sau route ở 25 MHz. GitHub API xác nhận run `46039405039` là lượt số 3, chạy đúng commit `f2e74e09bb46206bf9bad79ada6c67a958d494e8`. Bốn job `gds`, `precheck`, `gl_test` và `viewer` đều có trạng thái `success`. [Repository](https://github.com/nktoan2309/hust-apb-uart-g7) · [Commit](https://github.com/nktoan2309/hust-apb-uart-g7/commit/f2e74e09bb46206bf9bad79ada6c67a958d494e8) · [Workflow](https://github.com/nktoan2309/hust-apb-uart-g7/actions/runs/46039405039)

## Đối chiếu RTL và điều kiện G7

- Cả 12 file trong `project.source_files` ở commit trên khớp với `rtl/` của đội và `src/` trong artifact GDS sau khi chuẩn hóa CRLF/LF. SHA-256 của cả 12 file RTL hiện tại cũng khớp snapshot B6. Wrapper tích hợp cả `spi2apb` và lõi `apb_uart`. [info.yaml](https://github.com/nktoan2309/hust-apb-uart-g7/blob/f2e74e09bb46206bf9bad79ada6c67a958d494e8/info.yaml) · [SHA-256 B6](../build/sta/rtl_sha256.csv)
- `info.yaml` khai báo tile `1x1` và `clock_hz: 25000000`. Cấu hình thực thi ghi top `tt_um_hust_apb_uart`, clock `clk` 40 ns, die 161 × 111,52 µm và thư viện `sky130_fd_sc_hd`. Artifact ghi LibreLane 3.0.14, Sky130A, Open PDKs `8afc8346a57fe1ab7934ba5a6056ea8b43078e71`. [Cấu hình thực thi](GDS_3/runs/wokwi/resolved.json) · [Phiên bản PDK](GDS_3/runs/wokwi/pdk.json)
- Flow đã chạy CTS, detailed routing, trích RC, STA sau route và xuất `tt_um_hust_apb_uart.gds`. Tài liệu dùng `GDS_3` làm nguồn cho G7 và G9. GDS cuối khớp SHA-256 với GDS ở bước Magic stream-out. Hai bản giải nén `GDS_3` và `GDS_logs` có `metrics.json` trùng SHA-256. Đối chiếu hash GDS được ghi ở mục G9. [Log flow](GDS_3/runs/wokwi/flow.log) · [GDS](GDS_3/runs/wokwi/final/gds/tt_um_hust_apb_uart.gds)
- Chỉ tiêu của thầy yêu cầu setup WS tại `ss` ≥ 0 và hold WS ở mọi corner ≥ 0. Setup tại `nom_ss_100C_1v60` đạt **+19,6311 ns**. Worst setup qua cả 9 corner đạt **+19,2976 ns** tại `max_ss_100C_1v60`. Worst hold đạt **+0,1178 ns** tại `min_ff_n40C_1v95`. Setup TNS và hold TNS đều **0 ns**. [Checklist G7](../taiLieu/HD-APB-UART-tuong-tac.html#kiem-tra) · [Hướng dẫn sau route](../taiLieu/HD-STA.html#s7) · [metrics.json](GDS_3/runs/wokwi/final/metrics.json)

## STA B6 trước CTS và G7 sau route

| Corner PVT | Setup B6 (ns) | Setup G7 RC nominal (ns) | Hold B6 (ns) | Hold G7 RC nominal (ns) |
| --- | ---: | ---: | ---: | ---: |
| tt · 25 °C · 1,80 V | +23,2461 | +22,8690 | +0,0958 | +0,3332 |
| ss · 100 °C · 1,60 V | +22,0693 | +19,6311 | +0,4235 | +0,8985 |
| ff · −40 °C · 1,95 V | +23,4001 | +23,1748 | −0,0207 | +0,1212 |

Ở ba corner tương ứng, setup giảm và vẫn dương. Hold tại `ff` tăng **0,1419 ns** khi so với `nom_ff` sau route. Nếu so hai giá trị worst hold của mỗi pha, mức tăng là **0,1385 ns**. Hold TNS chuyển từ **−0,0891 ns** lên **0 ns**. B6 dùng Yosys 0.52, OpenSTA 2.7.0, clock lý tưởng và chưa có SPEF. G7 dùng Yosys 0.62 của LibreLane, cây clock thực sau CTS và ký sinh dây đã trích xuất. Báo cáo Resizer ghi **155 hold buffer** được chèn ở bước sửa timing sau CTS. Giá trị slack là kết quả của toàn luồng với các điều kiện mô hình tương ứng. [B6](../build/sta/summary.md) · [Log repair timing](GDS_3/runs/wokwi/37-openroad-resizertimingpostcts/openroad-resizertimingpostcts.log#L57) · [STA sau route](GDS_3/runs/wokwi/55-openroad-stapostpnr/summary.rpt)

Đường setup xấu nhất B6 đi từ `rst_n` tới flip-flop chốt `uart_tx.tx` qua 7 ô tổ hợp. Sau route, ở `max_ss`, đường xấu nhất đi từ `rst_n` qua logic `soft_rst` đến flip-flop `_1393_`, chốt `baud_gen.cnt[6]`. Đường dữ liệu đi qua 17 ô, kể cả buffer. Ô chậm nhất là buffer `fanout12` với trễ 1,5692 ns. Dữ liệu đến ở 21,1957 ns, hạn là 40,4932 ns. Đường hold xấu nhất sau route ở `min_ff` đi từ Q về D của `_1235_`, thanh ghi `div_int[5]`. Theo đúng khóa `nom_ss` trong HD-STA, `f_est = 1000 / (40 − 19,6311)` ≈ **49,09 MHz**. Clock triển khai và kiểm chứng là 25 MHz. [Setup sau route](GDS_3/runs/wokwi/55-openroad-stapostpnr/max_ss_100C_1v60/max.rpt) · [Hold sau route](GDS_3/runs/wokwi/55-openroad-stapostpnr/min_ff_n40C_1v95/min.rpt)

## Ba cảnh báo lint

Verilator 5.044 của CI ghi 3 cảnh báo `UNUSEDSIGNAL` và 0 lỗi lint. Cả ba nằm ở wrapper. `ui_in[7:5]` là chân dự phòng, `uio_in` dành cho nhóm I/O hai chiều mà dự án chưa dùng, `ena` là cổng bắt buộc của Tiny Tapeout. Các cổng hiện hữu và pin map phần cứng đáp ứng giao diện wrapper. [Log lint CI](GDS_3/runs/wokwi/01-verilator-lint/verilator-lint.log) · [Wrapper](../rtl/tt_um_hust_apb_uart.v)

Có thể chốt bản G7 hiện tại. Nếu cần lint sạch cả wrapper, thêm `wire _unused = &{ena, uio_in, ui_in[7:5], 1'b0};` trong một thay đổi riêng. Thử nghiệm trên bản sao tạm với Verilator 5.032 cho 0 cảnh báo. Hai netlist Yosys tổng hợp generic giống hệt nhau sau khi bỏ duy nhất net `_unused` không có tải ở bản thử. Kết quả đó cho thấy rủi ro chức năng thấp. Nếu áp dụng, kiểm lại mô phỏng wrapper SPI–APB–UART, bộ 20 công khai và 108 ẩn, rồi lấy kết quả GDS/GL mới cho commit được chốt. Lần đối chiếu này chỉ cập nhật tài liệu dự án. [Ví dụ khai báo chân dự phòng của Tiny Tapeout](https://github.com/TinyTapeout/ttsky-verilog-template/blob/main/src/project.v#L21-L22)

## Tiến độ G8, G9 và bàn giao

1. **G8 đã đạt.** Lượt `core_min0` của lõi `apb_uart` đạt đủ 20 ca public ở từng corner TT, SS, FF với netlist và SDF sau PnR. GLS tích hợp trên wrapper dùng SDF của chính artifact G7, đạt 56 checks ở mỗi corner. Job `gl_test` của GDS #3 có thêm ca Cocotb `reset_idle` với model `FUNCTIONAL` và `UNIT_DELAY=#1`. [Tổng hợp G8](../README.md#g8--mô-phỏng-gate-level-với-sdf) · [CSV của lõi](../build/sim/gls-core/summary_min0.csv) · [Log GLS wrapper](../build/sim/gls-wrapper/) · [Test của commit](https://github.com/nktoan2309/hust-apb-uart-g7/blob/f2e74e09bb46206bf9bad79ada6c67a958d494e8/test/test.py)
2. **G9 đã đạt 5/5 tiêu chí.** KLayout độc lập có 0 marker và cả tám report KLayout của Precheck có 0 marker. [Bảng xác minh G9](#g9--physical-sign-off)
3. **Báo cáo và bàn giao.** Ghim commit, run ID, GDS, `metrics.json` và báo cáo STA sau route. Dùng các đường setup và hold đã nêu cho E7. Làm E8 bằng ít nhất hai phép thử thay đổi từng ràng buộc SDC một, giữ chung netlist và SPEF để so chênh lệch slack với bản gốc. Hai biến có thể thử là setup uncertainty và tải đầu ra. Điền tên các chân đang dùng trong `info.yaml` và nội dung vận hành/kiểm tra trong `docs/info.md` của repo Tiny Tapeout. [Bước 8 trong HD-STA](../taiLieu/HD-STA.html#s8) · [Tài liệu Tiny Tapeout tại commit](https://github.com/nktoan2309/hust-apb-uart-g7/blob/f2e74e09bb46206bf9bad79ada6c67a958d494e8/docs/info.md)

## G9 — Physical Sign-off

**G9 PASS, đạt đủ 5/5 tiêu chí** cho `tt_um_hust_apb_uart` của GDS #3, run `46039405039`, attempt 1, commit `f2e74e09bb46206bf9bad79ada6c67a958d494e8`. Bằng chứng vật lý gốc lấy từ `G7 Result/GDS_3/runs/wokwi/`. Báo cáo KLayout bổ sung và artifact Precheck được dẫn riêng ở bên dưới. [Checklist của thầy](../taiLieu/HD-APB-UART-tuong-tac.html#kiem-tra) · [Metrics GDS #3](GDS_3/runs/wokwi/final/metrics.json) · [GitHub Actions GDS #3](https://github.com/nktoan2309/hust-apb-uart-g7/actions/runs/46039405039)

| Tiêu chí | Trạng thái | Kết quả và bằng chứng |
| --- | --- | --- |
| Magic DRC = 0 | **PASS** | `drc(full)`, `No errors found.`, `COUNT: 0`. Metric `magic__drc_error__count = 0`. [Log Magic](GDS_3/runs/wokwi/62-magic-drc/magic-drc.log#L99) · [Report Magic](GDS_3/runs/wokwi/62-magic-drc/reports/drc.magic.rpt#L3) |
| KLayout DRC = 0 | **PASS** | DRC độc lập có 0 marker. Precheck bổ sung 8/8 XML KLayout có 0 marker và 17/17 phép kiểm của suite đạt. [Report độc lập](../build/signoff/g9/drc.klayout.lyrdb) · [Kết quả Precheck](G9_precheck_reports/results.md) |
| LVS khớp | **PASS** | Netgen ghi `Final result: Circuits match uniquely.` Metric tổng và chênh lệch thiết bị, net, chân và thuộc tính đều bằng 0. [Report Netgen](GDS_3/runs/wokwi/66-netgen-lvs/reports/lvs.netgen.rpt#L1907) |
| Antenna violations = 0 | **PASS** | OpenROAD sau detailed routing báo 0 net và 0 pin vi phạm. Bước kiểm tra thuộc tính antenna ghi riêng 12 chân vào thiếu thông tin gate và 17 chân ra thiếu thông tin diffusion trong LEF. [Log antenna sau route](GDS_3/runs/wokwi/46-openroad-checkantennas-1/openroad-checkantennas-1.log#L13) · [Log thuộc tính antenna](GDS_3/runs/wokwi/61-odb-checkdesignantennaproperties/odb-checkdesignantennaproperties.log#L18) |
| GitHub Actions Tiny Tapeout xanh | **PASS** | Workflow `completed/success` và cả bốn job `gds`, `precheck`, `gl_test`, `viewer` đều `success` tại đúng commit. [Workflow GDS #3](https://github.com/nktoan2309/hust-apb-uart-g7/actions/runs/46039405039) · [Danh sách job](https://api.github.com/repos/nktoan2309/hust-apb-uart-g7/actions/runs/46039405039/jobs) |

### GDS dùng để sign-off

GDS ở bước Magic stream-out và GDS trong `final/gds` của `GDS_3` cùng có SHA-256 `1B20F64E5D860E9DFE4ED878BA99791CD6FE3EE4598E50F701302CBEC256BA9D`. Hai bản `GDS_3` và `GDS_logs` có cùng kích thước 2.438.572 byte nhưng hash thô khác nhau. Khi đặt về 0 các trường ngày giờ của 74 bản ghi `BGNLIB` và `BGNSTR` trong bản sao bộ nhớ, hai GDS cho cùng hash. Các liên kết bằng chứng G7/G9 trong tài liệu này trỏ tới bản đã chốt `GDS_3`. [GDS Magic stream-out](GDS_3/runs/wokwi/57-magic-streamout/tt_um_hust_apb_uart.gds) · [GDS cuối](GDS_3/runs/wokwi/final/gds/tt_um_hust_apb_uart.gds)

### KLayout trong Tiny Tapeout Precheck

Artifact `precheck_reports` của job `precheck` được giải nén tại `G7 Result/G9_precheck_reports/`. `results.md` có 17 dấu PASS và `results.xml` có 17 ca, 0 lỗi, 0 ca bị bỏ qua. Cả tám report XML ghi đúng top `tt_um_hust_apb_uart`. Đếm trực tiếp `items/item` cho tổng **0 marker**. [Job Precheck](https://github.com/nktoan2309/hust-apb-uart-g7/actions/runs/46039405039/job/140645194101) · [Kết quả Markdown](G9_precheck_reports/results.md) · [Kết quả XML](G9_precheck_reports/results.xml)

| Báo cáo KLayout Precheck | Số marker |
| --- | ---: |
| [drc_feol.xml](G9_precheck_reports/drc_feol.xml) | 0 |
| [drc_beol.xml](G9_precheck_reports/drc_beol.xml) | 0 |
| [drc_offgrid.xml](G9_precheck_reports/drc_offgrid.xml) | 0 |
| [drc_nwell_hvtp.xml](G9_precheck_reports/drc_nwell_hvtp.xml) | 0 |
| [drc_nwell_lvtn.xml](G9_precheck_reports/drc_nwell_lvtn.xml) | 0 |
| [drc_nwell_urpm.xml](G9_precheck_reports/drc_nwell_urpm.xml) | 0 |
| [drc_pin_label_purposes_overlapping_drawing.xml](G9_precheck_reports/drc_pin_label_purposes_overlapping_drawing.xml) | 0 |
| [drc_zero_area.xml](G9_precheck_reports/drc_zero_area.xml) | 0 |

Precheck chạy qua action `ttsky26d` trên GDS trong `tt_submission`. Ba report FEOL, BEOL và off-grid ghi generator `tech-files/sky130A_mr.drc`. Năm report còn lại đến từ các deck chuyên biệt. Suite còn kiểm tra tích hợp tile, pin, boundary, layer và các mục khác. Artifact đã lưu ghi tên deck và top, còn phiên bản KLayout và release chính xác của deck Precheck không được ghi trong các report đó. [Action `ttsky26d`](https://github.com/TinyTapeout/tt-gds-action/blob/ttsky26d/precheck/action.yml) · [Report FEOL](G9_precheck_reports/drc_feol.xml) · [Report kiểm tra pin label](G9_precheck_reports/drc_pin_label_purposes_overlapping_drawing.xml)

### KLayout DRC độc lập theo deck Open PDKs

Lượt độc lập dùng KLayout **0.30.7** trong Docker image `ghcr.io/librelane/librelane:3.0.14`, đọc `GDS_3/runs/wokwi/final/gds/tt_um_hust_apb_uart.gds`. Deck Sky130A `sky130A_mr.drc` thuộc Open PDKs `8afc8346a57fe1ab7934ba5a6056ea8b43078e71`, release **`2024.2.11_01.09`**, SHA-256 `CAF4A6B08CB12F78D6BB2D120737424C786B3BAE8D6489234B9B269E91107BFC`. Cấu hình lượt chạy gồm `feol=1`, `beol=1`, `offgrid=1`, `seal=1`, `floating_met=0`, `thr=1` và `top_cell=tt_um_hust_apb_uart`. [GDS đầu vào](GDS_3/runs/wokwi/final/gds/tt_um_hust_apb_uart.gds) · [Runset](../build/sim/gls-core/pdk/sky130A/libs.tech/klayout/drc/sky130A_mr.drc) · [Phiên bản PDK G7](GDS_3/runs/wokwi/pdk.json)

Lượt chạy hoàn tất với exit code 0 theo kết quả đã ghi nhận khi chạy. Log ghi các nhóm rule và release trên. Report `.lyrdb` xác nhận top `tt_um_hust_apb_uart`, có 256 mục rule và **0 marker** khi đếm `items/item`. Đây là kết quả của một lượt chạy deck Open PDKs với cấu hình đã nêu. Precheck là bằng chứng riêng cho các kiểm tra nộp tile của Tiny Tapeout. [Log KLayout](../build/signoff/g9/klayout.log#L2604) · [Report KLayout](../build/signoff/g9/drc.klayout.lyrdb)

Trong workflow GDS #3, LibreLane đã bỏ qua bước `KLayout.DRC` vì `RUN_KLAYOUT_DRC = false`. Kết quả KLayout của G9 lấy từ lượt DRC độc lập và artifact Precheck. Metric `route__drc_errors = 0` thuộc kiểm tra routing của OpenROAD. Các số DRV sau route của wrapper là max slew **105**, max fanout **16**, max capacitance **0**. [Log LibreLane](GDS_3/runs/wokwi/flow.log#L263) · [Metrics vật lý](GDS_3/runs/wokwi/final/metrics.json)
