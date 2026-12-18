// D6.01 — mục 6.3, 6.5 và 7.
// Ghi soft_rst và start_tx cùng lúc khi TX đang đợi CTS, sau đó nhả CTS.
// Đạt khi reset ưu tiên, trở về mặc định và không phát khung cũ.
task automatic t_d6_01();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[BAUD_I115200]);
  logic [31:0] s;
  set_watchdog(1_000_000.0);
  tb_start();
  uart_setup(c, BAUD_I115200);
  utx.set_cts_n(1'b1);
  tx_char(8'h7E);
  rd_stat(s);
  check(s[ST_TX_DONE] === 1'b0, "D6.01 TX đang đợi CTS");
  wr(ADDR_IER, 32'h7);
  wr(ADDR_CTRL, CTRL_SOFT_RST | CTRL_START_TX, 4'b0011);
  apb.idle(2);
  rm.reset();
  utx.set_cts_n(1'b0);
  rd_chk(ADDR_STAT, STAT_RESET, "D6.01 soft_rst ưu tiên");
  check_model_regs("D6.01 sau reset");
  #(12.0 * b);
  check(vuart.tx === 1'b1 && urx.pending() == 0, "D6.01 không phát khung cũ");
  check(vuart.irq === 1'b0, "D6.01 reset xoá IER và ngắt");
  uart_setup(c, BAUD_I115200);
  tx_and_check(8'h5A, c, b, "D6.01 phát lại sau reset");
endtask
