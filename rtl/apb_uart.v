
module apb_uart (
    input  wire        pclk,
    input  wire        presetn,

    input  wire        psel,
    input  wire        penable,
    input  wire        pwrite,
    input  wire [11:0] paddr,
    input  wire [31:0] pwdata,
    input  wire [3:0]  pstrb,
    output wire        pready,
    output wire        pslverr,
    output wire [31:0] prdata,

    input  wire        rx,
    input  wire        cts_n,
    output wire        tx,
    output wire        rts_n,
    output wire        irq,
    
    // Các cờ STAT đưa ra chân của wrapper Tiny Tapeout.
    output wire        tx_done,
    output wire        rx_done,
    output wire        parity_err
);

    // APB Slave <-> APB Registers
    wire [2:0]  reg_sel;
    wire [31:0] reg_wdata;
    wire [3:0]  reg_wstrb;
    wire        reg_wr_en;
    wire        reg_rd_en;
    wire [31:0] reg_rdata;

    // Configuration and control
    wire [7:0]  tx_data;
    wire [6:0]  cfg;
    wire [11:0] div_int;
    wire [3:0]  div_frac;
    wire        start_tx;
    wire        soft_rst;
    wire        baud_reload;

    // UART status and receive data
    wire        rx_busy;
    wire [7:0]  rx_data;
    wire        rx_valid;
    wire        rx_parity_err;
    wire        rx_frame_err;

    wire        tick;

    // APB Slave
    apb_slave u_apb_slave (
        .presetn         (presetn),
        .psel            (psel),
        .penable         (penable),
        .pwrite          (pwrite),
        .paddr           (paddr),
        .pwdata          (pwdata),
        .pstrb           (pstrb),
        .pready          (pready),
        .pslverr         (pslverr),
        .prdata          (prdata),
        .tx_done         (tx_done),
        .rx_busy         (rx_busy),
        .baud_int_current(div_int),
        .reg_rdata       (reg_rdata),
        .reg_sel         (reg_sel),
        .reg_wdata       (reg_wdata),
        .reg_wstrb       (reg_wstrb),
        .reg_wr_en       (reg_wr_en),
        .reg_rd_en       (reg_rd_en)
    );

    // APB Registers
    apb_regs u_apb_regs (
        .pclk            (pclk),
        .presetn         (presetn),
        .reg_sel         (reg_sel),
        .reg_wdata       (reg_wdata),
        .reg_wstrb       (reg_wstrb),
        .reg_wr_en       (reg_wr_en),
        .reg_rd_en       (reg_rd_en),
        .reg_rdata       (reg_rdata),
        .tx_done         (tx_done),
        .rx_busy         (rx_busy),
        .rx_data         (rx_data),
        .rx_valid        (rx_valid),
        .rx_parity_err   (rx_parity_err),
        .rx_frame_err    (rx_frame_err),
        .tx_data         (tx_data),
        .cfg             (cfg),
        .div_int         (div_int),
        .div_frac        (div_frac),
        .start_tx        (start_tx),
        .soft_rst        (soft_rst),
        .baud_reload     (baud_reload),
        .rts_n           (rts_n),
        .irq             (irq),
        .rx_done         (rx_done),
        .parity_err      (parity_err)
    );

    // Fractional Baud Generator
    baud_gen u_baud_gen (
        .pclk            (pclk),
        .presetn         (presetn),
        .soft_rst        (soft_rst),
        .baud_reload     (baud_reload),
        .div_int         (div_int),
        .div_frac        (div_frac),
        .tick            (tick)
    );

    // UART Transmitter
    uart_tx u_uart_tx (
        .pclk            (pclk),
        .presetn         (presetn),
        .soft_rst        (soft_rst),
        .tick            (tick),
        .cts_n           (cts_n),
        .start_tx        (start_tx),
        .tx_data         (tx_data),
        .cfg             (cfg),
        .tx              (tx),
        .tx_done         (tx_done)
    );

    // UART Receiver
    uart_rx u_uart_rx (
        .pclk            (pclk),
        .presetn         (presetn),
        .soft_rst        (soft_rst),
        .tick            (tick),
        .rx              (rx),
        .cfg             (cfg),
        .rx_data         (rx_data),
        .rx_valid        (rx_valid),
        .rx_parity_err   (rx_parity_err),
        .rx_frame_err    (rx_frame_err),
        .rx_busy         (rx_busy)
    );

endmodule
