// D1.01 — mục 4.5, 5.1.
// Ghi bit dự phòng và thử riêng từng byte lane trên các thanh ghi RW.
// Đạt khi đọc về đúng mặt nạ và chỉ byte đã chọn đổi giá trị.
task automatic t_d1_01();
  set_watchdog(100_000.0);
  tb_start();
  wr(ADDR_TXDATA, 32'hFFFF_FFA6);
  wr(ADDR_CFG, 32'hFFFF_FF80);
  wr(ADDR_IER, 32'hFFFF_FFF8);
  wr(ADDR_BAUD, 32'hFFFF_1234);
  wr(ADDR_TXDATA, 32'hFF01_005B, 4'b1110);
  wr(ADDR_CFG, 32'h0000_007F, 4'b0010);
  wr(ADDR_IER, 32'h0000_0007, 4'b1000);
  wr(ADDR_BAUD, 32'hFFFF_AA00, 4'b1110);
  wr(ADDR_BAUD, 32'hFFFF_FF56, 4'b0001);
  rd_chk(ADDR_TXDATA, 32'hA6, "D1.01 TXDATA giữ byte thấp");
  rd_chk(ADDR_CFG, 32'h0, "D1.01 CFG và bit dự phòng");
  rd_chk(ADDR_IER, 32'h0, "D1.01 IER và bit dự phòng");
  rd_chk(ADDR_BAUD, 32'hAA56, "D1.01 BAUD ghép đúng byte và che nửa cao");
  rd_chk(ADDR_CTRL, 32'h0, "D1.01 CTRL đọc về 0");
endtask
