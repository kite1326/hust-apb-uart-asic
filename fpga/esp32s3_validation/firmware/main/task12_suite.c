/* Shared application/test runner. MOCK and FPGA modes use different backends.
 * No SPI calls from ISR; one app task owns all driver transactions.
 * Bench test is destructive: resets IP and writes registers. */
#include <stdbool.h>
#include <stdint.h>
#include <inttypes.h>
#include <stdio.h>
#include <string.h>
#include "fpga_apb.h"
#include "fpga_spi.h"
#include "fpga_uart.h"
#include "fpga_signals.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

#ifndef TASK12_IS_MOCK
#define TASK12_IS_MOCK 0
#endif

#if !TASK12_IS_MOCK
#include "board_config.h"
#include "driver/gpio.h"
#endif

#define PCLK_HZ 25000000u
#define WAIT_MS 300u
#define ERR_MASK (FPGA_APB_STAT_PARITY_ERR | FPGA_APB_STAT_FRAME_ERR | FPGA_APB_STAT_OVERRUN)
#define RX_FLAGS (FPGA_APB_STAT_RX_DONE | FPGA_APB_STAT_RX_BUSY | ERR_MASK)
#define IDLE_MASK (FPGA_APB_STAT_TX_DONE | RX_FLAGS)
#define CASE_COUNT 183u
#define NITEMS(a) (sizeof(a)/sizeof((a)[0]))

static bool uart_open;
static unsigned total, passed;
static const uint32_t rates[] = {115200,57600,38400,19200,9600,4800,2400};
static const uint32_t div_words[] = {0x900d,0x201b,0xb028,0x6051,0xc0a2,0x8145,0x128b};

/* Do not count mock success as RTL or hardware success. */
static void check(const char *name, bool pass)
{
    ++total;
    if (pass) ++passed;
    printf("[%s] %s %s\n", TASK12_IS_MOCK ? "TASK12 MOCK" : "TASK12 FPGA", pass ? "PASS":"FAIL",name);
}

static bool ok(const char *name, esp_err_t err)
{
    if (err == ESP_OK) return true;
    printf("  %s: %s\n", name, esp_err_to_name(err));
    return false;
}

static void dump(const char *name, const uint8_t *bytes)
{
    printf("  %s:",name);
    for (size_t i=0;i<FPGA_SPI_FRAME_BYTES;++i) printf(" %02X",(unsigned)bytes[i]);
    putchar('\n');
}

static bool apb_ok(const char *op, uint32_t addr, fpga_apb_result_t r, fpga_apb_status_t expected)
{
    if (r.status==expected) return true;
    printf("  %s addr=%03" PRIX32 " driver=%d expected=%d transport=%s\n",
           op,addr,(int)r.status,(int)expected,esp_err_to_name(r.transport_error));
    dump("MOSI",r.tx_frame);
    dump("MISO",r.rx_frame);
    /* Never auto-retry RXDATA or CTRL: they have side effects. */
    return false;
}
static bool rd(uint32_t a,uint32_t *v){return apb_ok("read",a,fpga_apb_read32(a,v),FPGA_APB_OK);}
static bool wr(uint32_t a,uint32_t v){return apb_ok("write",a,fpga_apb_write32(a,v),FPGA_APB_OK);}
static bool wr_error(uint32_t a,uint32_t v){return apb_ok("write reject",a,fpga_apb_write32(a,v),FPGA_APB_SLAVE_ERROR);}
static bool expect(uint32_t a,uint32_t expected)
{
    uint32_t got=0;
    if(!rd(a,&got)) return false;
    if(got==expected) return true;
    printf("  addr=%03" PRIX32 " got=%08" PRIX32 " expected=%08" PRIX32 "\n",a,got,expected);
    return false;
}
static TickType_t ticks(uint32_t ms)
{
    uint64_t t=((uint64_t)ms*configTICK_RATE_HZ+999u)/1000u;
    return (TickType_t)(t>=portMAX_DELAY ? portMAX_DELAY-1u:t);
}
static void delay_ms(uint32_t ms){vTaskDelay(ticks(ms));}

