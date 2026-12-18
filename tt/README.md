# HUST APB UART trên Tiny Tapeout (repo G7)

Thư mục này là bản sao repo Tiny Tapeout của nhóm, [`nktoan2309/hust-apb-uart-g7`](https://github.com/nktoan2309/hust-apb-uart-g7).
GitHub Actions của repo đó đã chạy LibreLane ra **GDS #3** ở commit `f2e74e0`. Kết quả nằm trong `../G7 Result/GDS_3/`.

| Đường dẫn | Nội dung |
| --- | --- |
| `info.yaml` | Thông tin dự án cho Tiny Tapeout: top `tt_um_hust_apb_uart`, 25 MHz, tile 1×1, danh sách file, bảng chân |
| `docs/info.md` | Datasheet (tiếng Anh, theo yêu cầu của Tiny Tapeout): cách hoạt động, bản đồ thanh ghi, cách thử |
| `src/config.json` | Cấu hình LibreLane của GDS #3, giống hệt `../G7 Result/GDS_3/src/config.json` |
| `test/` | Testbench cocotb (`tb.v`, `test.py`) chạy trên RTL và trên netlist sau route (job `gl_test`). `reset_idle`: mức chân sau reset (có từ repo gốc). `spi_apb_uart_flow`: ghi/đọc thanh ghi qua SPI, phát và nhận khung UART 8E1/57600, lỗi parity, IRQ (thêm ngày 13/12, chuyển từ `../sim/tb/tb_tt_um_hust_apb_uart.v`) |
| `.github/workflows/` | Bốn workflow: `gds` (LibreLane + precheck + viewer), `test`, `docs`, `fpga` |

## Khác với repo gốc

- Không chép `src/*.v`. Trên GitHub các file này giống hệt `../rtl/`, trừ `tt_um_hust_apb_uart.v` (bản ở `../rtl/` có thêm `_unused` cho lint, đã chứng minh tương đương bằng EQY, xem `../docs/THAY_DOI.md`).
- `info.yaml`: điền bảng chân (repo gốc để trống). Phần `project:` giữ nguyên.
- `docs/info.md`: điền nội dung datasheet (repo gốc còn là template).
- `test/test.py`: thêm test `spi_apb_uart_flow`; test `reset_idle` giữ nguyên.

Các thay đổi này chỉ là tài liệu và test, không ảnh hưởng tới GDS #3.

## Muốn ra GDS lại

1. Chép `../rtl/*.v` vào `src/` của repo GitHub, cùng `info.yaml` và `docs/info.md` ở đây.
2. Push lên GitHub: workflow `gds` tự chạy LibreLane, precheck và test trên netlist.
3. Tải artifact `tt_submission` rồi so `metrics.csv` với `../G7 Result/GDS_3/runs/wokwi/final/metrics.csv`.

Chạy cocotb trên máy: oss-cad-suite đã có sẵn cocotb 2.1, pytest và Icarus Verilog, không cần cài thêm. Từ thư mục gốc repo:

```bash
bash scripts/run_all.sh tt
```

Lệnh này chạy cả RTL lẫn netlist `pnl` của GDS #3 trong `build/run_all/tmp/`, log ở `build/run_all/tt/`. Chạy tay trong `test/` (sinh `sim_build/`, `results.xml`, `tb.fst` tại chỗ):

```bash
source ../../scripts/env.sh && cd test && make SRC_DIR=$ROOT/rtl
```
