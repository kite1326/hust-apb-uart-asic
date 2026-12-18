#ifndef BOARD_CONFIG_H
#define BOARD_CONFIG_H

// Pin mapping tạm thời cho DevKit tương thích ESP32-S3 N16R8.
// Kiểm tra sơ đồ board thực tế trước khi đấu dây. Hướng tính từ ESP32-S3.
#define BOARD_FPGA_SPI_CS_N_GPIO 10  // Output, active low.
#define BOARD_FPGA_SPI_MOSI_GPIO 11  // Output.
#define BOARD_FPGA_SPI_SCLK_GPIO 12  // Output.
#define BOARD_FPGA_SPI_MISO_GPIO 13  // Input.

// Dành cho các bài kiểm thử sau. Transport SPI chưa cấu hình các chân này.
#define BOARD_FPGA_UART_TX_GPIO 17  // Output tới RX của FPGA.
#define BOARD_FPGA_UART_RX_GPIO 18  // Input từ TX của FPGA.
#define BOARD_FPGA_UART_RTS_N_GPIO 16  // Output tới CTS_n của FPGA.
#define BOARD_FPGA_UART_CTS_N_GPIO 15  // Input từ RTS_n của FPGA.
#define BOARD_FPGA_IRQ_GPIO 14  // Input.

#endif
