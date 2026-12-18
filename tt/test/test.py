
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, Timer


@cocotb.test()
async def reset_idle(dut):

    # Bat thiet ke
    dut.ena.value = 1

    # ui_in mapping:
    # bit 0: UART RX = 1 (idle)
    # bit 1: CTS_n = 1
    # bit 2: SPI CS_n = 1 (inactive)
    # bit 3: SPI SCLK = 0
    # bit 4: SPI MOSI = 0
    dut.ui_in.value = 0x07

    dut.uio_in.value = 0

    # Reset active low
    dut.rst_n.value = 0

    # Clock 25 MHz = 40 ns
    cocotb.start_soon(
        Clock(dut.clk, 40, unit="ns").start()
    )

    # Giu reset 10 chu ky
    await ClockCycles(dut.clk, 10)

    # Nha reset
    dut.rst_n.value = 1

    # Cho mach on dinh
    await ClockCycles(dut.clk, 10)
    await Timer(1, unit="ns")

    outputs = int(dut.uo_out.value)
    uio_oe = int(dut.uio_oe.value)

    # UART TX o muc cao khi idle
    assert (outputs & 0x01) != 0, \
        "UART TX khong o muc idle"

    # RX_DONE = 0 sau reset
    assert (outputs & 0x10) == 0, \
        "RX_DONE khong bang 0"

    # Khong su dung bidirectional outputs
    assert uio_oe == 0, \
        "UIO_OE phai bang 0"

    dut._log.info("APB-UART reset/idle test PASS")


# ---------------------------------------------------------------------------
# Test chuc nang qua chan Tiny Tapeout: SPI -> APB -> UART TX/RX.
# Chuyen tu sim/tb/tb_tt_um_hust_apb_uart.v cua nhom sang cocotb, chay duoc ca RTL
# lan gate-level (make GATES=yes).
# ---------------------------------------------------------------------------
from cocotb.triggers import FallingEdge

HALF_SCLK_NS = 200          # SCLK 2,5 MHz
UART_BIT_NS = 17360         # BAUD 0x201B: 16 * (27 + 2/16) chu ky 40 ns ~ 57600 baud
CFG_8E1 = 0x1B
BAUD_57600 = 0x201B
REG_TXDATA, REG_RXDATA, REG_CFG, REG_CTRL, REG_STAT, REG_BAUD, REG_IER = range(7)
UI_RX, UI_CTS_N, UI_CS_N, UI_SCLK, UI_MOSI = range(5)
UO_TX, UO_RTS_N, UO_MISO, UO_TX_DONE, UO_RX_DONE, UO_PAR_ERR, UO_IRQ = range(7)


class Pins:
    """Giu gia tri ui_in de dat tung bit."""

    def __init__(self, dut, value):
        self.dut = dut
        self.value = value
        dut.ui_in.value = value

    def set(self, bit, level):
        self.value = (self.value & ~(1 << bit)) | (int(level) << bit)
        self.dut.ui_in.value = self.value


def uo(dut, bit):
    return (int(dut.uo_out.value) >> bit) & 1


async def spi_xfer(dut, pins, cmd, payload=0):
    """Khung SPI mode 0, 56 bit MSB truoc: {cmd, 0x00, payload[31:0], 0x00}.
    Tra ve (du lieu doc 32 bit, byte trang thai)."""
    request = (cmd << 48) | (payload << 8)
    response = 0
    await FallingEdge(dut.clk)
    await Timer(7, unit="ns")           # lech pha SCLK so voi canh clk
    pins.set(UI_CS_N, 0)
    for i in range(55, -1, -1):
        pins.set(UI_MOSI, (request >> i) & 1)
        await Timer(HALF_SCLK_NS, unit="ns")
        response |= uo(dut, UO_MISO) << i
        pins.set(UI_SCLK, 1)
        await Timer(HALF_SCLK_NS, unit="ns")
        pins.set(UI_SCLK, 0)
    await Timer(HALF_SCLK_NS, unit="ns")
    pins.set(UI_CS_N, 1)
    await Timer(HALF_SCLK_NS, unit="ns")
    assert response >> 40 == 0, f"CMD={cmd:02x}: 16 bit dau cua MISO phai bang 0"
    assert uo(dut, UO_MISO) == 0, "MISO phai thap khi CS_n = 1"
    return (response >> 8) & 0xFFFFFFFF, response & 0xFF


async def spi_check(dut, pins, cmd, payload, exp_data, exp_status):
    data, status = await spi_xfer(dut, pins, cmd, payload)
    assert (data, status) == (exp_data, exp_status), \
        f"CMD={cmd:02x}: doc {data:08x}/{status:02x}, mong doi {exp_data:08x}/{exp_status:02x}"


