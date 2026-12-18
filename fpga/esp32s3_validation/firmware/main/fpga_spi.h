#ifndef FPGA_SPI_H
#define FPGA_SPI_H

#include <stddef.h>
#include <stdint.h>

#include "esp_err.h"

#define FPGA_SPI_FRAME_BYTES 7
#define FPGA_SPI_CLOCK_HZ 500000

// Driver sở hữu riêng SPI2_HOST. Gọi các API tuần tự từ một task.
esp_err_t fpga_spi_init(void);

// TX và RX là hai buffer riêng, mỗi buffer đúng FPGA_SPI_FRAME_BYTES byte.
// RX chỉ hợp lệ khi trả về ESP_OK. Hàm chờ đến khi transaction hoàn tất.
esp_err_t fpga_spi_transfer(const uint8_t *tx, size_t tx_len,
                            uint8_t *rx, size_t rx_len);

// Giải phóng SPI device và bus, giữ CS_n ở mức HIGH.
esp_err_t fpga_spi_deinit(void);

#endif
