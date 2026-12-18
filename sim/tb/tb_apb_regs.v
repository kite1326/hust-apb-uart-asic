`timescale 1ns/1ps

module tb_apb_regs;

    localparam [2:0] SEL_RXDATA = 3'd1,
                     SEL_STAT   = 3'd4,
                     SEL_IER    = 3'd6;

    reg pclk, presetn;
    reg [2:0] reg_sel;
    reg [31:0] reg_wdata;
    reg [3:0] reg_wstrb;
    reg reg_wr_en, reg_rd_en;
    reg tx_done, rx_busy;
    reg [7:0] rx_data;
    reg rx_valid, rx_parity_err, rx_frame_err;
    wire [31:0] reg_rdata;
    wire rts_n, irq;
    wire [7:0] tx_data;
    wire [6:0] cfg;
    wire [11:0] div_int;
    wire [3:0] div_frac;
    wire start_tx, soft_rst, baud_reload;

    integer errors;

    apb_regs dut (
        .pclk(pclk), .presetn(presetn),
        .reg_sel(reg_sel), .reg_wdata(reg_wdata), .reg_wstrb(reg_wstrb),
        .reg_wr_en(reg_wr_en), .reg_rd_en(reg_rd_en), .reg_rdata(reg_rdata),
        .tx_done(tx_done), .rx_busy(rx_busy), .rx_data(rx_data),
        .rx_valid(rx_valid), .rx_parity_err(rx_parity_err),
        .rx_frame_err(rx_frame_err), .rts_n(rts_n), .irq(irq),
        .tx_data(tx_data), .cfg(cfg),
        .div_int(div_int), .div_frac(div_frac),
        .start_tx(start_tx), .soft_rst(soft_rst),
        .baud_reload(baud_reload)
    );

    always #20 pclk = ~pclk;

    task check;
        input condition;
        input [8*80-1:0] description;
        begin
            if (condition !== 1'b1) begin
                errors = errors + 1;
                $display("FAIL @ %0t: %0s", $time, description);
            end
        end
    endtask

    task check_stat;
        input [7:0] expected;
        begin
            reg_sel = SEL_STAT;
            #1;
            check(reg_rdata === {24'd0, expected}, "STAT readback");
            if (reg_rdata !== {24'd0, expected})
                $display("  STAT expected=%02h actual=%08h", expected, reg_rdata);
        end
    endtask

    task write_ier;
        input [2:0] value;
        begin
            @(negedge pclk);
            reg_sel   = SEL_IER;
            reg_wdata = {29'd0, value};
            reg_wstrb = 4'b0001;
            reg_wr_en = 1'b1;
            @(negedge pclk);
            reg_wr_en = 1'b0;
            @(negedge pclk);
        end
    endtask

    task push_byte;
        input [7:0] value;
        input       parity_bad;
        input       frame_bad;
        begin
            @(negedge pclk);
            rx_data       = value;
            rx_parity_err = parity_bad;
            rx_frame_err  = frame_bad;
            rx_valid      = 1'b1;
            @(negedge pclk);
            rx_valid      = 1'b0;
            @(negedge pclk);
        end
    endtask

    task read_rx;
        input [7:0] expected;
        begin
            @(negedge pclk);
            reg_sel   = SEL_RXDATA;
            reg_rd_en = 1'b1;
            @(posedge pclk);
            check(reg_rdata === {24'd0, expected}, "RXDATA readback");
            @(negedge pclk);
            reg_rd_en = 1'b0;
            @(negedge pclk);
        end
    endtask

    initial begin
        pclk          = 1'b0;
        presetn       = 1'b0;
        reg_sel       = SEL_STAT;
        reg_wdata     = 32'd0;
        reg_wstrb     = 4'd0;
        reg_wr_en     = 1'b0;
        reg_rd_en     = 1'b0;
        tx_done       = 1'b1;
        rx_busy       = 1'b0;
        rx_data       = 8'd0;
        rx_valid      = 1'b0;
        rx_parity_err = 1'b0;
        rx_frame_err  = 1'b0;
        errors        = 0;

        repeat (3) @(negedge pclk);
        check(rts_n === 1'b1 && irq === 1'b0, "RTS inactive and IRQ clear in reset");
        presetn = 1'b1;
        @(negedge pclk);
        check_stat(8'h01);
        check(rts_n === 1'b0 && irq === 1'b0, "empty RX buffer is ready");

        $display("TEST: TH1 simultaneous RXDATA read and new byte");
        push_byte(8'hA5, 1'b0, 1'b0);
        check_stat(8'h03);
        @(negedge pclk);
        reg_sel   = SEL_RXDATA;
        reg_rd_en = 1'b1;
        rx_data   = 8'h3C;
        rx_valid  = 1'b1;
        @(posedge pclk);
        check(reg_rdata === 32'h0000_00A5, "TH1 returns old byte A");
        @(negedge pclk);
        reg_rd_en = 1'b0;
        rx_valid  = 1'b0;
        check_stat(8'h03);
        check(rts_n === 1'b1, "TH1 leaves new byte pending");
        read_rx(8'h3C);
        check_stat(8'h01);
        check(rts_n === 1'b0, "read frees RX buffer");

        $display("TEST: overrun preserves old data and its error flags");
        write_ier(3'b100);
        push_byte(8'h57, 1'b1, 1'b0);
        check_stat(8'h07);
        check(irq === 1'b1, "parity error raises IRQ");
        push_byte(8'hE2, 1'b0, 1'b1);
        check_stat(8'h87);
        read_rx(8'h57);
        check_stat(8'h01);
        check(irq === 1'b0 && rts_n === 1'b0, "read clears RX and error IRQ");

        $display("TEST: IRQ masks, framing error and multiple sources");
        write_ier(3'b000);
        push_byte(8'h81, 1'b0, 1'b1);
        check_stat(8'h43);
        check(irq === 1'b0, "IER masks all active sources");
        write_ier(3'b100);
        check(irq === 1'b1, "framing error raises IRQ");
        write_ier(3'b010);
        check(irq === 1'b1, "RX done raises IRQ");
        write_ier(3'b111);
        read_rx(8'h81);
        check(irq === 1'b1, "TX done holds IRQ after RX clear");
        tx_done = 1'b0;
        @(negedge pclk);
        check(irq === 1'b0, "IRQ clears when the remaining source clears");

        if (errors == 0)
            $display("PASS: tb_apb_regs");
        else
            $display("FAIL: tb_apb_regs (%0d errors)", errors);
        $finish;
    end

    initial begin
        #20000;
        $display("FAIL: tb_apb_regs watchdog expired");
        $finish;
    end

endmodule
