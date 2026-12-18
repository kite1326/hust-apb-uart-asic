#ifndef FPGA_APB_H
#define FPGA_APB_H

#include "apb_regs.h"
#include "fpga_spi.h"

// Wire status nằm trong byte cuối của MISO, tách biệt với thanh ghi STAT.
#define FPGA_APB_STATUS_BYTE 6u
#define FPGA_APB_WIRE_OK     0x00u
#define FPGA_APB_WIRE_PSLVERR 0x01u
#define FPGA_APB_WIRE_CMD_ERR 0x02u

typedef enum {
    FPGA_APB_OK = 0,
    FPGA_APB_INVALID_ARG,
    FPGA_APB_INVALID_ADDRESS,
    FPGA_APB_READ_ONLY,
    FPGA_APB_TRANSPORT_ERROR,
    FPGA_APB_SLAVE_ERROR,
    FPGA_APB_COMMAND_ERROR,
    FPGA_APB_INVALID_RESPONSE,
} fpga_apb_status_t;

typedef struct {
    fpga_apb_status_t status;
    esp_err_t transport_error;  // Mã gốc khi status là FPGA_APB_TRANSPORT_ERROR.
    uint8_t tx_frame[FPGA_SPI_FRAME_BYTES];
    uint8_t rx_frame[FPGA_SPI_FRAME_BYTES];  // Phản hồi thô nếu transport hoàn tất.
} fpga_apb_result_t;

// Gọi fpga_spi_init() trước và dùng cùng task sở hữu SPI.
// value chỉ thay đổi khi đọc thành công. Đọc RXDATA và ghi CTRL có side effect.
// Mỗi lời gọi hợp lệ thử gửi đúng một frame. Driver không tự retry.
fpga_apb_result_t fpga_apb_read32(uint32_t byte_address, uint32_t *value);
fpga_apb_result_t fpga_apb_write32(uint32_t byte_address, uint32_t value);

#endif
