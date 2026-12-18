module apb_regs (
    input  wire        pclk,
    input  wire        presetn,

    input  wire [2:0]  reg_sel,
    input  wire [31:0] reg_wdata,
    input  wire [3:0]  reg_wstrb,
    input  wire        reg_wr_en,
    input  wire        reg_rd_en,
    output reg  [31:0] reg_rdata,

    input  wire        tx_done,
    input  wire        rx_busy,
    input  wire [7:0]  rx_data,
    input  wire        rx_valid,
    input  wire        rx_parity_err,
    input  wire        rx_frame_err,

    output reg  [7:0]  tx_data,
    output reg  [6:0]  cfg,
    output reg  [11:0] div_int,
    output reg  [3:0]  div_frac,
    output wire        start_tx,
    output wire        soft_rst,
    output wire        baud_reload,
    output wire        rts_n,
    output reg         irq,
    output reg         rx_done,
    output reg         parity_err
);

    localparam [2:0] SEL_TXDATA = 3'd0;
    localparam [2:0] SEL_RXDATA = 3'd1;
    localparam [2:0] SEL_CFG    = 3'd2;
    localparam [2:0] SEL_CTRL   = 3'd3;
    localparam [2:0] SEL_STAT   = 3'd4;
    localparam [2:0] SEL_BAUD   = 3'd5;
    localparam [2:0] SEL_IER    = 3'd6;

    reg [7:0] rxdata_reg;
    reg [2:0] ier;
    reg frame_err, overrun;
    reg rts_reset_hold; //cờ 1 bit giữ rts_n = 1 trong quá trình reset

    wire ctrl_write, baud_write, rxdata_read;

    // Upper APB byte lanes are reserved in this register map.
    wire unused_write_lanes = &{reg_wdata[31:16], reg_wstrb[3:2]};                      //

    assign ctrl_write  = reg_wr_en && (reg_sel == SEL_CTRL);
    assign baud_write  = reg_wr_en && (reg_sel == SEL_BAUD);
    assign rxdata_read = reg_rd_en && (reg_sel == SEL_RXDATA);

    // These enables are sampled at the edge that completes APB ACCESS.
    assign soft_rst    = ctrl_write && reg_wstrb[1] && reg_wdata[8];
    assign start_tx    = ctrl_write && reg_wstrb[0] && reg_wdata[0] && !soft_rst;
    assign baud_reload = baud_write && (|reg_wstrb[1:0]);

    assign rts_n = rts_reset_hold || cfg[6] || rx_done;                                 //

    // Use the stored value during ACCESS, including when RX completes.
    always @(*) begin
        case (reg_sel)
            SEL_TXDATA: reg_rdata = {24'd0, tx_data};
            SEL_RXDATA: reg_rdata = {24'd0, rxdata_reg};
            SEL_CFG:    reg_rdata = {25'd0, cfg};
            SEL_CTRL:   reg_rdata = 32'd0;                                  //CTRL - Đọc trả 0
            SEL_STAT:   reg_rdata = {24'd0, overrun, frame_err, cfg[6:5],
                                    rx_busy, parity_err, rx_done, tx_done};
            SEL_BAUD:   reg_rdata = {16'd0, div_frac, div_int};
            SEL_IER:    reg_rdata = {29'd0, ier};
            default:    reg_rdata = 32'd0;
        endcase
    end

    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            tx_data <= 8'd1;
            cfg      <= 7'd0;
            div_int  <= 12'd13;
            div_frac <= 4'd9;
            ier      <= 3'd0;
        end else if (soft_rst) begin
            tx_data <= 8'd0;
            cfg      <= 7'd0;
            div_int  <= 12'd13;
            div_frac <= 4'd9;
            ier      <= 3'd0;
        end else if (reg_wr_en) begin
            case (reg_sel)
                SEL_TXDATA: if (reg_wstrb[0]) tx_data <= reg_wdata[7:0];
                SEL_CFG:    if (reg_wstrb[0]) cfg     <= reg_wdata[6:0];
                SEL_BAUD: begin
                    if (reg_wstrb[0])
                        div_int[7:0] <= reg_wdata[7:0];
                    if (reg_wstrb[1]) begin
                        div_int[11:8] <= reg_wdata[11:8];
                        div_frac      <= reg_wdata[15:12];
                    end
                end
                SEL_IER: if (reg_wstrb[0]) ier <= reg_wdata[2:0];
                default: begin end
            endcase
        end
    end

    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            rxdata_reg <= 8'd0;
            rx_done    <= 1'b0;
            parity_err <= 1'b0;
            frame_err  <= 1'b0;
            overrun    <= 1'b0;
        end else if (soft_rst) begin
            rxdata_reg <= 8'd0;
            rx_done    <= 1'b0;
            parity_err <= 1'b0;
            frame_err  <= 1'b0;
            overrun    <= 1'b0;
        end else begin
            if (rxdata_read) begin
                rx_done    <= 1'b0;
                parity_err <= 1'b0;
                frame_err  <= 1'b0;
                overrun    <= 1'b0;
            end

            if (rx_valid) begin
                if (!rx_done || rxdata_read) begin  //Nếu dữ liệu cũ đã được đọc hoặc có lệnh đọc từ host, thì ghi dữ liệu mới
                    // A simultaneous read consumes the old byte and frees the slot.
                    rxdata_reg <= rx_data;
                    rx_done    <= 1'b1;
                    parity_err <= rx_parity_err;
                    frame_err  <= rx_frame_err;
                end else begin
                    overrun <= 1'b1;
                end
            end
        end
    end

    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            rts_reset_hold <= 1'b1;
            irq            <= 1'b0;
        end else begin
            rts_reset_hold <= soft_rst;
            if (soft_rst)
                irq <= 1'b0;
            else
                irq <= (ier[0] && tx_done)
                       || (ier[1] && rx_done)
                       || (ier[2] && (parity_err || frame_err || overrun));
        end
    end

endmodule
