module apb_slave (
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

    input  wire        tx_done,
    input  wire        rx_busy,
    input  wire [11:0] baud_int_current,
    input  wire [31:0] reg_rdata,
    output reg  [2:0]  reg_sel,
    output wire [31:0] reg_wdata,
    output wire [3:0]  reg_wstrb,
    output wire        reg_wr_en,
    output wire        reg_rd_en
);

    localparam [2:0] SEL_TXDATA  = 3'd0;
    localparam [2:0] SEL_RXDATA  = 3'd1;
    localparam [2:0] SEL_CFG     = 3'd2;
    localparam [2:0] SEL_CTRL    = 3'd3;
    localparam [2:0] SEL_STAT    = 3'd4;
    localparam [2:0] SEL_BAUD    = 3'd5;
    localparam [2:0] SEL_IER     = 3'd6;
    localparam [2:0] SEL_INVALID = 3'd7;

    wire access;
    wire start_tx_req, soft_rst_req;
    wire [11:0] baud_int_next;
    wire err_e1, err_e2, err_e3, err_e4, err_e5;

    // Decode all address bits to reject unaligned addresses and aliases.
    always @(*) begin
        case (paddr)
            12'h000: reg_sel = SEL_TXDATA;
            12'h004: reg_sel = SEL_RXDATA;
            12'h008: reg_sel = SEL_CFG;
            12'h00C: reg_sel = SEL_CTRL;
            12'h010: reg_sel = SEL_STAT;
            12'h014: reg_sel = SEL_BAUD;
            12'h018: reg_sel = SEL_IER;
            default: reg_sel = SEL_INVALID;
        endcase
    end

    assign pready = 1'b1;
    assign access = presetn && psel && penable && pready;

    assign start_tx_req = (reg_sel == SEL_CTRL) && pstrb[0] && pwdata[0];
    assign soft_rst_req = (reg_sel == SEL_CTRL) && pstrb[1] && pwdata[8];

    // E5 kiểm tra phần nguyên của bộ chia BAUD sau khi ghép các phần mới và cũ theo pstrb.
    assign baud_int_next[7:0]  = pstrb[0] ? pwdata[7:0]            // Lấy 8 bit thấp mới khi ghi byte 0.
                                         : baud_int_current[7:0];  // Giữ 8 bit thấp cũ khi byte 0 không được chọn.
    assign baud_int_next[11:8] = pstrb[1] ? pwdata[11:8]           // Lấy 4 bit cao của phần nguyên khi ghi byte 1.
                                         : baud_int_current[11:8]; // Giữ 4 bit cao cũ khi byte 1 không được chọn.

    assign err_e1 = (reg_sel == SEL_INVALID); // Địa chỉ APB không hợp lệ.
    assign err_e2 = (reg_sel == SEL_RXDATA) || (reg_sel == SEL_STAT); // RXDATA và STAT là thanh ghi chỉ đọc.
    assign err_e3 = !tx_done && (((reg_sel == SEL_TXDATA) && pstrb[0]) // TX bận và lệnh ghi TXDATA chọn byte thấp.
                               || (start_tx_req && !soft_rst_req)); // Hoặc TX bận và có lệnh START_TX không kèm reset mềm.
    assign err_e4 = (!tx_done || rx_busy)                          // TX hoặc RX đang bận.
                    && (((reg_sel == SEL_CFG) && pstrb[0])         // Lệnh ghi chọn byte 0 của CFG.
                        || ((reg_sel == SEL_BAUD) && (|pstrb[1:0]))); // Hoặc chọn byte 0 hay byte 1 của BAUD.
    assign err_e5 = (reg_sel == SEL_BAUD) && (baud_int_next == 12'd0); // Phần nguyên của bộ chia BAUD sau ghi bằng 0.

    assign pslverr = access                                       // Chỉ báo lỗi trong pha ACCESS hợp lệ.
                     && (err_e1 || (pwrite && (err_e2 || err_e3 || err_e4 || err_e5))); // E1 áp dụng khi đọc và ghi. E2 đến E5 chỉ khi ghi.

    assign reg_wdata = pwdata;
    assign reg_wstrb = pstrb;
    assign reg_wr_en = access &&  pwrite && !pslverr && (|pstrb);
    assign reg_rd_en = access && !pwrite && !pslverr;
    assign prdata    = reg_rd_en ? reg_rdata : 32'd0;

endmodule
