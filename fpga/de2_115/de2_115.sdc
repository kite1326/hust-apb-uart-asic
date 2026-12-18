# de2_115.sdc - ràng buộc thời gian cho de2_115_top

# CLOCK_50: 50 MHz. PLL tạo clock 25 MHz cho chip (derive_pll_clocks).
create_clock -name CLOCK_50 -period 20.000 [get_ports {CLOCK_50}]
derive_pll_clocks
derive_clock_uncertainty

# Đầu vào bất đồng bộ: đều qua đồng bộ 2 FF (phím, công tắc trong demo_ctrl/top; rx, cts_n trong lõi UART)
set_false_path -from [get_ports {KEY[*] SW[*] UART_RXD GPIO_RXD GPIO_CTS_N EXT_SPI_CS_N EXT_SPI_SCLK EXT_SPI_MOSI}]

# Đầu ra tới người nhìn hoặc tới UART bên ngoài, không chung clock
set_false_path -to [get_ports {LEDR[*] LEDG[*] HEX0[*] HEX1[*] HEX2[*] HEX3[*] HEX4[*] HEX5[*] HEX6[*] HEX7[*]}]
set_false_path -to [get_ports {UART_TXD UART_CTS GPIO_TXD GPIO_RTS_N GPIO_PROBE[*] EXT_SPI_MISO}]
