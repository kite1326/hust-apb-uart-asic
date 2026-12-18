# Hardware validation only. Same sources and dependencies as TASK12_FPGA.
set(app_sources "fpga_apb.c" "task12_suite.c" "fpga_spi.c" "fpga_uart.c" "fpga_signals.c")
idf_component_register(SRCS ${app_sources}
                       INCLUDE_DIRS "."
                       PRIV_REQUIRES esp_driver_spi esp_driver_gpio esp_driver_uart esp_rom freertos)
