#include "fpga_signals.h"
#include "board_config.h"
#include "driver/gpio.h"
#include "freertos/FreeRTOS.h"
#include "freertos/semphr.h"
#include "freertos/task.h"

#define RTS_PIN ((gpio_num_t)BOARD_FPGA_UART_RTS_N_GPIO)
#define CTS_PIN ((gpio_num_t)BOARD_FPGA_UART_CTS_N_GPIO)
#define IRQ_PIN ((gpio_num_t)BOARD_FPGA_IRQ_GPIO)

static SemaphoreHandle_t irq_wakeup;
static bool irq_enabled;
static uint32_t irq_edges;
static portMUX_TYPE irq_lock = portMUX_INITIALIZER_UNLOCKED;

static TickType_t ms_to_ticks(uint32_t ms)
{
    uint64_t n = ((uint64_t)ms * configTICK_RATE_HZ + 999U) / 1000U;
    if (n >= (uint64_t)portMAX_DELAY) {
        n = (uint64_t)portMAX_DELAY - 1U;
    }
    return (TickType_t)n;
}

esp_err_t fpga_handshake_init_manual(void)
{
    /* Reset GPIO matrix routes before using a former peripheral output. */
    esp_err_t err = gpio_reset_pin(RTS_PIN);
    if (err != ESP_OK) return err;
    /* Idle high = not ready: do not permit FPGA TX before setup completes. */
    if ((err = gpio_set_level(RTS_PIN, 1)) != ESP_OK) return err;
    if ((err = gpio_set_direction(RTS_PIN, GPIO_MODE_OUTPUT)) != ESP_OK) return err;

    const gpio_config_t c = {
        .pin_bit_mask = 1ULL << CTS_PIN,
        .mode = GPIO_MODE_INPUT,
        .pull_up_en = GPIO_PULLUP_ENABLE,
        .pull_down_en = GPIO_PULLDOWN_DISABLE,
        .intr_type = GPIO_INTR_DISABLE,
    };
    return gpio_config(&c);
}

esp_err_t fpga_handshake_set_ready(bool ready)
{
    return gpio_set_level(RTS_PIN, ready ? 0U : 1U);
}

bool fpga_handshake_peer_ready(void)
{
    return gpio_get_level(CTS_PIN) == 0;
}

static void irq_isr(void *arg)
{
    (void)arg;
    BaseType_t woken = pdFALSE;
    portENTER_CRITICAL_ISR(&irq_lock);
    ++irq_edges;
    portEXIT_CRITICAL_ISR(&irq_lock);
    xSemaphoreGiveFromISR(irq_wakeup, &woken);
    if (woken == pdTRUE) {
        portYIELD_FROM_ISR();
    }
}

esp_err_t fpga_irq_init(void)
{
    if (irq_enabled) return ESP_ERR_INVALID_STATE;
    /* One semaphore is retained for the application lifetime, so its address
       remains valid even across interrupt unregister/re-register. */
    if (!irq_wakeup) {
        irq_wakeup = xSemaphoreCreateBinary();
        if (!irq_wakeup) return ESP_ERR_NO_MEM;
    }
    (void)xSemaphoreTake(irq_wakeup, 0);
    portENTER_CRITICAL(&irq_lock);
    irq_edges = 0;
    portEXIT_CRITICAL(&irq_lock);

    const gpio_config_t c = {
        .pin_bit_mask = 1ULL << IRQ_PIN,
        .mode = GPIO_MODE_INPUT,
        .pull_up_en = GPIO_PULLUP_DISABLE,
        .pull_down_en = GPIO_PULLDOWN_ENABLE,
        .intr_type = GPIO_INTR_DISABLE,
    };
    esp_err_t err = gpio_config(&c);
    if (err != ESP_OK) return err;
    err = gpio_install_isr_service(0);
    if (err != ESP_OK && err != ESP_ERR_INVALID_STATE) return err;
    err = gpio_isr_handler_add(IRQ_PIN, irq_isr, NULL);
    if (err != ESP_OK) return err;
    err = gpio_set_intr_type(IRQ_PIN, GPIO_INTR_ANYEDGE);
    if (err == ESP_OK) err = gpio_intr_enable(IRQ_PIN);
    if (err != ESP_OK) {
        (void)gpio_intr_disable(IRQ_PIN);
        (void)gpio_isr_handler_remove(IRQ_PIN);
        return err;
    }
    irq_enabled = true;
    return ESP_OK;
}

esp_err_t fpga_irq_deinit(void)
{
    if (!irq_enabled) return ESP_ERR_INVALID_STATE;
    esp_err_t err = gpio_intr_disable(IRQ_PIN);
    if (err != ESP_OK) return err;
    err = gpio_isr_handler_remove(IRQ_PIN);
    if (err != ESP_OK) return err;
    /* Do not uninstall shared GPIO ISR service. */
    irq_enabled = false;
    return ESP_OK;
}

bool fpga_irq_asserted(void)
{
    return gpio_get_level(IRQ_PIN) != 0;
}

uint32_t fpga_irq_edge_count(void)
{
    portENTER_CRITICAL(&irq_lock);
    const uint32_t count = irq_edges;
    portEXIT_CRITICAL(&irq_lock);
    return count;
}

esp_err_t fpga_irq_wait_level(bool asserted, uint32_t timeout_ms)
{
    if (!irq_enabled) return ESP_ERR_INVALID_STATE;
    const TickType_t start = xTaskGetTickCount();
    const TickType_t timeout = ms_to_ticks(timeout_ms);
    for (;;) {
        /* Check before waiting, including an IRQ that was high already. */
        if (fpga_irq_asserted() == asserted) return ESP_OK;
        const TickType_t elapsed = xTaskGetTickCount() - start;
        if (elapsed >= timeout) return ESP_ERR_TIMEOUT;
        (void)xSemaphoreTake(irq_wakeup, timeout - elapsed);
        /* Wakeups may be stale/coalesced. Always re-check actual pin level. */
    }
}
