## How it works

`tt_um_hust_apb_uart` contains two blocks clocked by `clk` (25 MHz, `pclk`) and reset by `rst_n` (`presetn`):

- `spi2apb`: SPI mode 0 slave. Every 56-bit frame (one `spi_cs_n` low period) becomes one APB access.
  Byte 0 is the command (`[7]` = 1 write, `[6:4]` = 000, `[3:0]` = register index = `paddr[5:2]`), byte 1 is a
  turnaround byte, bytes 2–5 carry `pwdata` (write) or `prdata` (read, on MISO), byte 6 returns
  `[1]` `cmd_err` and `[0]` `pslverr` on MISO. SCLK must be at most 2.5 MHz (`clk`/10).
- `apb_uart`: APB4 completer (`pready` = 1) with seven registers, a fractional baud divider (step 1/16,
  16 ticks per bit), a transmitter and a receiver with 2-flip-flop synchronizers on `rx` and `cts_n`,
  frames of 5–8 data bits, no/odd/even parity, 1 or 2 stop bits, RTS/CTS flow control and a level interrupt.

| Index | Address | Register | Access | Reset |
|---|---|---|---|---|
| 0 | 0x00 | TXDATA | RW | 0 |
| 1 | 0x04 | RXDATA | RO | 0 |
| 2 | 0x08 | CFG | RW | 0 |
| 3 | 0x0C | CTRL (start_tx, soft_rst) | RW | 0 |
| 4 | 0x10 | STAT | RO | 0x1 |
| 5 | 0x14 | BAUD (div_int[11:0], div_frac[15:12]) | RW | 0x900D (115 200 baud) |
| 6 | 0x18 | IER | RW | 0 |

## How to test

With the RP2040 as SPI master (mode 0, 2.5 MHz or slower):

1. Write CFG = 0x03 (8N1): MOSI `82 00 00 00 00 03 00`.
2. Keep BAUD at 0x900D (115 200 baud) or write another value from the BAUD table.
3. Write TXDATA = 0x41: MOSI `80 00 00 00 00 41 00`, then CTRL = 0x01: MOSI `83 00 00 00 00 01 00`.
4. Drive `cts_n` low: the character appears on `tx` (`uo_out[0]`) and `tx_done` (`uo_out[3]`) goes high at the end of the stop bit.
5. Send a character into `rx` (`ui_in[0]`): `rx_done` (`uo_out[4]`) goes high and `rts_n` goes high; read RXDATA with MOSI
   `01 00 00 00 00 00 00`, the byte comes back in MISO byte 5.

## External hardware

A USB-UART adapter or a second UART on `tx`/`rx`, with `cts_n` tied low if flow control is not used.