static bool wait_stat(uint32_t mask,uint32_t expected,uint32_t *last)
{
    const TickType_t start=xTaskGetTickCount();
    for(;;){
        uint32_t s=0;
        if(!rd(FPGA_APB_REG_STAT,&s)) return false;
        if(last) *last=s;
        if((s&mask)==expected) return true;
        if(xTaskGetTickCount()-start>=ticks(WAIT_MS)){
            printf("  STAT timeout: got=%02" PRIX32 " mask=%02" PRIX32 " expected=%02" PRIX32 "\n",s,mask,expected);
            return false;
        }
        vTaskDelay(1);
    }
}
static bool ready(bool expected)
{
    const TickType_t start=xTaskGetTickCount();
    do {
        if(fpga_handshake_peer_ready()==expected) return true;
        vTaskDelay(1);
    }while(xTaskGetTickCount()-start<ticks(WAIT_MS));
    printf("  FPGA RTS timeout, expected ready=%d\n",(int)expected);
    return false;
}
static bool irq(bool level){return ok(level?"IRQ high":"IRQ low",fpga_irq_wait_level(level,WAIT_MS));}

static bool reset_values(void)
{
    /* Check informative nonzero values first; all-zero MISO must not pass. */
    return expect(FPGA_APB_REG_BAUD,FPGA_APB_BAUD_RESET) &&
           expect(FPGA_APB_REG_STAT,FPGA_APB_STAT_RESET) &&
           expect(FPGA_APB_REG_CFG,FPGA_APB_CFG_RESET) &&
           expect(FPGA_APB_REG_IER,FPGA_APB_IER_RESET) &&
           expect(FPGA_APB_REG_TXDATA,FPGA_APB_TXDATA_RESET) &&
           expect(FPGA_APB_REG_CTRL,FPGA_APB_CTRL_RESET) &&
           expect(FPGA_APB_REG_RXDATA,FPGA_APB_RXDATA_RESET) &&
           ready(true) && irq(false);
}
static bool soft_reset(void)
{
    return wr(FPGA_APB_REG_CTRL,FPGA_APB_CTRL_SOFT_RST) &&
           wait_stat(IDLE_MASK,FPGA_APB_STAT_TX_DONE,NULL);
}