async def check_tx_frame(dut, byte):
    for _ in range(4 * UART_BIT_NS // 40):
        if uo(dut, UO_TX) == 0:
            break
        await FallingEdge(dut.clk)
    else:
        assert False, "TX khong phat start bit"
    await Timer(UART_BIT_NS // 2, unit="ns")
    assert uo(dut, UO_TX) == 0, "TX start bit"
    for i in range(8):
        await Timer(UART_BIT_NS, unit="ns")
        assert uo(dut, UO_TX) == (byte >> i) & 1, f"TX bit du lieu {i}"
    await Timer(UART_BIT_NS, unit="ns")
    assert uo(dut, UO_TX) == bin(byte).count("1") % 2, "TX bit parity chan"
    await Timer(UART_BIT_NS, unit="ns")
    assert uo(dut, UO_TX) == 1, "TX stop bit"
    await Timer(UART_BIT_NS, unit="ns")
    assert uo(dut, UO_TX_DONE) == 1 and uo(dut, UO_TX) == 1, "TX ve trang thai nghi"


async def send_rx_frame(dut, pins, byte, bad_parity=False):
    await FallingEdge(dut.clk)
    await Timer(7, unit="ns")
    bits = [0] + [(byte >> i) & 1 for i in range(8)]
    bits += [(bin(byte).count("1") % 2) ^ int(bad_parity), 1]
    for b in bits:
        pins.set(UI_RX, b)
        await Timer(UART_BIT_NS, unit="ns")


def flags(dut):
    """{rts_n, rx_done, parity_err, irq} tren chan uo_out."""
    return (uo(dut, UO_RTS_N) << 3) | (uo(dut, UO_RX_DONE) << 2) | \
           (uo(dut, UO_PAR_ERR) << 1) | uo(dut, UO_IRQ)


@cocotb.test()
async def spi_apb_uart_flow(dut):
    dut.ena.value = 1
    dut.uio_in.value = 0
    pins = Pins(dut, (1 << UI_RX) | (1 << UI_CTS_N) | (1 << UI_CS_N))   # CTS_n = 1: chua cho phat
    dut.rst_n.value = 0
    cocotb.start_soon(Clock(dut.clk, 40, unit="ns").start())
    await ClockCycles(dut.clk, 4)
    await FallingEdge(dut.clk)
    assert int(dut.uo_out.value) == 0x0B, "chan ra trong reset: tx = rts_n = tx_done = 1"
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 4)
    await FallingEdge(dut.clk)
    assert uo(dut, UO_RTS_N) == 0, "RX san sang sau reset"

    # Ghi cau hinh qua SPI va doc lai qua MISO
    await spi_check(dut, pins, REG_STAT, 0, 0x1, 0x00)
    await spi_check(dut, pins, 0x80 | REG_CFG, CFG_8E1, 0, 0x00)
    await spi_check(dut, pins, 0x80 | REG_BAUD, BAUD_57600, 0, 0x00)
    await spi_check(dut, pins, 0x80 | REG_IER, 0x6, 0, 0x00)
    await spi_check(dut, pins, REG_CFG, 0, CFG_8E1, 0x00)
    await spi_check(dut, pins, REG_BAUD, 0, BAUD_57600, 0x00)
    await spi_check(dut, pins, REG_IER, 0, 0x6, 0x00)
    await spi_check(dut, pins, 0x0F, 0, 0, 0x01)        # dia chi APB sai -> pslverr
    await spi_check(dut, pins, 0x12, 0, 0, 0x02)        # bit du phong trong CMD khac 0 -> cmd_err

    # Phat 0xA7: TX doi CTS, nha CTS thi phat dung khung 8E1
    await spi_check(dut, pins, 0x80 | REG_TXDATA, 0xA7, 0, 0x00)
    await spi_check(dut, pins, 0x80 | REG_CTRL, 0x1, 0, 0x00)
    assert uo(dut, UO_TX_DONE) == 0 and uo(dut, UO_TX) == 1, "TX doi CTS sau lenh start qua SPI"
    await spi_check(dut, pins, REG_STAT, 0, 0x0, 0x00)
    pins.set(UI_CTS_N, 0)
    await check_tx_frame(dut, 0xA7)
    await spi_check(dut, pins, REG_STAT, 0, 0x1, 0x00)

    # Nhan 0x96 dung parity, roi 0xA3 sai parity, doc ket qua qua SPI
    await send_rx_frame(dut, pins, 0x96)
    assert flags(dut) == 0b1101, "co RX tren chan: rts_n, rx_done, irq"
    await spi_check(dut, pins, REG_STAT, 0, 0x3, 0x00)
    await spi_check(dut, pins, REG_RXDATA, 0, 0x96, 0x00)
    assert flags(dut) == 0, "doc RXDATA xoa co"
    await send_rx_frame(dut, pins, 0xA3, bad_parity=True)
    assert flags(dut) == 0b1111, "loi parity va IRQ tren chan"
    await spi_check(dut, pins, REG_STAT, 0, 0x7, 0x00)
    await spi_check(dut, pins, REG_RXDATA, 0, 0xA3, 0x00)
    assert flags(dut) == 0, "doc RXDATA xoa loi parity"
    await spi_check(dut, pins, REG_STAT, 0, 0x1, 0x00)
    dut._log.info("SPI -> APB -> UART flow test PASS")
