module rx_datapath (
    input  wire       pclk,
    input  wire       presetn,
    input  wire       soft_rst,
    input  wire       tick,
    input  wire       rx,
    input  wire [1:0] data_width,
    input  wire       two_stop_bits,
    input  wire       even_parity,

    // Control from controller
    input  wire       clear_ticks,
    input  wire       clear_frame,
    input  wire       sample_data,
    input  wire       sample_parity,
    input  wire       sample_stop,

    // Status to controller
    output wire       start_edge,
    output wire       start_sample,
    output wire       bit_sample,
    output wire       rx_low,
    output wire       last_data,
    output wire       last_stop,
    
    output reg  [7:0] rx_data,
    output reg        rx_valid,        // Xung một chu kỳ pclk báo nhận xong sau khi lấy mẫu bit stop cuối.
    output reg        rx_parity_err,   // Cờ lỗi khi mẫu bit parity sai theo cấu hình chẵn hoặc lẻ.
    output reg        rx_frame_err     // Cờ lỗi được giữ nếu bất kỳ bit stop nào được lấy mẫu ở mức 0.
);

    reg [1:0] rx_sync;
    reg       rx_previous_tick;
    reg [3:0] tick_cnt;
    reg [2:0] bit_idx;
    reg       first_stop_done;

    wire [2:0] last_index = {1'b1, data_width};

    assign rx_low       = !rx_sync[1];
    assign start_edge   = tick && rx_previous_tick && rx_low;
    // Xác nhận start sớm một tick để bù độ trễ phát hiện cạnh xuống theo tick.
    assign start_sample = tick && (tick_cnt == 4'd6);
    assign bit_sample   = tick && (tick_cnt == 4'd15);
    assign last_data    = (bit_idx == last_index);
    assign last_stop    = !two_stop_bits || first_stop_done;

    // Synchronize the asynchronous RX input.
    always @(posedge pclk or negedge presetn) begin
        if (!presetn)
            rx_sync <= 2'b11;
        else
            rx_sync <= {rx_sync[0], rx};
    end

    // Sample timing, frame data and error checks.
    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            rx_previous_tick <= 1'b1;
            tick_cnt         <= 4'd0;
            bit_idx          <= 3'd0;
            first_stop_done  <= 1'b0;
            rx_data          <= 8'd0;
            rx_valid         <= 1'b0;
            rx_parity_err    <= 1'b0;
            rx_frame_err     <= 1'b0;
        end else if (soft_rst) begin
            rx_previous_tick <= 1'b0;
            tick_cnt         <= 4'd0;
            bit_idx          <= 3'd0;
            first_stop_done  <= 1'b0;
            rx_data          <= 8'd0;
            rx_valid         <= 1'b0;
            rx_parity_err    <= 1'b0;
            rx_frame_err     <= 1'b0;
        end else begin
            rx_valid <= 1'b0;

            if (tick)
                rx_previous_tick <= rx_sync[1];

            if (clear_ticks)
                tick_cnt <= 4'd0;
            else if (tick)
                tick_cnt <= tick_cnt + 4'd1;

            if (clear_frame) begin
                bit_idx         <= 3'd0;
                first_stop_done <= 1'b0;
                rx_data         <= 8'd0;
                rx_parity_err   <= 1'b0;
                rx_frame_err    <= 1'b0;
            end

            if (sample_data) begin
                bit_idx          <= bit_idx + 3'd1;
                rx_data[bit_idx] <= rx_sync[1];
            end else if (sample_parity) begin
                rx_parity_err <= (^{rx_data, rx_sync[1]}) != !even_parity;
            end else if (sample_stop) begin
                rx_frame_err    <= rx_frame_err || rx_low;
                first_stop_done <= 1'b1;
                rx_valid        <= last_stop;   // Xung một chu kỳ pclk báo nhận xong sau khi lấy mẫu bit stop cuối.
            end
        end
    end

endmodule

