module uart_rx (
    input  wire       pclk,
    input  wire       presetn,
    input  wire       soft_rst,
    input  wire       tick,
    input  wire       rx,
    input  wire [6:0] cfg,

    output wire [7:0] rx_data,
    output wire       rx_valid,
    output wire       rx_parity_err,
    output wire       rx_frame_err,
    output wire       rx_busy
);

    // Control from controller
    wire clear_ticks;
    wire clear_frame;
    wire sample_data;
    wire sample_parity;
    wire sample_stop;

    // Status from datapath
    wire start_edge;
    wire start_sample;
    wire bit_sample;
    wire rx_low;
    wire last_data;
    wire last_stop;

    wire frame_busy;

    // Giữ busy đến cạnh pclk mà APB chốt RXDATA từ rx_valid.
    assign rx_busy = frame_busy || rx_valid;

    wire unused_tx_disable = cfg[5];

    rx_controller u_controller (
        .pclk          (pclk),
        .presetn       (presetn),
        .soft_rst      (soft_rst),
        .rx_disable    (cfg[6]),
        .parity_enable (cfg[3]),
        .start_edge    (start_edge),
        .start_sample  (start_sample),
        .bit_sample    (bit_sample),
        .rx_low        (rx_low),
        .last_data     (last_data),
        .last_stop     (last_stop),
        .clear_ticks   (clear_ticks),
        .clear_frame   (clear_frame),
        .sample_data   (sample_data),
        .sample_parity (sample_parity),
        .sample_stop   (sample_stop),
        .rx_busy       (frame_busy)
    );

    rx_datapath u_datapath (
        .pclk          (pclk),
        .presetn       (presetn),
        .soft_rst      (soft_rst),
        .tick          (tick),
        .rx            (rx),
        .data_width    (cfg[1:0]),
        .two_stop_bits (cfg[2]),
        .even_parity   (cfg[4]),
        .clear_ticks   (clear_ticks),
        .clear_frame   (clear_frame),
        .sample_data   (sample_data),
        .sample_parity (sample_parity),
        .sample_stop   (sample_stop),
        .start_edge    (start_edge),
        .start_sample  (start_sample),
        .bit_sample    (bit_sample),
        .rx_low        (rx_low),
        .last_data     (last_data),
        .last_stop     (last_stop),
        .rx_data       (rx_data),
        .rx_valid      (rx_valid),
        .rx_parity_err (rx_parity_err),
        .rx_frame_err  (rx_frame_err)
    );

endmodule