static fpga_uart_config_t fmt(uint32_t rate,unsigned bits,fpga_uart_parity_t parity,unsigned stop)
{
    return (fpga_uart_config_t){.baud_rate=rate,.data_bits=(uint8_t)bits,.parity=parity,
        .stop_bits=(uint8_t)stop,.flow_control=FPGA_UART_FLOW_NONE};
}
static uint32_t cfg_word(fpga_uart_config_t c)
{
    uint32_t word=(uint32_t)c.data_bits-5u;
    if(c.stop_bits==2) word|=FPGA_APB_CFG_STOP_2;
    if(c.parity!=FPGA_UART_PARITY_NONE) word|=FPGA_APB_CFG_PARITY_EN;
    if(c.parity==FPGA_UART_PARITY_EVEN) word|=FPGA_APB_CFG_PARITY_EVEN;
    return word;
}
static uint8_t mask_byte(unsigned bits,uint8_t data){return data & (uint8_t)((1u<<bits)-1u);}
static uint32_t baud_word(uint32_t rate)
{
    /* Round clocks per full UART bit; fractional field is in units of 1/16. */
    uint32_t n=(PCLK_HZ+rate/2u)/rate;
    return ((n%16u)<<FPGA_APB_BAUD_DIV_FRAC_SHIFT)|(n/16u);
}
static bool reopen(fpga_uart_config_t c)
{
    if(uart_open){
        if(!ok("UART deinit",fpga_uart_deinit()))return false;
        uart_open=false;
    }
    if(!ok("UART init",fpga_uart_init(&c)))return false;
    uart_open=true;
    delay_ms(20); /* settle line high before reset/configuration */
    return ok("UART flush",fpga_uart_flush_rx());
}
static bool prepare(fpga_uart_config_t dut,fpga_uart_config_t peer,uint32_t ier)
{
    /* FPGA TX is blocked during reconfiguration; UART peer uses no auto RTS/CTS. */
    return ok("block FPGA CTS",fpga_handshake_set_ready(false)) &&
        reopen(peer) && soft_reset() &&
        wr(FPGA_APB_REG_BAUD,baud_word(dut.baud_rate)) &&
        wr(FPGA_APB_REG_CFG,cfg_word(dut)) &&
        expect(FPGA_APB_REG_BAUD,baud_word(dut.baud_rate)) &&
        expect(FPGA_APB_REG_CFG,cfg_word(dut)) &&
        wr(FPGA_APB_REG_IER,ier) &&
        ok("flush RX",fpga_uart_flush_rx()) &&
        ready(true);
}
static bool start_tx(uint8_t data)
{
    return wr(FPGA_APB_REG_TXDATA,data) && wr(FPGA_APB_REG_CTRL,FPGA_APB_CTRL_START_TX);
}
static bool peer_receive(uint8_t expected)
{
    uint8_t got=0;size_t n=0;
    esp_err_t err=fpga_uart_receive(&got,1,WAIT_MS,&n);
    if(err==ESP_OK && n==1 && got==expected)return true;
    printf("  peer RX err=%s n=%zu got=%02X expected=%02X\n",esp_err_to_name(err),n,(unsigned)got,(unsigned)expected);
    return false;
}
static bool peer_empty(uint32_t ms)
{
    uint8_t got=0;size_t n=0;
    esp_err_t err=fpga_uart_receive(&got,1,ms,&n);
    if(err==ESP_ERR_TIMEOUT && n==0)return true;
    printf("  peer unexpected RX err=%s n=%zu data=%02X\n",esp_err_to_name(err),n,(unsigned)got);
    return false;
}
static bool peer_send(uint8_t data,bool ignore_rts)
{
    if(!ignore_rts && !ready(true))return false;
    size_t accepted=0;
    esp_err_t err=fpga_uart_send(&data,1,WAIT_MS,&accepted);
    if(err==ESP_OK && accepted==1)return true;
    printf("  peer TX err=%s accepted=%zu data=%02X\n",esp_err_to_name(err),accepted,(unsigned)data);
    return false; /* no retry after partial/timeout */
}
static bool consume_rx(uint8_t data,uint32_t flags)
{
    /* Read STAT first, then consume RXDATA exactly once. */
    uint32_t s=0;
    if(!wait_stat(FPGA_APB_STAT_RX_DONE|FPGA_APB_STAT_RX_BUSY|ERR_MASK,FPGA_APB_STAT_RX_DONE|flags,&s))return false;
    if(!ready(false))return false;
    return expect(FPGA_APB_REG_RXDATA,(uint32_t)data) &&
        wait_stat(RX_FLAGS,0,NULL) && ready(true);
}
static bool raw_error(uint8_t cmd,uint8_t status)
{
    const uint8_t tx[FPGA_SPI_FRAME_BYTES]={cmd};
    uint8_t rx[FPGA_SPI_FRAME_BYTES]={0};
    const uint8_t expected[FPGA_SPI_FRAME_BYTES]={0,0,0,0,0,0,status};
    if(!ok("raw SPI",fpga_spi_transfer(tx,sizeof(tx),rx,sizeof(rx))))return false;
    if(memcmp(rx,expected,sizeof(rx))==0)return true;
    dump("MOSI",tx);dump("MISO",rx);dump("expected",expected);
    return false;
}

