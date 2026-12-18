// D7.01 — mục 1, 6.1–6.4.
// Song công 1000 byte mỗi chiều, 8O2 ở 115200, thay đổi CTS và tuân RTS.
// Đạt khi dữ liệu, parity, stop, thời gian bit và cờ của từng khung đúng.
task automatic t_d7_01();
  frame_cfg_t c = mk_cfg(8, 1, 1, 0);
  real b = bit_ns(BAUD_RATE[BAUD_I115200]);
  set_watchdog(500_000_000.0);
  tb_start();
  duplex_batch(c, BAUD_I115200, 1000, 0, "D7.01");
  #(2.0 * frame_ns(c, b));
  check(urx.pending() == 0, "D7.01 không có khung TX thừa");
endtask
