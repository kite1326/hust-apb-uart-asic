module spi2apb (
    input  wire        pclk,
    input  wire        presetn,

    input  wire        spi_cs_n,
    input  wire        spi_sclk,
    input  wire        spi_mosi,
    output wire        spi_miso,

    output wire        psel,
    output wire        penable,
    output reg         pwrite,
    output reg  [11:0] paddr,
    output reg  [31:0] pwdata,
    output wire [3:0]  pstrb,
    input  wire        pready,
    input  wire [31:0] prdata,
    input  wire        pslverr
);

    localparam [1:0] APB_IDLE   = 2'd0;
    localparam [1:0] APB_SETUP  = 2'd1;
    localparam [1:0] APB_ACCESS = 2'd2;

    reg  [1:0] cs_n_sync;
    reg  [1:0] sclk_sync;
    reg  [1:0] mosi_sync;
    reg  sclk_prev;                     // Mức SCLK đã đồng bộ ở chu kỳ pclk trước.
    wire sclk_rise, sclk_fall;          // Xung báo cạnh lên và cạnh xuống của SCLK đã đồng bộ.

    reg  [5:0] bit_count;               // Số cạnh lên SCLK đã xử lý trong khung SPI.
    reg  [6:0] cmd_prefix;              // Giữ 7 bit đầu của byte lệnh SPI.

    wire [7:0] cmd_byte;                // Ghép 7 bit đầu với bit MOSI hiện tại thành byte lệnh.
    
    reg  [30:0] write_prefix;           // Giữ 31 bit đầu của dữ liệu ghi APB.
    reg  frame_write, cmd_err;          // frame_write báo lệnh ghi. cmd_err báo lỗi định dạng lệnh.
    reg  [3:0] frame_addr;              // Chỉ số thanh ghi 4 bit lấy từ byte lệnh.
    wire read_request, write_request;   // Yêu cầu đọc APB khi đủ byte lệnh, yêu cầu ghi khi đủ dữ liệu.

    reg [1:0] apb_state;                // Trạng thái hiện tại của FSM giao dịch APB.
    reg [31:0] read_data;               // Dữ liệu đọc APB đã chốt để trả qua MISO.
    reg apb_error;                      // Giá trị pslverr chốt khi giao dịch APB kết thúc.
    reg miso_bit;                       // Bit đã chốt để đưa ra MISO khi SPI được chọn.

    // Two-stage synchronizers and SCLK history.
    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            cs_n_sync <= 2'b11;
            sclk_sync <= 2'b00;
            mosi_sync <= 2'b00;
            sclk_prev <= 1'b0;
        end else begin
            cs_n_sync <= {cs_n_sync[0], spi_cs_n};
            sclk_sync <= {sclk_sync[0], spi_sclk};
            mosi_sync <= {mosi_sync[0], spi_mosi};
            sclk_prev <= sclk_sync[1];
        end
    end

    assign sclk_rise =  sclk_sync[1] && !sclk_prev;
    assign sclk_fall = !sclk_sync[1] &&  sclk_prev;
    assign cmd_byte  = {cmd_prefix, mosi_sync[1]};

    // The current MOSI bit completes B0 at edge 8 or B5 at edge 48.
    assign read_request = !cs_n_sync[1] && sclk_rise && bit_count == 6'd7
                          && !cmd_byte[7] && cmd_byte[6:4] == 3'b000;
    assign write_request = !cs_n_sync[1] && sclk_rise && bit_count == 6'd47
                           && frame_write && !cmd_err;

    assign psel    = apb_state != APB_IDLE;
    assign penable = apb_state == APB_ACCESS;
    assign pstrb   = psel && pwrite ? 4'b1111 : 4'b0000;

    // Deassertion at the pin forces MISO low. Only synchronized CS drives state.
    assign spi_miso = !spi_cs_n && !cs_n_sync[1] && miso_bit;

    // Capture MOSI on the synchronized rising edge, MSB first.
    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            bit_count    <= 6'd0;
            cmd_prefix   <= 7'd0;
            write_prefix <= 31'd0;
            frame_write  <= 1'b0;
            frame_addr   <= 4'd0;
            cmd_err      <= 1'b0;
        end else if (cs_n_sync[1]) begin
            bit_count   <= 6'd0;
            frame_write <= 1'b0;
            cmd_err     <= 1'b0;
        end else if (sclk_rise && bit_count < 6'd56) begin
            bit_count <= bit_count + 6'd1;

            if (bit_count < 6'd7)
                cmd_prefix <= {cmd_prefix[5:0], mosi_sync[1]};

            if (bit_count == 6'd7) begin
                frame_write <= cmd_byte[7];
                frame_addr  <= cmd_byte[3:0];
                cmd_err     <= cmd_byte[6:4] != 3'b000;
            end

            if (frame_write && bit_count >= 6'd16 && bit_count < 6'd47)
                write_prefix <= {write_prefix[29:0], mosi_sync[1]};
        end
    end

    // Once launched, the APB transaction runs to completion even if CS rises.
    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            apb_state <= APB_IDLE;
            pwrite    <= 1'b0;
            paddr     <= 12'd0;
            pwdata    <= 32'd0;
            read_data <= 32'd0;
            apb_error <= 1'b0;
        end else begin
            case (apb_state)
                APB_IDLE: begin
                    if (read_request || write_request) begin
                        apb_state <= APB_SETUP;
                        pwrite    <= write_request;
                        paddr     <= {6'd0, (write_request ? frame_addr : cmd_byte[3:0]), 2'b00};
                        pwdata    <= write_request ? {write_prefix, mosi_sync[1]} : 32'd0;
                        read_data <= 32'd0;
                        apb_error <= 1'b0;
                    end
                end
                APB_SETUP: apb_state <= APB_ACCESS;
                APB_ACCESS: begin
                    if (pready) begin
                        apb_state <= APB_IDLE;
                        apb_error <= pslverr;
                        if (!pwrite)
                            read_data <= prdata;
                    end
                end
                default: apb_state <= APB_IDLE;
            endcase
        end
    end

    // On a falling edge, bit_count is the index of the next bit to send.
    always @(posedge pclk or negedge presetn) begin
        if (!presetn)
            miso_bit <= 1'b0;
        else if (cs_n_sync[1])
            miso_bit <= 1'b0;
        else if (sclk_fall) begin
            if (!frame_write && !cmd_err && bit_count >= 6'd16 && bit_count <= 6'd47)
                miso_bit <= read_data[32'd47 - {26'd0, bit_count}];
            else if (bit_count == 6'd54)
                miso_bit <= cmd_err;
            else if (bit_count == 6'd55)
                miso_bit <= !cmd_err && apb_error;
            else
                miso_bit <= 1'b0;
        end
    end

endmodule
