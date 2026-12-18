`timescale 1ns/1ps

module tb_uart_rx;

    localparam integer BIT_NS = 2560;

    reg pclk, presetn, soft_rst, tick, rx;
    reg [6:0] cfg;
    reg [1:0] tick_divider;
    wire [7:0] rx_data;
    wire rx_valid, rx_parity_err, rx_frame_err, rx_busy;

    reg [9:0] expected [0:63];
    integer queued, received, busy_cycles, errors;
    reg previous_valid;
    integer size_code, parity_mode, stop_count, tick_index, phase;
    integer busy_before;

    uart_rx dut (
        .pclk(pclk), .presetn(presetn), .soft_rst(soft_rst),
        .tick(tick), .rx(rx), .cfg(cfg), .rx_data(rx_data),
        .rx_valid(rx_valid), .rx_parity_err(rx_parity_err),
        .rx_frame_err(rx_frame_err), .rx_busy(rx_busy)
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

    always @(posedge pclk) begin
        #1;
        if (presetn) begin
            if (rx_busy === 1'b1)
                busy_cycles = busy_cycles + 1;
            if (rx_valid === 1'b1) begin
                check(previous_valid === 1'b0, "rx_valid is one PCLK cycle");
                if (received >= queued)
                    check(1'b0, "received unexpected frame");
                else if ({rx_frame_err, rx_parity_err, rx_data} !== expected[received]) begin
                    check(1'b0, "received data or flags differ");
                    $display("  frame %0d expected=%03h got=%03h", received,
                             expected[received], {rx_frame_err, rx_parity_err, rx_data});
                end
                received = received + 1;
            end
            previous_valid = rx_valid;
        end
    end

    task wait_tick;
        begin
            @(posedge pclk);
            while (tick !== 1'b1)
                @(posedge pclk);
            #2;
        end
    endtask

    task drive_frame;
        input [7:0] data_byte;
        input integer data_bits;
        input integer parity_kind; // 0: none, 1: even, 2: odd
        input integer stop_bits;
        input integer bit_time_ns;
        input bad_parity;
        input integer bad_stop;
        input expect_rx;
        integer bit_index, stop_index;
        reg parity_value;
        reg [7:0] data_mask;
        begin
            data_mask = 8'hFF >> (8 - data_bits);
            if (expect_rx) begin
                expected[queued] = {(bad_stop != 0), bad_parity, data_byte & data_mask};
                queued = queued + 1;
            end
            parity_value = 1'b0;
            rx = 1'b0;
            #(bit_time_ns);
            for (bit_index = 0; bit_index < data_bits; bit_index = bit_index + 1) begin
                rx = data_byte[bit_index];
                parity_value = parity_value ^ data_byte[bit_index];
                #(bit_time_ns);
            end
            if (parity_kind != 0) begin
                rx = parity_value ^ (parity_kind == 2) ^ bad_parity;
                #(bit_time_ns);
            end
            for (stop_index = 1; stop_index <= stop_bits; stop_index = stop_index + 1) begin
                rx = (stop_index != bad_stop);
                #(bit_time_ns);
            end
            rx = 1'b1;
        end
    endtask

    task settle_and_check;
        begin
            #(BIT_NS);
            check(received == queued, "all expected frames received");
            check(rx_busy === 1'b0, "receiver returns to idle");
        end
    endtask

    initial begin
        pclk           = 1'b0;
        presetn        = 1'b0;
        soft_rst       = 1'b0;
        rx             = 1'b1;
        cfg            = 7'h03;
        queued         = 0;
        received       = 0;
        busy_cycles    = 0;
        errors         = 0;
        previous_valid = 1'b0;

        repeat (3) @(negedge pclk);
        presetn = 1'b1;

        $display("TEST: TC-RX-01 start detection and validation");
        wait_tick;
        rx = 1'b0;
        @(negedge pclk);
        check(dut.rx_low === 1'b0, "RX input does not bypass synchronizer");
        repeat (2) @(negedge pclk);
        check(dut.rx_low === 1'b1, "RX reaches synchronizer output");
        wait_tick;
        check(rx_busy === 1'b0, "start detection is not yet confirmation");
        // rx_datapath xác nhận start ở tick_cnt == 6, tức tick thứ 7 sau tick phát hiện cạnh,
        // sớm một tick so với bản đầu để bù độ trễ phát hiện cạnh theo tick (cần cho H4.28).
        for (tick_index = 1; tick_index < 7; tick_index = tick_index + 1) begin
            wait_tick;
            check(rx_busy === 1'b0, "start waits seven ticks after detection");
        end
        wait_tick;
        check(rx_busy === 1'b1, "start confirmed on seventh tick");
        @(negedge pclk);
        rx       = 1'b1;
        soft_rst = 1'b1;
        @(negedge pclk);
        soft_rst = 1'b0;
        settle_and_check;

        $display("TEST: TC-RX-02 all 24 formats, including zero extension");
        for (size_code = 0; size_code < 4; size_code = size_code + 1)
            for (parity_mode = 0; parity_mode < 3; parity_mode = parity_mode + 1)
                for (stop_count = 1; stop_count <= 2; stop_count = stop_count + 1) begin
                    cfg = {2'b00, (parity_mode == 1), (parity_mode != 0),
                           (stop_count == 2), size_code[1:0]};
                    drive_frame(8'hE6, size_code + 5, parity_mode, stop_count,
                                BIT_NS, 1'b0, 0, 1'b1);
                    settle_and_check;
                end

        $display("TEST: TC-RX-03 parity and stop-bit errors");
        cfg = 7'h1F;
        drive_frame(8'h5A, 8, 1, 2, BIT_NS, 1'b1, 0, 1'b1);
        settle_and_check;
        drive_frame(8'hA5, 8, 1, 2, BIT_NS, 1'b0, 1, 1'b1);
        settle_and_check;
        drive_frame(8'h37, 8, 1, 2, BIT_NS, 1'b0, 2, 1'b1);
        settle_and_check;

        $display("TEST: TC-RX-04 baud mismatch +/-2 percent");
        for (phase = 0; phase < 8; phase = phase + 1) begin
            wait_tick;
            #(phase * 20 + 1);
            drive_frame(8'h55, 8, 1, 2, 2510, 1'b0, 0, 1'b1);
            settle_and_check;
            wait_tick;
            #(phase * 20 + 1);
            drive_frame(8'hAA, 8, 1, 2, 2612, 1'b0, 0, 1'b1);
            settle_and_check;
        end

        $display("TEST: TC-RX-05 back-to-back frames");
        cfg = 7'h03;
        drive_frame(8'hA5, 8, 0, 1, BIT_NS, 1'b0, 0, 1'b1);
        drive_frame(8'h3C, 8, 0, 1, BIT_NS, 1'b0, 0, 1'b1);
        settle_and_check;

        $display("TEST: TC-RX-06 reject a pulse shorter than 0.4 bit");
        busy_before = busy_cycles;
        rx = 1'b0;
        #1000;
        rx = 1'b1;
        settle_and_check;
        check(busy_cycles == busy_before, "short pulse never asserts rx_busy");

        $display("TEST: TC-RX-07 receiver disabled");
        cfg = 7'h43;
        busy_before = busy_cycles;
        drive_frame(8'h12, 8, 0, 1, BIT_NS, 1'b0, 0, 1'b0);
        settle_and_check;
        check(busy_cycles == busy_before, "RX disable prevents receive state");

        if (errors == 0)
            $display("PASS: tb_uart_rx (%0d frames)", received);
        else
            $display("FAIL: tb_uart_rx (%0d errors)", errors);
        $finish;
    end

    initial begin
        #3000000;
        $display("FAIL: tb_uart_rx watchdog expired");
        $finish;
    end

endmodule
