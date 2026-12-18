// D3.01 — mục 4.3, 6.1.
// Phát mẫu 0x55 qua 24 dạng khung tại mỗi tốc độ trong 7 baud bắt buộc.
// Đạt khi dữ liệu, parity, stop và độ rộng bit đều đúng dung sai.
task automatic t_d3_01();
  set_watchdog(500_000_000.0);
  tb_start();
  for (int bi = 0; bi < BAUD_MAND; bi++)
    tx_sweep(bi, 1, $sformatf("D3.01 baud %0d", BAUD_RATE[bi]));
endtask
