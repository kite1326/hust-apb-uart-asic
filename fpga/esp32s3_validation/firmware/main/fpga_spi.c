#include "fpga_spi.h"

#include <stdbool.h>

#include "board_config.h"
#include "driver/gpio.h"
#include "driver/spi_master.h"
#include "esp_rom_sys.h"

// Fixture dùng tối thiểu 200 ns cho mỗi khoảng CS setup, hold và CS HIGH.
#define CS_GUARD_US 1

static spi_device_handle_t spi_device;
static bool spi_bus_initialized;

esp_err_t fpga_spi_init(void)
{
    if (spi_bus_initialized) {
        return ESP_ERR_INVALID_STATE;
    }

    const gpio_config_t cs_config = {
        .pin_bit_mask = 1ULL << BOARD_FPGA_SPI_CS_N_GPIO,
        .mode = GPIO_MODE_OUTPUT,
        .pull_up_en = GPIO_PULLUP_ENABLE,
        .pull_down_en = GPIO_PULLDOWN_DISABLE,
        .intr_type = GPIO_INTR_DISABLE,
    };
    // Nạp trước mức nghỉ HIGH vào output latch để tránh chọn FPGA lúc init.
    esp_err_t err = gpio_set_level(BOARD_FPGA_SPI_CS_N_GPIO, 1);
    if (err != ESP_OK) {
        return err;
    }
    err = gpio_config(&cs_config);
    if (err != ESP_OK) {
        return err;
    }

    const spi_bus_config_t bus_config = {
        .mosi_io_num = BOARD_FPGA_SPI_MOSI_GPIO,
        .miso_io_num = BOARD_FPGA_SPI_MISO_GPIO,
        .sclk_io_num = BOARD_FPGA_SPI_SCLK_GPIO,
        .quadwp_io_num = -1,
        .quadhd_io_num = -1,
        .data4_io_num = -1,
        .data5_io_num = -1,
        .data6_io_num = -1,
        .data7_io_num = -1,
        .max_transfer_sz = FPGA_SPI_FRAME_BYTES,
    };
    err = spi_bus_initialize(SPI2_HOST, &bus_config, SPI_DMA_DISABLED);
    if (err != ESP_OK) {
        return err;
    }
    spi_bus_initialized = true;

    const spi_device_interface_config_t device_config = {
        .command_bits = 0,
        .address_bits = 0,
        .dummy_bits = 0,
        .mode = 0,
        .clock_speed_hz = FPGA_SPI_CLOCK_HZ,
        .spics_io_num = -1,  // Điều khiển CS bằng GPIO để đặt guard khi full-duplex.
        .flags = 0,  // Full-duplex, MSB first.
        .queue_size = 1,
    };
    err = spi_bus_add_device(SPI2_HOST, &device_config, &spi_device);
    if (err != ESP_OK) {
        fpga_spi_deinit();
    }
    return err;
}

esp_err_t fpga_spi_transfer(const uint8_t *tx, size_t tx_len,
                            uint8_t *rx, size_t rx_len)
{
    if (!tx || !rx || tx_len != FPGA_SPI_FRAME_BYTES || rx_len != FPGA_SPI_FRAME_BYTES) {
        return ESP_ERR_INVALID_ARG;
    }
    if (!spi_device) {
        return ESP_ERR_INVALID_STATE;
    }

    spi_transaction_t transaction = {
        .length = FPGA_SPI_FRAME_BYTES * 8,
        .rxlength = FPGA_SPI_FRAME_BYTES * 8,
        .tx_buffer = tx,
        .rx_buffer = rx,
    };
    esp_err_t err = gpio_set_level(BOARD_FPGA_SPI_CS_N_GPIO, 0);
    if (err == ESP_OK) {
        esp_rom_delay_us(CS_GUARD_US);  // CS setup trước cạnh SCLK đầu tiên.
        err = spi_device_polling_transmit(spi_device, &transaction);
        esp_rom_delay_us(CS_GUARD_US);  // CS hold sau khi SPI hoàn tất.
    }
    const esp_err_t cs_err = gpio_set_level(BOARD_FPGA_SPI_CS_N_GPIO, 1);
    esp_rom_delay_us(CS_GUARD_US);  // Giữ CS HIGH trước frame kế tiếp, kể cả khi lỗi.
    return err == ESP_OK ? cs_err : err;
}

esp_err_t fpga_spi_deinit(void)
{
    if (!spi_bus_initialized) {
        return ESP_OK;
    }

    const esp_err_t cs_err = gpio_set_level(BOARD_FPGA_SPI_CS_N_GPIO, 1);
    if (spi_device) {
        const esp_err_t err = spi_bus_remove_device(spi_device);
        if (err != ESP_OK) {
            return err;
        }
        spi_device = NULL;
    }

    const esp_err_t err = spi_bus_free(SPI2_HOST);
    if (err != ESP_OK) {
        return err;
    }
    spi_bus_initialized = false;
    return cs_err;
}
