`timescale 1ns/1ps

module tb_uart_tx;

    reg pclk, presetn, soft_rst, tick;
    reg cts_n, start_tx;
    reg [7:0] tx_data;
    reg [6:0] cfg;
    wire tx, tx_done;

    reg [1:0] tick_divider;
    integer errors;
    integer size_code, parity_mode, stop_count;

    uart_tx dut (
        .pclk(pclk), .presetn(presetn), .soft_rst(soft_rst), .tick(tick),
        .cts_n(cts_n), .start_tx(start_tx), .tx_data(tx_data), .cfg(cfg),
        .tx(tx), .tx_done(tx_done)
    );

    always #20 pclk = ~pclk;

    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            tick_divider <= 2'd0;
            tick <= 1'b0;
        end else begin
            tick_divider <= tick_divider + 2'd1;
            tick <= (tick_divider == 2'd3);
        end
    end

    task check;
        input condition;
        input [8*90-1:0] description;
        begin
            if (condition !== 1'b1) begin
                errors = errors + 1;
                $display("FAIL @ %0t: %0s (cfg=%02h)", $time, description, cfg);
            end
        end
    endtask

    task request_tx;
        input [7:0] data_byte;
        begin
            @(negedge pclk);
            tx_data  = data_byte;
            start_tx = 1'b1;
            @(negedge pclk);
            start_tx = 1'b0;
            // Any following frame must still use the latched byte.
            tx_data  = ~data_byte;
        end
    endtask

    // Starts after the edge that placed the bit on TX.
    // Returns after the edge that advances to the next bit.
    task check_bit;
        input expected_bit;
        integer tick_index;
        begin
            check(tx === expected_bit && tx_done === 1'b0, "value and busy at bit start");
            for (tick_index = 1; tick_index <= 16; tick_index = tick_index + 1) begin
                @(posedge pclk);
                while (tick !== 1'b1) begin
                    #1;
                    check(tx === expected_bit && tx_done === 1'b0, "bit held between ticks");
                    @(posedge pclk);
                end
                #1;
                if (tick_index < 16)
                    check(tx === expected_bit && tx_done === 1'b0, "bit held for 16 ticks");
            end
        end
    endtask

    task check_frame;
        input [7:0] data_byte;
        input integer data_bits;
        input integer parity_kind; // 0: none, 1: even, 2: odd
        input integer stop_bits;
        integer bit_index, wait_cycles;
        reg parity_value;
        begin
            wait_cycles = 0;
            while (tx !== 1'b0 && wait_cycles < 20) begin
                @(posedge pclk);
                #1;
                wait_cycles = wait_cycles + 1;
            end
            check(tx === 1'b0, "start bit observed within 20 cycles");
            check_bit(1'b0);
            parity_value = 1'b0;
            for (bit_index = 0; bit_index < data_bits; bit_index = bit_index + 1) begin
                check_bit(data_byte[bit_index]);
                parity_value = parity_value ^ data_byte[bit_index];
            end
            if (parity_kind != 0)
                check_bit(parity_value ^ (parity_kind == 2));
            for (bit_index = 0; bit_index < stop_bits; bit_index = bit_index + 1)
                check_bit(1'b1);
            check(tx === 1'b1 && tx_done === 1'b1, "TX returns to idle after final stop bit");
        end
    endtask

    initial begin
        pclk     = 1'b0;
        presetn  = 1'b0;
        soft_rst = 1'b0;
        cts_n    = 1'b0;
        start_tx = 1'b0;
        tx_data  = 8'd0;
        cfg      = 7'h03;
        errors   = 0;

        repeat (3) @(negedge pclk);
        check(tx === 1'b1 && tx_done === 1'b1, "reset drives TX idle");
        presetn = 1'b1;
        repeat (4) @(negedge pclk);

        $display("TEST: CTS gate and two consecutive TX requests");
        cts_n = 1'b1;
        repeat (4) @(negedge pclk);
        request_tx(8'hA5);
        repeat (24) begin
            @(negedge pclk);
            check(tx === 1'b1 && tx_done === 1'b0, "CTS holds pending TX");
        end
        cts_n = 1'b0;
        check_frame(8'hA5, 8, 0, 1);
        request_tx(8'h3C);
        check_frame(8'h3C, 8, 0, 1);

        $display("TEST: all 24 UART TX formats");
        for (size_code = 0; size_code < 4; size_code = size_code + 1)
            for (parity_mode = 0; parity_mode < 3; parity_mode = parity_mode + 1)
                for (stop_count = 1; stop_count <= 2; stop_count = stop_count + 1) begin
                    cfg = {2'b00, (parity_mode == 1), (parity_mode != 0),
                           (stop_count == 2), size_code[1:0]};
                    request_tx(8'hA6);
                    check_frame(8'hA6, size_code + 5, parity_mode, stop_count);
                end

        $display("TEST: TX disable and soft reset during a frame");
        cfg = 7'h23;
        request_tx(8'h00);
        repeat (24) begin
            @(negedge pclk);
            check(tx === 1'b1 && tx_done === 1'b1, "TX disable ignores start_tx");
        end
        cfg = 7'h03;
        request_tx(8'h00);
        repeat (16) @(negedge pclk);
        check(tx === 1'b0 && tx_done === 1'b0, "frame active before reset");
        soft_rst = 1'b1;
        @(negedge pclk);
        check(tx === 1'b1 && tx_done === 1'b1, "soft reset aborts frame");
        soft_rst = 1'b0;

        if (errors == 0)
            $display("PASS: tb_uart_tx");
        else
            $display("FAIL: tb_uart_tx (%0d errors)", errors);
        $finish;
    end

    initial begin
        #2000000;
        $display("FAIL: tb_uart_tx watchdog expired");
        $finish;
    end

endmodule
