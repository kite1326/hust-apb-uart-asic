#ifndef FPGA_SIGNALS_H
#define FPGA_SIGNALS_H

#include <stdbool.h>
#include <stdint.h>
#include "esp_err.h"

/* Single application-task ownership. Manual RTS GPIO16 controls FPGA CTS_n.
 * Call before configuring UART hardware CTS, or with UART flow NONE.
 * Do not call init/set_ready while UART hardware RTS owns GPIO16. */
esp_err_t fpga_handshake_init_manual(void);
esp_err_t fpga_handshake_set_ready(bool ready);
/* Reads FPGA RTS_n on ESP CTS GPIO15: low means FPGA is ready. */
bool fpga_handshake_peer_ready(void);

/* FPGA IRQ is active-high, level based. Edge ISR wakes a waiting task;
 * current pin level is authoritative. Use one waiting task, no concurrent
 * init/deinit. These APIs do not read or acknowledge FPGA registers. */
esp_err_t fpga_irq_init(void);
esp_err_t fpga_irq_deinit(void);
bool fpga_irq_asserted(void);
uint32_t fpga_irq_edge_count(void);
esp_err_t fpga_irq_wait_level(bool asserted, uint32_t timeout_ms);

#endif
