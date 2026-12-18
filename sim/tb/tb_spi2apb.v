`timescale 1ns/1ps

module tb_spi2apb;

    localparam integer HALF_SCLK_NS = 200; // 2.5 MHz, PCLK = 25 MHz
    localparam [31:0] APB_READ_VALUE = 32'h8A51_C3E7;

    reg pclk, presetn;
    reg spi_cs_n, spi_sclk, spi_mosi;
    wire spi_miso;
    wire psel, penable, pwrite;
    wire [11:0] paddr;
    wire [31:0] pwdata;
    wire [3:0] pstrb;

    reg expected_write, model_error;
    reg [11:0] expected_address;
    reg [31:0] expected_write_data;
    integer expected_launch_edge;
    integer wait_cycles, access_cycles;
    wire pready = (access_cycles >= wait_cycles);
    wire pslverr = psel && penable && model_error;
    wire [31:0] prdata = model_error ? 32'd0 : APB_READ_VALUE;

    integer errors, phase, spi_edges, setup_count, completion_count;
    reg waiting_for_access;
    time last_spi_rise;

    spi2apb dut (
        .pclk(pclk), .presetn(presetn), .spi_cs_n(spi_cs_n), .spi_sclk(spi_sclk),
        .spi_mosi(spi_mosi), .spi_miso(spi_miso), .psel(psel), .penable(penable),
        .pwrite(pwrite), .paddr(paddr), .pwdata(pwdata), .pstrb(pstrb),
        .pready(pready), .prdata(prdata), .pslverr(pslverr)
    );

    always #20 pclk = ~pclk;

    task check;
        input condition;
        input [8*92-1:0] description;
        begin
            if (condition !== 1'b1) begin
                errors = errors + 1;
                $display("FAIL @ %0t: %0s", $time, description);
            end
        end
    endtask

    // APB slave model and monitor at the sampling edge of PCLK.
    always @(posedge pclk) begin
        if (!presetn) begin
            setup_count        <= 0;
            completion_count   <= 0;
            access_cycles      <= 0;
            waiting_for_access <= 1'b0;
        end else begin
            check(!penable || psel, "PENABLE requires PSEL");
            if (waiting_for_access)
                check(psel && penable, "SETUP or stalled ACCESS must be followed by ACCESS");
            if (psel) begin
                check(pwrite === expected_write, "PWRITE matches command");
                check(paddr === expected_address, "PADDR is four times the word index");
                check(pstrb === (expected_write ? 4'hF : 4'h0), "PSTRB matches direction");
                if (expected_write)
                    check(pwdata === expected_write_data, "PWDATA matches the MOSI word");
                if (!penable) begin
                    check(spi_edges == expected_launch_edge, "APB SETUP after expected SPI bit");
                    check(($time - last_spi_rise >= 120) && ($time - last_spi_rise <= 160),
                          "SETUP sampling allows SCLK synchronizer latency");
                    setup_count        <= setup_count + 1;
                    access_cycles      <= 0;
                    waiting_for_access <= 1'b1;
                end else begin
                    access_cycles <= access_cycles + 1;
                    if (pready) begin
                        completion_count   <= completion_count + 1;
                        waiting_for_access <= 1'b0;
                    end
                end
            end
        end
    end

    // abort_after_setup releases CS as soon as the bridge launches APB.
    // MOSI changes with SCLK low and MISO is sampled at the rising edge.
    task send_frame;
        input [7:0] command;
        input [31:0] payload;
        input integer bits_to_send;
        input integer phase_ns;
        input abort_after_setup;
        output [55:0] response;
        reg [55:0] request;
        integer bit_index;
        begin
            request = {command, 8'h5A, payload, 8'h00};
            response = 56'd0;
            @(negedge pclk);
            #(phase_ns + 1);
            spi_edges = 0;
            spi_cs_n  = 1'b0;
            for (bit_index = 55; bit_index >= 56 - bits_to_send; bit_index = bit_index - 1) begin
                spi_mosi = request[bit_index];
                #(HALF_SCLK_NS);
                spi_edges = spi_edges + 1;
                last_spi_rise = $time;
                response[bit_index] = spi_miso;
                spi_sclk = 1'b1;
                if (abort_after_setup && bit_index == 56 - bits_to_send) begin
                    wait (psel === 1'b1 && penable === 1'b0);
                    spi_cs_n = 1'b1;
                end
                #(HALF_SCLK_NS);
                spi_sclk = 1'b0;
            end
            #(HALF_SCLK_NS);
            spi_cs_n = 1'b1;
            #1;
            check(spi_miso === 1'b0, "MISO low with CS deasserted");
            #(HALF_SCLK_NS);
        end
    endtask

    task run_frame;
        input [7:0] command;
        input [31:0] payload;
        input integer bits_to_send;
        input integer phase_ns;
        input integer transaction_count;
        input abort_after_setup;
        input apb_error;
        input integer stalls;
        input [55:0] expected_response;
        integer setups_before, completions_before;
        reg [55:0] response;
        begin
            setups_before         = setup_count;
            completions_before    = completion_count;
            expected_write        = command[7];
            expected_address      = {6'd0, command[3:0], 2'b00};
            expected_write_data   = payload;
            expected_launch_edge  = command[7] ? 48 : 8;
            wait_cycles           = stalls;
            model_error           = apb_error;
            send_frame(command, payload, bits_to_send, phase_ns, abort_after_setup, response);
            check(setup_count == setups_before + transaction_count, "one SETUP per accepted frame");
            check(completion_count == completions_before + transaction_count, "APB completion count");
            if (bits_to_send == 56) begin
                check(response === expected_response, "MISO frame and status byte");
                if (response !== expected_response)
                    $display("  CMD=%h expected MISO=%014h actual=%014h",
                             command, expected_response, response);
            end
        end
    endtask

    initial begin
        pclk                 = 1'b0;
        presetn              = 1'b0;
        spi_cs_n             = 1'b1;
        spi_sclk             = 1'b0;
        spi_mosi             = 1'b0;
        expected_write       = 1'b0;
        model_error          = 1'b0;
        expected_address     = 12'd0;
        expected_write_data  = 32'd0;
        expected_launch_edge = 0;
        wait_cycles          = 0;
        spi_edges            = 0;
        last_spi_rise        = 0;
        errors               = 0;

        repeat (3) @(negedge pclk);
        check(psel === 1'b0 && penable === 1'b0 && spi_miso === 1'b0, "reset idle");
        presetn = 1'b1;
        repeat (4) @(negedge pclk);

        $display("TEST: Mode 0 read/write, MSB first, turnaround and status");
        run_frame(8'h05, 32'd0, 56, 0, 1, 1'b0, 1'b0, 0,
                  {16'd0, APB_READ_VALUE, 8'h00});
        run_frame(8'h82, 32'h1D3F_E25A, 56, 9, 1, 1'b0, 1'b0, 0, 56'd0);
        run_frame(8'h0F, 32'd0, 56, 18, 1, 1'b0, 1'b1, 0, 56'h01);
        run_frame(8'h84, 32'hAB34_5678, 56, 27, 1, 1'b0, 1'b1, 0, 56'h01);

        $display("TEST: invalid read/write CMD and APB wait states");
        run_frame(8'h15, 32'd0, 56, 5, 0, 1'b0, 1'b0, 0, 56'h02);
        run_frame(8'hC2, 32'hFFFF_FFFF, 56, 15, 0, 1'b0, 1'b0, 0, 56'h02);
        run_frame(8'h05, 32'd0, 56, 25, 1, 1'b0, 1'b0, 3,
                  {16'd0, APB_READ_VALUE, 8'h00});

        $display("TEST: abort before and after APB SETUP");
        run_frame(8'h05, 32'd0, 7, 4, 0, 1'b0, 1'b0, 0, 56'd0);
        run_frame(8'h82, 32'h1234_5678, 47, 14, 0, 1'b0, 1'b0, 0, 56'd0);
        run_frame(8'h05, 32'd0, 8, 24, 1, 1'b1, 1'b0, 2, 56'd0);
        run_frame(8'h82, 32'h1234_5678, 48, 34, 1, 1'b1, 1'b0, 2, 56'd0);

        $display("TEST: consecutive frames and all 40 SCLK phases at 2.5 MHz");
        for (phase = 0; phase < 40; phase = phase + 1) begin
            run_frame(8'h06, 32'd0, 56, phase, 1, 1'b0, 1'b0, 0,
                      {16'd0, APB_READ_VALUE, 8'h00});
            run_frame(8'h80, 32'h9625_C000 ^ phase, 56, phase, 1, 1'b0, 1'b0, 0, 56'd0);
        end

        if (errors == 0)
            $display("PASS: tb_spi2apb (%0d APB completions)", completion_count);
        else
            $display("FAIL: tb_spi2apb (%0d errors)", errors);
        $finish;
    end

    initial begin
        #3000000;
        $display("FAIL: tb_spi2apb watchdog expired");
        $finish;
    end

endmodule
