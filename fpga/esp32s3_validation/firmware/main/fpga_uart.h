#ifndef FPGA_UART_H
#define FPGA_UART_H

#include <stddef.h>
#include <stdint.h>
#include "esp_err.h"

#ifdef __cplusplus
extern "C" {
#endif

/* ESP32 UART peer for testing FPGA APB UART, not the FPGA register driver.
 * Intended for a single controlling task; not thread-safe. */
#define FPGA_UART_MAX_IO_BYTES 64U

typedef enum {
    FPGA_UART_PARITY_NONE = 0,
    FPGA_UART_PARITY_EVEN,
    FPGA_UART_PARITY_ODD,
} fpga_uart_parity_t;

typedef enum {
    FPGA_UART_FLOW_NONE = 0,
    FPGA_UART_FLOW_CTS,
    FPGA_UART_FLOW_RTS,
    FPGA_UART_FLOW_CTS_RTS,
} fpga_uart_flow_t;

typedef struct {
    uint32_t baud_rate;
    uint8_t data_bits;    /* 5..8 */
    fpga_uart_parity_t parity;
    uint8_t stop_bits;    /* 1 or 2 */
    fpga_uart_flow_t flow_control;
} fpga_uart_config_t;

esp_err_t fpga_uart_init(const fpga_uart_config_t *config);
esp_err_t fpga_uart_deinit(void);
esp_err_t fpga_uart_flush_rx(void);

/* Enqueue a short frame without blocking on a full FIFO, then wait for TX done.
 * accepted reports bytes accepted by the UART, NOT bytes delivered to peer.
 * If timeout/partial enqueue occurs, bytes can still be queued or sent:
 * do not automatically retry. Caller must manage recovery and peer pacing. */
esp_err_t fpga_uart_send(const uint8_t *data, size_t size,
                         uint32_t timeout_ms, size_t *accepted);

/* Receive exactly size bytes or report timeout; received retains partial count.
 * timeout is rounded up to at least one RTOS tick when nonzero. */
esp_err_t fpga_uart_receive(uint8_t *data, size_t size,
                            uint32_t timeout_ms, size_t *received);

#ifdef __cplusplus
}
#endif
#endif