static bool register_test(void)
{
    if(!soft_reset())return false;
    return wr(FPGA_APB_REG_TXDATA,0xffffffffu) && expect(FPGA_APB_REG_TXDATA,0xffu) &&
           wr(FPGA_APB_REG_CFG,0xa5a5001bu) && expect(FPGA_APB_REG_CFG,0x1bu) &&
           wr(FPGA_APB_REG_BAUD,0xdead201bu) && expect(FPGA_APB_REG_BAUD,0x201bu) &&
           wr_error(FPGA_APB_REG_BAUD,0x9000u) && expect(FPGA_APB_REG_BAUD,0x201bu) &&
           wr(FPGA_APB_REG_IER,0xfffffff7u) && expect(FPGA_APB_REG_IER,7u) &&
           expect(FPGA_APB_REG_CTRL,0) && soft_reset() && reset_values();
}
static bool cts_irq_test(void)
{
    fpga_uart_config_t c=fmt(57600,8,FPGA_UART_PARITY_EVEN,1);
    return prepare(c,c,FPGA_APB_IER_TX_DONE_IE) && irq(true) &&
        start_tx(0xa7) && wait_stat(FPGA_APB_STAT_TX_DONE,0,NULL) && irq(false) &&
        wr_error(FPGA_APB_REG_TXDATA,0x55) &&
        wr_error(FPGA_APB_REG_CTRL,FPGA_APB_CTRL_START_TX) &&
        wr_error(FPGA_APB_REG_CFG,3) && wr_error(FPGA_APB_REG_BAUD,0x900d) &&
        expect(FPGA_APB_REG_TXDATA,0xa7) &&
        expect(FPGA_APB_REG_CFG,cfg_word(c)) && expect(FPGA_APB_REG_BAUD,baud_word(c.baud_rate)) &&
        peer_empty(40) && ok("allow CTS",fpga_handshake_set_ready(true)) &&
        peer_receive(0xa7) && wait_stat(IDLE_MASK,FPGA_APB_STAT_TX_DONE,NULL) &&
        irq(true) && peer_empty(30) && wr(FPGA_APB_REG_IER,0) && irq(false);
}
static bool rx_irq_test(void)
{
    fpga_uart_config_t c=fmt(57600,8,FPGA_UART_PARITY_EVEN,1);
    return prepare(c,c,FPGA_APB_IER_RX_DONE_IE) && irq(false) &&
        peer_send(0x96,false) &&
        wait_stat(FPGA_APB_STAT_RX_DONE|ERR_MASK,FPGA_APB_STAT_RX_DONE,NULL) &&
        irq(true) && ready(false) &&
        wait_stat(FPGA_APB_STAT_RX_DONE|ERR_MASK,FPGA_APB_STAT_RX_DONE,NULL) &&
        irq(true) && consume_rx(0x96,0) && irq(false);
}
static bool error_test(bool frame)
{
    const fpga_uart_config_t dut=frame ? fmt(9600,7,FPGA_UART_PARITY_NONE,1) : fmt(57600,8,FPGA_UART_PARITY_EVEN,1);
    const fpga_uart_config_t peer=frame ? fmt(9600,8,FPGA_UART_PARITY_NONE,1) : fmt(57600,8,FPGA_UART_PARITY_ODD,1);
    const uint8_t data=frame?0x35:0xa3;
    const uint32_t flag=frame?FPGA_APB_STAT_FRAME_ERR:FPGA_APB_STAT_PARITY_ERR;
    /* For framing: DUT expects stop after bit 6. Peer bit 7 is 0. */
    return prepare(dut,peer,FPGA_APB_IER_ERR_IE) && irq(false) &&
        peer_send(data,false) &&
        wait_stat(FPGA_APB_STAT_RX_DONE|ERR_MASK,FPGA_APB_STAT_RX_DONE|flag,NULL) &&
        irq(true) && consume_rx(data,flag) && irq(false);
}
static bool overrun_test(void)
{
    fpga_uart_config_t c=fmt(9600,8,FPGA_UART_PARITY_NONE,1);
    return prepare(c,c,FPGA_APB_IER_ERR_IE) && irq(false) &&
        peer_send(0x96,false) &&
        wait_stat(FPGA_APB_STAT_RX_DONE|ERR_MASK,FPGA_APB_STAT_RX_DONE,NULL) &&
        ready(false) && irq(false) &&
        peer_send(0x3c,true) && /* deliberate violation: do NOT honor RTS */
        wait_stat(FPGA_APB_STAT_RX_DONE|ERR_MASK,FPGA_APB_STAT_RX_DONE|FPGA_APB_STAT_OVERRUN,NULL) &&
        irq(true) && consume_rx(0x96,FPGA_APB_STAT_OVERRUN) && irq(false);
}
static bool verify_disabled_rx(void)
{
    delay_ms(20);
    return wait_stat(IDLE_MASK,FPGA_APB_STAT_TX_DONE,NULL) && irq(false);
}
static bool disable_test(void)
{
    fpga_uart_config_t c=fmt(9600,8,FPGA_UART_PARITY_NONE,1);
    return prepare(c,c,0) &&
        wr(FPGA_APB_REG_CFG,cfg_word(c)|FPGA_APB_CFG_TX_DISABLE|FPGA_APB_CFG_RX_DISABLE) &&
        wait_stat(FPGA_APB_STAT_TX_DISABLE|FPGA_APB_STAT_RX_DISABLE,
                  FPGA_APB_STAT_TX_DISABLE|FPGA_APB_STAT_RX_DISABLE,NULL) &&
        ready(false) && ok("allow CTS",fpga_handshake_set_ready(true)) &&
        start_tx(0xa7) && peer_empty(40) &&
        peer_send(0x55,true) &&
        /* Give even a slow receiver ample time; check absence, not early match. */
        verify_disabled_rx() &&
        wr(FPGA_APB_REG_CFG,cfg_word(c)) && ready(true) &&
        start_tx(0x5a) && peer_receive(0x5a) &&
        wait_stat(IDLE_MASK,FPGA_APB_STAT_TX_DONE,NULL) &&
        peer_send(0x96,false) && consume_rx(0x96,0);
}
static bool reset_pending_test(void)
{
    fpga_uart_config_t c=fmt(9600,8,FPGA_UART_PARITY_NONE,1);
    return prepare(c,c,FPGA_APB_IER_RX_DONE_IE) &&
        start_tx(0xa7) && wait_stat(FPGA_APB_STAT_TX_DONE,0,NULL) &&
        peer_send(0x96,false) &&
        wait_stat(FPGA_APB_STAT_RX_DONE,FPGA_APB_STAT_RX_DONE,NULL) && irq(true) &&
        wr(FPGA_APB_REG_CTRL,FPGA_APB_CTRL_SOFT_RST|FPGA_APB_CTRL_START_TX) &&
        wait_stat(IDLE_MASK,FPGA_APB_STAT_TX_DONE,NULL) && reset_values() &&
        ok("release after reset",fpga_handshake_set_ready(true)) && peer_empty(40);
}
static bool bidirectional_test(void)
{
    /* Long frame at 2400 increases overlap margin. Data exchange is checked;
       actual overlap must be measured in Task13, not inferred from this code. */
    fpga_uart_config_t c=fmt(2400,8,FPGA_UART_PARITY_NONE,1);
    return prepare(c,c,0) && ok("allow TX",fpga_handshake_set_ready(true)) &&
        start_tx(0xa7) && peer_send(0x96,false) &&
        peer_receive(0xa7) && consume_rx(0x96,0) &&
        wait_stat(IDLE_MASK,FPGA_APB_STAT_TX_DONE,NULL);
}
static bool irq_or_test(void)
{
    fpga_uart_config_t c=fmt(9600,8,FPGA_UART_PARITY_NONE,1);
    return prepare(c,c,FPGA_APB_IER_TX_DONE_IE|FPGA_APB_IER_RX_DONE_IE) &&
        irq(true) && peer_send(0x55,false) &&
        wait_stat(FPGA_APB_STAT_RX_DONE,FPGA_APB_STAT_RX_DONE,NULL) &&
        consume_rx(0x55,0) && irq(true) &&
        wr(FPGA_APB_REG_IER,0) && irq(false);
}
static bool matrix_case(fpga_uart_config_t c)
{
    if(!prepare(c,c,0)||!ok("allow CTS",fpga_handshake_set_ready(true)))return false;
    const uint8_t txs[]={0xa7,0x5a},rxs[]={0x96,0x3c};
    for(size_t i=0;i<NITEMS(txs);++i){
        const uint8_t tx=mask_byte(c.data_bits,txs[i]),rx=mask_byte(c.data_bits,rxs[i]);
        if(!start_tx(tx)||!peer_receive(tx)||!wait_stat(IDLE_MASK,FPGA_APB_STAT_TX_DONE,NULL)||
           !peer_send(rx,false)||!consume_rx(rx,0)||!irq(false))return false;
    }
    return true;
}

