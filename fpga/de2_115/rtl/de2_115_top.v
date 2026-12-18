// de2_115_top - chạy tt_um_hust_apb_uart (đúng top đã ra GDS #3, gồm cầu SPI và lõi apb_uart) trên kit
// Terasic DE2-115 (Cyclone IV E EP4CE115F29C7). RTL của chip không sửa gì, chỉ bọc thêm:
//   - PLL 50 MHz -> 25 MHz: cùng tần số với ASIC, nên bảng BAUD trong docs/HUONG_DAN_DOC_CODE.md dùng nguyên.
//   - demo_ctrl: SPI master trong FPGA, đổi phím/công tắc thành khung SPI 56 bit (vai trò RP2040 trên Tiny Tapeout).
//   - Hiển thị: HEX, LED. UART ra cả cổng RS-232 (DB9) lẫn USB-TTL 3,3 V trên header GPIO.
//
// Phím (nhấn = 0)            Công tắc                        LED xanh (LEDG)
//   KEY0  reset                SW[15:0]  dữ liệu ghi           0 tx_done      5 pslverr lần thao tác cuối
//   KEY1  ghi thanh ghi đang   SW[17:16] chế độ                1 rx_done      6 có phát (TX)
//         chọn (TXDATA: ghi      00 thường (cts_n = 0)         2 parity_err   7 có nhận (RX)
//         xong tự ghi CTRL=1)    01 dùng CTS từ GPIO[2]        3 irq          8 nhịp tim (PLL đã khoá)
//   KEY2  đọc thanh ghi          10 echo: nhận byte nào        4 rts_n
//         đang chọn                 phát lại byte đó
//   KEY3  chọn thanh ghi kế      11 loopback trong FPGA (rx <- tx)
//
// HEX7..6 địa chỉ thanh ghi đang chọn (00..18, 1C là địa chỉ sai để thử E1)
// HEX5..4 byte nhận cuối cùng (đọc RXDATA)   HEX3..0 dữ liệu đọc cuối cùng [15:0]   LEDR = SW
//
// SPI master ngoài (ESP32-S3, STM32...) trên GPIO[10..13]: khi EXT_SPI_CS_N = 0 thì chip nhận SPI từ ngoài
// (giống RP2040 trên board Tiny Tapeout). Lúc đó không bấm KEY1/KEY2 và để SW17..16 khác 10 (echo).
`default_nettype none

module de2_115_top #(
    parameter integer DEB_BITS = 18,   // chống dội phím: ổn định 2^18 chu kỳ 25 MHz (khoảng 10 ms)
    parameter integer ACT_BITS = 21    // LED hoạt động TX/RX sáng thêm 2^21 chu kỳ (khoảng 84 ms)
) (
    input  wire        CLOCK_50,
    input  wire [3:0]  KEY,
    input  wire [17:0] SW,
    output wire [17:0] LEDR,
    output wire [8:0]  LEDG,
    output wire [6:0]  HEX0,
    output wire [6:0]  HEX1,
    output wire [6:0]  HEX2,
    output wire [6:0]  HEX3,
    output wire [6:0]  HEX4,
    output wire [6:0]  HEX5,
    output wire [6:0]  HEX6,
    output wire [6:0]  HEX7,

    // Cổng RS-232 DB9 (qua MAX3232). Tên chân theo tài liệu DE2-115: UART_CTS là đầu ra của FPGA.
    input  wire        UART_RXD,
    output wire        UART_TXD,
    output wire        UART_CTS,

    // USB-TTL 3,3 V trên header GPIO (JP5), jumper JP6 phải để 3,3 V.
    input  wire        GPIO_RXD,       // GPIO[0], chân 1 <- TXD của USB-TTL
    output wire        GPIO_TXD,       // GPIO[1], chân 2 -> RXD của USB-TTL
    input  wire        GPIO_CTS_N,     // GPIO[2], chân 3 <- RTS# của USB-TTL (chỉ dùng ở chế độ 01)
    output wire        GPIO_RTS_N,     // GPIO[3], chân 4 -> CTS# của USB-TTL
    output wire [5:0]  GPIO_PROBE,     // GPIO[4..9], chân 5..10: cs_n, sclk, mosi, miso, irq, tx để đo

    // SPI master ngoài, mode 0, SCLK <= 2,5 MHz. Các chân vào có điện trở kéo lên: để hở là không chọn.
    input  wire        EXT_SPI_CS_N,   // GPIO[10], chân 13
    input  wire        EXT_SPI_SCLK,   // GPIO[11], chân 14
    input  wire        EXT_SPI_MOSI,   // GPIO[12], chân 15
    output wire        EXT_SPI_MISO    // GPIO[13], chân 16
);

    localparam [1:0] MODE_NORMAL = 2'b00;
    localparam [1:0] MODE_FLOW   = 2'b01;
    localparam [1:0] MODE_ECHO   = 2'b10;
    localparam [1:0] MODE_LOOP   = 2'b11;

    // ------------------------------------------------------------ clock 25 MHz và reset
    wire clk;
    wire pll_locked;

    de2_pll u_pll (
        .inclk0 (CLOCK_50),
        .c0     (clk),
        .locked (pll_locked)
    );

    // Reset khi giữ KEY0 hoặc PLL chưa khoá: xác nhận bất đồng bộ, nhả đồng bộ theo clk.
    wire      rst_src_n = KEY[0] & pll_locked;
    reg [1:0] rst_sync;

    always @(posedge clk or negedge rst_src_n) begin
        if (!rst_src_n)
            rst_sync <= 2'b00;
        else
            rst_sync <= {rst_sync[0], 1'b1};
    end

    wire rst_n = rst_sync[1];

    // ------------------------------------------------------------ công tắc (không có mạch chống dội trên kit)
    reg [17:0] sw_meta, sw_sync;

    always @(posedge clk) begin
        sw_meta <= SW;
        sw_sync <= sw_meta;
    end

    wire [1:0] mode = sw_sync[17:16];

    // ------------------------------------------------------------ chip Tiny Tapeout
    wire [7:0] uo;
    wire       spi_cs_n, spi_sclk, spi_mosi;     // SPI master trong FPGA (demo_ctrl)

    // Gộp hai SPI master: CS tích cực thấp nên AND; SCLK, MOSI của bên nào chỉ đi qua khi CS bên đó đang chọn.
    // Ở mode 0 SCLK nghỉ ở 0 lúc CS đổi, nên cổng chặn theo CS không tạo thêm cạnh SCLK.
    wire dut_cs_n = spi_cs_n & EXT_SPI_CS_N;
    wire dut_sclk = (!spi_cs_n & spi_sclk) | (!EXT_SPI_CS_N & EXT_SPI_SCLK);
    wire dut_mosi = (!spi_cs_n & spi_mosi) | (!EXT_SPI_CS_N & EXT_SPI_MOSI);

    wire tx         = uo[0];
    wire rts_n      = uo[1];
    wire spi_miso   = uo[2];
    wire tx_done    = uo[3];
    wire rx_done    = uo[4];
    wire parity_err = uo[5];
    wire irq        = uo[6];

    // Hai nguồn RX đều nghỉ ở mức 1 (GPIO có điện trở kéo lên, MAX3232 ra 1 khi hở) nên AND lại là đủ:
    // cắm USB-TTL hay cáp RS-232 đều dùng được, chỉ cần không gửi từ cả hai cùng lúc.
    wire rx_ext = GPIO_RXD & UART_RXD;
    wire dut_rx    = (mode == MODE_LOOP) ? tx : rx_ext;
    wire dut_cts_n = (mode == MODE_FLOW) ? GPIO_CTS_N : 1'b0;   // GPIO[2] để hở: kéo lên 1, TX phải chờ

    tt_um_hust_apb_uart u_dut (
        .ui_in   ({3'b000, dut_mosi, dut_sclk, dut_cs_n, dut_cts_n, dut_rx}),
        .uo_out  (uo),
        .uio_in  (8'h00),
        .uio_out (),
        .uio_oe  (),
        .ena     (1'b1),
        .clk     (clk),
        .rst_n   (rst_n)
    );

    // ------------------------------------------------------------ phím -> giao dịch SPI -> APB
    wire [2:0]  reg_idx;
    wire [15:0] rd_data;
    wire [7:0]  rx_byte;
    wire        op_err;

    demo_ctrl #(
        .DEB_BITS (DEB_BITS)
    ) u_ctrl (
        .clk      (clk),
        .rst_n    (rst_n),
        .key_n    (KEY[3:1]),
        .wdata    (sw_sync[15:0]),
        .echo_en  (mode == MODE_ECHO),
        .tx_done  (tx_done),
        .rx_done  (rx_done),
        .spi_cs_n (spi_cs_n),
        .spi_sclk (spi_sclk),
        .spi_mosi (spi_mosi),
        .spi_miso (spi_miso),
        .reg_idx  (reg_idx),
        .rd_data  (rd_data),
        .rx_byte  (rx_byte),
        .op_err   (op_err)
    );

    // ------------------------------------------------------------ chân UART
    assign UART_TXD   = tx;
    assign GPIO_TXD   = tx;
    assign UART_CTS   = rts_n;
    assign GPIO_RTS_N = rts_n;
    assign GPIO_PROBE = {tx, irq, spi_miso, dut_mosi, dut_sclk, dut_cs_n};
    assign EXT_SPI_MISO = spi_miso;    // spi2apb tự đưa MISO về 0 khi CS không chọn

    // ------------------------------------------------------------ LED
    // Một khung UART chỉ dài cỡ 0,1-4 ms nên kéo dài để mắt thấy được.
    reg [ACT_BITS-1:0] tx_act, rx_act;
    reg [24:0]         heartbeat;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_act    <= {ACT_BITS{1'b0}};
            rx_act    <= {ACT_BITS{1'b0}};
            heartbeat <= 25'd0;
        end else begin
            heartbeat <= heartbeat + 25'd1;
            if (!tx)
                tx_act <= {ACT_BITS{1'b1}};
            else if (tx_act != {ACT_BITS{1'b0}})
                tx_act <= tx_act - 1'b1;
            if (!dut_rx)
                rx_act <= {ACT_BITS{1'b1}};
            else if (rx_act != {ACT_BITS{1'b0}})
                rx_act <= rx_act - 1'b1;
        end
    end

    assign LEDR = sw_sync;
    assign LEDG = {heartbeat[24],
                   |rx_act,
                   |tx_act,
                   op_err,
                   rts_n,
                   irq,
                   parity_err,
                   rx_done,
                   tx_done};

    // ------------------------------------------------------------ HEX (tích cực thấp)
    wire [7:0] reg_addr = {3'b000, reg_idx, 2'b00};

    hex7seg u_hex7 (.d(reg_addr[7:4]), .seg_n(HEX7));
    hex7seg u_hex6 (.d(reg_addr[3:0]), .seg_n(HEX6));
    hex7seg u_hex5 (.d(rx_byte[7:4]),  .seg_n(HEX5));
    hex7seg u_hex4 (.d(rx_byte[3:0]),  .seg_n(HEX4));
    hex7seg u_hex3 (.d(rd_data[15:12]), .seg_n(HEX3));
    hex7seg u_hex2 (.d(rd_data[11:8]),  .seg_n(HEX2));
    hex7seg u_hex1 (.d(rd_data[7:4]),   .seg_n(HEX1));
    hex7seg u_hex0 (.d(rd_data[3:0]),   .seg_n(HEX0));

endmodule

`default_nettype wire
