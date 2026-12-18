`timescale 1ns/1ps

module tb_apb_uart;

    localparam [11:0] ADDR_TXDATA = 12'h000;
    localparam [11:0] ADDR_RXDATA = 12'h004;
    localparam [11:0] ADDR_CFG    = 12'h008;
    localparam [11:0] ADDR_CTRL   = 12'h00C;
    localparam [11:0] ADDR_STAT   = 12'h010;
    localparam [11:0] ADDR_BAUD   = 12'h014;
    localparam [11:0] ADDR_IER    = 12'h018;

    reg         pclk;
    reg         presetn;
    reg         psel;
    reg         penable;
    reg         pwrite;
    reg  [11:0] paddr;
    reg  [31:0] pwdata;
    reg  [3:0]  pstrb;
    reg         rx;
    reg         cts_n;

    wire        pready;
    wire        pslverr;
    wire [31:0] prdata;
    wire        tx;
    wire        rts_n;
    wire        irq;

    integer checks;
    integer errors;

    apb_uart dut (
        .pclk    (pclk),
        .presetn (presetn),
        .psel    (psel),
        .penable (penable),
        .pwrite  (pwrite),
        .paddr   (paddr),
        .pwdata  (pwdata),
        .pstrb   (pstrb),
        .pready  (pready),
        .pslverr (pslverr),
        .prdata  (prdata),
        .rx      (rx),
        .cts_n   (cts_n),
        .tx      (tx),
        .rts_n   (rts_n),
        .irq     (irq)
    );

    always #20 pclk = ~pclk;

    task check;
        input condition;
        input [8*96-1:0] description;
        begin
            checks = checks + 1;
            if (condition !== 1'b1) begin
                errors = errors + 1;
                $display("FAIL @ %0t: %0s", $time, description);
            end
        end
    endtask

    task hard_reset;
        begin
            @(negedge pclk);
            presetn = 1'b0;
            rx      = 1'b1;
            cts_n   = 1'b0;
            psel    = 1'b0;
            penable = 1'b0;
            repeat (3) @(negedge pclk);
            check(rts_n === 1'b1, "RTS is inactive during reset");
            presetn = 1'b1;
            @(negedge pclk);
            check(rts_n === 1'b0, "RX is ready after reset");
            check(tx === 1'b1, "TX is idle after reset");
            check(irq === 1'b0, "IRQ is low after reset");
        end
    endtask

    task apb_transfer;
        input        is_write;
        input [11:0] address;
        input [31:0] write_data;
        input [3:0]  strobes;
        input        expected_error;
        output [31:0] read_data;
        begin
            // SETUP. Drive at the falling edge and hold through rising edge.
            @(negedge pclk);
            psel    = 1'b1;
            penable = 1'b0;
            pwrite  = is_write;
            paddr   = address;
            pwdata  = write_data;
            pstrb   = strobes;

            @(posedge pclk);
            check(pslverr === 1'b0, "PSLVERR is low in SETUP");

            // ACCESS. Read before any register update at completion.
            @(negedge pclk);
            penable = 1'b1;
            @(posedge pclk);
            read_data = prdata;
            check(pready === 1'b1, "PREADY is high in ACCESS");
            check(pslverr === expected_error, "PSLVERR matches ACCESS expectation");
            if (pslverr !== expected_error)
                $display("  addr=0x%03h write=%b expected PSLVERR=%b got=%b",
                         address, is_write, expected_error, pslverr);

            @(negedge pclk);
            psel    = 1'b0;
            penable = 1'b0;
            pwrite  = 1'b0;
            pstrb   = 4'b0000;
        end
    endtask

    task apb_read_check;
        input [11:0] address;
        input [31:0] expected;
        reg   [31:0] actual;
        begin
            apb_transfer(1'b0, address, 32'd0, 4'b0000, 1'b0, actual);
            check(actual === expected, "APB read data matches expectation");
            if (actual !== expected)
                $display("  addr=0x%03h expected=0x%08h got=0x%08h",
                         address, expected, actual);
        end
    endtask

    task apb_write_check;
        input [11:0] address;
        input [31:0] data;
        input [3:0]  strobes;
        input        expected_error;
        reg   [31:0] read_data;
        begin
            apb_transfer(1'b1, address, data, strobes, expected_error, read_data);
        end
    endtask

    task check_reset_registers;
        begin
            apb_read_check(ADDR_CFG,    32'h0000_0000);
            apb_read_check(ADDR_BAUD,   32'h0000_900D);
            apb_read_check(ADDR_IER,    32'h0000_0000);
            apb_read_check(ADDR_STAT,   32'h0000_0001);
            apb_read_check(ADDR_RXDATA, 32'h0000_0000);
        end
    endtask

    initial begin : run_tests
        reg [31:0] read_data;

        pclk    = 1'b0;
        presetn = 1'b1;
        psel    = 1'b0;
        penable = 1'b0;
        pwrite  = 1'b0;
        paddr   = 12'd0;
        pwdata  = 32'd0;
        pstrb   = 4'b0000;
        rx      = 1'b1;
        cts_n   = 1'b0;
        checks  = 0;
        errors  = 0;

        $display("TEST: hard reset and register defaults");
        hard_reset;
        check_reset_registers;

        $display("TEST: PSTRB, zero strobe and reserved bits");
        apb_write_check(ADDR_CFG,  32'hFFFF_FF83, 4'b0001, 1'b0);
        apb_read_check(ADDR_CFG,   32'h0000_0003);
        apb_write_check(ADDR_CFG,  32'd0,        4'b0000, 1'b0);
        apb_read_check(ADDR_CFG,   32'h0000_0003);
        apb_write_check(ADDR_IER,  32'hFFFF_FFFF, 4'b0001, 1'b0);
        apb_read_check(ADDR_IER,   32'h0000_0007);
        apb_write_check(ADDR_BAUD, 32'h0000_0021, 4'b0001, 1'b0);
        apb_read_check(ADDR_BAUD,  32'h0000_9021);
        apb_write_check(ADDR_BAUD, 32'h0000_4200, 4'b0010, 1'b0);
        apb_read_check(ADDR_BAUD,  32'h0000_4221);

        $display("TEST: APB errors E1, E2 and E5");
        apb_transfer(1'b0, 12'h01C, 32'd0, 4'b0000, 1'b1, read_data);
        apb_transfer(1'b0, 12'h009, 32'd0, 4'b0000, 1'b1, read_data);
        apb_write_check(ADDR_RXDATA, 32'h0000_00FF, 4'b0001, 1'b1);
        apb_write_check(ADDR_STAT,   32'h0000_00FF, 4'b0001, 1'b1);
        apb_read_check(ADDR_RXDATA,  32'h0000_0000);
        apb_read_check(ADDR_STAT,    32'h0000_0001);
        apb_write_check(ADDR_BAUD,   32'h0000_A000, 4'b0011, 1'b1);
        apb_read_check(ADDR_BAUD,    32'h0000_4221);
        apb_write_check(ADDR_BAUD,   32'h0000_900D, 4'b0011, 1'b0);
        apb_write_check(ADDR_BAUD,   32'h0000_0000, 4'b0001, 1'b1);
        apb_read_check(ADDR_BAUD,    32'h0000_900D);

        $display("TEST: APB errors E3 and E4 while TX is busy");
        cts_n = 1'b1;
        repeat (3) @(negedge pclk);
        apb_write_check(ADDR_TXDATA, 32'h0000_005A, 4'b0001, 1'b0);
        apb_write_check(ADDR_CTRL,   32'h0000_0001, 4'b0001, 1'b0);
        apb_read_check(ADDR_STAT,    32'h0000_0000);
        apb_write_check(ADDR_TXDATA, 32'h0000_00A5, 4'b0001, 1'b1);
        apb_write_check(ADDR_CTRL,   32'h0000_0001, 4'b0001, 1'b1);
        apb_write_check(ADDR_CFG,    32'h0000_0002, 4'b0001, 1'b1);
        apb_write_check(ADDR_BAUD,   32'h0000_0010, 4'b0011, 1'b1);
        apb_read_check(ADDR_CFG,     32'h0000_0003);
        apb_read_check(ADDR_BAUD,    32'h0000_900D);

        $display("TEST: soft reset takes priority over start_tx");
        apb_write_check(ADDR_CTRL, 32'h0000_0101, 4'b0011, 1'b0);
        check_reset_registers;

        $display("TEST: APB error E4 while RX is busy");
        hard_reset;
        rx = 1'b0;
        // Default BAUD uses 217 PCLK cycles per bit. After 180 cycles,
        // the receiver has confirmed the start bit and is receiving data.
        repeat (180) @(negedge pclk);
        apb_read_check(ADDR_STAT,  32'h0000_0009);
        apb_write_check(ADDR_CFG,  32'h0000_0003, 4'b0001, 1'b1);
        apb_write_check(ADDR_BAUD, 32'h0000_0010, 4'b0011, 1'b1);
        apb_read_check(ADDR_CFG,   32'h0000_0000);
        apb_read_check(ADDR_BAUD,  32'h0000_900D);
        apb_write_check(ADDR_CTRL, 32'h0000_0100, 4'b0010, 1'b0);
        rx = 1'b1;
        check_reset_registers;

        if (errors == 0)
            $display("PASS: tb_apb_uart (%0d checks)", checks);
        else
            $display("FAIL: tb_apb_uart (%0d errors / %0d checks)", errors, checks);

        $finish;
    end

    initial begin
        #100000;
        $display("FAIL: tb_apb_uart watchdog expired");
        $finish;
    end

endmodule
