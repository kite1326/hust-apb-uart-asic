# Thiết kế ASIC APB4-UART trên Sky130 từ G1 đến G9

**Báo cáo kỹ thuật đồ án.** Ứng viên bàn giao là layout Tiny Tapeout `tt_um_hust_apb_uart` của **GDS #3**, commit `f2e74e09bb46206bf9bad79ada6c67a958d494e8`, workflow `46039405039`. Các liên kết tương đối trong tài liệu bắt đầu từ thư mục dự án. Các số liệu đo trích từ artifact đã lưu. Bảng baud là phép tính từ công thức bộ chia và được đối chiếu với các giá trị dùng trong testbench. [Chỉ mục dự án](README.md#chỉ-mục-báo-cáo-g1g9) · [Định danh GDS #3](<G7 Result/GDS_3/runs/wokwi/final/commit_id.json>) · [Hướng dẫn của học phần](taiLieu/HD-APB-UART-tuong-tac.html)

## Tóm tắt

Đồ án thiết kế một UART song công có vùng thanh ghi APB4, tạo baud bằng bộ chia phân số, hỗ trợ nhiều định dạng khung, điều khiển luồng CTS/RTS, ngắt và reset mềm. Nhóm kiểm chứng lõi qua giao diện APB, sau đó mở rộng kết nối ngoài bằng SPI để tích hợp vào một tile Tiny Tapeout 1×1. `apb_uart` phục vụ đặc tả và testbench chấm lõi. `tt_um_hust_apb_uart` phục vụ layout và kiểm chứng hệ thống có cầu SPI. Thiết kế dùng công nghệ Sky130A, thư viện `sky130_fd_sc_hd` và clock 25 MHz, chu kỳ 40 ns. [RTL lõi](rtl/apb_uart.v) · [RTL wrapper](rtl/tt_um_hust_apb_uart.v) · [Cấu hình thực thi](<G7 Result/GDS_3/runs/wokwi/resolved.json>) · [PDK](<G7 Result/GDS_3/runs/wokwi/pdk.json>)

Lượt hồi quy chạy lại ngày 13/12/2026 trên RTL cuối đạt **60/60** lượt public, **90/90** lượt suite `doi` (20 public + 10 ca đội) và **324/324** lượt hidden, mỗi bộ ở ba seed 1, 7 và 2026. Độ phủ lõi đạt **99,03% statement, 98,70% branch, 100% FSM state và 100% FSM transition**. Hai statement và hai branch chưa phủ là nhánh `default` không thể tới của hai FSM. Netlist tổng hợp G4 bằng `synth.tcl` của gói đề đạt **20/20 public**. Lượt GLS có SDF của lõi `core_min0` đạt **60/60** lượt ở TT/SS/FF. Layout wrapper GDS #3 có worst setup **+19,2976 ns**, worst hold **+0,1178 ns**, TNS setup/hold bằng 0 và đủ **5/5 tiêu chí physical sign-off** của checklist. Các điểm vượt max-slew/max-fanout của SDC được phân tích riêng. [Kết quả chạy lại](build/run_all/SUMMARY.md) · [Coverage](build/run_all/g3/doi/coverage_rtl_totals.csv) · [Provenance G3/G4](README.md#provenance-g3g4) · [GLS lõi](build/sim/gls-core/summary_min0.csv) · [Metrics wrapper](<G7 Result/GDS_3/runs/wokwi/final/metrics.json>) · [Bảng sign-off](<G7 Result/summary.md#g9--physical-sign-off>)

## Chương 1. Phạm vi và phương pháp triển khai

### 1.1. Yêu cầu và chuỗi kiểm chứng

Lõi có một miền clock `pclk`, reset ngoài tích cực thấp `presetn`, thanh ghi dữ liệu một byte mỗi chiều, đường RX/TX độc lập, và APB không chèn wait state. Cấu hình hỗ trợ 5–8 bit dữ liệu, 1 hoặc 2 stop bit, không parity, parity chẵn hoặc parity lẻ. Bảy baud từ 2.400 đến 115.200 là tập bắt buộc trong khung test. Các tốc độ cao hơn được tài liệu liệt kê trong phần cộng điểm. Bản triển khai vật lý đưa đường truy cập APB ra bốn chân SPI, đồng thời xuất chân UART và các cờ trạng thái theo giao diện wrapper. [Tổng quan và checklist](taiLieu/HD-APB-UART-tuong-tac.html) · [Danh sách baud và cấu hình test](sim/public-tests/tb/tb_pkg.sv)

Chuỗi công việc của nhóm bắt đầu bằng đặc tả và tách RTL, tiếp theo là Verilator lint và Yosys kiểm latch, kiểm chứng Questa trên cổng DUT, rồi tổng hợp và chạy lại bộ public trên netlist G4. Nhóm lấy STA và EQY trên wrapper đã ánh xạ Sky130 để phát hiện đường timing ngắn trước layout. Sau đó LibreLane chạy physical design wrapper trên GitHub Actions. Nhánh GLS của lõi được thực hiện riêng bằng LibreLane local để giữ nguyên giao diện của 20 ca public. Sign-off vật lý và hai phép thử E8 lấy dữ liệu trực tiếp từ GDS #3. [Checklist G1–G9](README.md#chỉ-mục-báo-cáo-g1g9) · [Báo cáo B6](build/sta/summary.md) · [Log physical design](<G7 Result/GDS_3/runs/wokwi/flow.log>) · [Hồ sơ E8](build/sta/e8-sensitivity/summary.md)

### 1.2. Định danh các đối tượng kiểm chứng

| Đối tượng | Top | Vai trò | Bằng chứng chính |
| --- | --- | --- | --- |
| RTL lõi và RTL đã tích hợp | `apb_uart` | Testbench public/hidden nối trực tiếp các cổng thuộc đặc tả. Lượt trước tích hợp và lượt `doi` có phạm vi revision riêng. | [G3 gốc](build/sim/public-tests/rtl_sha256.csv) · [G3 sau tích hợp](build/sim/doi/summary.csv) |
| Netlist G4 | `apb_uart` | Netlist tổng hợp chức năng của Yosys. 20 ca public được chạy lại trên netlist này. | [Netlist G4](build/sim/netlist/apb_uart_netlist.v) · [CSV G4](build/sim/netlist/tests/summary.csv) |
| Netlist B6 | `tt_um_hust_apb_uart` | Netlist ánh xạ Sky130 trước placement/CTS/routing, dùng cho STA và EQY. | [Netlist B6](build/sta/teacher_sta/out/tt_um_hust_apb_uart.v) · [Hash B6](build/sta/wrapper_netlist.sha256) |
| Netlist `core` và `core_min0` | `apb_uart` | Hai lượt physical design của lõi cho G8. `core` là lượt chẩn đoán, `core_min0` cung cấp kết quả GLS 60/60. | [Cấu hình ban đầu](build/sim/gls-core/config.json) · [Cấu hình min0](build/sim/gls-core/config_min0.json) · [Netlist core_min0](build/sim/gls-core/runs/core_min0/final/nl/apb_uart.nl.v) |
| Netlist và GDS #3 | `tt_um_hust_apb_uart` | Wrapper sau route, dùng cho GLS tích hợp, STA sau route, E8 và sign-off vật lý. | [Netlist sau route](<G7 Result/GDS_3/runs/wokwi/final/nl/tt_um_hust_apb_uart.nl.v>) · [GDS](<G7 Result/GDS_3/runs/wokwi/final/gds/tt_um_hust_apb_uart.gds>) |

## Chương 2. G1 — Đặc tả APB4-UART

### 2.1. Giao dịch APB và xử lý lỗi

Pha SETUP có `psel=1, penable=0`. Pha ACCESS có `psel=1, penable=1`. `paddr[11:0]` mang địa chỉ byte, `pwrite` phân biệt đọc/ghi, `pwdata[31:0]` và `prdata[31:0]` mang dữ liệu, `pstrb[3:0]` chọn byte ghi. Lõi giữ `pready=1` nên ACCESS hoàn tất tại cạnh `pclk` kế tiếp. `apb_slave` giải mã đầy đủ 12 bit địa chỉ, kiểm lỗi trong ACCESS với reset đã nhả và chỉ kích hoạt đọc/ghi thanh ghi khi hợp lệ. `prdata` bằng 0 ngoài pha đọc hợp lệ. Với thanh ghi RW hợp lệ, ghi `pstrb=0000` không thay đổi giá trị. Byte dự phòng được bỏ qua theo mặt nạ của từng thanh ghi. [RTL APB slave](rtl/apb_slave.v) · [Test APB](sim/public-tests/tb/tests/t_p1_3.sv) · [Hướng dẫn giao dịch](taiLieu/HD-APB-UART-tuong-tac.html)

| Mã lỗi APB | Điều kiện tạo `pslverr` theo RTL | Hậu quả giao dịch |
| --- | --- | --- |
| E1 | Địa chỉ ngoài bảy địa chỉ hợp lệ, kể cả lệch hàng 4 byte. Áp dụng cho cả đọc và ghi. | Đọc trả 0, ghi không kích hoạt cập nhật. |
| E2 | Ghi vào `RXDATA` hoặc `STAT`. | Thanh ghi chỉ đọc giữ nguyên. |
| E3 | TX đang bận và ghi byte thấp của `TXDATA` hoặc yêu cầu `start_tx` hợp lệ. Ghi kèm `soft_rst` hợp lệ ưu tiên reset. | Giao dịch lỗi không ghi thanh ghi và không khởi phát khung. |
| E4 | TX hoặc RX đang bận và ghi byte có hiệu lực của `CFG` hoặc `BAUD`. | Giữ nguyên cấu hình của khung đang xử lý. |
| E5 | Ghi `BAUD` làm `div_int` bằng 0 sau khi ghép các byte mới và cũ theo `pstrb`. | Từ chối giá trị bộ chia. |

Các mã lỗi trong bảng thuộc giao thức APB. Các mã E1–E10 của rubric báo cáo thuộc một danh mục riêng. [Điều kiện lỗi trong RTL](rtl/apb_slave.v) · [Ánh xạ test cho lỗi APB](sim/testplan.md)

### 2.2. Bản đồ thanh ghi

| Offset | Thanh ghi | Truy cập | Trường hữu hiệu | Giá trị reset đọc được |
| --- | --- | --- | --- | --- |
| `0x00` | `TXDATA` | RW | `[7:0] tx_data`, byte chờ phát. | `0x00000000` |
| `0x04` | `RXDATA` | RO, có hiệu ứng khi đọc | `[7:0] rx_data`, byte đã nhận. Đọc hợp lệ tiêu thụ byte và xóa các cờ RX, có xử lý riêng nếu byte mới hoàn tất đồng thời. | `0x00000000` |
| `0x08` | `CFG` | RW | `[1:0] data_bits` mã hóa 5–8 bit, `[2] stop_bits`, `[3] parity_en`, `[4] parity_type` (1 chẵn, 0 lẻ), `[5] tx_dis`, `[6] rx_dis`. | `0x00000000` |
| `0x0C` | `CTRL` | Ghi lệnh, đọc trả 0 | `[0] start_tx` và `[8] soft_rst`. Bit lệnh cần byte strobe tương ứng. Reset mềm ưu tiên khi hai lệnh cùng được ghi. | `0x00000000` |
| `0x10` | `STAT` | RO | `[0] tx_done`, `[1] rx_done`, `[2] parity_err`, `[3] rx_busy`, `[4] tx_dis`, `[5] rx_dis`, `[6] frame_err`, `[7] overrun`. | `0x00000001` |
| `0x14` | `BAUD` | RW | `[11:0] div_int`, `[15:12] div_frac`. | `0x0000900D` |
| `0x18` | `IER` | RW | `[0] tx_done_ie`, `[1] rx_done_ie`, `[2] err_ie`. | `0x00000000` |

Các bit còn lại đọc về 0. Khi RX hoàn thành mà dữ liệu cũ chưa đọc, `overrun` lên 1 và khe RX giữ dữ liệu cùng cờ của khung cũ. Nếu đọc đúng chu kỳ chốt khung mới, ACCESS trả byte cũ và khe vừa giải phóng nhận byte mới. `rts_n` lên 1 khi reset hold, `rx_dis` hoặc `rx_done` đang bật. `irq` được đăng ký theo `IER` và ba nhóm trạng thái TX done, RX done, lỗi RX. [RTL thanh ghi](rtl/apb_regs.v) · [Kiểm reset mặc định](sim/public-tests/tb/tests/t_p1_2.sv) · [Kiểm flow control](sim/public-tests/tb/tests/t_p5_2.sv)

### 2.3. Khung UART và định lượng sai số baud

