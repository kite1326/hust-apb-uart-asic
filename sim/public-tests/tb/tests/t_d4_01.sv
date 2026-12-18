// D4.01 — mục 6.2.
// Gửi lần lượt khung 8N1 ở 9600 và 8E2 ở 115200, đọc STAT liên tục.
// Đạt khi rx_done xuất hiện đúng cửa sổ, rx_busy hạ cùng lúc và RXDATA đúng.
task automatic t_d4_01();
  set_watchdog(5_000_000.0);
  tb_start();
  rx_done_timing(mk_cfg(8), BAUD_I9600, 8'h3C, "D4.01 9600 8N1");
  rx_done_timing(mk_cfg(8, 1, 1, 1), BAUD_I115200, 8'hA5, "D4.01 115200 8E2");
endtask
