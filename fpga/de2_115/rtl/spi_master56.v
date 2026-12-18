// spi_master56 - SPI master mode 0 phát một khung 56 bit cho spi2apb (cùng clock với chip).
//   MOSI: {cmd, 8'h00, wdata[31:0], 8'h00}, MSB trước, đổi khi SCLK xuống.
//   MISO: lấy mẫu ngay trước cạnh lên SCLK. rdata = byte B2..B5, stat = B6 ([1] cmd_err, [0] pslverr).
// spi2apb đồng bộ SCLK qua 2 FF và đổi MISO 3 chu kỳ sau cạnh xuống, nên nửa chu kỳ SCLK cần >= 5 clk.
`default_nettype none

module spi_master56 #(
    parameter integer HALF = 5
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,
    input  wire [7:0]  cmd,
    input  wire [31:0] wdata,
    output reg         cs_n,
    output reg         sclk,
    output wire        mosi,
    input  wire        miso,
    output reg         done,
    output reg  [31:0] rdata,
    output reg  [7:0]  stat
);

    localparam [2:0] M_IDLE = 3'd0;
    localparam [2:0] M_LOW  = 3'd1;   // SCLK = 0, chờ trước cạnh lên
    localparam [2:0] M_HIGH = 3'd2;   // SCLK = 1, chờ trước cạnh xuống
    localparam [2:0] M_END  = 3'd3;   // sau cạnh xuống cuối, giữ CS thấp thêm nửa chu kỳ
    localparam [2:0] M_GAP  = 3'd4;   // CS cao giữa hai khung

    reg [2:0]  st;
    reg [7:0]  cnt;
    reg [5:0]  edges;                 // số cạnh lên đã phát
    reg [55:0] tx_sr, rx_sr;

    assign mosi = tx_sr[55];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st    <= M_IDLE;
            cnt   <= 8'd0;
            edges <= 6'd0;
            tx_sr <= 56'd0;
            rx_sr <= 56'd0;
            cs_n  <= 1'b1;
            sclk  <= 1'b0;
            done  <= 1'b0;
            rdata <= 32'd0;
            stat  <= 8'd0;
        end else begin
            done <= 1'b0;
            case (st)
                M_IDLE: begin
                    if (start) begin
                        tx_sr <= {cmd, 8'h00, wdata, 8'h00};
                        cs_n  <= 1'b0;
                        cnt   <= 8'd0;
                        edges <= 6'd0;
                        st    <= M_LOW;
                    end
                end
                M_LOW: begin
                    if (cnt == HALF - 1) begin
                        cnt   <= 8'd0;
                        sclk  <= 1'b1;
                        rx_sr <= {rx_sr[54:0], miso};
                        edges <= edges + 6'd1;
                        st    <= M_HIGH;
                    end else
                        cnt <= cnt + 8'd1;
                end
                M_HIGH: begin
                    if (cnt == HALF - 1) begin
                        cnt  <= 8'd0;
                        sclk <= 1'b0;
                        if (edges == 6'd56) begin
                            tx_sr <= 56'd0;
                            st    <= M_END;
                        end else begin
                            tx_sr <= {tx_sr[54:0], 1'b0};
                            st    <= M_LOW;
                        end
                    end else
                        cnt <= cnt + 8'd1;
                end
                M_END: begin
                    if (cnt == HALF - 1) begin
                        cnt   <= 8'd0;
                        cs_n  <= 1'b1;
                        rdata <= rx_sr[39:8];
                        stat  <= rx_sr[7:0];
                        st    <= M_GAP;
                    end else
                        cnt <= cnt + 8'd1;
                end
                M_GAP: begin
                    if (cnt == 2 * HALF - 1) begin
                        cnt  <= 8'd0;
                        done <= 1'b1;
                        st   <= M_IDLE;
                    end else
                        cnt <= cnt + 8'd1;
                end
                default: st <= M_IDLE;
            endcase
        end
    end

endmodule

`default_nettype wire
