// tt_um_hust_apb_uart - Tiny Tapeout wrapper: cầu spi2apb (u_spi2apb) nối lõi apb_uart (u_apb_uart).
// Một clock domain: clk là pclk, rst_n là presetn.
//
//   ui_in[0] rx          uo_out[0] tx
//   ui_in[1] cts_n       uo_out[1] rts_n
//   ui_in[2] spi_cs_n    uo_out[2] spi_miso
//   ui_in[3] spi_sclk    uo_out[3] tx_done
//   ui_in[4] spi_mosi    uo_out[4] rx_done
//   ui_in[5] (không dùng) uo_out[5] parity_err
//   ui_in[6] (không dùng) uo_out[6] irq
//   ui_in[7] (không dùng) uo_out[7] 0 (scan_out dự phòng, không có DFT)
//   uio không dùng: uio_out = 0, uio_oe = 0.
`default_nettype none

module tt_um_hust_apb_uart (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);

    wire        psel, penable, pwrite, pready, pslverr;
    wire [11:0] paddr;
    wire [31:0] pwdata, prdata;
    wire [3:0]  pstrb;

    // Các chân hai chiều và chân scan_out dự phòng được buộc về 0.
    assign uio_out   = 8'h00;
    assign uio_oe    = 8'h00;
    assign uo_out[7] = 1'b0;

    // ena, uio_in và ui_in[7:5] là các đầu vào không dùng trong thiết kế này.
    // Gom chúng vào một wire không tải để Verilator -Wall không báo UNUSEDSIGNAL (cách của template Tiny Tapeout).
    // Yosys xoá wire này khi tổng hợp nên netlist không đổi.
    wire _unused = &{ena, uio_in, ui_in[7:5], 1'b0};

    spi2apb u_spi2apb (
        .pclk     (clk),
        .presetn  (rst_n),
        .spi_cs_n (ui_in[2]),
        .spi_sclk (ui_in[3]),
        .spi_mosi (ui_in[4]),
        .spi_miso (uo_out[2]),
        .psel     (psel),
        .penable  (penable),
        .pwrite   (pwrite),
        .paddr    (paddr),
        .pwdata   (pwdata),
        .pstrb    (pstrb),
        .pready   (pready),
        .prdata   (prdata),
        .pslverr  (pslverr)
    );

    apb_uart u_apb_uart (
        .pclk       (clk),
        .presetn    (rst_n),
        .psel       (psel),
        .penable    (penable),
        .pwrite     (pwrite),
        .paddr      (paddr),
        .pwdata     (pwdata),
        .pstrb      (pstrb),
        .pready     (pready),
        .prdata     (prdata),
        .pslverr    (pslverr),
        .rx         (ui_in[0]),
        .cts_n      (ui_in[1]),
        .tx         (uo_out[0]),
        .rts_n      (uo_out[1]),
        .tx_done    (uo_out[3]),
        .rx_done    (uo_out[4]),
        .parity_err (uo_out[5]),
        .irq        (uo_out[6])
    );

endmodule

`default_nettype wire
