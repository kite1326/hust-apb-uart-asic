#include "fpga_uart.h"
#include "board_config.h"

#include <stdbool.h>
#include <limits.h>
#include "driver/uart.h"
#include "freertos/FreeRTOS.h"

#define PEER_UART UART_NUM_1
#define RX_BUFFER_SIZE 1024
#define RTS_THRESHOLD 64

static bool initialized;

static TickType_t timeout_ticks(uint32_t ms)
{
    /* Round up with 64-bit arithmetic to avoid overflow on conversion. */
    uint64_t ticks = ((uint64_t)ms * configTICK_RATE_HZ + 999U) / 1000U;
    if (ticks >= (uint64_t)portMAX_DELAY) {
        ticks = (uint64_t)portMAX_DELAY - 1U;
    }
    return (TickType_t)ticks;
}

esp_err_t fpga_uart_init(const fpga_uart_config_t *config)
{
    if (!config || config->baud_rate == 0 || config->baud_rate > INT_MAX ||
        config->data_bits < 5 || config->data_bits > 8 ||
        (config->stop_bits != 1 && config->stop_bits != 2)) {
        return ESP_ERR_INVALID_ARG;
    }
    if (initialized) {
        return ESP_ERR_INVALID_STATE;
    }

    uart_word_length_t word_length;
    switch (config->data_bits) {
    case 5: word_length = UART_DATA_5_BITS; break;
    case 6: word_length = UART_DATA_6_BITS; break;
    case 7: word_length = UART_DATA_7_BITS; break;
    default: word_length = UART_DATA_8_BITS; break;
    }
    uart_parity_t parity;
    switch (config->parity) {
    case FPGA_UART_PARITY_NONE: parity = UART_PARITY_DISABLE; break;
    case FPGA_UART_PARITY_EVEN: parity = UART_PARITY_EVEN; break;
    case FPGA_UART_PARITY_ODD: parity = UART_PARITY_ODD; break;
    default: return ESP_ERR_INVALID_ARG;
    }
    uart_hw_flowcontrol_t flow;
    switch (config->flow_control) {
    case FPGA_UART_FLOW_NONE: flow = UART_HW_FLOWCTRL_DISABLE; break;
    case FPGA_UART_FLOW_CTS: flow = UART_HW_FLOWCTRL_CTS; break;
    case FPGA_UART_FLOW_RTS: flow = UART_HW_FLOWCTRL_RTS; break;
    case FPGA_UART_FLOW_CTS_RTS: flow = UART_HW_FLOWCTRL_CTS_RTS; break;
    default: return ESP_ERR_INVALID_ARG;
    }
    const bool use_cts = config->flow_control == FPGA_UART_FLOW_CTS ||
                         config->flow_control == FPGA_UART_FLOW_CTS_RTS;
    const bool use_rts = config->flow_control == FPGA_UART_FLOW_RTS ||
                         config->flow_control == FPGA_UART_FLOW_CTS_RTS;

    const uart_config_t uart_config = {
        .baud_rate = (int)config->baud_rate,
        .data_bits = word_length,
        .parity = parity,
        .stop_bits = config->stop_bits == 1 ? UART_STOP_BITS_1 : UART_STOP_BITS_2,
        .flow_ctrl = flow,
        .rx_flow_ctrl_thresh = RTS_THRESHOLD,
        .source_clk = UART_SCLK_DEFAULT,
    };

    /* TX ring buffer disabled so uart_tx_chars() can enqueue nonblocking.
     * No event queue in this bring-up version; add it when testing line errors. */
    esp_err_t err = uart_driver_install(PEER_UART, RX_BUFFER_SIZE, 0, 0, NULL, 0);
    if (err != ESP_OK) {
        return err;
    }

    err = uart_param_config(PEER_UART, &uart_config);
    if (err == ESP_OK) {
        err = uart_set_pin(PEER_UART,
                           BOARD_FPGA_UART_TX_GPIO, BOARD_FPGA_UART_RX_GPIO,
                           use_rts ? BOARD_FPGA_UART_RTS_N_GPIO : UART_PIN_NO_CHANGE,
                           use_cts ? BOARD_FPGA_UART_CTS_N_GPIO : UART_PIN_NO_CHANGE,
                           UART_PIN_NO_CHANGE, UART_PIN_NO_CHANGE);
    }
    if (err != ESP_OK) {
        (void)uart_driver_delete(PEER_UART);
        return err;
    }
    initialized = true;
    return ESP_OK;
}

esp_err_t fpga_uart_deinit(void)
{
    if (!initialized) {
        return ESP_ERR_INVALID_STATE;
    }
    const esp_err_t err = uart_driver_delete(PEER_UART);
    if (err == ESP_OK) {
        initialized = false;
    }
    return err;
}

esp_err_t fpga_uart_flush_rx(void)
{
    if (!initialized) {
        return ESP_ERR_INVALID_STATE;
    }
    return uart_flush_input(PEER_UART);
}

esp_err_t fpga_uart_send(const uint8_t *data, size_t size,
                         uint32_t timeout_ms, size_t *accepted)
{
    if (!accepted) {
        return ESP_ERR_INVALID_ARG;
    }
    *accepted = 0;
    if (!data || size == 0 || size > FPGA_UART_MAX_IO_BYTES) {
        return ESP_ERR_INVALID_ARG;
    }
    if (!initialized) {
        return ESP_ERR_INVALID_STATE;
    }

    const int n = uart_tx_chars(PEER_UART, (const char *)data, (uint32_t)size);
    if (n < 0) {
        return ESP_FAIL;
    }
    *accepted = (size_t)n;
    if (*accepted != size) {
        return ESP_ERR_TIMEOUT; /* FIFO did not accept the full frame. */
    }
    return uart_wait_tx_done(PEER_UART, timeout_ticks(timeout_ms));
}

esp_err_t fpga_uart_receive(uint8_t *data, size_t size,
                            uint32_t timeout_ms, size_t *received)
{
    if (!received) {
        return ESP_ERR_INVALID_ARG;
    }
    *received = 0;
    if (!data || size == 0 || size > FPGA_UART_MAX_IO_BYTES) {
        return ESP_ERR_INVALID_ARG;
    }
    if (!initialized) {
        return ESP_ERR_INVALID_STATE;
    }
    const int n = uart_read_bytes(PEER_UART, data, (uint32_t)size,
                                  timeout_ticks(timeout_ms));
    if (n < 0) {
        return ESP_FAIL;
    }
    *received = (size_t)n;
    return *received == size ? ESP_OK : ESP_ERR_TIMEOUT;
}
