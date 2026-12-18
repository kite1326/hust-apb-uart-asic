`timescale 1ns/1ps

module tb_baud_gen;

    reg pclk, presetn, soft_rst, baud_reload;
    reg [11:0] div_int;
    reg [3:0] div_frac;
    wire tick;

    integer errors;
    integer cycle;

    baud_gen dut (
        .pclk(pclk), .presetn(presetn), .soft_rst(soft_rst),
        .baud_reload(baud_reload), .div_int(div_int), .div_frac(div_frac),
        .tick(tick)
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

    // Independent reference: tick n is due on cycle n*D + floor(n*F/16).
    // Start with cycle zero at the falling edge following reset or reload.
    task check_ticks;
        input integer integer_divisor;
        input integer fraction;
        input integer tick_count;
        integer tick_index;
        integer due_cycle;
        integer previous_cycle;
        begin
            previous_cycle = 0;
            for (tick_index = 1; tick_index <= tick_count; tick_index = tick_index + 1) begin
                due_cycle = tick_index * integer_divisor + (tick_index * fraction) / 16;
                for (cycle = previous_cycle + 1; cycle <= due_cycle; cycle = cycle + 1) begin
                    @(negedge pclk);
                    if (tick !== (cycle == due_cycle)) begin
                        errors = errors + 1;
                        $display("FAIL @ %0t: D=%0d F=%0d cycle=%0d next_tick=%0d tick=%b",
                                 $time, integer_divisor, fraction, cycle, due_cycle, tick);
                    end
                end
                previous_cycle = due_cycle;
            end
        end
    endtask

    task reload;
        input [11:0] integer_divisor;
        input [3:0]  fraction;
        begin
            @(negedge pclk);
            div_int     = integer_divisor;
            div_frac    = fraction;
            baud_reload = 1'b1;
            @(negedge pclk);
            check(tick === 1'b0, "reload suppresses tick");
            baud_reload = 1'b0;
        end
    endtask

    initial begin
        pclk        = 1'b0;
        presetn     = 1'b0;
        soft_rst    = 1'b0;
        baud_reload = 1'b0;
        div_int     = 12'd5;
        div_frac    = 4'd0;
        errors      = 0;

        repeat (3) @(negedge pclk);
        check(tick === 1'b0, "tick low during reset");
        presetn = 1'b1;

        $display("TEST: TC-BG-01 integer divisor");
        check_ticks(5, 0, 8);

        $display("TEST: TC-BG-02 BAUD=0x900D, all 16 intervals");
        reload(12'd13, 4'd9);
        check_ticks(13, 9, 16);

        $display("TEST: TC-BG-03 reload, soft reset and divisor limits");
        // Interrupt a non-empty count and fraction phase.
        repeat (6) @(negedge pclk);
        reload(12'd7, 4'd5);
        check_ticks(7, 5, 5);

        repeat (4) @(negedge pclk);
        soft_rst = 1'b1;
        @(negedge pclk);
        check(tick === 1'b0, "soft reset suppresses tick");
        soft_rst = 1'b0;
        check_ticks(7, 5, 5);

        reload(12'd1, 4'd0);
        check_ticks(1, 0, 5);
        reload(12'hFFF, 4'hF);
        check_ticks(4095, 15, 2);

        if (errors == 0)
            $display("PASS: tb_baud_gen");
        else
            $display("FAIL: tb_baud_gen (%0d errors)", errors);
        $finish;
    end

    initial begin
        #500000;
        $display("FAIL: tb_baud_gen watchdog expired");
        $finish;
    end

endmodule
