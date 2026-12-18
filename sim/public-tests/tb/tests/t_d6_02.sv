// D6.02 — mục 6.5.
// Ghi soft_rst khi khung đang chạy, 8E1/115200, dữ liệu 0x00 (parity chẵn = 0, nên phần khung còn lại không có cạnh xuống):
//   TX ở bit start (0,25 bit sau cạnh xuống của tx) và ở bit parity (9,5 bit);
//   RX ở bit dữ liệu thứ 4 (4 bit sau cạnh start) và ở bit parity (9 bit).
// Đạt khi sau mỗi lần reset: tx = 1, STAT và thanh ghi về mặc định, khung cũ không phát tiếp và không gây rx_done hay cờ lỗi;
// cấu hình lại thì phát và nhận đúng.
// Phủ 4 chuyển trạng thái FSM về IDLE do soft_rst (TX START, TX PARITY, RX DATA, RX PARITY) mà bộ P và D cũ chưa chạy tới.
task automatic t_d6_02();
  frame_cfg_t c = mk_cfg(8, 1'b0, 1'b1, 1'b1);
  real b = bit_ns(BAUD_RATE[BAUD_I115200]);
  real tx_at [2] = '{0.25, 9.5};
  real rx_at [2] = '{4.0, 9.0};
  logic [31:0] s;
  set_watchdog(3_000_000.0);
  tb_start();
  foreach (tx_at[i]) begin
    uart_setup(c, BAUD_I115200);
    tx_char(8'h00);
    @(negedge vuart.tx);
    #(tx_at[i] * b);
    rd_stat(s);
    check(s[ST_TX_DONE] === 1'b0, $sformatf("D6.02 TX đang phát ở %.2f bit", tx_at[i]));
    soft_reset();
    check(vuart.tx === 1'b1, $sformatf("D6.02 tx = 1 sau soft_rst ở %.2f bit", tx_at[i]));
    rd_chk(ADDR_STAT, STAT_RESET, $sformatf("D6.02 STAT sau soft_rst TX ở %.2f bit", tx_at[i]));
    check_model_regs($sformatf("D6.02 thanh ghi sau soft_rst TX ở %.2f bit", tx_at[i]));
    #(12.0 * b);
    check(vuart.tx === 1'b1, $sformatf("D6.02 không phát tiếp khung cũ (%.2f bit)", tx_at[i]));
    urx.flush();
  end
  foreach (rx_at[i]) begin
    uart_setup(c, BAUD_I115200);
    fork
      utx.send(8'h00, c, b);
      begin
        #(rx_at[i] * b);
        rd_stat(s);
        check(s[ST_RX_BUSY] === 1'b1, $sformatf("D6.02 RX đang thu ở %.1f bit", rx_at[i]));
        soft_reset();
      end
    join
    #(2.0 * b);
    rd_chk(ADDR_STAT, STAT_RESET, $sformatf("D6.02 khung bị bỏ sau soft_rst RX ở %.1f bit", rx_at[i]));
    check(vuart.rts_n === 1'b0, $sformatf("D6.02 rts_n = 0 sau soft_rst RX ở %.1f bit", rx_at[i]));
  end
  uart_setup(c, BAUD_I115200);
  tx_and_check(8'hA5, c, b, "D6.02 phát lại sau reset");
  rx_and_check(8'h5A, c, b, "D6.02 nhận lại sau reset");
endtask
