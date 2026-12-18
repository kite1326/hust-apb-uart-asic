module tx_datapath (
    input  wire       pclk,
    input  wire       presetn,
    input  wire       soft_rst,
    input  wire       tick,
    input  wire [7:0] tx_data,
    input  wire [1:0] data_width,
    input  wire       two_stop_bits,
    input  wire       even_parity,

    // Control from controller
    input  wire       load_data,
    input  wire       clear_ticks,
    input  wire       advance_data,
    input  wire       mark_stop,
    input  wire       next_tx,

    // Status and data to controller
    output wire       bit_done,
    output wire       last_data,
    output wire       last_stop,
    output wire       first_data_bit,
    output wire       next_data_bit,
    output reg        parity_bit,

    output reg        tx
);

    reg [3:0] tick_cnt;
    reg [2:0] bit_idx;
    reg [7:0] data_latched;
    reg       first_stop_done;

    wire [2:0] last_index = {1'b1, data_width};             //chỉ số cuối của bit data 1 00: 4, 1 01: 5, 1 10: 6, 1 11: 7
    wire [7:0] data_mask  = 8'hff >> (2'd3 - data_width);   //tạo mask để lấy đúng số data bit của frame

    assign bit_done        = tick && (tick_cnt == 4'd15);
    assign last_data      = (bit_idx == last_index);
    assign last_stop      = !two_stop_bits || first_stop_done;
    assign first_data_bit = data_latched[0];
    assign next_data_bit  = data_latched[bit_idx + 3'd1];

    // Frame data, counters and serial output register
    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            tx              <= 1'b1;
            tick_cnt        <= 4'd0;
            bit_idx         <= 3'd0;
            data_latched    <= 8'd0;
            parity_bit      <= 1'b0;
            first_stop_done <= 1'b0;
        end else if (soft_rst) begin
            tx              <= 1'b1;
            tick_cnt        <= 4'd0;
            bit_idx         <= 3'd0;
            data_latched    <= 8'd0;
            parity_bit      <= 1'b0;
            first_stop_done <= 1'b0;
        end else begin
            tx <= next_tx;

            if (clear_ticks)
                tick_cnt <= 4'd0;
            else if (tick)
                tick_cnt <= tick_cnt + 4'd1;

            if (load_data) begin
                data_latched    <= tx_data;
                parity_bit      <= ^(tx_data & data_mask) ^ !even_parity;
                bit_idx         <= 3'd0;
                first_stop_done <= 1'b0;
            end else begin
                if (advance_data)
                    bit_idx <= bit_idx + 3'd1;
                if (mark_stop)
                    first_stop_done <= 1'b1;
            end
        end
    end

endmodule

