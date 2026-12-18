#!/usr/bin/env bash
# run.sh - APB4-UART trên kit DE2-115.
#   bash fpga/de2_115/run.sh sim     mô phỏng cả top (PLL, phím, SPI, chip, PC qua UART) bằng Questa
#   bash fpga/de2_115/run.sh build   biên dịch Quartus -> output_files/de2_115.sof
#   bash fpga/de2_115/run.sh prog    nạp .sof vào FPGA qua USB-Blaster (mất khi tắt nguồn kit)
#   bash fpga/de2_115/run.sh flash   nạp .pof vào flash EPCS64 (SW19 = PROG khi nạp, xong về RUN rồi bật lại nguồn)
#   bash fpga/de2_115/run.sh         build rồi prog
# Đường dẫn Questa/Quartus lấy từ scripts/env.sh.
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$HERE/../../scripts/env.sh"
cd "$HERE"

sim() {
  local d=$HERE/sim_work
  local mf=$QUARTUS_BIN/../eda/sim_lib/altera_mf.v
  rm -rf "$d" && mkdir -p "$d" && cd "$d"
  vlib work >/dev/null
  vlog -quiet -sv -timescale 1ns/1ps "$mf" $RTL_ALL "$HERE"/rtl/*.v "$HERE"/tb/tb_de2_115_top.sv
  vsim -c -quiet work.tb_de2_115_top -l sim.log -do 'run -all; quit -f' >/dev/null
  grep -E "ok  :|FAIL|PASS|PC nhận" sim.log
  grep -q "^# PASS: tb_de2_115_top" sim.log
}

build() {
  quartus_sh --flow compile de2_115 > output_files.log 2>&1 || { tail -30 output_files.log; exit 1; }
  grep -E "Total logic elements|Total registers|Total PLLs" output_files/de2_115.fit.summary
  grep -A4 "Slow 1200mV 85C Model Setup Summary" output_files/de2_115.sta.rpt | tail -1
  echo "SOF: $HERE/output_files/de2_115.sof"
}

prog() {
  jtagconfig
  quartus_pgm -m jtag -o "p;output_files/de2_115.sof"
}

flash() {
  quartus_pgm -m as -o "pv;output_files/de2_115.pof"
}

case "${1:-all}" in
  sim)   sim ;;
  build) build ;;
  prog)  prog ;;
  flash) flash ;;
  all)   build && prog ;;
  *) echo "dùng: $0 [sim|build|prog|flash]"; exit 2 ;;
esac
