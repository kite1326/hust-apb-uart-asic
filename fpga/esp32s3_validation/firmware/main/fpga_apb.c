#include "fpga_apb.h"

#include <stdbool.h>

static void encode_request(uint8_t frame[FPGA_SPI_FRAME_BYTES],
                           uint32_t address, bool write, uint32_t data)
{
    frame[0] = (uint8_t)(address >> 2);
    if (write) {
        frame[0] |= 0x80u;
    }
    frame[1] = 0;  // Turnaround.
    frame[2] = (uint8_t)(data >> 24);
    frame[3] = (uint8_t)(data >> 16);
    frame[4] = (uint8_t)(data >> 8);
    frame[5] = (uint8_t)data;
    frame[FPGA_APB_STATUS_BYTE] = 0;  // Tạo xung clock để lấy status trên MISO.
}

static uint32_t decode_data(const uint8_t frame[FPGA_SPI_FRAME_BYTES])
{
    return ((uint32_t)frame[2] << 24) | ((uint32_t)frame[3] << 16) |
           ((uint32_t)frame[4] << 8) | (uint32_t)frame[5];
}

static fpga_apb_status_t decode_response(const uint8_t frame[FPGA_SPI_FRAME_BYTES], bool write)
{
    const uint8_t status = frame[FPGA_APB_STATUS_BYTE];
    // RTL phát 0 ở hai byte đầu và ở trường DATA của phản hồi ghi/lỗi.
    if (frame[0] != 0 || frame[1] != 0 ||
        ((write || status != FPGA_APB_WIRE_OK) && decode_data(frame) != 0)) {
        return FPGA_APB_INVALID_RESPONSE;
    }

    switch (status) {
        case FPGA_APB_WIRE_OK:      return FPGA_APB_OK;
        case FPGA_APB_WIRE_PSLVERR: return FPGA_APB_SLAVE_ERROR;
        case FPGA_APB_WIRE_CMD_ERR: return FPGA_APB_COMMAND_ERROR;
        default:                   return FPGA_APB_INVALID_RESPONSE;
    }
}

static fpga_apb_result_t exchange(uint32_t address, bool write, uint32_t data)
{
    fpga_apb_result_t result = {0};
    // Bảy địa chỉ liên tiếp, mỗi thanh ghi chiếm bốn byte. Kiểm trước khi ép kiểu CMD.
    if (address > FPGA_APB_REG_IER || (address & 3u) != 0) {
        result.status = FPGA_APB_INVALID_ADDRESS;
        return result;
    }
    if (write && (address == FPGA_APB_REG_RXDATA || address == FPGA_APB_REG_STAT)) {
        result.status = FPGA_APB_READ_ONLY;
        return result;
    }

    encode_request(result.tx_frame, address, write, data);
    result.transport_error = fpga_spi_transfer(result.tx_frame, sizeof(result.tx_frame),
                                               result.rx_frame, sizeof(result.rx_frame));
    if (result.transport_error != ESP_OK) {
        result.status = FPGA_APB_TRANSPORT_ERROR;
        return result;
    }

    result.status = decode_response(result.rx_frame, write);
    return result;
}

fpga_apb_result_t fpga_apb_read32(uint32_t byte_address, uint32_t *value)
{
    if (value == NULL) {
        return (fpga_apb_result_t){.status = FPGA_APB_INVALID_ARG};
    }
    const fpga_apb_result_t result = exchange(byte_address, false, 0);
    if (result.status == FPGA_APB_OK) {
        *value = decode_data(result.rx_frame);
    }
    return result;
}

fpga_apb_result_t fpga_apb_write32(uint32_t byte_address, uint32_t value)
{
    return exchange(byte_address, true, value);
}
