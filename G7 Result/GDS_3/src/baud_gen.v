module baud_gen (
    input  wire        pclk,
    input  wire        presetn,
    input  wire        soft_rst,
    input  wire        baud_reload, //Xung báo ghi BAUD hợp lệ, đưa cnt, acc và tick về 0 để đếm lại theo bộ chia mới.
    input  wire [11:0] div_int,
    input  wire [3:0]  div_frac,
    output reg         tick
);

    reg [11:0] cnt;
    reg [3:0]  acc;

    wire [4:0]  frac_sum; // Tổng của acc và div_frac. Bit 4 là bit nhớ, các bit [3:0] là giá trị tiếp theo của acc.
    wire [12:0] cycles_per_tick; // Số chu kỳ xung nhịp cho mỗi tick, bằng div_int cộng với bit nhớ.

    // acc is constant during an interval, so its carry sets that interval's length.
    assign frac_sum     = {1'b0, acc} + {1'b0, div_frac};
    assign cycles_per_tick = {1'b0, div_int} + {12'd0, frac_sum[4]};

    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            cnt  <= 12'd0;
            acc  <= 4'd0;
            tick <= 1'b0;
        end else if (soft_rst || baud_reload) begin
            cnt  <= 12'd0;
            acc  <= 4'd0;
            tick <= 1'b0;
        end else if ({1'b0, cnt} == cycles_per_tick - 13'd1) begin
            cnt  <= 12'd0;
            acc  <= frac_sum[3:0]; //frac_sum[3:0] = frac_sum mod 16
            tick <= 1'b1;
        end else begin
            cnt  <= cnt + 12'd1;
            tick <= 1'b0;
        end
    end

endmodule
