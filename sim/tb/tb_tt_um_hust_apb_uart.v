`timescale 1ns/1ps

module tb_tt_um_hust_apb_uart;

    localparam integer HALF_SCLK_NS = 200;  // SCLK 2,5 MHz, clk 25 MHz.
    localparam [31:0] BAUD_57600 = 32'h0000_201B;
    localparam integer UART_BIT_NS = 17360;  // (16 * 27 + 2) chu kỳ clk.
    localparam [31:0] CFG_8E1 = 32'h0000_001B;

    localparam [3:0] REG_TXDATA = 4'd0, REG_RXDATA = 4'd1, REG_CFG = 4'd2,
                     REG_CTRL = 4'd3, REG_STAT = 4'd4, REG_BAUD = 4'd5,
                     REG_IER = 4'd6;
    localparam [7:0] TX_BYTE = 8'hA7, RX_BYTE = 8'h96, RX_BAD_BYTE = 8'hA3;

    reg clk, rst_n;
    reg spi_cs_n, spi_sclk, spi_mosi;
    reg rx, cts_n;
    wire [7:0] uo_out, uio_out, uio_oe;
    wire spi_miso   = uo_out[2];
    wire tx         = uo_out[0];
    wire rts_n      = uo_out[1];
    wire tx_done    = uo_out[3];
    wire rx_done    = uo_out[4];
    wire parity_err = uo_out[5];
    wire irq        = uo_out[6];
    integer checks;

    tt_um_hust_apb_uart dut (
        .ui_in   ({3'b111, spi_mosi, spi_sclk, spi_cs_n, cts_n, rx}),
        .uo_out  (uo_out),
        .uio_in  (8'hFF),
        .uio_out (uio_out),
        .uio_oe  (uio_oe),
        .ena     (1'b1),
        .clk     (clk),
        .rst_n   (rst_n)
    );

    always #20 clk = ~clk;

    task automatic check;
        input condition;
        input [8*100-1:0] description;
        begin
            checks = checks + 1;
            if (condition !== 1'b1)
                $fatal(1, "FAIL @ %0t: %0s", $time, description);
        end
    endtask

    // Truyền 56 bit SPI mode 0, MSB trước. Kiểm tra toàn bộ phản hồi MISO.
    task automatic check_spi;
        input [7:0] command;
        input [31:0] payload, expected_data;
        input [7:0] expected_status;
        reg [55:0] request, response;
        integer bit_index;
        begin
            request = {command, 8'd0, payload, 8'd0};
            response = 56'd0;
            // Đặt cạnh SCLK lệch pha so với các cạnh của clk.
            @(negedge clk);
            #7;
            spi_cs_n = 1'b0;
            for (bit_index = 55; bit_index >= 0; bit_index = bit_index - 1) begin
                spi_mosi = request[bit_index];
                #(HALF_SCLK_NS);
                response[bit_index] = spi_miso;
                spi_sclk = 1'b1;
                #(HALF_SCLK_NS);
                spi_sclk = 1'b0;
            end
            #(HALF_SCLK_NS);
            spi_cs_n = 1'b1;
            #(HALF_SCLK_NS);
            if (response !== {16'd0, expected_data, expected_status})
                $display("CMD=%02h MISO=%014h expected=%014h", command, response,
                         {16'd0, expected_data, expected_status});
            check(response === {16'd0, expected_data, expected_status}, "SPI response");
            check(spi_miso === 1'b0, "MISO low when CS is high");
        end
    endtask

    task automatic check_tx_frame;
        input [7:0] data_byte;
        integer bit_index;
        begin
            @(negedge tx);
            #(UART_BIT_NS/2);
            check(tx === 1'b0, "TX start bit");
            for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
                #(UART_BIT_NS);
                check(tx === data_byte[bit_index], "TX data bit, LSB first");
            end
            #(UART_BIT_NS);
            check(tx === (^data_byte), "TX even parity bit");
            #(UART_BIT_NS);
            check(tx === 1'b1, "TX stop bit");
            #(UART_BIT_NS);
            check(tx_done === 1'b1 && tx === 1'b1, "TX returns to idle");
        end
    endtask

    task automatic send_rx_frame;
        input [7:0] data_byte;
        input bad_parity;
        integer bit_index;
        begin
            @(negedge clk);
            #7;
            rx = 1'b0;
            #(UART_BIT_NS);
            for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
                rx = data_byte[bit_index];
                #(UART_BIT_NS);
            end
            rx = (^data_byte) ^ bad_parity;
            #(UART_BIT_NS);
            rx = 1'b1;
            #(UART_BIT_NS);
        end
    endtask

    initial begin
        clk      = 1'b0;
        rst_n    = 1'b0;
        spi_cs_n = 1'b1;
        spi_sclk = 1'b0;
        spi_mosi = 1'b0;
        rx       = 1'b1;
        cts_n    = 1'b1;
        checks   = 0;

        repeat (4) @(negedge clk);
        check(uo_out === 8'h0B, "wrapper output pins during reset");
        check({uio_out, uio_oe} === 16'h0000, "unused UIO pins");
        rst_n = 1'b1;
        repeat (4) @(negedge clk);
        check(rts_n === 1'b0, "receiver ready after reset");

        // Ghi cấu hình qua SPI và đọc lại qua MISO.
        check_spi({4'h0, REG_STAT}, 32'd0, 32'h1, 8'h00);
        check_spi({4'h8, REG_CFG}, CFG_8E1, 32'd0, 8'h00);
        check_spi({4'h8, REG_BAUD}, BAUD_57600, 32'd0, 8'h00);
        check_spi({4'h8, REG_IER}, 32'h6, 32'd0, 8'h00);
        check_spi({4'h0, REG_CFG}, 32'd0, CFG_8E1, 8'h00);
        check_spi({4'h0, REG_BAUD}, 32'd0, BAUD_57600, 8'h00);
        check_spi({4'h0, REG_IER}, 32'd0, 32'h6, 8'h00);
        check_spi(8'h0F, 32'd0, 32'd0, 8'h01);  // Địa chỉ APB sai.
        check_spi(8'h12, 32'd0, 32'd0, 8'h02);  // Bit dự phòng trong CMD khác 0.

        // Lệnh phát tới APB từ SPI. CTS giữ TX cho tới khi bên nhận sẵn sàng.
        check_spi({4'h8, REG_TXDATA}, {24'd0, TX_BYTE}, 32'd0, 8'h00);
        check_spi({4'h8, REG_CTRL}, 32'h1, 32'd0, 8'h00);
        check(tx_done === 1'b0 && tx === 1'b1, "TX waits for CTS after SPI start");
        check_spi({4'h0, REG_STAT}, 32'd0, 32'h0, 8'h00);
        cts_n = 1'b0;
        check_tx_frame(TX_BYTE);
        check_spi({4'h0, REG_STAT}, 32'd0, 32'h1, 8'h00);

        // Kích UART RX từ chân vật lý rồi lấy kết quả qua SPI.
        send_rx_frame(RX_BYTE, 1'b0);
        check({rts_n, rx_done, parity_err, irq} === 4'b1101, "valid RX flags on wrapper pins");
        check_spi({4'h0, REG_STAT}, 32'd0, 32'h3, 8'h00);
        check_spi({4'h0, REG_RXDATA}, 32'd0, {24'd0, RX_BYTE}, 8'h00);
        check({rts_n, rx_done, parity_err, irq} === 4'b0000, "reading RXDATA clears flags");

        send_rx_frame(RX_BAD_BYTE, 1'b1);
        check({rts_n, rx_done, parity_err, irq} === 4'b1111, "parity error and IRQ on wrapper pins");
        check_spi({4'h0, REG_STAT}, 32'd0, 32'h7, 8'h00);
        check_spi({4'h0, REG_RXDATA}, 32'd0, {24'd0, RX_BAD_BYTE}, 8'h00);
        check({rts_n, rx_done, parity_err, irq} === 4'b0000, "reading RXDATA clears parity error");
        check_spi({4'h0, REG_STAT}, 32'd0, 32'h1, 8'h00);

        $display("PASS: tb_tt_um_hust_apb_uart (%0d checks)", checks);
        $finish;
    end

    initial begin
        #2000000;
        $fatal(1, "FAIL: tb_tt_um_hust_apb_uart watchdog expired");
    end

endmodule