UART nghỉ ở mức 1 và bắt đầu bằng bit start mức 0. Dữ liệu phát LSB trước, sau đó là parity nếu bật và một hoặc hai bit stop mức 1. Tích Descartes của bốn độ dài dữ liệu, ba chế độ parity và hai cấu hình stop tạo ra 24 dạng khung. Với `CFG=0x03`, cấu hình là 8N1. Bản reset `CFG=0` tương ứng 5N1, còn `BAUD=0x900D` đặt tốc độ gần 115.200 baud ở 25 MHz. [Mã hóa cấu hình trong testbench](sim/public-tests/tb/tb_pkg.sv) · [RTL TX](rtl/uart_tx.v) · [RTL RX](rtl/uart_rx.v)

Đặt $f_{pclk}=25\,000\,000$ Hz và $B$ là baud yêu cầu. Vì một bit gồm 16 tick, bộ chia lý tưởng là $D_\mathrm{ideal}=f_{pclk}/(16B)$. Tính $N=\operatorname{round}(16D_\mathrm{ideal})$, $I=\lfloor N/16\rfloor$, $F=N\bmod16$. Mã thanh ghi là $(F\ll12)\mathbin{\vert}I$. Bộ chia thực là $D=I+F/16$, baud trung bình là $B_\mathrm{thực}=f_{pclk}/N$, và sai số tương đối là $100(B_\mathrm{thực}/B-1)\%$. Khoảng cách hai tick có thể là $I$ hoặc $I+1$ chu kỳ clock tùy carry, tổng trên 16 khoảng tick là $16I+F$. [Mô hình bộ chia](taiLieu/HD-APB-UART-tuong-tac.html#baud) · [RTL bộ tạo baud](rtl/baud_gen.v)

| Baud yêu cầu | $I$ | $F$ | BAUD | Chu kỳ clock/bit | Baud tính được | Sai số (%) |
| ---: | ---: | ---: | --- | ---: | ---: | ---: |
| 2.400 | 651 | 1 | `0x128B` | 10417 | 2399,923 | −0,00320 |
| 4.800 | 325 | 8 | `0x8145` | 5208 | 4800,307 | +0,00640 |
| 9.600 | 162 | 12 | `0xC0A2` | 2604 | 9600,614 | +0,00640 |
| 19.200 | 81 | 6 | `0x6051` | 1302 | 19201,229 | +0,00640 |
| 38.400 | 40 | 11 | `0xB028` | 651 | 38402,458 | +0,00640 |
| 57.600 | 27 | 2 | `0x201B` | 434 | 57603,687 | +0,00640 |
| 115.200 | 13 | 9 | `0x900D` | 217 | 115207,373 | +0,00640 |

Bảng được tính từ $f_{pclk}$ danh định và đối chiếu với toàn bộ bảy hằng `BAUD_REG` tương ứng. Sai số ở đây là sai số lượng tử của bộ chia, tách với dung sai clock nguồn, độ lệch baud của thiết bị bên ngoài và sai lệch thời điểm lấy mẫu trong RX. Nhóm kiểm chức năng các tổ hợp baud và định dạng khung riêng trong G3. [Hằng số testbench](sim/public-tests/tb/tb_pkg.sv) · [Quét TX](sim/public-tests/tb/tests/t_d3_01.sv) · [Quét RX](sim/public-tests/tb/tests/t_d4_02.sv)

## Chương 3. G2 — Kiến trúc RTL

### 3.1. Phân cấp và luồng tín hiệu

| Khối | Vai trò | Tín hiệu chính |
| --- | --- | --- |
| [`tt_um_hust_apb_uart`](rtl/tt_um_hust_apb_uart.v) | Top vật lý, nối cầu SPI với lõi và ánh xạ chân Tiny Tapeout. | `clk` đi vào `pclk`, `rst_n` đi vào `presetn`, các bus APB là dây nội bộ. |
| [`spi2apb`](rtl/spi2apb.v) | Giải mã khung SPI và phát giao dịch APB. | `CS_n/SCLK/MOSI/MISO`, `psel/penable/pwrite/paddr/pwdata/prdata/pslverr`. |
| [`apb_uart`](rtl/apb_uart.v) | Top logic của lõi, kết nối APB, thanh ghi, baud, TX và RX. | `start_tx`, `soft_rst`, `baud_reload`, `tick`, `cfg`, `rx_valid`. |
| [`apb_slave`](rtl/apb_slave.v) và [`apb_regs`](rtl/apb_regs.v) | Kiểm tra giao dịch, giải mã và lưu dữ liệu/cấu hình. | `reg_sel`, `reg_wr_en`, `reg_rd_en`, `reg_wstrb` và `reg_rdata`. |
| [`baud_gen`](rtl/baud_gen.v) | Bộ đếm và bộ tích lũy phần phân số. | `div_int`, `div_frac`, `tick`. Xung `tick` là enable trong miền `pclk`. |
| [`uart_tx`](rtl/uart_tx.v), [`tx_controller`](rtl/tx_controller.v), [`tx_datapath`](rtl/tx_datapath.v) | Bộ phát tách FSM và datapath. | `load_data`, `next_tx`, `bit_done`, `tx_done` và `cts_n`. |
| [`uart_rx`](rtl/uart_rx.v), [`rx_controller`](rtl/rx_controller.v), [`rx_datapath`](rtl/rx_datapath.v) | Bộ thu tách FSM và datapath. | `start_edge`, `start_sample`, `bit_sample`, `sample_stop`, `rx_valid`, `rx_busy` và cờ lỗi. |

Trong một thao tác phát, host ghi `CFG/BAUD`, ghi `TXDATA` và đặt `CTRL.start_tx`. Đường điều khiển đi từ APB đến thanh ghi, qua FSM phát và đến thanh ghi đầu ra `tx`. Đường nhận đi từ cổng `rx` qua đồng bộ, lấy mẫu, ghép byte và kiểm lỗi. Xung `rx_valid` chuyển kết quả sang `apb_regs`. Host đọc `STAT` và `RXDATA` qua APB. Wrapper định tuyến thêm `tx_done`, `rx_done`, `parity_err` ra chân để quan sát cùng `irq`. [Phân cấp RTL](rtl/apb_uart.v) · [Wrapper](rtl/tt_um_hust_apb_uart.v)

### 3.2. Bộ phát TX

FSM có chuỗi trạng thái `IDLE → WAIT_CTS → START → DATA → PARITY (nếu bật) → STOP → IDLE`. `load_data` chỉ lên khi có yêu cầu phát hợp lệ, TX rảnh và TX được cho phép. Data và parity được chốt khi nhận lệnh. `cts_n` qua hai tầng đồng bộ. START chỉ bắt đầu tại tick khi CTS đã xuống thấp. Khi khung đã bắt đầu, FSM hoàn thành khung theo cấu hình hiện tại dù CTS đổi mức. `tx_done` lên khi FSM trở về IDLE sau stop cuối. [Controller TX](rtl/tx_controller.v) · [Kiểm CTS](sim/public-tests/tb/tests/t_p3_3.sv)

Datapath lưu `data_latched`, `parity_bit`, `tick_cnt`, `bit_idx` và `first_stop_done`. Mặt nạ dữ liệu ngăn các bit nằm ngoài độ dài khung tham gia XOR parity. `bit_done=tick && (tick_cnt==15)` đánh dấu biên bit. Datapath đưa bit đầu, bit kế tiếp và cờ bit cuối cho FSM. FSM trả `next_tx` để chốt đầu ra theo `pclk`. [Datapath TX](rtl/tx_datapath.v) · [Sơ đồ TX datapath và TX controller](Diagram/APB_UART.drawio)

### 3.3. Bộ thu RX

RX qua hai flip-flop trước khi dùng. Datapath phát hiện cạnh xuống dựa trên cặp mẫu ở các tick liên tiếp. FSM chạy `IDLE → START_CHECK → DATA → PARITY (nếu bật) → STOP → IDLE`. `START_CHECK` kiểm tra RX còn thấp ở mốc xác nhận start. **RTL cuối dùng điều kiện `tick_cnt==6`** cho `start_sample` để bù pha phát hiện cạnh theo tick. Các mốc lấy mẫu tiếp theo dùng `tick_cnt==15`. Nội dung thuyết minh nên ghi đúng điều kiện RTL và diễn giải độ lệch pha của phát hiện start. [Datapath RX](rtl/rx_datapath.v) · [FSM RX](rtl/rx_controller.v)

Các bit được chốt theo chỉ số tăng dần. Parity được đối chiếu bằng XOR, còn `rx_frame_err` được tích lũy nếu một stop bit lấy mẫu ở mức thấp. Ở stop cuối, datapath phát xung `rx_valid` một chu kỳ. `uart_rx` xuất `rx_busy=frame_busy || rx_valid` để giữ trạng thái bận đến cạnh mà `apb_regs` thực sự chốt byte và đặt `rx_done`. Sau đó host có thể đọc `RXDATA` hoặc xử lý ngắt. [Wrapper RX](rtl/uart_rx.v) · [Chốt byte và cờ RX](rtl/apb_regs.v)

### 3.4. Bộ tạo tick và cầu SPI

`baud_gen` tính tổng 5 bit của accumulator 4 bit và `div_frac`. Carry chọn độ dài khoảng tick bằng `div_int+1`, phần thấp trở thành accumulator cho khoảng sau. `cnt` là bộ đếm 12 bit, so với độ dài khoảng trừ một. Reset và ghi BAUD hợp lệ khởi tạo lại pha đếm. Bộ tạo baud, TX, RX và SPI cùng chạy theo `pclk`. [RTL bộ tạo baud](rtl/baud_gen.v)

Cầu dùng **SPI mode 0**, MSB trước, một khung **56 bit**. B0 mang `cmd[7]` đọc/ghi và `cmd[3:0]` chỉ số thanh ghi. B1 là turnaround. B2–B5 là dữ liệu 32 bit, chiều MOSI với ghi hoặc MISO với đọc. B6 trả trạng thái, bit 1 là `cmd_err` và bit 0 là lỗi APB đã chốt. Các bit dự phòng `cmd[6:4]` phải bằng 0 để khởi tạo APB. `paddr` lấy từ chỉ số thanh ghi nhân bốn. Cầu phát yêu cầu đọc ở cạnh lên SPI thứ 8 và ghi ở cạnh thứ 48. FSM APB chạy `APB_IDLE → APB_SETUP → APB_ACCESS`, chốt kết quả khi thấy `pready`. [Giao thức SPI của đồ án](taiLieu/HD-APB-UART-tuong-tac.html#spi) · [RTL cầu SPI](rtl/spi2apb.v)

`CS_n`, `SCLK` và `MOSI` qua hai tầng đồng bộ và cạnh SCLK được phát hiện trong miền `pclk`. Cầu chốt bit MISO theo cạnh xuống SCLK đã đồng bộ. MISO còn được chặn trực tiếp bởi CS tại pin để về 0 khi bỏ chọn. Giới hạn SCLK **2,5 MHz** ở pclk 25 MHz là điều kiện thiết kế trong hướng dẫn và cấu hình thử. Phần timing board cần ngân sách riêng khi có phần cứng cụ thể. [RTL đồng bộ và MISO](rtl/spi2apb.v) · [Testbench SPI](sim/tb/tb_spi2apb.v) · [Testbench tích hợp](sim/tb/tb_tt_um_hust_apb_uart.v)

| Chân wrapper | Chức năng theo RTL |
| --- | --- |
| `ui_in[0]`, `ui_in[1]` | UART `rx`, `cts_n`. |
| `ui_in[2]`, `ui_in[3]`, `ui_in[4]` | SPI CS_n, SCLK, MOSI. |
| `uo_out[0]` đến `uo_out[2]` | TX, RTS_n, MISO. |
| `uo_out[3]` đến `uo_out[6]` | `tx_done`, `rx_done`, `parity_err`, `irq`. |
| `uo_out[7]`, `uio_out`, `uio_oe` | Buộc 0. `ena`, `uio_in` và `ui_in[7:5]` nằm ngoài logic chức năng. |

Nguồn bảng chân là RTL wrapper và hướng dẫn chân Tiny Tapeout của đồ án. [Khai báo và ánh xạ cổng](rtl/tt_um_hust_apb_uart.v) · [Hướng dẫn chân](taiLieu/HD-APB-UART-tuong-tac.html)

### 3.5. Lint và kiểm tra latch

Nhóm chạy Verilator 5.032 với `--lint-only -Wall --top-module apb_uart` cho lõi, thu được exit code 0 và 0 dòng cảnh báo trong log đã lưu. Yosys chạy `hierarchy -check` và `proc`, sau đó đếm các kiểu latch và `select -assert-none`. Kết quả là **0 objects**. Báo cáo CI wrapper dùng Verilator 5.044, ghi **0 lỗi, 3 cảnh báo `UNUSEDSIGNAL`** cho `ena`, `uio_in` và `ui_in[7:5]`. Nhóm đã xem xét bản thử gom các chân không dùng vào một dây để kiểm lint, sau đó giữ nguyên RTL của commit đã sinh GDS #3. [Verilator lõi](build/lint/verilator.log) · [Kiểm tra latch](build/lint/check_latch.ys) · [Kết quả Yosys](build/lint/yosys_proc.log) · [Log CI wrapper](<G7 Result/GDS_3/runs/wokwi/01-verilator-lint/verilator-lint.log>) · [Phân tích cảnh báo](<G7 Result/summary.md#ba-cảnh-báo-lint>)

## Chương 4. G3 — Kiểm chứng RTL và các vòng gỡ lỗi

### 4.1. Môi trường và kế hoạch kiểm chứng

Testbench của học phần biên dịch bằng SystemVerilog và dùng `tb_top` với `pclk` 25 MHz. DUT được nối theo tên qua 16 cổng gốc. `apb_master` làm chủ giao dịch, `reg_model` dự đoán dữ liệu và lỗi của thanh ghi, `uart_ext_tx` tạo khung vào và `uart_ext_rx` giải mã khung ra theo thời gian bit. Scoreboard đối chiếu kết quả, còn `checker.sv` giám sát các điều kiện cấp giao diện như `pready`, `pslverr`, reset, mức RTS và trình tự APB. Bộ H được phân phối dưới dạng package mã hóa, dùng qua filelist riêng `files_hidden.f`. Kết luận về một ca H lấy từ transcript và tín hiệu được quan sát. [Khung testbench](sim/public-tests/README.md) · [Top testbench](sim/public-tests/tb/tb_top.sv) · [Checker](sim/public-tests/tb/checker.sv) · [Filelist mã hóa](sim/public-tests/files_hidden.f)

| Ca public | Nội dung chính |
| --- | --- |
| P1.1, P1.2, P1.3 | Reset cổng và thanh ghi, đọc/ghi byte lane. |
| P2.1, P2.2, P2.3 | Địa chỉ lỗi, thao tác TX khi bận, bộ chia có phần nguyên bằng 0. |
| P3.1–P3.4 | Dữ liệu/parity TX, thời điểm TX done, CTS và reset mềm trong phát. |
| P4.1–P4.5 | RX bình thường, loại xung thấp ngắn, lỗi parity, lỗi stop và xóa cờ khi đọc RXDATA. |
| P5.1, P5.2 | Overrun, giữ byte cũ và điều khiển RTS. |
| P6.1, P6.2 | Ngắt theo IER và trạng thái sau reset mềm. |
| P7.1 | Song công 100 ký tự mỗi chiều ở 8N1/115.200 baud. |

Nguồn bảng là danh sách suite và mô tả hành vi từng test. [Danh sách public](sim/public-tests/suites/public.txt) · [Testplan theo yêu cầu](sim/testplan.md) · [Đặc tả bài P7.1](sim/public-tests/tb/tests/t_p7_1.sv)

| Ca của đội | Mục đích tăng độ phủ |
| --- | --- |
| D1.01 | Bit dự phòng, mặt nạ thanh ghi, ghi riêng byte BAUD. |
| D2.01 | Strobe và lỗi khi ghi các thanh ghi chỉ đọc hoặc khi TX/RX đang bận. |
| D3.01 | 24 dạng khung × 7 baud, kiểm dữ liệu và thời gian bit TX. |
| D4.01 | Quan sát chuyển `rx_busy`/`rx_done` trong cửa sổ nhận ở 8N1/9.600 và 8E2/115.200. |
| D4.02 | 24 dạng khung × 7 baud × 3 độ lệch (−2%, 0%, +2%), kiểm byte và cờ RX. |
| D4.03 | Tắt RX bằng `rx_dis` khi RX vừa thấy cạnh start, trước mốc kiểm giữa bit start, rồi bật lại và nhận đúng. Thêm ngày 13/12/2026. |
| D5.01 | Lỗi parity, overrun, RTS, IRQ và phục hồi sau đọc dữ liệu. |
| D6.01 | Reset mềm ưu tiên khi TX chờ CTS, sau đó thử phát lại. |
| D6.02 | Reset mềm giữa khung: TX ở bit start và bit parity, RX ở bit dữ liệu và bit parity. Thêm ngày 13/12/2026. |
| D7.01 | Song công 1.000 byte mỗi chiều ở 8O2/115.200, điều khiển luồng qua CTS/RTS. |

Các mã nhóm G trong bảng testplan phân loại chức năng của test. Các chương G1–G9 của báo cáo theo các mốc triển khai. [Chi tiết ca đội](sim/testplan.md#test-của-đội) · [Danh sách suite doi](sim/public-tests/suites/doi.txt)

Các testbench riêng cũng được dùng để chẩn đoán theo khối khi phát triển. Artifact đã lưu ghi 194 checks cho lõi, 45 khung cho test bộ thu và 87 giao dịch APB hoàn tất cho test cầu SPI. Ngoài ra có log PASS riêng cho bộ tạo baud, TX và thanh ghi. Các lượt testbench riêng bổ sung bằng chứng chức năng và được trình bày theo đúng phạm vi artifact. [Log test lõi](build/sim/coverage/tb_apb_uart.log) · [Log RX](build/sim/coverage/tb_uart_rx.log) · [Log cầu SPI](build/sim/coverage/tb_spi2apb.log) · [Log bộ tạo baud](build/sim/coverage/tb_baud_gen.log)

### 4.2. Gỡ lỗi H4.28 và xác nhận lại RX

1. **Quan sát lỗi.** Lượt debug của `H4.28` ghi **50.711 checks, 6 lỗi**. Có trường hợp `rx_done` đến sau cửa sổ cho phép và có trường hợp ngay trước lần thấy done, lần đọc STAT đã không thấy busy. Log có ví dụ ở 8N1/115.200, 8E2/115.200, 5N1/38.400 và 8N1/9.600. Các mốc là thời gian quan sát qua testbench. [Log fail gốc](build/sim/public-tests/debug-h4.28/H4.28.log#L34) · [VCD chẩn đoán](build/sim/public-tests/debug-h4.28/rx_timing.vcd)
2. **Khoanh vùng.** Dạng sóng so sánh `sample_stop`, `rx_valid`, `rx_busy` và `rx_done` với clock và pha đọc APB. FSM RX có thể trở về IDLE tại cạnh phát `rx_valid`. Khối thanh ghi chốt byte theo `rx_valid` ở cạnh sau, tạo một chu kỳ giữa lúc busy hạ và lúc done lên. Pha phát hiện start theo tick cũng góp phần làm thời điểm hoàn thành muộn ở một số cấu hình. [Tín hiệu đã ghi trong VCD](build/sim/public-tests/debug-h4.28/H4.28.log#L31) · [RTL FSM RX](rtl/rx_controller.v) · [Chốt RXDATA](rtl/apb_regs.v)
3. **Xử lý.** Bản RTL giữ busy qua khoảng giao nhận bằng `frame_busy || rx_valid`. Datapath đưa mốc xác nhận start sớm một tick, dùng `tick_cnt==6`. Một thay đổi điều chỉnh thời điểm kết thúc khung. Thay đổi còn lại giữ đúng trạng thái busy trong chu kỳ giao nhận nội bộ. Sau sửa, `H4.28` đạt **50.363 checks, 0 lỗi**. Ca `D4.01` của đội kiểm lại cửa sổ timing qua cổng APB với test đọc được. [Điều kiện busy](rtl/uart_rx.v) · [Mốc lấy mẫu](rtl/rx_datapath.v) · [H4.28 PASS](build/sim/public-tests/hidden/H4.28.transcript) · [Ca D4.01](sim/public-tests/tb/tests/t_d4_01.sv)
4. **Hồi quy và tích hợp.** Nhóm chạy lại 20 public và 108 hidden trên RTL lõi đã sửa. Sau đó nhóm thêm wrapper, đưa các cờ TX done, RX done và parity error ra chân, rồi chạy public và suite của đội. Artifact còn ghi một lần kiểm `H4.28` riêng sau tích hợp. Lượt riêng này chỉ xác nhận ca đại diện. [CSV public gốc](build/sim/public-tests/public/summary.csv) · [CSV hidden gốc](build/sim/public-tests/hidden/summary.csv) · [H4.28 sau tích hợp](build/sim/wrapper/hidden/H4.28.transcript) · [Hồi quy sau tích hợp](build/sim/doi/summary.csv)

Nhóm hiệu chỉnh testbench của đội và chạy lại `D2.01` và `D4.02` trước khi chốt 28 ca PASS của lượt 27/11/2026, rồi hợp nhất lại coverage. Ngày 13/12/2026, sau khi đọc báo cáo độ phủ, nhóm thêm `D4.03` và `D6.02` để phủ các bin còn tới được, nâng suite `doi` lên 30 ca. Các thử nghiệm mutation được thực hiện trên bản sao RTL. Chúng xác nhận các ca có khả năng phát hiện sai khác như bỏ carry của BAUD, sai giá trị reset, bỏ kiểm stop thứ hai hoặc bỏ mặt nạ IER. Cả tám mutant thử tại chỗ đều bị ca tương ứng phát hiện. Điểm mutation chính thức cần bộ mutant của ban tổ chức. [Lịch sử kết quả doi](sim/testplan.md#kết-quả-lần-chạy-ngày-27112026) · [CSV mutation](build/sim/doi/mutations/summary.csv)

### 4.3. Kết quả, coverage và provenance

| Bằng chứng | Cấu hình và phạm vi | Kết quả |
| --- | --- | --- |
| Hồi quy chạy lại trên RTL cuối | Questa Starter 2025.2 với `-nocvg`, ngày 13/12/2026, seed 1, 7 và 2026, chạy bằng `bash scripts/run_all.sh g3`. Script ghi SHA-256 của `rtl/` trước và sau lượt, báo lỗi nếu RTL đổi giữa chừng. | 60/60 public, 90/90 `doi` (20 public + 10 ca đội), 324/324 hidden, 7/7 testbench khối. Tự kiểm khung trên stub rỗng FAIL đúng như mong đợi. [Tổng hợp](build/run_all/SUMMARY.md) · [Manifest RTL](build/run_all/rtl_sha256.txt) · [CSV public](build/run_all/g3/public/summary.csv) · [CSV doi](build/run_all/g3/doi/summary.csv) · [CSV hidden](build/run_all/g3/hidden/summary.csv) |
| Hồi quy gốc | Questa Starter 2025.2, ngày 27/11/2026, seed 1, RTL trước tích hợp wrapper. Manifest lấy trước compile và được đối chiếu lại trong lượt. | 20/20 public và 108/108 hidden, tổng 128/128. [Manifest](build/sim/public-tests/rtl_sha256.csv) · [Public](build/sim/public-tests/public/summary.csv) · [Hidden](build/sim/public-tests/hidden/summary.csv) |
| Hồi quy RTL sau tích hợp | Questa Starter 2025.2, ngày 27/11/2026, seed 1, `files.f` và `rtl/*.v`. Đối chiếu các log/UCDB public, trình tự compile và số dòng coverage. Lượt này thiếu hash riêng tại thời điểm compile. | 20/20 public, 8/8 ca đội. [Log đại diện](build/sim/doi/P1.1.transcript) · [CSV 28 ca](build/sim/doi/summary.csv) |
| Mô phỏng tích hợp RTL | `tb_tt_um_hust_apb_uart` kiểm reset, truy cập thanh ghi qua SPI, lỗi địa chỉ/lệnh, TX/CTS, RX, parity, RTS và IRQ. | 56 checks PASS. [Log wrapper](build/sim/wrapper/tb_tt_um_hust_apb_uart.transcript) · [Testbench](sim/tb/tb_tt_um_hust_apb_uart.v) |

| Chỉ số coverage trên RTL lõi | Bin đã phủ/tổng | Tỷ lệ |
| --- | ---: | ---: |
| Statement | 205/207 | 99,03% |
| Branch | 152/154 | 98,70% |
| FSM state được công cụ nhận diện | 11/11 | 100% |
| FSM transition được công cụ nhận diện | 20/20 | 100% |

Coverage lấy từ UCDB hợp nhất của suite `doi` ở lượt 13/12/2026, ba seed, lọc theo các design unit RTL lõi và loại bin testbench. Hai statement và hai branch chưa phủ là nhánh `default` của FSM TX và FSM RX. Thanh ghi trạng thái chỉ nhận mã hợp lệ nên hai nhánh này không thể tới. Lượt 27/11/2026 đạt 98,55% statement và 98,05% branch. Phần thiếu khi đó gồm tình huống đổi `rx_dis` lúc RX xác nhận start và các chuyển về IDLE do `soft_rst`, nay được `D4.03` và `D6.02` phủ. Giá trị 100% FSM là tỷ lệ trạng thái và chuyển trạng thái được nhận diện và đã thăm. [Số liệu coverage](build/run_all/g3/doi/coverage_rtl_totals.csv) · [Báo cáo coverage](build/run_all/g3/doi/cov_summary.txt) · [Nhánh default của TX](rtl/tx_controller.v#L133) · [Nhánh default của RX](rtl/rx_controller.v#L76) · [Coverage lượt 27/11](build/sim/doi/coverage_rtl_totals.csv)

Audit trước khi dàn báo cáo chỉ ra trong 11 file có mặt ở cả hai manifest, chỉ `apb_regs.v` và `apb_uart.v` thay đổi. `apb_regs` đưa hai cờ nội bộ `rx_done` và `parity_err` ra cổng. `apb_uart` đưa wire `tx_done` ra cổng và nối hai cờ còn lại từ khối thanh ghi. Logic cập nhật cờ và các cổng APB/UART gốc giữ nguyên. Bản stdout, CSV và testbench wrapper bổ sung kiểm chứng trực tiếp cho các cờ mới. [Bảng hash G3–GDS #3](README.md#provenance-g3g4) · [Manifest bản cuối](build/sta/rtl_sha256.csv)

| Tệp | SHA-256 RTL G3 trước tích hợp | SHA-256 nguồn trong GDS #3 |
| --- | --- | --- |
| `apb_regs.v` | `E6133F5798FB98AE2D4453DDAFF1C310AF72E41ABAC1305364D41C38E1C34C8F` | `E0F4CBD18C9D1834C858C11B03F93833418D3DC355EF0D11E8BE0590C7FCF8E3` |
| `apb_uart.v` | `824B22288533951B811FEEED58C55A636786D9379306848E5B3C6F8C2090C131` | `CD78D7F16C60D73F2BD1CBA9701403CB257EE044BCD4DD20A8CB7DAB2920749D` |

Các hash trên tính từ byte gốc của từng phiên bản. Bản nguồn GDS #3 dùng LF và khớp nội dung bản cuối trong workspace sau khi chuẩn hóa dấu xuống dòng. [Manifest G3](build/sim/public-tests/rtl_sha256.csv) · [Nguồn GDS #3](<G7 Result/GDS_3/src/>)

**Phạm vi G3.** Hướng dẫn Bước 8 nêu sản phẩm là CSV bộ H trên RTL cuối cùng. Lượt 13/12/2026 đáp ứng yêu cầu này với đủ 108 ca H ở ba seed trên RTL cuối, cùng manifest SHA-256 của RTL. Ban chấm chạy bộ H với seed riêng, nên ba seed của nhóm là bằng chứng hồi quy, không thay cho lượt chấm. Questa Starter không có license covergroup, nên hồ sơ có độ phủ code nhưng không có độ phủ chức năng. Bộ 128/128 ngày 27/11/2026 được giữ làm bằng chứng của revision trước tích hợp. [CSV bộ H trên RTL cuối](build/run_all/g3/hidden/summary.csv) · [Yêu cầu về bộ H](taiLieu/HD-testplan-testbench.html#b8)

## Chương 5. G4 — Tổng hợp và kiểm chứng netlist

Lượt tổng hợp chính chạy lại ngày 13/12/2026 bằng `bash scripts/run_all.sh g4`, dùng `synth.tcl` của gói đề với **Yosys 0.71**. Script đọc Liberty `sky130_fd_sc_hd__tt_025C_1v80` và chạy `synth -flatten`. Flip-flop được ánh xạ bằng `dfflibmap`, logic tổ hợp bằng `abc`, cả hai bỏ qua **236 ô dont_use** theo danh sách của LibreLane. Sau đó script buộc hằng bằng `conb_1` và kết thúc bằng `check -assert`. Netlist có **640 ô**, gồm 631 ô chuẩn và 9 đối tượng `$scopeinfo` không có diện tích. Trong đó có **120 flip-flop** (106 `dfrtp_2` và 14 `dfstp_2`), tổng diện tích **7.831,26 µm²**. Số `dfstp` khớp số bit có giá trị reset bằng 1 trong RTL. Yosys mã hóa lại hai FSM sang one-hot: TX dùng 6 flip-flop, RX dùng 5 flip-flop. [Script tổng hợp](sim/public-tests/sta/synth.tcl) · [Thống kê ô](build/run_all/g4/apb_uart.stat.txt) · [Log Yosys](build/run_all/g4/synth_apb_uart.log) · [Netlist](build/run_all/g4/apb_uart.v)

Top của netlist là lõi APB4-UART, nên `tb_top` và filelist public của thầy được giữ nguyên để kiểm tra chức năng sau tổng hợp. Netlist chạy với mô hình ô Sky130 ở chế độ `FUNCTIONAL` và `UNIT_DELAY=#1` trên Questa Starter 2025.2. 20 ca P ở seed 1 đạt **20/20 PASS**. Đây là mô phỏng chức năng của netlist đã ánh xạ thư viện, chưa có timing thật. [Kết quả mô phỏng](build/run_all/g4/gate/summary.csv) · [Tổng hợp](build/run_all/SUMMARY.md)

Thứ tự đọc file nguồn ảnh hưởng tới kết quả `abc`. Đọc theo thứ tự filelist lõi `RTL_CORE` cho netlist trùng từng byte giữa các lượt. Đọc theo thứ tự chữ cái cho 639 ô và 7.818,75 µm². Báo cáo dùng thứ tự của script. [Thứ tự file lõi](scripts/env.sh)

Lượt ban đầu dùng **Yosys 0.52** với `synth -top apb_uart` tổng quát. Lượt này chưa ánh xạ thư viện Sky130, đã qua `check -assert` và cũng đạt **20/20 PASS** trên 20 ca P. Lượt được giữ làm lịch sử. [Script lượt đầu](build/sim/netlist/synth.ys) · [Log Yosys lượt đầu](build/sim/netlist/yosys.log) · [Kết quả lượt đầu](build/sim/netlist/tests/summary.csv)

Lượt gốc đưa `apb_uart_netlist.v` vào cùng `files.f` với `vlog -sv -mfcu`. Sau khi chuẩn hóa thư mục kết quả, việc tái tạo netlist bằng cùng quy trình cho SHA-256 trùng trước/sau và khớp netlist hiện có. Chuỗi đối chiếu này giải thích vì sao file netlist hiện tại có timestamp sau thư mục test nhưng vẫn gắn được với lượt 20/20. SHA-256 đã xác minh là `453D7865A5F7D24A3064B0024CFA9B77BAE9D3D6553889249F7A750978A50B23`. [Netlist G4](build/sim/netlist/apb_uart_netlist.v) · [Provenance lưu trong README](README.md#provenance-g3g4)

## Chương 6. G5 — Phạm vi DFT

Kế hoạch học phần xếp DFT vào phần cộng điểm. Thiết kế đã chốt chưa triển khai scan chain, scan enable, ATPG, BIST hoặc đánh giá fault coverage. Trong wrapper, chân dự phòng `uo_out[7]` buộc 0 và các cổng hai chiều không được bật. Sign-off đồ án ghi DFT ngoài phạm vi triển khai. Nếu cần DFT trong một đợt chế tạo, việc chọn chuỗi scan, điểm quan sát/điều khiển và bằng chứng ATPG thuộc một vòng triển khai riêng. [Lịch G1–G9](taiLieu/HD-APB-UART-tuong-tac.html#tong-quan) · [RTL wrapper](rtl/tt_um_hust_apb_uart.v)

## Chương 7. G6 — STA trước route và formal equivalence

### 7.1. Tổng hợp ánh xạ và SDC

G6 dùng top wrapper, thực hiện ánh xạ Yosys 0.52 sang `sky130_fd_sc_hd` corner TT bằng `dfflibmap` và `abc`, loại 236 ô trong danh sách hạn chế. Netlist B6 có **807 ô Sky130**, gồm **202 flip-flop**, diện tích cell **11.038,0864 µm²**. Báo cáo Yosys còn đếm 11 đối tượng metadata `$scopeinfo` trong thống kê RTLIL. OpenSTA 2.7.0 phân tích netlist với Liberty TT/SS/FF, clock lý tưởng và chưa có SPEF. [Báo cáo G6](build/sta/summary.md) · [Script ánh xạ](sim/public-tests/sta/synth.tcl) · [Log G6](build/sta/sta_run.log)

| Ràng buộc | Giá trị G6 |
| --- | --- |
| Clock và thời gian chuyển mức clock | `clk` chu kỳ 40 ns, clock transition 0,15 ns. |
| Clock uncertainty | 0,25 ns cho setup và hold. |
| I/O | Input delay và output delay 8 ns theo clock, driver vào `inv_2` và tải đầu ra 0,0334 pF. |
| Timing derate | 0,95 early và 1,05 late. |
| Giới hạn DRV | Max transition 0,75 ns, max capacitance 0,20 pF, max fanout 10. |

SDC là mô hình thời gian và môi trường phân tích. Trước CTS, clock lý tưởng và uncertainty cung cấp một phần biên dự phòng. Sau CTS, STA dùng clock propagated và ký sinh trích xuất, vẫn giữ uncertainty theo cấu hình đã chốt. [SDC trước route](sim/public-tests/sta/tt_wrapper.sdc) · [SDC sau route](<G7 Result/GDS_3/runs/wokwi/final/sdc/tt_um_hust_apb_uart.sdc>)

### 7.2. Đọc báo cáo và xử lý hold FF

Setup yêu cầu dữ liệu đến trước hạn tại cạnh capture, với $slack_\mathrm{setup}=t_\mathrm{required}-t_\mathrm{arrival}$. Hold yêu cầu dữ liệu cũ duy trì đủ lâu, với $slack_\mathrm{hold}=t_\mathrm{arrival}-t_\mathrm{required}$. Clock latency/skew, clock uncertainty, thời gian clock-to-Q, trễ logic và đặc tính setup/hold của cell cùng xuất hiện trong phép tính. WS là slack nhỏ nhất được ghi nhận. TNS tổng hợp phần slack âm. [Phương trình STA](taiLieu/HD-STA.html#s1)

| Corner B6 | Setup WS (ns) | Setup TNS (ns) | Hold WS (ns) | Hold TNS (ns) |
| --- | ---: | ---: | ---: | ---: |
| TT 25 °C, 1,80 V | +23,2461 | 0 | +0,0958 | 0 |
| SS 100 °C, 1,60 V | +22,0693 | 0 | +0,4235 | 0 |
| FF −40 °C, 1,95 V | +23,4001 | 0 | −0,0207 | −0,0891 |

Nguồn bảng là ba báo cáo OpenSTA trên cùng netlist B6. [TT](build/sta/teacher_sta/out/tt/summary.txt) · [SS](build/sta/teacher_sta/out/ss/summary.txt) · [FF](build/sta/teacher_sta/out/ff/summary.txt)

Đường setup B6 tại SS đi từ `rst_n` đến `_1323_/D`, flip-flop chốt `uart_tx.tx`. Dữ liệu đến **17,5336 ns**, hạn **39,6029 ns**, WS **+22,0693 ns**. Đường FF hold `_1230_/Q → _1231_/D` nằm giữa hai tầng đồng bộ CS của SPI. Arrival **0,2345 ns**, required **0,2552 ns** và slack **−0,0207 ns**. Năm đường hold âm nằm giữa các tầng đồng bộ RX, CTS, SPI CS/SCLK/MOSI. Nhóm đưa các đường này vào đối chiếu sau physical design. Kết quả B6 định hướng kiểm tra trước route, còn tiêu chí timing cuối lấy từ G7 sau route. [Đường setup](build/sta/teacher_sta/out/ss/setup.rpt) · [Đường hold](build/sta/teacher_sta/out/ff/hold.rpt) · [Hướng dẫn lấy số](taiLieu/HD-STA.html#s7)

### 7.3. Chứng minh tương đương EQY

EQY v0.54 dùng RTL wrapper làm gold và netlist B6 cùng mô hình chức năng Liberty TT làm gate. Cấu hình flatten, ghép chân và tín hiệu trạng thái giữa hai thiết kế, rồi chia bài toán thành 33 phân vùng. Các chiến lược gồm SAT và SBY/ABC PDR cho phân vùng cần chứng minh sâu hơn như `div_frac`. Log kết thúc bằng **DONE (PASS, rc=0)**. Netlist dùng trong phép chứng minh có SHA-256 `c7dec3a1876e54d12ce663cadb56f0ef1309301a7c61e2cb299e69aa729bf676`. Nhóm còn chạy mô phỏng chức năng wrapper trên netlist B6 với mô hình `FUNCTIONAL`, `UNIT_DELAY=0` và đạt 56 checks. [Cấu hình EQY](build/sta/wrapper_final.eqy) · [Log EQY](build/sta/eqy.log) · [Hash B6](build/sta/wrapper_netlist.sha256) · [Log mô phỏng B6](build/sta/mapped_wrapper_sim/mapped.log)

Phạm vi EQY kết thúc ở netlist B6. Trong flow GDS #3, bước `Yosys.EQY` bị tắt. Các bằng chứng nối tiếp cho wrapper sau route là kết quả GLS, STA và LVS trong phạm vi tương ứng. [Flow GDS #3](<G7 Result/GDS_3/runs/wokwi/flow.log>) · [Báo cáo sign-off](<G7 Result/summary.md#g9--physical-sign-off>)

## Chương 8. G7 — Physical Design của wrapper Tiny Tapeout

### 8.1. Đầu vào và cách triển khai

Nhóm đóng gói wrapper và 12 file RTL của bản cuối cho template Tiny Tapeout, chọn **tile 1×1**, clock **40 ns**, die **161 × 111,52 µm**, PDK **Sky130A** và thư viện **sky130_fd_sc_hd**. Artifact ghi **LibreLane 3.0.14**, Open PDKs revision `8afc8346a57fe1ab7934ba5a6056ea8b43078e71` và synthesis **Yosys 0.62** trong CI. Mục tiêu là tạo layout có thể truy vết tới commit và chứng minh timing theo SDC sau route. [Cấu hình resolved](<G7 Result/GDS_3/runs/wokwi/resolved.json>) · [Phiên bản PDK](<G7 Result/GDS_3/runs/wokwi/pdk.json>) · [Log synthesis](<G7 Result/GDS_3/runs/wokwi/06-yosys-synthesis/yosys-synthesis.log>) · [Thông tin run](<G7 Result/GDS_3/runs/wokwi/final/commit_id.json>)

| Giai đoạn | Thao tác và bằng chứng |
| --- | --- |
| **Synthesis và floorplan** | Ánh xạ logic sang standard cell, áp dụng kích thước tile, khởi tạo rows và đường lưới, bố trí pin và tạo mạng nguồn. Cấu hình lưu `FP_CORE_UTIL=50` và `PL_TARGET_DENSITY_PCT=60`. Hai số là thông số cấu hình. [Floorplan](<G7 Result/GDS_3/runs/wokwi/13-openroad-floorplan/openroad-floorplan.log>) · [Cấu hình](<G7 Result/GDS_3/runs/wokwi/resolved.json>) |
| **Placement** | Global placement tìm vị trí và tối ưu theo ràng buộc. Detailed placement hợp thức hóa vị trí theo rows và site trước CTS. [Log flow](<G7 Result/GDS_3/runs/wokwi/flow.log>) · [Detailed placement](<G7 Result/GDS_3/runs/wokwi/34-openroad-detailedplacement/openroad-detailedplacement.log>) |
| **CTS** | OpenROAD dựng cây clock cho **202 sinks** và log ghi tạo **21 clock buffers** tại bước CTS. [Log CTS](<G7 Result/GDS_3/runs/wokwi/35-openroad-cts/openroad-cts.log>) |
| **Timing repair sau CTS** | Resizer sửa các đường timing ngắn, ghi **155 hold buffers**. Sau route, hold toàn thiết kế chuyển sang dương. [Log repair](<G7 Result/GDS_3/runs/wokwi/37-openroad-resizertimingpostcts/openroad-resizertimingpostcts.log#L57>) · [So sánh B6/G7](<G7 Result/summary.md#sta-b6-trước-cts-và-g7-sau-route>) |
| **Routing và hoàn thiện** | Global route định hướng dây, kiểm và sửa antenna. Detailed route đặt dây/via cụ thể, lặp sửa lỗi routing, rồi fill insertion và RC extraction. Metric cuối `route__drc_errors=0`. [Detailed routing](<G7 Result/GDS_3/runs/wokwi/44-openroad-detailedrouting/openroad-detailedrouting.log>) · [Ký sinh trích xuất](<G7 Result/GDS_3/runs/wokwi/final/spef/>) · [Metrics](<G7 Result/GDS_3/runs/wokwi/final/metrics.json>) |
| **STA và xuất layout** | Clock propagated, đọc SPEF ở min/nom/max, lấy chín tổ hợp RC/PVT. Sau đó stream-out bằng Magic và KLayout, render layout và thực hiện sign-off. [STA sau route](<G7 Result/GDS_3/runs/wokwi/55-openroad-stapostpnr/summary.rpt>) · [GDS cuối](<G7 Result/GDS_3/runs/wokwi/final/gds/tt_um_hust_apb_uart.gds>) · [Ảnh layout](<G7 Result/GDS_3/runs/wokwi/final/render/tt_um_hust_apb_uart.png>) |

### 8.2. Kết quả và đường găng sau route

| Corner RC/PVT | Setup WS (ns) | Hold WS (ns) | Điểm vượt max-slew | Điểm vượt max-fanout |
| --- | ---: | ---: | ---: | ---: |
| `nom_tt_025C_1v80` | +22,8690 | +0,3332 | 11 | 16 |
| `nom_ss_100C_1v60` | +19,6311 | +0,8985 | 94 | 16 |
| `nom_ff_n40C_1v95` | +23,1748 | +0,1212 | 0 | 16 |
| `min_tt_025C_1v80` | +22,8872 | +0,3287 | 11 | 16 |
| `min_ss_100C_1v60` | +20,0228 | +0,8902 | 47 | 16 |
| `min_ff_n40C_1v95` | +23,1870 | **+0,1178** | 0 | 16 |
| `max_tt_025C_1v80` | +22,8531 | +0,3376 | 11 | 16 |
| `max_ss_100C_1v60` | **+19,2976** | +0,9067 | 105 | 16 |
| `max_ff_n40C_1v95` | +23,1630 | +0,1237 | 0 | 16 |

TNS setup và hold bằng 0. Max capacitance có 0 vi phạm ở cả chín corner. `nom_ss` là khóa hướng dẫn dùng để tính $f_\mathrm{est}=1000/(40-19{,}6311)\approx49{,}09$ MHz. Đây là ước lượng từ biên setup của mô hình STA. Tần số triển khai và kiểm chứng của đồ án là 25 MHz. [Metrics theo corner](<G7 Result/GDS_3/runs/wokwi/final/metrics.json>) · [Hướng dẫn lấy kết quả](taiLieu/HD-STA.html#s7)

Tại `max_ss`, đường setup xấu nhất đi từ `rst_n` qua `input1`, cây phân phối reset với `fanout82`, logic tạo `soft_rst` và các bộ đệm như `fanout12`, đến `_1393_/D`, flip-flop chốt `u_apb_uart.u_baud_gen.cnt[6]`. Đường có 17 ô tổ hợp kể cả buffer, với trễ qua `fanout12` khoảng **1,5692 ns**. Arrival **21,195652 ns** gồm input delay, required **40,493221 ns** và slack **+19,297569 ns**. Đường này là đường dữ liệu từ reset qua logic nội bộ tới D. Recovery/removal của các chân reset bất đồng bộ được đọc ở nhóm kiểm riêng. [Đường setup](<G7 Result/GDS_3/runs/wokwi/55-openroad-stapostpnr/max_ss_100C_1v60/max.rpt>) · [Tra endpoint trong netlist](<G7 Result/GDS_3/runs/wokwi/final/nl/tt_um_hust_apb_uart.nl.v>)

Tại `min_ff`, đường hold xấu nhất là `_1235_/Q → _0976_/X → _1235_/D`, phản hồi của `div_int[5]`. Arrival **0,728194 ns**, required **0,610402 ns** và slack **+0,117792 ns**. So với B6, hold FF danh định tăng **0,1419 ns** khi đối chiếu `nom_ff` và worst hold giữa hai pha tăng khoảng **0,1385 ns**. Kết quả phản ánh tổng hợp, placement, CTS, timing repair và SPEF của hai giai đoạn. [Đường hold sau route](<G7 Result/GDS_3/runs/wokwi/55-openroad-stapostpnr/min_ff_n40C_1v95/min.rpt>) · [Bảng đối chiếu](<G7 Result/summary.md#sta-b6-trước-cts-và-g7-sau-route>)

Metrics lưu diện tích die **17.954,7 µm²**, `design__instance__count=2124`, `design__instance__area=16493.3` µm² và `design__instance__area__stdcell=14164.8` µm². Khi trình bày diện tích cần giữ tên metric vì số liệu sau route có phạm vi đếm khác B6. Power report `nom_tt` ghi **3,964392×10⁻⁴ W** với điều kiện mô hình của report. Công suất này là ước lượng công cụ. [Metrics diện tích](<G7 Result/GDS_3/runs/wokwi/final/metrics.json>) · [Power report nom_tt](<G7 Result/GDS_3/runs/wokwi/55-openroad-stapostpnr/nom_tt_025C_1v80/power.rpt>)

## Chương 9. G8 — Mô phỏng gate-level với SDF

### 9.1. Ba bản physical design trong hồ sơ GLS

| Bản triển khai | Top và cấu hình | Phép kiểm |
| --- | --- | --- |
| GDS #3 | Wrapper `tt_um_hust_apb_uart`, 40 ns, cấu hình Tiny Tapeout G7. | Testbench SPI–APB–UART với SDF TT/SS/FF và lượt FF diagnostic trên artifact chuẩn. [GDS #3](<G7 Result/summary.md>) |
| `core` | Lõi `apb_uart`, LibreLane local, 40 ns, `FP_CORE_UTIL=35`, `PL_TARGET_DENSITY_PCT=55`, input delay mặc định min và max cùng 8 ns. | 20 ca public/corner dùng để phát hiện sai khác timing. [Cấu hình core](build/sim/gls-core/config.json) · [CSV ban đầu](build/sim/gls-core/summary.csv) |
| `core_min0` | Cùng RTL lõi và cấu hình cơ bản. Đặt input delay min 0 ns, max 8 ns cho 51 bit tín hiệu APB đồng bộ. `rx`, `cts_n` và `presetn` giữ 8 ns. | Tái triển khai đến post-PNR STA, xuất netlist/SDF mới và chạy 20 public ở ba corner. [Cấu hình min0](build/sim/gls-core/config_min0.json) · [SDC min0](build/sim/gls-core/apb_uart_min0.sdc) |

Ba bản gồm một wrapper và hai lượt lõi. G4 là mô phỏng sau tổng hợp chức năng và B6 là netlist ánh xạ trước route. Bằng chứng CI `gl_test` thuộc bài Cocotb `reset_idle` với model `FUNCTIONAL` và `UNIT_DELAY=#1`, tách với các lượt chạy SDF bằng Questa ở workspace. [Phân biệt các bằng chứng GLS](<G7 Result/summary.md#tiến-độ-g8-g9-và-bàn-giao>) · [Kết quả G8 trong README](README.md#g8--mô-phỏng-gate-level-với-sdf)

### 9.2. Từ kết quả core ban đầu đến nguyên nhân tại P2.1

Trong `core`, audit đối chiếu từng log và CSV. Ba corner có đúng 3, 20 và 2 transcript với dòng testbench PASS. 17 ca TT và 18 ca FF có dòng FAIL của testbench. Do vậy kết quả ban đầu phản ánh sai khác mô phỏng đã đi vào phép kiểm chức năng. Các thông báo annotation phải được đánh giá riêng. [CSV ban đầu](build/sim/gls-core/summary.csv) · [Thư mục log TT](build/sim/gls-core/tt/) · [SS](build/sim/gls-core/ss/) · [FF](build/sim/gls-core/ff/)

`P2.1` là ca theo dõi đại diện. Tại khoảng **380 ns**, clocking block APB với `output #0` đổi `pwdata[15]` khi chuyển từ ghi BAUD sang ghi IER. Ở TT và FF, đầu D của `_1043_`, flip-flop giữ `div_frac[3]`, đổi trước cạnh clock nội lần lượt khoảng **3 ps** và **30 ps**. Timing check xung đột với cửa sổ setup, mô hình cell đưa Q về X, và test đọc `0x0000X145` thay vì `0x00008145`. Cả TT và FF ghi **66 checks, 3 lỗi**. SS có **66 checks, 0 lỗi**. Cơ chế này minh họa sự khác biệt giữa đổi tín hiệu đúng ở biên mô phỏng RTL và đường dữ liệu thực sự chạm chân D của flip-flop sau placement/CTS. [Clocking block](sim/public-tests/tb/apb_if.sv) · [P2.1 TT](build/sim/gls-core/tt/P2.1.log) · [P2.1 SS](build/sim/gls-core/ss/P2.1.log) · [P2.1 FF](build/sim/gls-core/ff/P2.1.log)

### 9.3. Điều chỉnh mô hình input min-delay và hồi quy

Nhóm giữ clock 40 ns, uncertainty 0,25 ns và RTL/testbench công khai. Nhóm dùng SDC riêng cho cả `PNR_SDC_FILE` và `SIGNOFF_SDC_FILE`. Khi min delay bằng 0, công cụ phải xét dữ liệu APB có thể đến ngay tại biên clock và tối ưu hold cho tình huống đó. Bước repair sau CTS ghi **77 hold buffer** ở `core_min0` so với **43** ở `core`. Netlist synthesis của hai lượt có SHA-256 trùng nhau. Netlist sau route thay đổi và có các buffer `hold133/134/135` trên đường tới `_1043_/D`. Log chẩn đoán cho thấy sau thay đổi, D tới sau cạnh clock nội khoảng **1,644 ps ở TT** và **1,052 ps ở FF**, Q giữ 1 và P2.1 đạt cả ba corner. [Repair core](build/sim/gls-core/runs/core/37-openroad-resizertimingpostcts/openroad-resizertimingpostcts.log) · [Repair core_min0](build/sim/gls-core/runs/core_min0/37-openroad-resizertimingpostcts/openroad-resizertimingpostcts.log) · [Netlist cuối](build/sim/gls-core/runs/core_min0/final/nl/apb_uart.nl.v) · [Chẩn đoán TT](build/sim/gls-core/min0_tt_P2.1.log) · [Chẩn đoán FF](build/sim/gls-core/min0_ff_P2.1.log)

| Corner mô phỏng | Tùy chọn SDF | `core` PASS | `core_min0` PASS | Setup WS mới (ns) | Hold WS mới (ns) |
| --- | --- | ---: | ---: | ---: | ---: |
| TT `nom_tt_025C_1v80` | `-sdftyp` | 3/20 | 20/20 | +18,9028 | +0,2723 |
| SS `max_ss_100C_1v60` | `-sdfmax` | 20/20 | 20/20 | +13,3531 | +0,8694 |
| FF `min_ff_n40C_1v95` | `-sdfmin` | 2/20 | 20/20 | +20,7930 | +0,0908 |
| Tổng lượt hoặc worst STA qua 9 corner | — | 25/60 | **60/60** | **+13,3531** | **+0,0826** |

Worst hold trên chín corner của `core_min0` nằm ở `max_ff`, còn lượt GLS FF là `min_ff`. TNS setup/hold sau sửa bằng 0. Kết quả STA theo corner giữ đầy đủ trong artifact. Model timing Sky130, netlist lõi và `files.f` được compile vào `work_min0` với Questa Starter 2025.2. SDF gắn tại `/tb_top/dut`, độ phân giải 1 ps và seed 1. Netlist sau route `core_min0` có SHA-256 `17af578b3ebf8538c381dc6113b806433bcdb54fd808aac5d33fb8836ca92892`. [CSV trước](build/sim/gls-core/summary.csv) · [CSV sau](build/sim/gls-core/summary_min0.csv) · [Metrics sau PNR](build/sim/gls-core/runs/core_min0/final/metrics.json) · [Netlist](build/sim/gls-core/runs/core_min0/final/nl/apb_uart.nl.v) · [SDF ba corner](build/sim/gls-core/runs/core_min0/final/sdf/)

Các log mới ghi PASS, `errors=0` và backannotation thành công. CSV có `SDF_OK=True` và `TimingMessages=0` cho 60 lượt, theo bộ mẫu đã kiểm. Cảnh báo `SDF-16107` liên quan tie-cell và cách Questa gắn tại cổng đích. `SDF-3438` liên quan cách biểu diễn interconnect tới các cổng ra. Chẩn đoán lõi ghi các cạnh IOPATH âm ở FF bị đưa về 0, 1.080 timing checks gắn được mỗi corner và một số cạnh reset annotate một phần. Nhóm `Suppressed Errors: 530` xuất hiện khi tối ưu mới ca đại diện và log lõi đang lưu chưa xác định ID của nhóm này. CSV 60 ca cũng không lưu exit code và `sim.status` riêng từng ca. [Giải thích annotation lõi](README.md#bằng-chứng-và-phạm-vi-annotation) · [Log FF đại diện](build/sim/gls-core/min0_ff/P2.1.log)

### 9.4. GLS tích hợp của wrapper và lượt FF diagnostic

Testbench wrapper kiểm mức pin trong reset, đọc/ghi thanh ghi bằng SPI, địa chỉ không hợp lệ và bit dự phòng trong CMD, TX chờ CTS, đọc lại byte RX, parity error và IRQ. TT dùng `-sdftyp` tại `nom_tt`, SS dùng `-sdfmax` tại `max_ss` và FF dùng `-sdfmin` tại `min_ff`. Mỗi corner đạt **56/56 checks**. Lượt ba corner đọc các file trong bản giải nén `GDS_logs`. Đối chiếu với `GDS_3` xác nhận netlist cùng SHA-256 `52568a59bce63cb680049fba503ae532ddce494c2e044d4cde9d163324277a4e`. Ba SDF trùng nội dung sau khi bỏ dòng `DATE` trong phép so sánh. [Testbench wrapper](sim/tb/tb_tt_um_hust_apb_uart.v) · [Log TT](build/sim/gls-wrapper/nom_tt_025C_1v80.log) · [Log SS](build/sim/gls-wrapper/max_ss_100C_1v60.log) · [Log FF](build/sim/gls-wrapper/min_ff_n40C_1v95.log) · [Đối chiếu hash đầu vào](build/sim/gls-wrapper/diagnostic-ff/artifact-sha256.txt)

Lượt FF diagnostic truy trực tiếp netlist và SDF `min_ff_n40C_1v95` của `GDS_3`, tách compile model, compile thiết kế, optimization, annotation và simulation. Bật `-sdfreport`, `+sdf_verbose`, `-negverbose` và thống kê annotation. Log ghi **56/56 checks, 0 lỗi, 20 cảnh báo**, không thấy timing violation trong phần runtime đã lưu. [Lệnh diagnostic](build/sim/gls-wrapper/diagnostic-ff/commands.txt) · [Transcript diagnostic](build/sim/gls-wrapper/diagnostic-ff/ff-transcript.log)

| Nội dung FF diagnostic | Kết quả quan sát |
| --- | --- |
| Path delays trong thống kê Questa | 4.383/4.383 được gắn. |
| Timing checks trong thống kê Questa | 1.212/1.212, gồm 404 SETUPHOLD, 606 WIDTH và 202 RECREM. |
| Chi tiết annotate một phần | `ff-sdfreport.txt` ghi 186 instance liên quan `IATE:01` ở các đường reset/set tới Q. Thống kê tổng hợp 100% và chi tiết chuyển cạnh dùng các phạm vi đếm khác nhau. |
| `SDF-16107` | 17 thông báo interconnect tie-cell tới cổng buộc hằng. Questa thay bằng annotation ở cổng đích. |
| `vsim-16066` | 3 cạnh IOPATH âm được clamp về 0, lần lượt **−27 ps** tại `_0698_`, **−8 ps** tại `_0738_` và **−46 ps** tại `_0883_`. |

Nguồn bảng là transcript, báo cáo SDF chi tiết và đối chiếu SDF cùng corner. [Thống kê annotation](build/sim/gls-wrapper/diagnostic-ff/ff-transcript.log#L94) · [Báo cáo cạnh annotate một phần](build/sim/gls-wrapper/diagnostic-ff/ff-sdfreport.txt) · [Thông báo annotation](build/sim/gls-wrapper/diagnostic-ff/ff-annotation.log)

Dòng `Suppressed Errors: 560` tái hiện trong một lượt legacy **chỉ elaboration/optimization**, kết thúc trước `run -all`. Khi hiện nhóm thông báo `2892`, bộ đếm suppressed biến mất và log lộ các cảnh báo thiếu khai báo net type tường minh trong timing model Sky130. Compile model diagnostic ghi 1.766 thông báo `vlog-2892` và một thông báo `vlog-13522` ở phạm vi compile thư viện. Log vopt sau đó hiện 281 thông báo `vopt-2892`. Đây là bằng chứng liên hệ bộ đếm cũ với cách báo thông báo khi compile/elaborate model. Các log hiện có không lập ánh xạ một-một giữa toàn bộ 560 mục và các dòng hiện lại. [Compile model](build/sim/gls-wrapper/diagnostic-ff/compile-model.log) · [Optimization](build/sim/gls-wrapper/diagnostic-ff/optimize.log) · [Legacy elaboration](build/sim/gls-wrapper/diagnostic-ff/legacy-load/legacy-load-transcript.log) · [Elaboration hiện 2892](build/sim/gls-wrapper/diagnostic-ff/legacy-load/show-2892-load-transcript.log)

## Chương 10. G9 — Kiểm tra sign-off vật lý

### 10.1. Bằng chứng từng phép kiểm

| Tiêu chí | Phép kiểm đã thực hiện và kết quả | Artifact gốc |
| --- | --- | --- |
| Magic DRC | Magic chạy `drc(full)`. Log ghi `No errors found`, `COUNT: 0`. | [Log Magic](<G7 Result/GDS_3/runs/wokwi/62-magic-drc/magic-drc.log>) · [Report Magic](<G7 Result/GDS_3/runs/wokwi/62-magic-drc/reports/drc.magic.rpt>) |
| KLayout DRC | Kiểm độc lập trên GDS #3 bằng KLayout 0.30.7 và deck Sky130A đã định danh. Báo cáo chứa **0 marker**. | [Log KLayout](build/signoff/g9/klayout.log) · [Report độc lập](build/signoff/g9/drc.klayout.lyrdb) |
| LVS | Netgen so schematic và mạch trích xuất. Báo `Circuits match uniquely`, không có chênh lệch thiết bị, net, pin và thuộc tính theo report. | [Report LVS](<G7 Result/GDS_3/runs/wokwi/66-netgen-lvs/reports/lvs.netgen.rpt>) |
| Antenna | OpenROAD sau detailed route ghi **0 net** và **0 pin** vi phạm. Kiểm thuộc tính LEF ghi 12 chân vào thiếu thông tin gate và 17 chân ra thiếu thông tin diffusion. | [Report antenna](<G7 Result/GDS_3/runs/wokwi/46-openroad-checkantennas-1/openroad-checkantennas-1.log>) · [Thuộc tính antenna](<G7 Result/GDS_3/runs/wokwi/61-odb-checkdesignantennaproperties/odb-checkdesignantennaproperties.log>) |
| Workflow Tiny Tapeout | Run `46039405039`, attempt 1, đạt **4/4 jobs** gồm `gds`, `precheck`, `gl_test`, `viewer`. | [Workflow GDS #3](https://github.com/nktoan2309/hust-apb-uart-g7/actions/runs/46039405039) · [Hồ sơ G9](<G7 Result/summary.md#g9--physical-sign-off>) |

### 10.2. Phạm vi DRC và kiểm tra artifact

CI tắt bước `KLayout.DRC` của LibreLane. Nhóm bổ sung hai nguồn KLayout có phạm vi rõ ràng. Tiny Tapeout Precheck gồm **17/17 phép kiểm đạt** và **8 report XML KLayout có tổng 0 marker** thuộc FEOL, BEOL, off-grid, n-well hvtp/lvtn/urpm, pin label và zero-area. Bộ Precheck còn kiểm tích hợp tile, pin, biên, layer và cú pháp. File đã lưu ghi tên một số deck và top. Chưa có phiên bản/deck release chính xác cho toàn bộ Precheck. [Flow CI](<G7 Result/GDS_3/runs/wokwi/flow.log>) · [Kết quả Precheck](<G7 Result/G9_precheck_reports/results.md>) · [Report XML](<G7 Result/G9_precheck_reports/results.xml>)

Lượt độc lập dùng Docker image `ghcr.io/librelane/librelane:3.0.14`, KLayout 0.30.7 và deck `sky130A_mr.drc` release `2024.2.11_01.09`. Cấu hình ghi `feol=1`, `beol=1`, `offgrid=1`, `seal=1`, `floating_met=0`, `thr=1` và `top_cell=tt_um_hust_apb_uart`. Report có 256 mục rule và đếm `items/item` bằng 0. DRC của detailed router OpenROAD, DRC Magic, Precheck và lượt KLayout độc lập là các phép kiểm riêng. [Runset](build/sim/gls-core/pdk/sky130A/libs.tech/klayout/drc/sky130A_mr.drc) · [KLayout log](build/signoff/g9/klayout.log) · [Chi tiết cấu hình kiểm](<G7 Result/summary.md#klayout-drc-độc-lập-theo-deck-open-pdks>)

GDS nghiệm thu của đồ án là `G7 Result/GDS_3/runs/wokwi/final/gds/tt_um_hust_apb_uart.gds`, SHA-256 **`1b20f64e5d860e9dfe4ed878ba99791cd6fe3ee4598e50f701302cbec256ba9d`**. Hash khớp file ở bước Magic stream-out của `GDS_3`. Bản giải nén `GDS_logs` cùng kích thước nhưng hash thô khác. Phép đối chiếu trong bộ nhớ sau khi bỏ trường ngày giờ của các record GDS cho hash trùng. Nhóm dùng `GDS_3` để định danh ứng viên và các bằng chứng nghiệm thu. [GDS cuối](<G7 Result/GDS_3/runs/wokwi/final/gds/tt_um_hust_apb_uart.gds>) · [Đối chiếu hash GDS](<G7 Result/summary.md#gds-dùng-để-sign-off>)

## Chương 11. E8 — Độ nhạy timing trên GDS #3

### 11.1. Thiết kế phép thử

Nhóm dùng OpenSTA 2.7.0 từ image LibreLane 3.0.14 để đọc netlist wrapper sau route, SPEF max/min và Liberty Sky130A cùng revision với flow GDS #3. Giữ mô hình clock propagated, clock 40 ns, I/O delay, timing derate và các ràng buộc khác. Mỗi phép thử dùng một SDC biến thể và thay đổi một yếu tố. Chạy đối chứng với SDC đã xuất ra để xác nhận worst slack khớp baseline CI. Mô hình CI ghi tải 0,033442 pF, còn SDC xuất làm tròn 0,0334 pF. Các delta của đường ra lấy đối chứng 0,0334 pF để giữ cùng độ chính xác. Hai thử nghiệm phân tích trên netlist/SPEF cố định. [Thiết lập E8, lệnh và hash](build/sta/e8-sensitivity/summary.md) · [Baseline STA](build/sta/e8-sensitivity/baseline.log)

| Cấu hình | Thay đổi | Worst setup `max_ss` (ns) | Δ setup (ns) | Worst hold `min_ff` (ns) | Δ hold (ns) |
| --- | --- | ---: | ---: | ---: | ---: |
| Baseline | Uncertainty 0,25 ns, tải 0,0334 pF theo SDC xuất | +19,297569 | — | +0,117792 | — |
| A | Setup uncertainty 1,00 ns, hold giữ 0,25 ns | +18,547569 | −0,750000 | +0,117792 | 0 |
| B | Tải 0,1000 pF trên 24 cổng ra | +19,297569 | 0 | +0,117792 | 0 |

TNS ở các corner đánh giá bằng 0 cho cả ba cấu hình. Endpoint và startpoint của hai đường găng toàn thiết kế giữ nguyên. Báo cáo và các hash trước/sau xác nhận không thay đổi SDC gốc, Liberty, SPEF, netlist hoặc GDS. [SDC A](build/sta/e8-sensitivity/A-setup-uncertainty.sdc) · [Log A](build/sta/e8-sensitivity/A.log) · [SDC B](build/sta/e8-sensitivity/B-output-load.sdc) · [Log B](build/sta/e8-sensitivity/B.log)

### 11.2. Diễn giải kết quả

Trong A, arrival của đường setup vẫn là **21,195652 ns**. Required time đổi từ **40,493221 xuống 39,743221 ns**, do dành thêm 0,75 ns biên cho uncertainty. Hold giữ nguyên vì phần uncertainty hold được giữ cố định. Trong B, tải mới làm đổi trễ và slew ở các tầng ra. Hai đường quyết định worst slack nằm trong mạch nội bộ nên chỉ số toàn thiết kế giữ nguyên. [Đối chứng](build/sta/e8-sensitivity/baseline.log) · [A](build/sta/e8-sensitivity/A.log)

| Đường ra đại diện | Setup baseline → B (ns) | Hold baseline → B (ns) | Nhận xét |
| --- | ---: | ---: | --- |
| `CS → uo_out[2]`, nhánh chặn trực tiếp MISO | +22,028854 → +21,682526 | +16,246840 → +16,320501 | Mất 0,346328 ns setup slack, vẫn là đường setup có slack nhỏ nhất trong các đường ra. |
| `_1295_/Q → uo_out[2]`, nhánh dữ liệu MISO | +28,780176 → +28,550642 | +8,622505 → +8,714855 | Tải tăng làm trễ output, giảm biên setup và tăng biên hold ở đường này. |
| Đường xấu nhất tới RTS_n | +27,984858 → +27,769115 | +8,599055 → +8,747867 | Điểm phát của đường hold báo cáo đổi từ `_1401_` sang `_1400_`. |

Ở `max_ss`, B đưa số điểm vượt giới hạn slew 0,75 ns từ **105 lên 119**. 14 điểm mới là bảy output có hoạt động và bảy chân driver tương ứng. MISO có slew **0,771074 ns**. Ở `min_ff` vẫn có 0 điểm vượt slew, fanout/capacitance vẫn là 16/0 ở cả hai corner. Đây là kết quả độ nhạy với tải giả định B. GDS #3 được chốt với baseline. [Chi tiết từng output của E8](build/sta/e8-sensitivity/summary.md#đường-ra-ở-biến-thể-b) · [Log B](build/sta/e8-sensitivity/B.log)

## Chương 12. Max-slew, max-fanout và giới hạn của mô hình

### 12.1. Đọc đúng chỉ số DRV

SDC sau route đặt `set_max_transition 0.7500`, `set_max_capacitance 0.2000` và `set_max_fanout 10`. Slew là thời gian chuyển mức, fanout trong bảng OpenSTA là fanout tại chân driver theo mô hình tải của thư viện. Các bảng `report_check_types` liệt kê điểm kiểm theo pin. Một net có thể xuất hiện ở đầu ra driver và nhiều chân nhận. **105** là giá trị lớn nhất theo corner tại `max_ss`, **16** xuất hiện tại từng corner và **0** là số vi phạm cap ở mọi corner kiểm tra. Không cộng những số này để suy ra số net duy nhất. [SDC sau route](<G7 Result/GDS_3/runs/wokwi/final/sdc/tt_um_hust_apb_uart.sdc>) · [Metrics và khóa theo corner](<G7 Result/GDS_3/runs/wokwi/final/metrics.json>) · [Bảng kiểm theo pin](<G7 Result/GDS_3/runs/wokwi/55-openroad-stapostpnr/max_ss_100C_1v60/checks.rpt>)

| Ví dụ `max_ss` | Giá trị | Vượt SDC | Ý nghĩa |
| --- | ---: | ---: | --- |
| `_1037_/A`, chân nhận trong nhóm slew lớn nhất | 1,407125 ns | +0,657125 ns | Điểm lớn nhất trong báo cáo max-slew của corner này. |
| `fanout12/X` trên `net12` | 1,406682 ns | +0,656682 ns | Driver trên mạng reset mềm và nằm trên đường setup xấu nhất. |
| `fanout82/X` trên `net82` | 0,870398 ns | +0,120398 ns | Buffer trên nhánh phân phối `rst_n`; slew ở một nhóm chân nhận mang giá trị gần driver. |
| `clkbuf_leaf_0_clk/X` và bốn clock leaf cùng mức | Fanout 13 | +3 | Các điểm fanout lớn nhất xuất hiện tại driver clock leaf. |
| Mười một clock leaf còn lại trong bảng fanout | Fanout 12 | +2 | Cùng nhóm clock leaf, nằm trong danh sách 16 điểm. |

Nguồn của bảng là `checks.rpt` và đường timing mở rộng ở `max_ss`. Các nhóm mạng reset, clock và đường logic dữ liệu cần được đọc theo pin/corner để đánh giá, vì tên net ghép từ implementation không suy ra chức năng một cách đáng tin nếu thiếu netlist. [Bảng pin và fanout](<G7 Result/GDS_3/runs/wokwi/55-openroad-stapostpnr/max_ss_100C_1v60/checks.rpt#L174>) · [Đường setup chi tiết](<G7 Result/GDS_3/runs/wokwi/55-openroad-stapostpnr/max_ss_100C_1v60/max.rpt>)

### 12.2. Giới hạn thiết kế và Liberty

SDC đặt biên thiết kế chung. Liberty ghi khả năng đã đặc trưng cho từng chân và từng cell, gồm max transition, max capacitance và dữ liệu timing theo slew/tải. Với ví dụ `sky130_fd_sc_hd__clkdlybuf4s25_1/X` tại SS, Liberty ghi max transition **1,498939 ns** và max capacitance **0,094309 pF**. Các driver `fanout12/X` và `fanout82/X` dùng cell này. Cap trên hai driver ở đường setup xấu nhất lần lượt khoảng **0,088870 pF** và **0,054632 pF**. Riêng `fanout12/X` ở SS còn khoảng **0,0923 ns** tới giới hạn transition của chân X, với mức tải gần giới hạn cap đó hơn `fanout82/X`. Các clock leaf vượt 10 tải theo SDC cần được đánh giá bằng cap và transition thực tế, cùng yêu cầu skew của cây clock. [Liberty SS của cell](build/sta/pdk/sky130A/libs.ref/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__ss_100C_1v60.lib#L47456) · [Đường có slew/cap](<G7 Result/GDS_3/runs/wokwi/55-openroad-stapostpnr/max_ss_100C_1v60/max.rpt>)

Audit hiện lưu chưa phát hiện điểm vượt giới hạn Liberty trong phạm vi đã đối chiếu. Các trị số trong SDC vẫn là ngoại lệ kỹ thuật cần ghi nhận, đặc biệt `net12` và `net82`. Slack dương xác nhận các kiểm setup/hold được mô hình hóa, còn DRC Magic/KLayout xác nhận các quy tắc hình học của deck tương ứng. Các phép kiểm này có đối tượng và phạm vi riêng. [Tổng hợp audit trong README](README.md#setuphold-slew-và-fanout-sau-route) · [Sign-off vật lý](<G7 Result/summary.md#g9--physical-sign-off>)

## Chương 13. Quyết định giữ GDS #3 và các giới hạn

### 13.1. Cơ sở lựa chọn ứng viên

Nhóm gắn GDS #3 với commit đã xác minh, cấu hình 1×1, clock 40 ns, netlist/SDF/SPEF và bộ báo cáo sign-off. Hold âm ở B6 được theo dõi đến G7 và worst hold sau route dương. Lỗi GLS của lượt `core` được giải quyết trong physical design riêng của lõi, cho `core_min0` đạt 60/60 với testbench công khai giữ nguyên. Wrapper GDS #3 có GL ba corner và lượt FF diagnostic trực tiếp. Kiểm G9 đạt đủ năm mục. E8 tiếp tục dùng cùng layout và cho thấy biên setup/hold vẫn dương dưới hai thay đổi được thử, đồng thời định lượng tác động lên slew và đường ra. [Kết quả G7](<G7 Result/summary.md>) · [Kết quả G8](README.md#g8--mô-phỏng-gate-level-với-sdf) · [Sign-off](<G7 Result/summary.md#g9--physical-sign-off>) · [E8](build/sta/e8-sensitivity/summary.md)

Trong phạm vi đồ án RTL-to-GDSII, chưa có bằng chứng kỹ thuật buộc phải tạo GDS #4. Một lượt PnR mới sẽ tạo bộ artifact cần truy vết, GLS, STA và sign-off lại. Giữ GDS #3 bảo toàn chuỗi bằng chứng đã xác minh. Các cảnh báo lint chân dư, ngoại lệ DRV của SDC và thay đổi load giả định trong E8 được giữ trong hồ sơ để người đọc đánh giá đúng phạm vi. Kết luận này áp dụng cho ứng viên đồ án và mô hình đã ghi. [Định danh GDS #3](<G7 Result/GDS_3/runs/wokwi/final/commit_id.json>) · [Setup/hold và DRV](README.md#setuphold-slew-và-fanout-sau-route)

### 13.2. Giới hạn và việc dành cho tapeout thực tế

| Chủ đề | Bằng chứng hiện có | Phần cần khi mở rộng phạm vi |
| --- | --- | --- |
| Revision RTL và hidden tests | Lượt 13/12/2026 trên RTL cuối đạt 60/60 public, 90/90 `doi` và 324/324 hidden ở seed 1, 7 và 2026, kèm manifest SHA-256 của RTL ghi trước và sau lượt. Bộ 128/128 ngày 27/11/2026 thuộc revision trước tích hợp. | Ban chấm chạy bộ H với seed riêng. Nếu RTL thay đổi sau lượt này, chạy lại `bash scripts/run_all.sh g3` và đối chiếu manifest. [Tổng hợp](build/run_all/SUMMARY.md) · [Manifest RTL](build/run_all/rtl_sha256.txt) · [Provenance](README.md#provenance-g3g4) · [Hướng dẫn bộ H](taiLieu/HD-testplan-testbench.html#b8) |
| Reset ngoài và CDC | RX/CTS/CS/SCLK/MOSI có các tầng đồng bộ. `presetn` là reset bất đồng bộ từ ngoài, còn `soft_rst` là điều khiển nội bộ được xử lý ở cạnh pclk. STA/GLS có bằng chứng recovery/removal theo mô hình đã đặt. | Với phần cứng thật, xác định nhả reset theo trình tự đóng/mở clock và kiểm recovery/removal với lệch pha thực tế. CDC cần giả định biên và mục tiêu độ tin cậy của hệ thống. [RTL RX](rtl/rx_datapath.v) · [RTL SPI](rtl/spi2apb.v) · [Report STA có recovery/removal](build/sta/e8-sensitivity/baseline.log) |
| SPI và tải ngoài | Testbench wrapper dùng chế độ SPI của đồ án. I/O delay 8 ns và tải từ SDC là giả định phân tích. | Khi biết board, lấy thông số SCLK high/low, CS setup/hold và khoảng nghỉ giữa khung, MOSI setup/hold, thời gian master lấy MISO, pha đối với pclk và tải pad/board. Sau đó mới lập ngân sách timing, kiểm các pha và khung CS liên tiếp cần thiết. [SDC wrapper](<G7 Result/GDS_3/runs/wokwi/final/sdc/tt_um_hust_apb_uart.sdc>) · [TB SPI](sim/tb/tb_spi2apb.v) |
| Phạm vi SDF và LEC | B6 có EQY, wrapper cuối có GLS/STA/LVS. Diagnostic FF có giới hạn annotate một phần và clamp delay âm, được lưu riêng. | Nếu yêu cầu đủ annotation ở từng corner hoặc LEC RTL ↔ netlist sau PNR, bổ sung các phép kiểm đúng đối tượng. [EQY B6](build/sta/eqy.log) · [SDF report](build/sim/gls-wrapper/diagnostic-ff/ff-sdfreport.txt) |
| Physical sign-off và sản xuất | Magic/KLayout/LVS/antenna và CI đạt trong phạm vi artifact và deck đã dùng. Flow còn cảnh báo thiếu dữ liệu vị trí nguồn cho IR-drop, cùng giới hạn thuộc tính antenna ở một số pin. | Tích hợp top-level chip, pad/nguồn, IR-drop/EM, các rule deck theo phiên shuttle, test sản xuất và kế hoạch bring-up phụ thuộc ứng viên tapeout thực tế. [Flow và cảnh báo](<G7 Result/GDS_3/runs/wokwi/flow.log>) · [Phạm vi kiểm ở G9](<G7 Result/summary.md#g9--physical-sign-off>) |

Hồ sơ chưa có board cụ thể, phép đo silicon và quyết định nộp shuttle. Báo cáo nên dùng cụm **ứng viên GDS cuối cho đồ án**. Các bước firmware, cấu hình RP2040 và đo điện trên board được dành cho lúc có phần cứng và yêu cầu triển khai.

### 13.3. Đối chiếu phần E của báo cáo

| Mục | Phạm vi xác nhận |
| --- | --- |
| E1–E3 | Chờ nội dung trong `03-tieu-chi-cham.md`. |
| E4 | Bảng testplan theo mã, nhóm, mục đặc tả, cấu hình, kích thích, điểm kiểm, tiêu chí đạt. Có thể dàn lại từ testplan và mã test. [Hướng dẫn E4](taiLieu/HD-testplan-testbench.html#b2) · [Testplan](sim/testplan.md) |
| E5 | Bảng kết quả mô phỏng gồm mã test, seed, trạng thái, log, ngày chạy và phiên bản tool. Lượt 13/12/2026 trên RTL cuối có CSV cho từng bộ: test, seed, số phép kiểm, số lỗi, kết quả và thời gian chạy. Phiên bản Questa và ngày chạy nằm trong bảng tổng hợp. [Hướng dẫn testbench](taiLieu/HD-testplan-testbench.html) · [Tổng hợp](build/run_all/SUMMARY.md) · [CSV public](build/run_all/g3/public/summary.csv) · [CSV doi](build/run_all/g3/doi/summary.csv) · [CSV hidden](build/run_all/g3/hidden/summary.csv) |
| E6 | Chờ nội dung trong `03-tieu-chi-cham.md`. |
| E7 | Phân tích đường găng, điểm đầu/cuối và tầng logic chính. Dùng đường `rst_n → _1393_/D` trong GDS #3 và có thể kèm đối chiếu B6/hold. [Hướng dẫn E7](taiLieu/HD-STA.html#s1) |
| E8 | Hai biến thể độc lập đã hoàn thành, có bảng baseline/A/B, lệnh chạy và report. [Hồ sơ E8](build/sta/e8-sensitivity/summary.md) |
| E9–E10 | Chờ nội dung trong `03-tieu-chi-cham.md`. |

Tài liệu gốc `03-tieu-chi-cham.md` được trích trong hướng dẫn học phần nhưng chưa có trong workspace đã rà soát. Các mục chờ rubric được giữ để đối chiếu khi có đúng bản áp dụng cho lớp. [Nguồn đặc tả và rubric được trích](taiLieu/HD-testplan-testbench.html)

## Chương 14. Kết luận và hướng phát triển

Đồ án hoàn thành chuỗi thiết kế và kiểm chứng từ khối UART truy cập qua APB4 đến wrapper có SPI và layout GDSII Sky130A. Bộ tạo baud phân số cho phép đạt bảy tốc độ bắt buộc với sai số lượng tử nhỏ theo clock danh định 25 MHz. Ba vấn đề chính đều có bằng chứng từ lần chạy tương ứng. Đó là biên kết thúc RX và chuyển busy/done ở RTL, hold ngắn giữa các tầng đồng bộ trong STA trước route, và thay đổi dữ liệu APB cận cạnh clock nội trong GLS lõi. Nhóm xử lý theo đúng tầng, từ cập nhật RTL cho lỗi chức năng đến điều chỉnh mô hình min-delay và tái triển khai cho bài GLS lõi. [Log H4.28](build/sim/public-tests/debug-h4.28/H4.28.log) · [STA B6](build/sta/summary.md) · [Hồ sơ GLS](README.md#g8--mô-phỏng-gate-level-với-sdf)

Ứng viên GDS #3 đạt setup/hold theo SDC hiện tại và các phép kiểm sign-off của đồ án, với các ngoại lệ slew/fanout đã được ghi. Phần tiếp theo của hồ sơ là hoàn thiện sơ đồ còn thiếu và đối chiếu rubric. Khi có nền tảng phần cứng cụ thể, hướng phát triển ưu tiên chốt giả định I/O/reset, kiểm các tình huống SPI ở biên và lập kế hoạch đo, kiểm sản xuất. GDS #3, hash và bộ bằng chứng hiện có là mốc so sánh cho mọi thay đổi sau này. [Hồ sơ GDS #3 và G9](<G7 Result/summary.md>) · [Chỉ mục bàn giao](README.md#chỉ-mục-báo-cáo-g1g9)

## Phụ lục A. Danh mục hình kỹ thuật để chèn vào Word

| Hình đề xuất | Trạng thái | Nguồn hoặc cách chuẩn bị |
| --- | --- | --- |
| Sơ đồ tổng thể ASIC SPI–APB4–UART | **Cần vẽ.** | Vẽ wrapper, cầu SPI, lõi APB, TX/RX, baud_gen, clock/reset. Ghi rõ các bus APB và tín hiệu `tick`/`rx_valid`. [RTL wrapper](rtl/tt_um_hust_apb_uart.v) · [RTL lõi](rtl/apb_uart.v) |
| Sơ đồ TX datapath | **Đã có.** | Xuất trang TX datapath từ Draw.io hiện có. [Draw.io](Diagram/APB_UART.drawio) |
| FSM TX | **Đã có.** | Xuất trang TX controller từ Draw.io, đối chiếu điều kiện từ WAIT_CTS sang START và từ STOP về IDLE. [Draw.io](Diagram/APB_UART.drawio) · [Controller TX](rtl/tx_controller.v) |
| RX datapath và FSM | **Cần vẽ.** | Thể hiện 2 FF, mẫu trước, bộ đếm, chỉ số bit, parity/stop, `rx_valid` và vị trí đăng ký `rx_done`. [Datapath RX](rtl/rx_datapath.v) · [FSM RX](rtl/rx_controller.v) |
| Mốc giao dịch APB và khung SPI 56 bit | **Có sơ đồ minh họa trong hướng dẫn.** | Nếu cần hình của đội, vẽ lại theo các phần SETUP/ACCESS và B0–B6, ghi mốc cạnh 8/48. [Hướng dẫn APB/SPI](taiLieu/HD-APB-UART-tuong-tac.html#spi) · [RTL cầu SPI](rtl/spi2apb.v) |
| Timing RX cuối khung của H4.28 | **Có dữ liệu waveform. Cần xuất hình.** | Chụp từ WLF/VCD đã lưu. Đánh dấu `pclk`, `sample_stop`, `rx_valid`, `rx_busy`, `rx_done` và giao dịch đọc STAT. Ghi revision của waveform. [VCD H4.28](build/sim/public-tests/debug-h4.28/rx_timing.vcd) |
| Chuỗi RTL → synthesis → STA/EQY → layout → GLS/sign-off | **Cần vẽ.** | Đặt hai nhánh lõi và wrapper song song. Ghi tên G4, B6, `core`, `core_min0` và GDS #3 tại các nhánh. [Sơ đồ phân phạm vi qua README](README.md) |
| Hình layout GDS #3 | **Đã có ảnh render.** | Dùng ảnh render cuối đã lưu. Ảnh 3D Viewer có thể xuất thêm từ workflow nếu cần. [PNG layout](<G7 Result/GDS_3/runs/wokwi/final/render/tt_um_hust_apb_uart.png>) · [Workflow](https://github.com/nktoan2309/hust-apb-uart-g7/actions/runs/46039405039) |
| Đường găng setup/hold và ví dụ P2.1 pre/post | **Có report/log. Cần dựng hình nếu dùng.** | Vẽ sơ đồ endpoints và tầng logic theo report. Với P2.1, minh họa pha tại chân D/CLK bằng mốc từ log và ghi rõ hình tái dựng theo dữ liệu. [Setup max_ss](<G7 Result/GDS_3/runs/wokwi/55-openroad-stapostpnr/max_ss_100C_1v60/max.rpt>) · [P2.1 chẩn đoán](build/sim/gls-core/min0_tt_P2.1.log) |

## Phụ lục B. Chỉ mục nguồn ưu tiên khi dàn trang

- **Yêu cầu và kiểm chứng** — [Hướng dẫn tương tác](taiLieu/HD-APB-UART-tuong-tac.html), [hướng dẫn testbench](taiLieu/HD-testplan-testbench.html), [testplan của đội](sim/testplan.md), [README của gói public](sim/public-tests/README.md).
- **RTL và synthesis** — [Thư mục RTL](rtl/), [log lint](build/lint/), [synthesis và test G4](build/sim/netlist/), [SDC và flow STA tham chiếu](sim/public-tests/sta/).
- **STA, layout và E8** — [B6/EQY](build/sta/summary.md), [hướng dẫn STA](taiLieu/HD-STA.html), [G7/G9](<G7 Result/summary.md>), [STA vật lý của wrapper](<G7 Result/GDS_3/runs/wokwi/55-openroad-stapostpnr/>), [E8](build/sta/e8-sensitivity/summary.md).
- **GLS và kiểm tra vật lý** — [GLS lõi](build/sim/gls-core/summary_min0.csv), [GLS wrapper](build/sim/gls-wrapper/), [FF diagnostic](build/sim/gls-wrapper/diagnostic-ff/), [Precheck](<G7 Result/G9_precheck_reports/>), [KLayout độc lập](build/signoff/g9/).