#if !TASK12_IS_MOCK
static esp_err_t hold_uart_tx_idle(void)
{
    const gpio_num_t tx_pin = (gpio_num_t)BOARD_FPGA_UART_TX_GPIO;
    // Giữ pull-up nội và nạp latch HIGH trước khi bật output.
    esp_err_t err = gpio_reset_pin(tx_pin);
    if (err != ESP_OK) {
        return err;
    }
    err = gpio_set_level(tx_pin, 1);
    if (err != ESP_OK) {
        return err;
    }
    return gpio_set_direction(tx_pin, GPIO_MODE_OUTPUT);
}

static void wait_for_key0(void)
{
    puts("[TASK12 FPGA] UART1 ready (115200 5N1, TX idle HIGH). Press and release FPGA KEY0 now.");
    puts("[TASK12 FPGA] Confirm PLL lock (LEDG4) before the reset signature check.");
    for (unsigned seconds = 10; seconds > 0; --seconds) {
        printf("[TASK12 FPGA] Checking reset signature in %u s\n", seconds);
        delay_ms(1000);
    }
}
#endif

void app_main(void)
{
    bool tx_idle = true;
#if !TASK12_IS_MOCK
    tx_idle = ok("UART TX idle GPIO setup", hold_uart_tx_idle());
#endif
    printf("[TASK12] mode=%s; FPGA clock reference=%" PRIu32 " Hz; SPI=%d Hz\n",
        TASK12_IS_MOCK?"MOCK (no hardware I/O)":"FPGA (real bench)",(uint32_t)PCLK_HZ,FPGA_SPI_CLOCK_HZ);
    puts(TASK12_IS_MOCK ?
        "[TASK12] Behavioral fixtures test application orchestration only." :
        "[TASK12] Remove ALL loopback jumpers. Reset FPGA when prompted. Test writes/reset are destructive.");
    bool gpio=tx_idle&&ok("handshake init",fpga_handshake_init_manual());
    bool irq_open=gpio&&ok("IRQ init",fpga_irq_init());
    bool spi=irq_open&&ok("SPI init",fpga_spi_init());
    bool guarded=false;
    if(spi&&reopen(fmt(115200,5,FPGA_UART_PARITY_NONE,1))){
#if !TASK12_IS_MOCK
        wait_for_key0();
#endif
        guarded=reset_values();
        check("reset register signature (nonzero BAUD/STAT)",guarded);
    }
    if(!guarded){
        puts("[TASK12] ABORT: reset signature/init failed. Do not continue with writes.");
        goto cleanup;
    }
    check("raw invalid register index",raw_error(0x0f,FPGA_APB_WIRE_PSLVERR));
    check("raw reserved command bits",raw_error(0x12,FPGA_APB_WIRE_CMD_ERR));
    check("raw write RXDATA read-only",raw_error(0x81,FPGA_APB_WIRE_PSLVERR));
    check("raw write STAT read-only",raw_error(0x84,FPGA_APB_WIRE_PSLVERR));
    check("register masks, invalid BAUD, soft reset",register_test());
    check("CTS block, busy rejects, TX IRQ",cts_irq_test());
    check("RX IRQ, RTS, STAT nonclear, RXDATA clear",rx_irq_test());
    check("parity error, retained data, IRQ clear",error_test(false));
    check("framing error, retained data, IRQ clear",error_test(true));
    check("overrun keeps first byte, error IRQ",overrun_test());
    check("TX/RX disable and re-enable",disable_test());
    check("soft reset wins over START; pending TX/RX clear",reset_pending_test());
    check("bidirectional exchange (overlap to be measured)",bidirectional_test());
    check("IRQ OR sources: RX clear does not clear TX source",irq_or_test());

    /* Full matrix of nominal FPGA PCLK=25 MHz, stated baud table and formats. */
    for(size_t b=0;b<NITEMS(rates);++b){
        for(unsigned bits=8;bits>=5;--bits){
            for(unsigned p=0;p<3;++p){
                for(unsigned stop=1;stop<=2;++stop){
                    fpga_uart_config_t c=fmt(rates[b],bits,(fpga_uart_parity_t)p,stop);
                    char name[64];
                    snprintf(name,sizeof(name),"matrix baud=%" PRIu32 " %u%c%u TX/RX (2+2)",rates[b],bits,"NEO"[p],stop);
                    check(name,baud_word(rates[b])==div_words[b] && matrix_case(c));
                }
            }
        }
    }
cleanup:
    /* Best effort safe end state; never reset an unverified peer. */
    bool cleanup_ok=true;
    if(gpio)cleanup_ok=ok("final block CTS",fpga_handshake_set_ready(false))&&cleanup_ok;
    if(guarded)cleanup_ok=soft_reset()&&cleanup_ok;
    if(uart_open)cleanup_ok=ok("UART deinit",fpga_uart_deinit())&&cleanup_ok;
    if(spi)cleanup_ok=ok("SPI deinit",fpga_spi_deinit())&&cleanup_ok;
    if(irq_open)cleanup_ok=ok("IRQ deinit",fpga_irq_deinit())&&cleanup_ok;
    printf("[TASK12 %s] Summary: %u/%u PASS, %u FAIL, planned=%u\n",TASK12_IS_MOCK?"MOCK":"FPGA",passed,total,total-passed,CASE_COUNT);
    printf("[TASK12 %s] %s\n",TASK12_IS_MOCK?"MOCK":"FPGA",
        cleanup_ok&&total==CASE_COUNT&&passed==total?"PASS":"FAIL / INCOMPLETE");
    if(TASK12_IS_MOCK)puts("[TASK12] No FPGA, GPIO, SPI or UART physical link was tested by this mode.");
}
