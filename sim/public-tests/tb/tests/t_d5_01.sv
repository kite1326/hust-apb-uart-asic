// D5.01 — mục 6.2, 6.4 và 7.
// Nhận một byte sai parity rồi gửi thêm byte đúng trong lúc RTS đang chặn.
// Đạt khi giữ byte/cờ cũ, báo overrun/IRQ và nhả RTS khi đọc RXDATA.
task automatic t_d5_01();
  frame_cfg_t c = mk_cfg(8, 0, 1, 1);
  real b = bit_ns(BAUD_RATE[BAUD_I115200]);
  logic [31:0] s;
  set_watchdog(1_000_000.0);
  tb_start();
  uart_setup(c, BAUD_I115200);
  utx.send(8'hC1, c, b, 1'b1);
  rd_stat(s);
  check(s[ST_RX_DONE] && s[ST_PARITY_ERR] && !s[ST_OVERRUN], "D5.01 cờ khung đầu");
  check(vuart.rts_n === 1'b1 && vuart.irq === 1'b0, "D5.01 RTS chặn, IER reset che IRQ");
  wr(ADDR_IER, 32'h4);
  apb.idle(2);
  check(vuart.irq === 1'b1, "D5.01 bật IRQ cho lỗi parity đang chờ");
  utx.send(8'hA7, c, b);
  rd_stat(s);
  check(s[ST_RX_DONE] && s[ST_PARITY_ERR] && s[ST_OVERRUN] && !s[ST_FRAME_ERR],
        "D5.01 giữ cờ parity cũ và thêm overrun");
  rd_chk(ADDR_RXDATA, 32'hC1, "D5.01 giữ byte đầu");
  rd_chk(ADDR_STAT, STAT_RESET, "D5.01 đọc RXDATA xoá cờ");
  check(vuart.rts_n === 1'b0 && vuart.irq === 1'b0, "D5.01 RTS/IRQ hạ sau khi đọc");
  rx_and_check(8'h29, c, b, "D5.01 nhận lại sau overrun");
endtask
