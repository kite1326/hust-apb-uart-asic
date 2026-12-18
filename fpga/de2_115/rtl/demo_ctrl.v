// demo_ctrl - đổi thao tác phím thành giao dịch trên chip qua SPI (vai trò RP2040 trên board Tiny Tapeout).
//   KEY3: chọn thanh ghi kế (0..7, chỉ số 7 = địa chỉ 0x1C không tồn tại để thử lỗi E1)
//   KEY2: đọc thanh ghi đang chọn. Đọc RXDATA thì cập nhật luôn byte nhận (rx_byte).
//   KEY1: ghi {16'h0, wdata} vào thanh ghi đang chọn. Riêng TXDATA: ghi xong (không lỗi) tự ghi tiếp CTRL = 1
//         (start_tx) để một lần nhấn là phát một byte. Hai lần ghi vẫn là hai giao dịch APB riêng.
//   echo_en: khi rx_done = 1, đọc RXDATA, chờ tx_done = 1, ghi TXDATA rồi CTRL = 1.
// op_err = cmd_err hoặc pslverr của bất kỳ khung nào trong thao tác cuối cùng.
`default_nettype none

module demo_ctrl #(
    parameter integer DEB_BITS = 18,
    parameter integer SPI_HALF = 5      // nửa chu kỳ SCLK = 5 clk: SCLK 2,5 MHz ở 25 MHz (giới hạn clk/10 của spi2apb)
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [2:0]  key_n,           // [0] KEY1 ghi, [1] KEY2 đọc, [2] KEY3 chọn thanh ghi kế
    input  wire [15:0] wdata,
    input  wire        echo_en,
    input  wire        tx_done,
    input  wire        rx_done,
    output wire        spi_cs_n,
    output wire        spi_sclk,
    output wire        spi_mosi,
    input  wire        spi_miso,
    output reg  [2:0]  reg_idx,
    output reg  [15:0] rd_data,
    output reg  [7:0]  rx_byte,
    output reg         op_err
);

    localparam [2:0] IDX_TXDATA = 3'd0;
    localparam [2:0] IDX_RXDATA = 3'd1;
    localparam [2:0] IDX_CTRL   = 3'd3;

    localparam [3:0] S_IDLE   = 4'd0;
    localparam [3:0] S_RD     = 4'd1;   // đọc thanh ghi đang chọn
    localparam [3:0] S_WR     = 4'd2;   // ghi thanh ghi đang chọn
    localparam [3:0] S_WR_GO  = 4'd3;   // CTRL = 1 sau khi ghi TXDATA
    localparam [3:0] S_E_RD   = 4'd4;   // echo: đọc RXDATA
    localparam [3:0] S_E_WAIT = 4'd5;   // echo: chờ TX rảnh
    localparam [3:0] S_E_WR   = 4'd6;   // echo: ghi TXDATA
    localparam [3:0] S_E_GO   = 4'd7;   // echo: CTRL = 1

    wire press_wr, press_rd, press_next;

    key_press #(.DEB_BITS(DEB_BITS)) u_key1 (.clk(clk), .rst_n(rst_n), .key_n(key_n[0]), .press(press_wr));
    key_press #(.DEB_BITS(DEB_BITS)) u_key2 (.clk(clk), .rst_n(rst_n), .key_n(key_n[1]), .press(press_rd));
    key_press #(.DEB_BITS(DEB_BITS)) u_key3 (.clk(clk), .rst_n(rst_n), .key_n(key_n[2]), .press(press_next));

    reg         spi_start;
    reg  [7:0]  spi_cmd;
    reg  [31:0] spi_wdata;
    wire        spi_done;
    wire [31:0] spi_rdata;
    wire [7:0]  spi_stat;

    spi_master56 #(.HALF(SPI_HALF)) u_spi (
        .clk   (clk),
        .rst_n (rst_n),
        .start (spi_start),
        .cmd   (spi_cmd),
        .wdata (spi_wdata),
        .cs_n  (spi_cs_n),
        .sclk  (spi_sclk),
        .mosi  (spi_mosi),
        .miso  (spi_miso),
        .done  (spi_done),
        .rdata (spi_rdata),
        .stat  (spi_stat)
    );

    // Byte lệnh B0: [7] 1 = ghi, [6:4] = 000, [3:0] chỉ số thanh ghi (= paddr[5:2]).
    function [7:0] cmd_byte;
        input       wr;
        input [2:0] idx;
        cmd_byte = {wr, 4'b0000, idx};
    endfunction

    reg [3:0] state;
    reg       issued;     // đã phát khung SPI cho bước hiện tại, đang chờ spi_done
    wire      frame_err = spi_stat[1] | spi_stat[0];   // cmd_err | pslverr

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= S_IDLE;
            issued    <= 1'b0;
            spi_start <= 1'b0;
            spi_cmd   <= 8'd0;
            spi_wdata <= 32'd0;
            reg_idx   <= IDX_TXDATA;
            rd_data   <= 16'd0;
            rx_byte   <= 8'd0;
            op_err    <= 1'b0;
        end else begin
            spi_start <= 1'b0;

            case (state)
                S_IDLE: begin
                    // Nhấn phím khi đang bận (vài chục µs) thì bỏ qua lần nhấn đó.
                    if (press_next)
                        reg_idx <= reg_idx + 3'd1;
                    else if (press_rd) begin
                        state  <= S_RD;
                        op_err <= 1'b0;
                    end else if (press_wr) begin
                        state  <= S_WR;
                        op_err <= 1'b0;
                    end else if (echo_en && rx_done) begin
                        state  <= S_E_RD;
                        op_err <= 1'b0;
                    end
                end

                S_E_WAIT: begin
                    if (!echo_en)
                        state <= S_IDLE;          // rời chế độ echo thì bỏ byte đang chờ phát lại
                    else if (tx_done)
                        state <= S_E_WR;
                end

                S_RD, S_WR, S_WR_GO, S_E_RD, S_E_WR, S_E_GO: begin
                    if (!issued) begin
                        issued    <= 1'b1;
                        spi_start <= 1'b1;
                        case (state)
                            S_RD:    begin spi_cmd <= cmd_byte(1'b0, reg_idx);    spi_wdata <= 32'd0;             end
                            S_WR:    begin spi_cmd <= cmd_byte(1'b1, reg_idx);    spi_wdata <= {16'd0, wdata};    end
                            S_WR_GO: begin spi_cmd <= cmd_byte(1'b1, IDX_CTRL);   spi_wdata <= 32'd1;             end
                            S_E_RD:  begin spi_cmd <= cmd_byte(1'b0, IDX_RXDATA); spi_wdata <= 32'd0;             end
                            S_E_WR:  begin spi_cmd <= cmd_byte(1'b1, IDX_TXDATA); spi_wdata <= {24'd0, rx_byte};  end
                            default: begin spi_cmd <= cmd_byte(1'b1, IDX_CTRL);   spi_wdata <= 32'd1;             end
                        endcase
                    end else if (spi_done) begin
                        issued <= 1'b0;
                        op_err <= op_err | frame_err;
                        case (state)
                            S_RD: begin
                                rd_data <= spi_rdata[15:0];
                                if (reg_idx == IDX_RXDATA && !frame_err)
                                    rx_byte <= spi_rdata[7:0];
                                state <= S_IDLE;
                            end
                            S_WR:    state <= (reg_idx == IDX_TXDATA && !frame_err) ? S_WR_GO : S_IDLE;
                            S_E_RD: begin
                                rx_byte <= spi_rdata[7:0];
                                state   <= S_E_WAIT;
                            end
                            S_E_WR:  state <= S_E_GO;
                            default: state <= S_IDLE;   // S_WR_GO, S_E_GO
                        endcase
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule

// key_press - đồng bộ 2 FF, chống dội, phát xung 1 chu kỳ khi phím (tích cực thấp) được nhấn.
module key_press #(
    parameter integer DEB_BITS = 18
) (
    input  wire clk,
    input  wire rst_n,
    input  wire key_n,
    output reg  press
);

    reg [1:0]          sync;
    reg                stable;
    reg [DEB_BITS-1:0] cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync   <= 2'b11;
            stable <= 1'b1;
            cnt    <= {DEB_BITS{1'b0}};
            press  <= 1'b0;
        end else begin
            sync  <= {sync[0], key_n};
            press <= 1'b0;
            if (sync[1] == stable)
                cnt <= {DEB_BITS{1'b0}};
            else if (&cnt) begin
                cnt    <= {DEB_BITS{1'b0}};
                stable <= sync[1];
                press  <= stable;           // 1 -> 0 là nhấn
            end else
                cnt <= cnt + 1'b1;
        end
    end

endmodule

`default_nettype wire
