// hex7seg - giải mã 1 chữ số hex cho LED 7 đoạn của DE2-115 (tích cực thấp, seg_n[0] = a ... seg_n[6] = g).
`default_nettype none

module hex7seg (
    input  wire [3:0] d,
    output reg  [6:0] seg_n
);

    always @(*) begin
        case (d)
            4'h0: seg_n = 7'b1000000;
            4'h1: seg_n = 7'b1111001;
            4'h2: seg_n = 7'b0100100;
            4'h3: seg_n = 7'b0110000;
            4'h4: seg_n = 7'b0011001;
            4'h5: seg_n = 7'b0010010;
            4'h6: seg_n = 7'b0000010;
            4'h7: seg_n = 7'b1111000;
            4'h8: seg_n = 7'b0000000;
            4'h9: seg_n = 7'b0010000;
            4'hA: seg_n = 7'b0001000;
            4'hB: seg_n = 7'b0000011;
            4'hC: seg_n = 7'b1000110;
            4'hD: seg_n = 7'b0100001;
            4'hE: seg_n = 7'b0000110;
            default: seg_n = 7'b0001110;   // F
        endcase
    end

endmodule

`default_nettype wire
