module tx_controller (
    input  wire       pclk,
    input  wire       presetn,
    input  wire       soft_rst,
    input  wire       tick,
    input  wire       cts_n,
    input  wire       start_tx,
    input  wire       tx_disable,
    input  wire       parity_enable,

    // Tín hiệu trạng thái và dữ liệu từ datapath
    input  wire       bit_done,        // Báo kết thúc một bit tại tick thứ 16.
    input  wire       last_data,      // Báo bit dữ liệu đang phát là bit cuối của khung.
    input  wire       last_stop,      // Báo bit stop hiện tại là bit stop cuối theo cấu hình.
    input  wire       first_data_bit, // Bit thấp nhất của dữ liệu đã chốt, được phát đầu tiên.
    input  wire       next_data_bit,  // Bit dữ liệu kế tiếp tại vị trí bit_idx + 1.
    input  wire       parity_bit,     // Giá trị bit kiểm tra chẵn lẻ đã chốt.
    input  wire       tx_current,    // Mức TX hiện tại, dùng để giữ đầu ra khi chưa cần đổi bit.

    // Tín hiệu điều khiển gửi tới datapath
    output wire       load_data,      // Chốt byte phát và bit parity, đồng thời xóa bit_idx và first_stop_done.
    output wire       clear_ticks,    // Đưa bộ đếm tick về 0 khi ở IDLE hoặc WAIT_CTS.
    output wire       advance_data,   // Tăng chỉ số bit khi phát xong một bit dữ liệu và còn bit kế tiếp.
    output wire       mark_stop,      // Đánh dấu đã phát xong một bit stop.
    output reg        next_tx,        // Mức TX mà datapath sẽ chốt tại cạnh lên pclk.
    output wire       tx_done         // Báo ra ngoài rằng bộ phát đang ở IDLE.
);

    localparam [2:0] IDLE     = 3'd0,
                     WAIT_CTS = 3'd1,
                     START    = 3'd2,
                     DATA     = 3'd3,
                     PARITY   = 3'd4,
                     STOP     = 3'd5;

    reg [2:0] state, next_state;
    reg [1:0] cts_sync;

    // 1. Thanh ghi trạng thái và bộ đồng bộ CTS
    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            state    <= IDLE;
            cts_sync <= 2'b11;
        end else begin
            cts_sync <= {cts_sync[0], cts_n};

            if (soft_rst)
                state <= IDLE;
            else
                state <= next_state;
        end
    end

    // 2. Hàm trạng thái kế tiếp
    always @(*) begin
        next_state = state;

        case (state)
            IDLE:
                if (load_data)
                    next_state = WAIT_CTS;

            WAIT_CTS:
                if (tick && !cts_sync[1])
                    next_state = START;

            START:
                if (bit_done)
                    next_state = DATA;

            DATA:
                if (bit_done) begin
                    if (!last_data)
                        next_state = DATA;
                    else if (parity_enable)
                        next_state = PARITY;
                    else
                        next_state = STOP;
                end

            PARITY:
                if (bit_done)
                    next_state = STOP;

            STOP:
                if (bit_done && last_stop)
                    next_state = IDLE;

            default:
                next_state = IDLE;
        endcase
    end

    // 3. Logic đầu ra
    assign tx_done      = (state == IDLE);
    assign load_data    = tx_done && start_tx && !tx_disable;
    assign clear_ticks  = tx_done || (state == WAIT_CTS);
    assign advance_data = (state == DATA) && bit_done && !last_data;
    assign mark_stop    = (state == STOP) && bit_done;

    always @(*) begin
        next_tx = tx_current;

        case (state)
            IDLE:
                next_tx = 1'b1;

            WAIT_CTS:
                if (tick && !cts_sync[1])
                    next_tx = 1'b0;

            START:
                if (bit_done)
                    next_tx = first_data_bit;

            DATA:
                if (bit_done) begin
                    if (!last_data)
                        next_tx = next_data_bit;
                    else if (parity_enable)
                        next_tx = parity_bit;
                    else
                        next_tx = 1'b1;
                end

            PARITY:
                if (bit_done)
                    next_tx = 1'b1;

            STOP:
                next_tx = tx_current;

            default:
                next_tx = 1'b1;
        endcase
    end

endmodule
