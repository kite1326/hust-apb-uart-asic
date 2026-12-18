// D4.02 — mục 6.2.
// Quét 24 dạng khung ở 7 baud bắt buộc, với độ lệch bên phát -2%, 0%, +2%.
// Đạt khi RXDATA khớp byte đã phát theo data_bits và không có cờ lỗi.
task automatic t_d4_02();
  // Quét đủ 504 khung, phần lớn thời gian mô phỏng nằm ở các baud thấp.
  set_watchdog(1_200_000_000.0);
  tb_start();
  for (int bi = 0; bi < BAUD_MAND; bi++) begin
    for (int delta_pct = -2; delta_pct <= 2; delta_pct += 2) begin
      real delta = real'(delta_pct) / 100.0;
      real b = bit_ns(BAUD_RATE[bi], delta);
      for (int ci = 0; ci < 24; ci++) begin
        frame_cfg_t c = cfg_of_index(ci);
        uart_setup(c, bi);
        rx_and_check(8'($urandom), c, b,
                     $sformatf("D4.02 %s baud %0d delta %0d%%", cfg_str(c), BAUD_RATE[bi], delta_pct));
        cov.sample_frame(c, bi, delta);
      end
    end
  end
endtask
