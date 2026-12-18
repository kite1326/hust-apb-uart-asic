// D4.03 — mục 6.2, 6.4.
// Bật CFG.rx_dis khi RX vừa thấy cạnh xuống của bit start, trước mốc kiểm giữa bit start (trạng thái START_CHECK).
// Đạt khi RX bỏ khung đang tới (không rx_done, không cờ lỗi), rts_n = 1 khi tắt RX và nhận lại đúng sau khi bật RX.
// Phủ nhánh START_CHECK → IDLE do rx_disable trong rx_controller, nhánh duy nhất bộ P và D cũ chưa chạy tới.
task automatic t_d4_03();
  frame_cfg_t c = mk_cfg(8);
  real b = bit_ns(BAUD_RATE[BAUD_I115200]);
  logic [31:0] s;
  set_watchdog(2_000_000.0);
  tb_start();
  uart_setup(c, BAUD_I115200);
  fork
    utx.send(8'hA5, c, b);
    begin
      #(0.25 * b);
      rd_stat(s);
      check(s[ST_RX_BUSY] === 1'b0 && s[ST_RX_DONE] === 1'b0, "D4.03 đang kiểm bit start, chưa rx_busy");
      wr(ADDR_CFG, cfg_word(c) | 32'h40);
    end
  join
  #(2.0 * b);
  rd_chk(ADDR_STAT, STAT_RESET | (32'h1 << ST_RX_DIS), "D4.03 khung bị bỏ khi tắt RX giữa bit start");
  check(vuart.rts_n === 1'b1, "D4.03 rts_n = 1 khi tắt RX");
  wr(ADDR_CFG, cfg_word(c));
  rx_and_check(8'h3C, c, b, "D4.03 nhận lại sau khi bật RX");
endtask
