module uart_tx (
    input  wire       pclk,
    input  wire       presetn,
    input  wire       soft_rst,
    input  wire       tick,
    input  wire       cts_n,
    input  wire       start_tx,
    input  wire [7:0] tx_data,
    input  wire [6:0] cfg,

    output wire       tx,
    output wire       tx_done
);

    // Control from controller
    wire load_data, clear_ticks, advance_data, mark_stop, next_tx;

    // Status and data from datapath
    wire bit_done, last_data, last_stop, first_data_bit, next_data_bit, parity_bit;

    wire unused_rx_disable = cfg[6];

    tx_controller u_controller (
        .pclk           (pclk),
        .presetn        (presetn),
        .soft_rst       (soft_rst),
        .tick           (tick),
        .cts_n          (cts_n),
        .start_tx       (start_tx),
        .tx_disable     (cfg[5]),
        .parity_enable  (cfg[3]),
        .bit_done        (bit_done),
        .last_data      (last_data),
        .last_stop      (last_stop),
        .first_data_bit (first_data_bit),
        .next_data_bit  (next_data_bit),
        .parity_bit     (parity_bit),
        .tx_current     (tx),
        .load_data      (load_data),
        .clear_ticks    (clear_ticks),
        .advance_data   (advance_data),
        .mark_stop      (mark_stop),
        .next_tx        (next_tx),
        .tx_done        (tx_done)
    );

    tx_datapath u_datapath (
        .pclk           (pclk),
        .presetn        (presetn),
        .soft_rst       (soft_rst),
        .tick           (tick),
        .tx_data        (tx_data),
        .data_width     (cfg[1:0]),
        .two_stop_bits  (cfg[2]),
        .even_parity    (cfg[4]),
        .load_data      (load_data),
        .clear_ticks    (clear_ticks),
        .advance_data   (advance_data),
        .mark_stop      (mark_stop),
        .next_tx        (next_tx),
        .bit_done        (bit_done),
        .last_data      (last_data),
        .last_stop      (last_stop),
        .first_data_bit (first_data_bit),
        .next_data_bit  (next_data_bit),
        .parity_bit     (parity_bit),
        .tx             (tx)
    );

endmodule
