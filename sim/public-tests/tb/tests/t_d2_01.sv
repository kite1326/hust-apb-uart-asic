// D2.01 — mục 5.2 E2, E3, E4.
// Ghi thanh ghi RO, thử byte strobe cao khi TX đợi CTS và thử ghi CFG/BAUD khi RX bận.
// Đạt khi pslverr đúng cho từng strobe và các thanh ghi giữ giá trị.
task automatic t_d2_01();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[BAUD_I115200]);
  logic [31:0] s;
  bit busy_seen;
  set_watchdog(500_000.0);
  tb_start();
  wr(ADDR_RXDATA, 32'hFF, 4'hF, 1'b1);
  wr(ADDR_STAT, 32'h00, 4'hF, 1'b1);
  rd_chk(ADDR_RXDATA, 32'h0, "D2.01 ghi RXDATA bị từ chối");
  rd_chk(ADDR_STAT, STAT_RESET, "D2.01 ghi STAT bị từ chối");

  utx.set_cts_n(1'b1);
  uart_setup(c, BAUD_I115200);
  tx_char(8'h69);
  rd_stat(s);
  check(s[ST_TX_DONE] === 1'b0, "D2.01 TX bận khi đợi CTS");
  wr(ADDR_TXDATA, 32'h27, 4'b1110);
  wr(ADDR_TXDATA, 32'h27, 4'b0000);
  wr(ADDR_TXDATA, 32'h27, 4'b0001, 1'b1);
  rd_chk(ADDR_TXDATA, 32'h69, "D2.01 E3 giữ TXDATA");
  wr(ADDR_CFG, 32'h1B, 4'b0001, 1'b1);
  wr(ADDR_BAUD, 32'h0501, 4'b0010, 1'b1);
  soft_reset();
  utx.set_cts_n(1'b0);
  uart_setup(c, BAUD_I115200);
  // Giữ RX ở mức nghỉ trước khi bắt đầu khung sau reset mềm và nạp lại BAUD.
  #(b);

  fork
    utx.send(8'hC7, c, b);
    begin
      wait_stat(ST_RX_BUSY, 1'b1, 2.0 * b, busy_seen, s);
      check(busy_seen, "D2.01 RX báo bận sau start");
      wr(ADDR_CFG, 32'h1B, 4'b0001, 1'b1);
      wr(ADDR_BAUD, 32'h0501, 4'b0001, 1'b1);
      wr(ADDR_CFG, 32'h1B, 4'b1110);
      wr(ADDR_BAUD, 32'h0501, 4'b1100);
      rd_chk(ADDR_CFG, cfg_word(c), "D2.01 E4 giữ CFG");
      rd_chk(ADDR_BAUD, BAUD_RESET, "D2.01 E4 giữ BAUD");
    end
  join
  rd_chk(ADDR_RXDATA, 32'hC7, "D2.01 khung nhận giữ cấu hình cũ");
endtask
