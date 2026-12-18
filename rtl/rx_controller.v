module rx_controller (
    input  wire       pclk,
    input  wire       presetn,
    input  wire       soft_rst,
    input  wire       rx_disable,
    input  wire       parity_enable,

    // Tín hiệu trạng thái từ datapath
    input  wire       start_edge,      // Phát hiện cạnh xuống của RX giữa hai lần lấy mẫu theo tick.
    input  wire       start_sample,    // Mốc 8 tick sau cạnh xuống để kiểm tra giữa bit start.
    input  wire       bit_sample,      // Mốc lấy mẫu giữa bit dữ liệu, parity hoặc stop, cách nhau 16 tick.
    input  wire       rx_low,          // Báo tín hiệu RX sau đồng bộ đang ở mức 0.
    input  wire       last_data,       // Báo bit đang lấy mẫu là bit dữ liệu cuối theo độ dài đã cấu hình.
    input  wire       last_stop,       // Báo bit stop hiện tại là bit cuối theo cấu hình một hoặc hai bit stop.

    // Tín hiệu điều khiển gửi tới datapath
    output wire       clear_ticks,     // Đưa bộ đếm tick về 0 khi ở IDLE hoặc đến mốc kiểm tra bit start.
    output wire       clear_frame,     // Xóa dữ liệu, chỉ số bit, cờ stop và cờ lỗi khi xác nhận bit start.
    output wire       sample_data,     // Chốt mức RX vào bit dữ liệu hiện tại rồi tăng chỉ số bit.
    output wire       sample_parity,   // Lấy mẫu bit parity và kiểm tra lỗi chẵn lẻ.
    output wire       sample_stop,     // Kiểm tra lỗi khung nếu RX thấp và báo nhận xong ở bit stop cuối.

    output wire       rx_busy
);

    localparam [2:0] IDLE        = 3'd0,
                     START_CHECK = 3'd1,
                     DATA        = 3'd2,
                     PARITY      = 3'd3,
                     STOP        = 3'd4;

    reg [2:0] state, next_state;

    // 1. Thanh ghi trạng thái
    always @(posedge pclk or negedge presetn) begin
        if (!presetn)
            state <= IDLE;
        else if (soft_rst)
            state <= IDLE;
        else
            state <= next_state;
    end

    // 2. Hàm trạng thái kế tiếp
    always @(*) begin
        next_state = state;

        case (state)
            IDLE: begin
                if (start_edge && !rx_disable)
                    next_state = START_CHECK;
            end

            START_CHECK: begin
                if (rx_disable)
                    next_state = IDLE;
                else if (start_sample)
                    next_state = rx_low ? DATA : IDLE;
            end

            DATA: begin
                if (sample_data && last_data)
                    next_state = parity_enable ? PARITY : STOP;
            end

            PARITY: begin
                if (sample_parity)
                    next_state = STOP;
            end

            STOP: begin
                if (sample_stop && last_stop)
                    next_state = IDLE;
            end

            default: next_state = IDLE;
        endcase
    end

    // 3. Logic đầu ra
    assign clear_ticks   = (state == IDLE) || ((state == START_CHECK) && start_sample);
    assign clear_frame   = (state == START_CHECK) && (next_state == DATA);
    assign sample_data   = (state == DATA) && bit_sample;
    assign sample_parity = (state == PARITY) && bit_sample;
    assign sample_stop   = (state == STOP) && bit_sample;
    assign rx_busy       = (state == DATA) || (state == PARITY) || (state == STOP);

endmodule
