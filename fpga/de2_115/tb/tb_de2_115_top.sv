// tb_de2_115_top - kiểm tra de2_115_top như trên kit: bấm phím, gạt công tắc, đọc HEX/LED,
// PC (USB-TTL) gửi và nhận UART qua GPIO. Chạy: bash fpga/de2_115/run.sh sim
`timescale 1ns/1ps

module tb_de2_115_top;

    reg         CLOCK_50 = 1'b0;
    reg  [3:0]  KEY      = 4'hF;
    reg  [17:0] SW       = 18'd0;
    wire [17:0] LEDR;
    wire [8:0]  LEDG;
    wire [6:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, HEX6, HEX7;
    reg         UART_RXD   = 1'b1;
    wire        UART_TXD, UART_CTS;
    reg         GPIO_RXD   = 1'b1;
    wire        GPIO_TXD;
    reg         GPIO_CTS_N = 1'b1;
    wire        GPIO_RTS_N;
    wire [5:0]  GPIO_PROBE;
    reg         EXT_SPI_CS_N = 1'b1;   // trên kit: điện trở kéo lên khi để hở
    reg         EXT_SPI_SCLK = 1'b0;
    reg         EXT_SPI_MOSI = 1'b0;
    wire        EXT_SPI_MISO;

    always #10 CLOCK_50 = ~CLOCK_50;

    de2_115_top #(
        .DEB_BITS (3),
        .ACT_BITS (4)
    ) dut (
        .CLOCK_50 (CLOCK_50), .KEY (KEY), .SW (SW), .LEDR (LEDR), .LEDG (LEDG),
        .HEX0 (HEX0), .HEX1 (HEX1), .HEX2 (HEX2), .HEX3 (HEX3),
        .HEX4 (HEX4), .HEX5 (HEX5), .HEX6 (HEX6), .HEX7 (HEX7),
        .UART_RXD (UART_RXD), .UART_TXD (UART_TXD), .UART_CTS (UART_CTS),
        .GPIO_RXD (GPIO_RXD), .GPIO_TXD (GPIO_TXD), .GPIO_CTS_N (GPIO_CTS_N), .GPIO_RTS_N (GPIO_RTS_N),
        .GPIO_PROBE (GPIO_PROBE),
        .EXT_SPI_CS_N (EXT_SPI_CS_N), .EXT_SPI_SCLK (EXT_SPI_SCLK),
        .EXT_SPI_MOSI (EXT_SPI_MOSI), .EXT_SPI_MISO (EXT_SPI_MISO)
    );

    // ------------------------------------------------------------ kiểm tra
    integer checks = 0, errors = 0;

    task automatic check(input bit cond, input string msg);
        checks++;
        if (!cond) begin
            errors++;
            $display("[%t] FAIL: %s", $time, msg);
        end else
            $display("[%t] ok  : %s", $time, msg);
    endtask

    function automatic [3:0] seg2hex(input [6:0] s);
        case (s)
            7'b1000000: seg2hex = 4'h0;  7'b1111001: seg2hex = 4'h1;  7'b0100100: seg2hex = 4'h2;
            7'b0110000: seg2hex = 4'h3;  7'b0011001: seg2hex = 4'h4;  7'b0010010: seg2hex = 4'h5;
            7'b0000010: seg2hex = 4'h6;  7'b1111000: seg2hex = 4'h7;  7'b0000000: seg2hex = 4'h8;
            7'b0010000: seg2hex = 4'h9;  7'b0001000: seg2hex = 4'hA;  7'b0000011: seg2hex = 4'hB;
            7'b1000110: seg2hex = 4'hC;  7'b0100001: seg2hex = 4'hD;  7'b0000110: seg2hex = 4'hE;
            default:    seg2hex = 4'hF;
        endcase
    endfunction

    wire [15:0] hex_data = {seg2hex(HEX3), seg2hex(HEX2), seg2hex(HEX1), seg2hex(HEX0)};
    wire [7:0]  hex_rx   = {seg2hex(HEX5), seg2hex(HEX4)};
    wire [7:0]  hex_addr = {seg2hex(HEX7), seg2hex(HEX6)};

    // ------------------------------------------------------------ PC qua USB-TTL (8N1)
    real bit_ns = 1.0e9 / 115200.0;

    byte unsigned pc_rx_q[$];

    always begin
        byte unsigned b;
        @(negedge GPIO_TXD);
        #(bit_ns * 1.5);
        for (int i = 0; i < 8; i++) begin
            b[i] = GPIO_TXD;
            #(bit_ns);
        end
        if (GPIO_TXD !== 1'b1)
            $display("[%t] PC: lỗi stop bit", $time);
        pc_rx_q.push_back(b);
        $display("[%t] PC nhận 0x%02h", $time, b);
    end

    task automatic pc_send(input byte unsigned b);
        GPIO_RXD = 1'b0;
        #(bit_ns);
        for (int i = 0; i < 8; i++) begin
            GPIO_RXD = b[i];
            #(bit_ns);
        end
        GPIO_RXD = 1'b1;
        #(bit_ns);
    endtask

    task automatic wait_pc(input int n, input real timeout_ns);
        real t0 = $realtime;
        while (pc_rx_q.size() < n && $realtime - t0 < timeout_ns)
            #1000;
    endtask

    task automatic wait_led(input int idx, input bit val, input real timeout_ns);
        real t0 = $realtime;
        while (LEDG[idx] !== val && $realtime - t0 < timeout_ns)
            #100;
    endtask

    // ------------------------------------------------------------ SPI master ngoài (vai ESP32-S3), mode 0, 1 MHz
    task automatic ext_spi(input bit wr, input [7:0] addr, input [31:0] wdata,
                           output [31:0] rdata, output [7:0] stat);
        logic [55:0] txv, rxv;
        txv = {wr, 3'b000, addr[5:2], 8'h00, wdata, 8'h00};
        EXT_SPI_CS_N = 1'b0;
        #1000;
        for (int i = 55; i >= 0; i--) begin
            EXT_SPI_MOSI = txv[i];
            #500;
            EXT_SPI_SCLK = 1'b1;
            rxv[i] = EXT_SPI_MISO;
            #500;
            EXT_SPI_SCLK = 1'b0;
        end
        #1000;
        EXT_SPI_CS_N = 1'b1;
        EXT_SPI_MOSI = 1'b0;
        #2000;
        rdata = rxv[39:8];
        stat  = rxv[7:0];
    endtask

    // ------------------------------------------------------------ phím
    task automatic wait_idle();
        repeat (3) @(posedge dut.clk);
        while (dut.u_ctrl.state != 0)
            @(posedge dut.clk);
        repeat (3) @(posedge dut.clk);
    endtask

    task automatic press(input int k);
        KEY[k] = 1'b0;
        repeat (30) @(posedge dut.clk);
        KEY[k] = 1'b1;
        repeat (30) @(posedge dut.clk);
        wait_idle();
    endtask

    task automatic select_reg(input int idx);
        while (dut.u_ctrl.reg_idx != idx)
            press(3);
    endtask

    task automatic set_mode(input [1:0] m, input [15:0] data);
        SW = {m, data};
        repeat (5) @(posedge dut.clk);
    endtask

    // ------------------------------------------------------------ kịch bản
    initial begin
        $timeformat(-6, 1, " us", 9);
        KEY[0] = 1'b0;
        #2000;
        KEY[0] = 1'b1;
        wait (dut.rst_n === 1'b1);
        repeat (10) @(posedge dut.clk);
        $display("[%t] PLL khoá, hết reset", $time);

        check(LEDG[0] === 1'b1 && LEDG[4] === 1'b0, "sau reset: tx_done = 1, rts_n = 0");
        check(hex_addr == 8'h00, "HEX7..6 = 00 (TXDATA)");

        // 0. CFG sau reset = 00 là khung 5N1: ghi CFG = 0003 để thành 8N1 như terminal trên PC
        select_reg(2);
        set_mode(2'b00, 16'h0003);
        press(1);
        press(2);
        check(hex_data == 16'h0003 && LEDG[5] === 1'b0, "ghi CFG = 0003 (8N1), đọc lại đúng");

        // 1. Đọc STAT, BAUD
        select_reg(4);
        check(hex_addr == 8'h10, "KEY3 x4: HEX7..6 = 10 (STAT)");
        press(2);
        check(hex_data == 16'h0001 && LEDG[5] === 1'b0, "đọc STAT = 0001");
        select_reg(5);
        press(2);
        check(hex_data == 16'h900D, "đọc BAUD = 900D (115200 ở 25 MHz)");

        // 2. Phát một byte ra PC
        select_reg(0);
        set_mode(2'b00, 16'h0055);
        press(1);
        wait_pc(1, 200_000);
        check(pc_rx_q.size() == 1 && pc_rx_q[0] == 8'h55 && LEDG[5] === 1'b0, "ghi TXDATA = 55: PC nhận 0x55");
        pc_rx_q.delete();

        // 3. PC gửi một byte
        pc_send(8'hA7);
        wait_led(1, 1'b1, 50_000);
        check(LEDG[1] === 1'b1 && LEDG[4] === 1'b1 && GPIO_RTS_N === 1'b1, "PC gửi A7: rx_done = 1, rts_n = 1");
        select_reg(1);
        press(2);
        check(hex_rx == 8'hA7 && hex_data == 16'h00A7, "đọc RXDATA: HEX5..4 = A7");
        check(LEDG[1] === 1'b0 && LEDG[4] === 1'b0, "đọc RXDATA xoá rx_done, rts_n về 0");

        // 4. Lỗi APB
        select_reg(7);
        check(hex_addr == 8'h1C, "chỉ số 7: HEX7..6 = 1C");
        press(2);
        check(LEDG[5] === 1'b1, "đọc 0x1C: pslverr (E1)");
        select_reg(4);
        press(1);
        check(LEDG[5] === 1'b1, "ghi STAT: pslverr (E2)");
        press(2);
        check(LEDG[5] === 1'b0, "đọc STAT hợp lệ: hết pslverr");

        // 5. Echo: PC gửi liền hai byte
        set_mode(2'b10, 16'h0000);
        fork
            begin pc_send("H"); pc_send("i"); end
        join
        wait_pc(2, 500_000);
        check(pc_rx_q.size() == 2 && pc_rx_q[0] == "H" && pc_rx_q[1] == "i", "echo: PC nhận lại \"Hi\"");
        check(hex_rx == "i", "echo: HEX5..4 = 69 ('i')");
        pc_rx_q.delete();
        set_mode(2'b00, 16'h0000);
        wait_idle();

        // 6. Loopback trong FPGA
        set_mode(2'b11, 16'h003C);
        select_reg(0);
        press(1);
        wait_led(1, 1'b1, 200_000);
        select_reg(1);
        press(2);
        check(hex_rx == 8'h3C, "loopback: gửi 3C, đọc RXDATA = 3C");
        wait_pc(1, 50_000);
        pc_rx_q.delete();

        // 7. CTS từ GPIO[2]
        set_mode(2'b01, 16'h0081);
        GPIO_CTS_N = 1'b1;
        select_reg(0);
        press(1);
        #300_000;
        check(pc_rx_q.size() == 0 && LEDG[0] === 1'b0, "cts_n = 1: TX chờ, tx_done = 0");
        press(1);
        check(LEDG[5] === 1'b1, "ghi TXDATA khi TX bận: pslverr (E3)");
        GPIO_CTS_N = 1'b0;
        wait_pc(1, 200_000);
        check(pc_rx_q.size() == 1 && pc_rx_q[0] == 8'h81, "cts_n = 0: PC nhận 0x81");
        pc_rx_q.delete();

        // 8. Đổi baud sang 9600
        set_mode(2'b00, 16'hC0A2);
        select_reg(5);
        press(1);
        press(2);
        check(hex_data == 16'hC0A2 && LEDG[5] === 1'b0, "ghi BAUD = C0A2 (9600), đọc lại đúng");
        bit_ns = 1.0e9 / 9600.0;
        set_mode(2'b00, 16'h005A);
        select_reg(0);
        press(1);
        wait_pc(1, 2_000_000);
        check(pc_rx_q.size() == 1 && pc_rx_q[0] == 8'h5A, "9600 baud: PC nhận 0x5A");
        pc_rx_q.delete();
        pc_send(8'h33);
        wait_led(1, 1'b1, 200_000);
        select_reg(1);
        press(2);
        check(hex_rx == 8'h33, "9600 baud: PC gửi 33, đọc RXDATA = 33");

        // 9. SPI master ngoài (ESP32-S3) trên GPIO[10..13]
        begin
            logic [31:0] rd;
            logic [7:0]  st;
            ext_spi(1'b0, 8'h14, 32'd0, rd, st);
            check(rd == 32'h0000C0A2 && st == 8'h00, "SPI ngoài: đọc BAUD = C0A2");
            ext_spi(1'b0, 8'h1C, 32'd0, rd, st);
            check(st == 8'h01, "SPI ngoài: đọc 0x1C, B6 = 01 (pslverr)");
            ext_spi(1'b1, 8'h00, 32'h45, rd, st);
            ext_spi(1'b1, 8'h0C, 32'h01, rd, st);
            check(st == 8'h00, "SPI ngoài: ghi TXDATA = 45, CTRL = 1");
            wait_pc(1, 2_000_000);
            check(pc_rx_q.size() == 1 && pc_rx_q[0] == 8'h45, "SPI ngoài: PC nhận 0x45 ('E')");
            pc_rx_q.delete();
            check(EXT_SPI_MISO === 1'b0, "SPI ngoài: MISO = 0 khi CS không chọn");
        end

        // 10. Reset mềm qua CTRL[8]
        set_mode(2'b00, 16'h0100);
        select_reg(3);
        press(1);
        select_reg(5);
        press(2);
        check(hex_data == 16'h900D, "CTRL = 0100 (soft_rst): BAUD về 900D");

        // RS-232 và GPIO cùng tín hiệu
        check(UART_TXD === GPIO_TXD && UART_CTS === GPIO_RTS_N, "UART_TXD = GPIO_TXD, UART_CTS = GPIO_RTS_N");

        if (errors == 0)
            $display("PASS: tb_de2_115_top (%0d checks)", checks);
        else
            $display("FAIL: tb_de2_115_top (%0d/%0d checks failed)", errors, checks);
        $finish;
    end

    initial begin
        #50_000_000;
        $display("FAIL: tb_de2_115_top timeout");
        $finish;
    end

endmodule
