#!/usr/bin/env bash
# run_all.sh - chạy lại mọi kiểm tra G2–G9 (và FPGA) của APB4-UART trên Linux, ghi build/run_all/SUMMARY.md.
#
#   bash scripts/run_all.sh                 # mọi bước: g2 g3 g4 g6 g7 g8 g9 tt fpga
#   bash scripts/run_all.sh g2 g3           # chỉ vài bước; SUMMARY.md vẫn gộp kết quả mới nhất của mọi bước
#   HIDDEN=0 bash scripts/run_all.sh g3     # bỏ 108 test H mã hoá
#   HIDDEN_SEEDS="1" bash scripts/run_all.sh g3   # test H chỉ seed 1 (mặc định dùng cùng SEEDS, mỗi seed khoảng 10 phút)
#   SEEDS="1" bash scripts/run_all.sh g3    # chỉ seed 1 cho bộ public và doi
#
# Các bước:
#   g2   lint Verilator -Wall (3 top), không latch (Yosys), Questa vlog -lint, quy tắc RTL tổng hợp được
#   g3   khung test của thầy trên RTL: 20 test P × seed, 30 test của bộ doi (20 P + 10 D của nhóm) có độ phủ,
#        108 test H × seed (ban chấm dùng seed riêng), tự kiểm khung bằng stub; 7 testbench riêng của nhóm (sim/tb)
#   g4   tổng hợp lõi apb_uart bằng synth.tcl của gói đề, 20 test P trên netlist (mô hình ô chức năng)
#   g6   tổng hợp wrapper, STA trước P&R ở tt/ss/ff với tt_wrapper.sdc, EQY RTL ≡ netlist wrapper
#   g7   EQY RTL hiện tại ≡ RTL đã ra GDS #3, đọc metrics sau route của GDS #3, chạy lại STA sau route 9 corner (OpenSTA)
#   g8   GLS có SDF sau route: lõi core_min0 (20 test P × 3 corner), wrapper GDS #3 (testbench SPI × 3 corner);
#        lượt nào có thông báo vi phạm timing check ($setup, $hold, ...) là FAIL dù testbench in PASS
#   g9   sign-off trên máy cho GDS #3: precheck Tiny Tapeout (Magic + KLayout DRC), tự kiểm DRC, LVS từ GDS, antenna
#        (công cụ: bash scripts/install_signoff_tools.sh)
#   tt   test cocotb của repo Tiny Tapeout (tt/test) bằng Icarus: trên RTL và trên netlist pnl của GDS #3
#   fpga Quartus Lite, Cyclone IV E: tài nguyên và Fmax của apb_uart
#
# Đường dẫn công cụ: scripts/env.sh. Mỗi bước chạy tiếp dù có kiểm tra FAIL; mã thoát khác 0 nếu có FAIL.
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/env.sh"
cd "$ROOT"
export LC_NUMERIC=C   # printf/awk dùng dấu chấm thập phân

OUT=$ROOT/build/run_all            # kết quả giữ lại (log, csv, báo cáo)
TMP=$OUT/tmp                       # thư viện Questa, netlist trung gian, thư mục EQY (không đưa lên git)
PT=$PUBLIC_TESTS
HIDDEN=${HIDDEN:-1}
HIDDEN_SEEDS=${HIDDEN_SEEDS:-$SEEDS}
# Giới hạn mỗi lần vsim ngoài Makefile của gói đề (netlist, GLS, testbench nhóm): Questa Starter có lúc treo khi thoát.
# Quá hạn thì lần đó FAIL thay vì chờ mãi. Khung test của thầy dùng SIM_TIMEOUT riêng trong sim/public-tests/Makefile.
VSIM_TIMEOUT=${VSIM_TIMEOUT:-1800}
ALL_STEPS="g2 g3 g4 g6 g7 g8 g9 tt fpga"
mkdir -p "$OUT" "$TMP"
NFAIL=0
STEP=

# ---------------------------------------------------------------- tiện ích
begin_step() {   # begin_step <bước> <tiêu đề>
  STEP=$1
  mkdir -p "$OUT/$STEP"
  : > "$OUT/$STEP/rows.md"
  date '+%Y-%m-%d %H:%M' > "$OUT/$STEP/date.txt"
  echo "== $1: $2"
}
record() {   # record <mốc> <kiểm tra> <PASS|FAIL|SKIP|INFO> <chi tiết>
  printf "| %s | %s | %s | %s |\n" "$1" "$2" "$3" "$4" >> "$OUT/$STEP/rows.md"
  printf "  %-4s %-52s %-4s %s\n" "$1" "$2" "$3" "$4"
  [ "$3" = FAIL ] && NFAIL=$((NFAIL + 1))
  return 0
}
need() { command -v "$1" >/dev/null 2>&1; }
rel() { echo "${1#$ROOT/}"; }

# Thông báo vi phạm timing check của mô hình ô Sky130 trong log Questa, ví dụ
#   # ** Error: $setup( negedge D &&& cond0:380471 ps, posedge CLK &&& cond0:380474 ps, 65 ps );
# G8 chạy với +no_notifier: khi vi phạm, Q không thành X nên testbench vẫn có thể in PASS. Thông báo này vẫn được in,
# nên phải đếm nó để không bỏ sót (ca P2.1 của lượt core cũ: có $setup nhưng PASS khi bật +no_notifier).
TIMING_VIOL_RE='\*\* (Error|Warning).*\$(setup|hold|setuphold|recovery|removal|recrem|width|period|skew|nochange)\('
count_timing_viol() {   # count_timing_viol <log>: số dòng vi phạm timing check, 0 nếu không có
  local n; n=$(grep -cE "$TIMING_VIOL_RE" "$1" 2>/dev/null); echo "${n:-0}"
}

# Questa Starter không có license svverification: thêm -nocvg cho khung test của thầy (xem sim/public-tests/Makefile).
nocvg_arg() {
  case "$NOCVG" in
    1) echo -nocvg ;;
    0) ;;
    *) vsim -version 2>/dev/null | grep -qi starter && echo -nocvg ;;
  esac
}

# pt_regress <suite> <seeds> <thư mục> [FILES_F] [COV]: make regress của gói đề, RTL lõi hiện tại
pt_regress() {
  local suite=$1 seeds=$2 dir=$3 ff=${4:-files.f} cov=${5:-}
  rm -rf "$dir"; mkdir -p "$dir"
  (cd "$PT" && make --no-print-directory regress SUITE="$suite" SEEDS="$seeds" FILES_F="$ff" RTL="$RTL_CORE" \
     REGRESS_DIR="$dir" ${cov:+COV=1}) > "$dir/regress.log" 2>&1
  REG_PASS=$(grep -c ',PASS,' "$dir/summary.csv" 2>/dev/null); REG_FAIL=$(grep -c ',FAIL,' "$dir/summary.csv" 2>/dev/null)
  REG_PASS=${REG_PASS:-0}; REG_FAIL=${REG_FAIL:-0}
  # Makefile chạy lại một lần test có vsim treo quá SIM_TIMEOUT (lỗi treo khi thoát của Questa), in dòng RETRY
  REG_RETRY=$(grep -c '^RETRY' "$dir/regress.log" 2>/dev/null); REG_RETRY=${REG_RETRY:-0}
  REG_NOTE=""; [ "$REG_RETRY" -gt 0 ] && REG_NOTE="; $REG_RETRY lần vsim treo sau \$finish phải chạy lại, xem regress.log"
  rm -f "$dir"/*.wlf   # dạng sóng chỉ cần khi gỡ lỗi: chạy lại một test bằng make sim
}

# cov_totals <cov_summary.txt> <out.csv>: cộng các design unit RTL (bỏ các package, interface của khung tb)
cov_totals() {
  python3 -I - "$1" "$2" <<'PY'
import sys, re
tb = set("tb_top tb_checker apb_if uart_if tb_pkg apb_master_pkg reg_model_pkg uart_ext_tx_pkg uart_ext_rx_pkg "
         "scoreboard_pkg coverage_pkg tests_pkg".split())
tot, cur = {}, None
for line in open(sys.argv[1]):
    m = re.match(r"^=== Design Unit: (\S+)", line)
    if m:
        cur = m.group(1).split(".")[-1]; continue
    m = re.match(r"^\s{4}(Statements|Branches|FSM States|FSM Transitions|Conditions|Expressions|Toggles)\s+(\d+)\s+(\d+)\s+(\d+)", line)
    if m and cur and cur not in tb:
        b = tot.setdefault(m.group(1), [0, 0]); b[0] += int(m.group(2)); b[1] += int(m.group(3))
with open(sys.argv[2], "w") as f:
    f.write("metric,bins,hits,misses,percent\n")
    for k in sorted(tot):
        b, h = tot[k]
        f.write(f"{k},{b},{h},{b-h},{100.0*h/b if b else 0:.2f}\n")
PY
}
cov_get() { awk -F, -v k="$2" '$1==k{printf "%s/%s = %s %%", $3, $2, $5}' "$1"; }
cov_pct() { awk -F, -v k="$2" '$1==k{print $5}' "$1"; }

make_dont_use() {   # danh sách ô không dùng giống LibreLane (no_synth.cells + drc_exclude.cells của PDK)
  DONT_USE=$TMP/dont_use.txt
  cat "$DONT_USE_DIR/no_synth.cells" "$DONT_USE_DIR/drc_exclude.cells" | sed -E 's/#.*//; s/[[:space:]]+//g' \
    | grep -v '^$' | LC_ALL=C sort -u > "$DONT_USE"
}
synth() {   # synth <top> <out.v> <log> <srcs...>: synth.tcl của gói đề (flatten, dfflibmap, abc, dont_use, hilomap)
  local top=$1 out=$2 log=$3; shift 3
  TOP=$top LIB=$LIB_tt DONT_USE=$DONT_USE OUT_V=$out SRCS="$*" "$YOSYS" -q -l "$log" -c "$PT/sta/synth.tcl"
}
stat_line() {   # stat_line <file .stat.txt của Yosys>: số ô, số flip-flop, diện tích
  awk '/[0-9]+ +[0-9.E+]+ +cells$/{c=$1} /sky130_fd_sc_hd__df/{f+=$1} /Chip area/{a=$NF}
       END{printf "%s ô, %d flip-flop, %.2f µm²", c, f, a}' "$1"
}

compile_cells() {   # compile_cells <work> functional|timing: mô hình ô sky130 của PDK
  if [ "$2" = functional ]; then
    vlog -quiet -suppress 2892,13522 -work "$1" -timescale 1ns/1ps +define+FUNCTIONAL +define+UNIT_DELAY=#1 "$CELL_PRIMS" "$CELL_MODELS"
  else
    vlog -quiet -suppress 2892,13522 -work "$1" -timescale 1ns/1ps +define+UNIT_DELAY= "$CELL_PRIMS" "$CELL_MODELS"
  fi
}

# gate_regress <thư mục> <netlist> <functional|timing> [tham số vsim thêm...]: 20 test P trên netlist của apb_uart
# Chế độ timing: test có thông báo vi phạm timing check là FAIL. GATE_VIOL = tổng số thông báo đó qua 20 test.
gate_regress() {
  local dir=$1 net=$2 mode=$3; shift 3
  local pass=0 fail=0 viol=0 nv t rc work=$TMP/work_$(basename "$dir")
  GATE_VIOL=0
  rm -rf "$dir" "$work"; mkdir -p "$dir"; vlib "$work" > /dev/null
  { compile_cells "$work" "$mode" && vlog -quiet -work "$work" -timescale 1ns/1ps "$net" \
    && (cd "$PT" && vlog -sv -mfcu -quiet -work "$work" -f files.f); } > "$dir/vlog.log" 2>&1 \
    || { GATE_PASS=0; GATE_FAIL=20; return 2; }
  echo "test,result,timing_violations" > "$dir/summary.csv"
  for t in $(grep -vE '^\s*(#|$)' "$PT/suites/public.txt" | awk '{print $1}'); do
    mkdir -p "$TMP/run_$$"; echo 2 > "$TMP/run_$$/sim.status"
    (cd "$TMP/run_$$" && LC_ALL=C timeout -k 10 "$VSIM_TIMEOUT" vsim -c -quiet -t 1ps -suppress 2685,2718 $NOCVG_ARG -lib "$work" "$@" tb_top \
       +TEST="$t" +SEED=1 -do "onfinish stop; run -all; quit -code [exec cat sim.status]" > "$dir/$t.log" 2>&1)
    rc=$?
    nv=0; [ "$mode" = timing ] && nv=$(count_timing_viol "$dir/$t.log")
    viol=$((viol + nv))
    if [ $rc -eq 0 ] && [ "$nv" -eq 0 ] && grep -qE "^# PASS $t( |$)" "$dir/$t.log"; then
      pass=$((pass + 1)); echo "$t,PASS,$nv" >> "$dir/summary.csv"
    else
      fail=$((fail + 1)); echo "$t,FAIL,$nv" >> "$dir/summary.csv"
      echo "    FAIL $t: $(rel "$dir/$t.log")$([ "$nv" -gt 0 ] && echo " ($nv thông báo vi phạm timing)")"
    fi
  done
  rm -rf "$TMP/run_$$"
  GATE_PASS=$pass; GATE_FAIL=$fail; GATE_VIOL=$viol
}

# ---------------------------------------------------------------- G2
g2() {
  begin_step g2 "lint, latch, quy tắc RTL"; local d=$OUT/g2
  if need "$VERILATOR"; then
    "$VERILATOR" --version > "$d/verilator_version.txt" 2>&1
    local top n
    for top in apb_uart spi2apb "$TT_TOP"; do
      "$VERILATOR" --lint-only -Wall --top-module "$top" $RTL_ALL > "$d/verilator_$top.log" 2>&1
      n=$(grep -cE '^%(Warning|Error)' "$d/verilator_$top.log")
      [ "$n" -eq 0 ] && record G2 "Verilator --lint-only -Wall ($top)" PASS "0 cảnh báo" \
                     || record G2 "Verilator --lint-only -Wall ($top)" FAIL "$n dòng, $(rel "$d/verilator_$top.log")"
    done
  else
    record G2 "Verilator" SKIP "không có verilator trong PATH"
  fi
  if need "$YOSYS"; then
    "$YOSYS" -l "$d/yosys_latch.log" -p "read_verilog $RTL_ALL; hierarchy -check -top $TT_TOP; proc; flatten; opt_clean; \
      select -assert-none t:\$dlatch t:\$adlatch t:\$dlatchsr t:\$sr; stat" > /dev/null 2>&1
    local rc=$? nl; nl=$(grep -c 'Latch inferred' "$d/yosys_latch.log")
    [ $rc -eq 0 ] && [ "$nl" -eq 0 ] && record G2 "Yosys proc: không có latch" PASS "0 latch, 0 ô \$dlatch/\$sr" \
                                     || record G2 "Yosys proc: không có latch" FAIL "$nl latch, $(rel "$d/yosys_latch.log")"
  fi
  if need vlog; then
    local w=$TMP/work_lint; rm -rf "$w"; vlib "$w" > /dev/null
    LC_ALL=C vlog -sv -lint -quiet -work "$w" $RTL_ALL > "$d/questa_vlog_lint.log" 2>&1
    local nq; nq=$(grep -cE '^\*\* (Warning|Error)' "$d/questa_vlog_lint.log")
    [ "$nq" -eq 0 ] && record G2 "Questa vlog -lint" PASS "0 Warning/Error" \
                    || record G2 "Questa vlog -lint" FAIL "$nq dòng, $(rel "$d/questa_vlog_lint.log")"
  fi
  grep -nE '^\s*initial\b|#[ ]*[0-9]|\$(display|finish|write|monitor)|sky130_' $RTL_ALL | grep -vE '^[^:]+:[0-9]+:\s*//' > "$d/rtl_rules.txt"
  [ ! -s "$d/rtl_rules.txt" ] && record G2 "Không initial, #delay, \$display, ô sky130_ trong rtl/" PASS "grep rỗng" \
                              || record G2 "Không initial, #delay, \$display, ô sky130_ trong rtl/" FAIL "$(rel "$d/rtl_rules.txt")"
  local extra; extra=$(ls "$ROOT/rtl" | grep -vE '\.v$' | tr '\n' ' ')
  [ -z "$extra" ] && record G2 "Thư mục rtl/ chỉ chứa .v" PASS "12 file" || record G2 "Thư mục rtl/ chỉ chứa .v" FAIL "$extra"
}

# ---------------------------------------------------------------- G3
g3() {
  begin_step g3 "kiểm chứng RTL bằng khung test của thầy và testbench của nhóm"; local d=$OUT/g3
  need vsim || { record G3 "Questa" SKIP "không có vsim trong PATH"; return; }
  [ -f "$PT/files.f" ] || { record G3 "Gói đề sim/public-tests" FAIL "thiếu $PT/files.f"; return; }
  vsim -version > "$d/questa_version.txt" 2>&1
  [ -n "$NOCVG_ARG" ] && record G3 "Bản Questa" INFO "$(head -1 "$d/questa_version.txt" | sed 's/^ *//') → chạy với -nocvg (không có covergroup)" \
               || record G3 "Bản Questa" INFO "$(head -1 "$d/questa_version.txt" | sed 's/^ *//') → có covergroup"

  pt_regress public "$SEEDS" "$d/public" files.f cov
  [ "$REG_FAIL" -eq 0 ] && [ "$REG_PASS" -gt 0 ] && record G3 "20 test P trên RTL, seed $SEEDS" PASS "$REG_PASS/$((REG_PASS + REG_FAIL)) lượt PASS$REG_NOTE" \
                        || record G3 "20 test P trên RTL, seed $SEEDS" FAIL "PASS $REG_PASS, FAIL $REG_FAIL; $(rel "$d/public/summary.csv")"
  (cd "$PT" && make --no-print-directory cov REGRESS_DIR="$d/public") > "$d/public/cov_table.txt" 2>&1
  [ -f "$d/public/cov_summary.txt" ] && cov_totals "$d/public/cov_summary.txt" "$d/public/coverage_rtl_totals.csv"

  pt_regress doi "$SEEDS" "$d/doi" files.f cov
  local nd; nd=$(grep -c '^D' "$d/doi/summary.csv" 2>/dev/null)
  [ "$REG_FAIL" -eq 0 ] && [ "$REG_PASS" -gt 0 ] && record G3 "Bộ doi: 20 P + 10 D của nhóm, seed $SEEDS" PASS "$REG_PASS/$((REG_PASS + REG_FAIL)) lượt PASS ($nd lượt D)$REG_NOTE" \
                        || record G3 "Bộ doi: 20 P + 10 D của nhóm, seed $SEEDS" FAIL "PASS $REG_PASS, FAIL $REG_FAIL; $(rel "$d/doi/summary.csv")"
  (cd "$PT" && make --no-print-directory cov REGRESS_DIR="$d/doi") > "$d/doi/cov_table.txt" 2>&1
  if [ -f "$d/doi/cov_summary.txt" ]; then
    local c=$d/doi/coverage_rtl_totals.csv; cov_totals "$d/doi/cov_summary.txt" "$c"
    if awk -v s="$(cov_pct "$c" Statements)" -v b="$(cov_pct "$c" Branches)" 'BEGIN{exit !(s>=90 && b>=90)}'; then
      record G3 "Độ phủ code của bộ doi ≥ 90 %" PASS "statement $(cov_get "$c" Statements), branch $(cov_get "$c" Branches), FSM state $(cov_get "$c" 'FSM States'), FSM transition $(cov_get "$c" 'FSM Transitions')"
    else
      record G3 "Độ phủ code của bộ doi ≥ 90 %" FAIL "statement $(cov_pct "$c" Statements) %, branch $(cov_pct "$c" Branches) %; $(rel "$d/doi/cov.txt")"
    fi
  else
    record G3 "Độ phủ code của bộ doi ≥ 90 %" FAIL "không có cov_summary.txt, $(rel "$d/doi/cov_table.txt")"
  fi

  if [ "$HIDDEN" = 1 ] && [ -f "$PT/files_hidden.f" ]; then
    pt_regress hidden "$HIDDEN_SEEDS" "$d/hidden" files_hidden.f
    [ "$REG_FAIL" -eq 0 ] && [ "$REG_PASS" -gt 0 ] && record G3 "108 test H mã hoá trên RTL cuối, seed $HIDDEN_SEEDS" PASS "$REG_PASS/$((REG_PASS + REG_FAIL)) lượt PASS$REG_NOTE" \
                          || record G3 "108 test H mã hoá trên RTL cuối, seed $HIDDEN_SEEDS" FAIL "PASS $REG_PASS, FAIL $REG_FAIL; $(rel "$d/hidden/summary.csv")"
  else
    record G3 "108 test H" SKIP "HIDDEN=0 hoặc thiếu files_hidden.f"
  fi

  # Tự kiểm khung: trên module rỗng tb/stub/apb_uart.v mọi test phải FAIL (khung không PASS "oan")
  rm -rf "$TMP/stub"
  if (cd "$PT" && make --no-print-directory sim TEST=P1.1 RTL=tb/stub/apb_uart.v REGRESS_DIR="$TMP/stub") > "$d/stub_P1.1.log" 2>&1; then
    record G3 "Tự kiểm khung: P1.1 trên stub rỗng phải FAIL" FAIL "stub lại PASS, $(rel "$d/stub_P1.1.log")"
  else
    record G3 "Tự kiểm khung: P1.1 trên stub rỗng phải FAIL" PASS "FAIL đúng như mong đợi"
  fi
  if grep -rqE '\bdut\.|tb_top\.dut' "$PT/tb"; then
    record G3 "Khung tb chỉ truy cập DUT qua cổng" FAIL "grep 'dut\.' trong sim/public-tests/tb"
  else
    record G3 "Khung tb chỉ truy cập DUT qua cổng" PASS "grep 'dut\.' rỗng trong sim/public-tests/tb (gồm test D)"
  fi

  # 7 testbench riêng của nhóm (sim/tb), tự kiểm bằng dòng "PASS: <tên tb>"
  local w=$TMP/work_unit tb top line; rm -rf "$w"; vlib "$w" > /dev/null
  if vlog -sv -quiet -work "$w" $RTL_ALL "$ROOT"/sim/tb/*.v > "$d/unit_vlog.log" 2>&1; then
    mkdir -p "$d/unit"
    for tb in "$ROOT"/sim/tb/*.v; do
      top=$(basename "$tb" .v)
      (cd "$TMP" && timeout -k 10 "$VSIM_TIMEOUT" vsim -c -quiet -lib "$w" "$top" -do "onfinish stop; run -all; quit -f" > "$d/unit/$top.log" 2>&1)
      line=$(grep -oE "PASS: $top.*" "$d/unit/$top.log" | head -1)
      [ -n "$line" ] && ! grep -q "FAIL" "$d/unit/$top.log" && record G3 "Testbench nhóm $top" PASS "$line" \
                     || record G3 "Testbench nhóm $top" FAIL "$(rel "$d/unit/$top.log")"
    done
  else
    record G3 "Biên dịch testbench nhóm (sim/tb)" FAIL "$(rel "$d/unit_vlog.log")"
  fi
}

# ---------------------------------------------------------------- G4
g4() {
  begin_step g4 "netlist Yosys của lõi apb_uart, 20 test P trên netlist"; local d=$OUT/g4
  need "$YOSYS" || { record G4 "Yosys" SKIP "không có yosys"; return; }
  make_dont_use
  if synth apb_uart "$d/apb_uart.v" "$d/synth_apb_uart.log" $RTL_CORE; then
    record G4 "Tổng hợp apb_uart (synth.tcl của gói đề, $(wc -l < "$DONT_USE") ô dont_use)" PASS \
      "$(stat_line "$d/apb_uart.stat.txt")"
  else
    record G4 "Tổng hợp apb_uart" FAIL "$(rel "$d/synth_apb_uart.log")"; return
  fi
  need vsim || { record G4 "Questa" SKIP "không có vsim"; return; }
  gate_regress "$d/gate" "$d/apb_uart.v" functional
  case $? in
    0) [ "$GATE_FAIL" -eq 0 ] && record G4 "20 test P trên netlist (ô FUNCTIONAL, UNIT_DELAY #1)" PASS "$GATE_PASS/20 PASS" \
                              || record G4 "20 test P trên netlist (ô FUNCTIONAL, UNIT_DELAY #1)" FAIL "PASS $GATE_PASS, FAIL $GATE_FAIL; $(rel "$d/gate/summary.csv")" ;;
    *) record G4 "20 test P trên netlist" FAIL "lỗi biên dịch, $(rel "$d/gate/vlog.log")" ;;
  esac
}

# ---------------------------------------------------------------- G6
g6() {
  begin_step g6 "STA trước P&R của wrapper ở 3 corner, EQY RTL ≡ netlist"; local d=$OUT/g6
  need "$YOSYS" || { record G6 "Yosys" SKIP "không có yosys"; return; }
  make_dont_use
  local net=$d/$TT_TOP.v
  if synth "$TT_TOP" "$net" "$d/synth_$TT_TOP.log" $RTL_ALL; then
    record G6 "Tổng hợp $TT_TOP" PASS "$(stat_line "$d/$TT_TOP.stat.txt")"
  else
    record G6 "Tổng hợp $TT_TOP" FAIL "$(rel "$d/synth_$TT_TOP.log")"; return
  fi
  local clks; clks=$(grep -oE '\.CLK\([^)]*\)' "$net" | sort | uniq -c | xargs)
  [ "$(grep -oE '\.CLK\([^)]*\)' "$net" | sort -u)" = ".CLK(clk)" ] && record G6 "Một net clock trong netlist" PASS "mọi chân CLK nối clk ($clks)" \
                                                                     || record G6 "Một net clock trong netlist" FAIL "$clks"
  if [ -x "$STA" ] || need "$STA"; then
    local c lib_var line sws hws
    for c in tt ss ff; do
      lib_var=LIB_$c
      CORNER=$c LIB=${!lib_var} NETLIST=$net SDC=$PT/sta/tt_wrapper.sdc OUT=$d/sta_$c TOP=$TT_TOP \
        "$STA" -no_splash -exit "$PT/sta/sta.tcl" > "$d/sta_$c.log" 2>&1
      line=$(cat "$d/sta_$c/summary.txt" 2>/dev/null)
      sws=$(sed -nE 's/.*setup_ws=([-0-9.]+).*/\1/p' <<< "$line"); hws=$(sed -nE 's/.*hold_ws=([-0-9.]+).*/\1/p' <<< "$line")
      if [ -z "$sws" ]; then record G6 "STA $c" FAIL "không có summary, $(rel "$d/sta_$c.log")"; continue; fi
      if awk -v s="$sws" -v h="$hws" 'BEGIN{exit !(s>=0 && h>=0)}'; then
        record G6 "STA $c trước P&R, 25 MHz" PASS "$line"
      elif [ "$c" = ff ] && awk -v s="$sws" 'BEGIN{exit !(s>=0)}'; then
        # Hold âm nhỏ trước P&R ở ff là bình thường (clock lý tưởng); LibreLane sửa hold sau CTS, xem g7.
        record G6 "STA $c trước P&R, 25 MHz" INFO "$line (hold âm trước CTS, đã sửa sau route: xem G7)"
      else
        record G6 "STA $c trước P&R, 25 MHz" FAIL "$line"
      fi
    done
  else
    record G6 "OpenSTA" SKIP "không tìm thấy sta (đặt STA=...)"
  fi
  if need "$EQY"; then
    local cfg=$TMP/eqy_wrapper.eqy f
    { echo "[gold]"; for f in $RTL_ALL; do echo "read_verilog -sv $f"; done; echo
      echo "[gate]"; echo "read_liberty -ignore_miss_func -ignore_miss_dir -ignore_miss_data_latch $LIB_tt"; echo "read_verilog $net"; echo
      cat "$ROOT/formal/wrapper_netlist.eqy"; } > "$cfg"
    "$EQY" -f -j "$(nproc)" -d "$TMP/eqy_wrapper" "$cfg" > "$d/eqy_wrapper.log" 2>&1
    local np nf; np=$(grep -c 'Successfully proved equivalence of partition' "$d/eqy_wrapper.log"); nf=$(grep -c 'Failed to prove' "$d/eqy_wrapper.log")
    grep -q "DONE (PASS" "$d/eqy_wrapper.log" && record G6 "EQY: RTL wrapper ≡ netlist Yosys" PASS "$np partition chứng minh" \
                                              || record G6 "EQY: RTL wrapper ≡ netlist Yosys" FAIL "$np PASS, $nf FAIL; $(rel "$d/eqy_wrapper.log")"
  else
    record G6 "EQY" SKIP "không có eqy"
  fi
}

# ---------------------------------------------------------------- G7
g7() {
  begin_step g7 "GDS #3: RTL hiện tại so với RTL đã ra GDS, metrics sau route, STA sau route trên máy"; local d=$OUT/g7
  local m="$GDS3_DIR/runs/wokwi/final/metrics.csv"
  if need "$EQY"; then
    local cfg=$TMP/eqy_gds3.eqy f
    { echo "[gold]"; for f in "$GDS3_DIR"/src/*.v; do [ "$(basename "$f")" = project.v ] || echo "read_verilog -sv \"$f\""; done; echo
      echo "[gate]"; for f in $RTL_ALL; do echo "read_verilog -sv $f"; done; echo
      cat "$ROOT/formal/rtl_vs_gds3.eqy"; } > "$cfg"
    "$EQY" -f -j "$(nproc)" -d "$TMP/eqy_gds3" "$cfg" > "$d/eqy_rtl_vs_gds3.log" 2>&1
    local np; np=$(grep -c 'Successfully proved equivalence of partition' "$d/eqy_rtl_vs_gds3.log")
    grep -q "DONE (PASS" "$d/eqy_rtl_vs_gds3.log" && record G7 "EQY: rtl/ ≡ G7 Result/GDS_3/src (RTL của GDS #3)" PASS "$np partition chứng minh" \
                                                 || record G7 "EQY: rtl/ ≡ G7 Result/GDS_3/src (RTL của GDS #3)" FAIL "$(rel "$d/eqy_rtl_vs_gds3.log")"
  fi
  ( cd "$ROOT/rtl" && for f in *.v; do
      if cmp -s "$f" "$GDS3_DIR/src/$f"; then echo "$f giống"
      elif diff -qbB "$f" "$GDS3_DIR/src/$f" >/dev/null; then echo "$f khác(chỉ khoảng trắng)"
      else echo "$f khác(nội dung)"; fi
    done ) > "$d/rtl_vs_gds3_files.txt"
  record G7 "So file rtl/ với GDS_3/src" INFO "$(grep -c 'giống' "$d/rtl_vs_gds3_files.txt") file giống hệt; $(grep 'khác' "$d/rtl_vs_gds3_files.txt" | sed 's/ khác(/ (/' | paste -sd, - | sed 's/,/, /g'); khác nội dung đã được EQY ở trên chứng minh tương đương"
  [ -f "$m" ] || { record G7 "metrics.csv của GDS #3" FAIL "không thấy $m"; return; }
  cp "$m" "$d/gds3_metrics.csv"
  mv_() { awk -F, -v k="$1" '$1==k{print $2}' "$m"; }
  local sws hws stns htns
  sws=$(mv_ timing__setup__ws); hws=$(mv_ timing__hold__ws); stns=$(mv_ timing__setup__tns); htns=$(mv_ timing__hold__tns)
  awk -v s="$sws" -v h="$hws" 'BEGIN{exit !(s>=0 && h>=0)}' \
    && record G7 "Timing sau route, mọi corner, 25 MHz" PASS "setup WS $(printf %.4f "$sws") ns (TNS $stns), hold WS $(printf %.4f "$hws") ns (TNS $htns)" \
    || record G7 "Timing sau route, mọi corner, 25 MHz" FAIL "setup WS $sws, hold WS $hws"
  record G7 "Diện tích, mật độ" INFO "die $(mv_ design__die__area) µm², $(mv_ design__instance__count) instance, utilization $(awk -v u="$(mv_ design__instance__utilization)" 'BEGIN{printf "%.1f", u*100}') %, dây $(mv_ route__wirelength) µm"
  record G7 "Vi phạm ràng buộc điện (DRV)" INFO "max_slew $(mv_ design__max_slew_violation__count), max_fanout $(mv_ design__max_fanout_violation__count), max_cap $(mv_ design__max_cap_violation__count)"
  # STA sau route chạy lại trên máy bằng OpenSTA: 9 corner = Liberty tt/ss/ff × SPEF nom/min/max, so với metrics của CI
  if [ -x "$STA" ] || need "$STA"; then
    local fin="$GDS3_DIR/runs/wokwi/final" c rc pvt cdir sw hw st ht ns nf ncap ci_s ci_h
    local ws_s=999 ws_h=999 c_s="" c_h="" dmax=0 bad=0 ci_slew loc_slew
    mkdir -p "$d/sta_post"
    echo "corner,setup_ws,hold_ws,setup_tns,hold_tns,max_slew_vio,max_fanout_vio,max_cap_vio,ci_setup_ws,ci_hold_ws" > "$d/sta_post/summary.csv"
    for c in nom_tt_025C_1v80 nom_ss_100C_1v60 nom_ff_n40C_1v95 min_tt_025C_1v80 min_ss_100C_1v60 min_ff_n40C_1v95 \
             max_tt_025C_1v80 max_ss_100C_1v60 max_ff_n40C_1v95; do
      rc=${c%%_*}; pvt=${c#*_}; cdir=$d/sta_post/$c; mkdir -p "$cdir"
      LIBF=$LIBDIR/sky130_fd_sc_hd__$pvt.lib NL="$fin/nl/$TT_TOP.nl.v" SPEF="$fin/spef/$rc/$TT_TOP.$rc.spef" \
        SDCF="$fin/sdc/$TT_TOP.sdc" OUTD="$cdir" "$STA" -no_init -no_splash -exit "$ROOT/scripts/sta_postroute.tcl" > "$cdir/sta.log" 2>&1
      sw=$(awk '/^worst slack max/{print $NF}' "$cdir/sta.log"); hw=$(awk '/^worst slack min/{print $NF}' "$cdir/sta.log")
      st=$(awk '/^tns max/{print $NF}' "$cdir/sta.log"); ht=$(awk '/^tns min/{print $NF}' "$cdir/sta.log")
      ns=$(sed -n '/^max slew/,/^max fanout/p' "$cdir/checks.rpt" 2>/dev/null | grep -c VIOLATED)
      nf=$(sed -n '/^max fanout/,$p' "$cdir/checks.rpt" 2>/dev/null | grep -c VIOLATED)
      ncap=$(sed -n '/^max capacitance/,/^max fanout/p' "$cdir/checks.rpt" 2>/dev/null | grep -c VIOLATED)
      ci_s=$(mv_ "timing__setup__ws__corner:$c"); ci_h=$(mv_ "timing__hold__ws__corner:$c")
      echo "$c,$sw,$hw,$st,$ht,$ns,$nf,$ncap,$ci_s,$ci_h" >> "$d/sta_post/summary.csv"
      if [ -z "$sw" ] || [ -z "$hw" ] || [ -z "$ci_s" ] || [ -z "$ci_h" ]; then bad=1; continue; fi
      awk -v a="$sw" -v b="$ws_s" 'BEGIN{exit !(a<b)}' && { ws_s=$sw; c_s=$c; }
      awk -v a="$hw" -v b="$ws_h" 'BEGIN{exit !(a<b)}' && { ws_h=$hw; c_h=$c; }
      dmax=$(awk -v m="$dmax" -v a="$sw" -v b="$ci_s" -v x="$hw" -v y="$ci_h" \
        'function abs(v){return v<0?-v:v} BEGIN{m=m+0; if(abs(a-b)>m)m=abs(a-b); if(abs(x-y)>m)m=abs(x-y); printf "%.4f", m}')
      [ "$c" = max_ss_100C_1v60 ] && loc_slew=$ns
    done
    ci_slew=$(mv_ "design__max_slew_violation__count__corner:max_ss_100C_1v60")
    if [ $bad -eq 0 ] && awk -v s="$ws_s" -v h="$ws_h" -v m="$dmax" 'BEGIN{exit !(s>=0 && h>=0 && m<=0.001)}'; then
      record G7 "STA sau route chạy lại trên máy (OpenSTA, 9 corner, SPEF của GDS #3)" PASS \
        "setup WS $ws_s ns ($c_s), hold WS $ws_h ns ($c_h), TNS 0; lệch so với CI tối đa $dmax ns; max_slew ở max_ss: $loc_slew (CI $ci_slew)"
    else
      record G7 "STA sau route chạy lại trên máy (OpenSTA, 9 corner, SPEF của GDS #3)" FAIL "xem $(rel "$d/sta_post/summary.csv")"
    fi
  else
    record G7 "STA sau route chạy lại trên máy" SKIP "không có OpenSTA"
  fi
  local drc lvs ant rdrc
  drc=$(mv_ magic__drc_error__count); lvs=$(mv_ design__lvs_error__count); ant=$(mv_ antenna__violating__nets); rdrc=$(mv_ route__drc_errors)
  [ "$drc" = 0 ] && [ "$lvs" = 0 ] && [ "$ant" = 0 ] && [ "$rdrc" = 0 ] \
    && record G9 "DRC Magic, DRC route, LVS, antenna của GDS #3 (số của CI; bước g9 chạy lại trên máy)" PASS "0 / 0 / 0 / 0" \
    || record G9 "DRC Magic, DRC route, LVS, antenna của GDS #3 (số của CI; bước g9 chạy lại trên máy)" FAIL "magic $drc, route $rdrc, lvs $lvs, antenna $ant"
}

# ---------------------------------------------------------------- G8
g8() {
  begin_step g8 "GLS có SDF sau route"; local d=$OUT/g8
  need vsim || { record G8 "Questa" SKIP "không có vsim"; return; }
  [ -f "$CELL_MODELS" ] || { record G8 "Mô hình ô sky130" SKIP "thiếu $CELL_MODELS (cài PDK bằng ciel)"; return; }
  # corner → (SDF LibreLane, cờ vsim) giống lượt của nhóm: tt = nom/typ, ss = max (setup xấu nhất), ff = min (hold xấu nhất)
  local c sdfname flag sdf
  for c in tt ss ff; do
    case $c in
      tt) sdfname=nom_tt_025C_1v80;  flag=-sdftyp ;;
      ss) sdfname=max_ss_100C_1v60;  flag=-sdfmax ;;
      ff) sdfname=min_ff_n40C_1v95;  flag=-sdfmin ;;
    esac
    # (a) lõi apb_uart sau route (LibreLane cục bộ core_min0) với khung test của thầy
    sdf=$CORE_PNR/sdf/$sdfname/apb_uart__$sdfname.sdf
    if [ -f "$CORE_PNR/nl/apb_uart.nl.v" ] && [ -f "$sdf" ]; then
      gate_regress "$d/core_$c" "$CORE_PNR/nl/apb_uart.nl.v" timing "$flag" "/tb_top/dut=$sdf" +no_notifier -sdfnoerror
      [ $? -eq 0 ] && [ "$GATE_FAIL" -eq 0 ] && record G8 "Lõi core_min0 + SDF $sdfname: 20 test P" PASS "$GATE_PASS/20 PASS, 0 vi phạm timing" \
                                             || record G8 "Lõi core_min0 + SDF $sdfname: 20 test P" FAIL "PASS $GATE_PASS, FAIL $GATE_FAIL, $GATE_VIOL thông báo vi phạm timing; $(rel "$d/core_$c/summary.csv")"
    else
      record G8 "Lõi core_min0, corner $c" SKIP "thiếu netlist hoặc SDF trong $(rel "$CORE_PNR")"
    fi
    # (b) wrapper GDS #3 với testbench SPI của nhóm (56 phép kiểm)
    local nl="$GDS3_DIR/runs/wokwi/final/nl/$TT_TOP.nl.v"
    sdf="$GDS3_DIR/runs/wokwi/final/sdf/$sdfname/${TT_TOP}__$sdfname.sdf"
    if [ -f "$nl" ] && [ -f "$sdf" ]; then
      local w=$TMP/work_wrap_$c; rm -rf "$w"; vlib "$w" > /dev/null
      { compile_cells "$w" timing && vlog -quiet -work "$w" -timescale 1ns/1ps "$nl" \
        && vlog -quiet -work "$w" "$ROOT/sim/tb/tb_tt_um_hust_apb_uart.v"; } > "$d/wrapper_${c}_vlog.log" 2>&1
      (cd "$TMP" && timeout -k 10 "$VSIM_TIMEOUT" vsim -c -quiet -t 1ps -lib "$w" "$flag" "/tb_tt_um_hust_apb_uart/dut=$sdf" +no_notifier -sdfnoerror \
         tb_tt_um_hust_apb_uart -do "onfinish stop; run -all; quit -f" > "$d/wrapper_$c.log" 2>&1)
      local line nv; line=$(grep -oE 'PASS: tb_tt_um_hust_apb_uart.*' "$d/wrapper_$c.log" | head -1)
      nv=$(count_timing_viol "$d/wrapper_$c.log")
      [ -n "$line" ] && [ "$nv" -eq 0 ] && record G8 "Wrapper GDS #3 + SDF $sdfname (SPI → APB → UART)" PASS "$line, 0 vi phạm timing" \
                     || record G8 "Wrapper GDS #3 + SDF $sdfname (SPI → APB → UART)" FAIL "${line:-không có dòng PASS}, $nv thông báo vi phạm timing; $(rel "$d/wrapper_$c.log")"
    else
      record G8 "Wrapper GDS #3, corner $c" SKIP "thiếu netlist hoặc SDF trong G7 Result/GDS_3"
    fi
  done
}

# ---------------------------------------------------------------- TT: cocotb của repo Tiny Tapeout
tt() {
  begin_step tt "test cocotb của repo Tiny Tapeout (tt/test) trên RTL và netlist GDS #3"; local d=$OUT/tt
  { need cocotb-config && need iverilog; } || { record TT "cocotb, Icarus Verilog" SKIP "không có cocotb-config hoặc iverilog (oss-cad-suite)"; return; }
  local mode w sum name pnl="$GDS3_DIR/runs/wokwi/final/pnl/$TT_TOP.pnl.v"
  for mode in rtl gl; do
    w=$TMP/cocotb_$mode; rm -rf "$w"; mkdir -p "$w"
    cp "$ROOT"/tt/test/{Makefile,tb.v,test.py} "$w/"
    if [ "$mode" = rtl ]; then
      name="cocotb tt/test trên RTL (Icarus)"
      (cd "$w" && make SRC_DIR="$ROOT/rtl") > "$d/cocotb_rtl.log" 2>&1
    else
      name="cocotb tt/test trên netlist GDS #3 (pnl, ô chức năng, như job gl_test của CI)"
      [ -f "$pnl" ] || { record TT "$name" SKIP "thiếu $(rel "$pnl")"; continue; }
      cp "$pnl" "$w/gate_level_netlist.v"
      (cd "$w" && make GATES=yes PDK_ROOT="$PDK_ROOT" SRC_DIR="$ROOT/rtl") > "$d/cocotb_gl.log" 2>&1
    fi
    cp "$w/results.xml" "$d/results_$mode.xml" 2>/dev/null
    sum=$(grep -oE 'TESTS=[0-9]+ PASS=[0-9]+ FAIL=[0-9]+' "$d/cocotb_$mode.log" | tail -1)
    if [ -n "$sum" ] && echo "$sum" | grep -q 'FAIL=0' && ! echo "$sum" | grep -q 'PASS=0'; then
      record TT "$name" PASS "$sum ($(grep -oE 'test\.[a-z_]+ +PASS' "$d/cocotb_$mode.log" | awk '{print $1}' | sed 's/^test\.//' | paste -sd, - | sed 's/,/, /g'))"
    else
      record TT "$name" FAIL "${sum:-không chạy được}; $(rel "$d/cocotb_$mode.log")"
    fi
  done
}

# ---------------------------------------------------------------- G9: sign-off vật lý trên máy
# Precheck của Tiny Tapeout (Magic DRC + 8 bộ luật KLayout + kiểm pin, biên, lớp) đúng bản CI dùng, tự kiểm DRC bằng một
# lỗi chèn cố ý, LVS (Magic trích từ GDS, Netgen so với pnl.v), antenna (Magic). Công cụ: scripts/install_signoff_tools.sh.
g9() {
  begin_step g9 "Sign-off trên máy cho GDS #3: precheck Tiny Tapeout, tự kiểm DRC, LVS từ GDS, antenna"; local d=$OUT/g9
  local fin="$GDS3_DIR/runs/wokwi/final" gds mg=$SIGNOFF_BIN/magic ng=$SIGNOFF_BIN/netgen py=$SIGNOFF_BIN/python
  local kl=$KLAYOUT_RUBY_BIN/klayout rc=$SKY130A/libs.tech/magic/sky130A.magicrc
  gds=$fin/gds/$TT_TOP.gds
  if ! [ -x "$mg" ] || ! [ -x "$ng" ] || ! [ -x "$kl" ] || ! [ -f "$TT_PRECHECK_DIR/precheck.py" ] || ! [ -d "$PRECHECK_PDK_ROOT/sky130A" ]; then
    record G9 "Công cụ sign-off trên máy" SKIP "chưa cài; chạy: bash scripts/install_signoff_tools.sh"; return
  fi
  local v_mg v_kl v_ng v_tt v_pdk
  v_mg=$(printf 'quit -noprompt\n' > "$TMP/mv.tcl"; "$mg" -dnull -noconsole "$TMP/mv.tcl" < /dev/null 2>/dev/null | grep -m1 -oE '8\.3 revision [0-9]+' | sed 's/ revision /./')
  v_kl=$("$kl" -v 2>/dev/null | awk '{print $2}'); v_ng=$("$ng" -batch quit < /dev/null 2>/dev/null | grep -m1 -oE 'Netgen [0-9.]+' | awk '{print $2}')
  v_tt=$(git -C "$TT_PRECHECK_DIR" log -1 --format=%h 2>/dev/null); v_pdk=$(head -1 "$PRECHECK_PDK_ROOT/sky130A/SOURCES" | awk '{print substr($2,1,8)}')
  record G9 "Công cụ sign-off trên máy" INFO "Magic ${v_mg:-?}, KLayout $v_kl (có Ruby), Netgen ${v_ng:-?}, tt-support-tools $v_tt, PDK precheck $v_pdk; GDS sha256 $(sha256sum "$gds" | cut -c1-16)"

  # 1. precheck của Tiny Tapeout trên GDS #3 (thư mục nộp giống artifact tt_submission của CI)
  local p=$d/precheck sub; sub=$p/tt_submission
  rm -rf "$p"; mkdir -p "$sub" "$p/reports"
  cp "$gds" "$fin/lef/$TT_TOP.lef" "$sub/"; cp "$fin/pnl/$TT_TOP.pnl.v" "$sub/$TT_TOP.v"; cp "$ROOT/tt/info.yaml" "$p/"
  precheck() { (cd "$TT_PRECHECK_DIR" && PDK_ROOT=$PRECHECK_PDK_ROOT PDK=sky130A PATH="$KLAYOUT_RUBY_BIN:$SIGNOFF_BIN:$PATH" "$py" precheck.py --gds "$1" < /dev/null); }
  local prc=0 nok ntot nmark f mcount
  precheck "$sub/$TT_TOP.gds" > "$p/precheck.log" 2>&1 || prc=$?
  cp "$TT_PRECHECK_DIR"/reports/*.md "$TT_PRECHECK_DIR"/reports/*.xml "$TT_PRECHECK_DIR"/reports/*.txt "$p/reports/" 2>/dev/null
  nok=$(grep -c '✅' "$p/reports/results.md" 2>/dev/null); ntot=$(grep -cE '^\| [A-Za-z]' "$p/reports/results.md" 2>/dev/null)
  ntot=$((ntot - 1))   # bỏ dòng tiêu đề "| Check | Result |"
  nmark=0; for f in "$p"/reports/drc_*.xml; do nmark=$((nmark + $(grep -c '<item>' "$f"))); done
  mcount=$(grep -oE 'COUNT: [0-9]+' "$p/reports/magic_drc.txt" 2>/dev/null | awk '{print $2}')
  if [ $prc -eq 0 ] && grep -q 'Precheck passed' "$p/precheck.log" && [ "$nmark" -eq 0 ] && [ "${mcount:-x}" = 0 ]; then
    record G9 "Precheck Tiny Tapeout trên máy (Magic DRC + KLayout DRC)" PASS "$nok/$ntot mục đạt; Magic DRC COUNT 0; $(ls "$p"/reports/drc_*.xml | wc -l) report KLayout, tổng $nmark marker"
  else
    record G9 "Precheck Tiny Tapeout trên máy (Magic DRC + KLayout DRC)" FAIL "rc=$prc, $nok/$ntot mục, Magic ${mcount:-?}, KLayout $nmark marker; $(rel "$p/precheck.log")"
  fi

  # 2. tự kiểm DRC: bản sao GDS có một hình met1 0,05 µm phải bị Magic và KLayout BEOL bắt
  local n=$TMP/precheck_neg nb
  rm -rf "$n"; mkdir -p "$n/tt_submission"; cp "$p/info.yaml" "$n/"; cp "$sub/$TT_TOP.lef" "$sub/$TT_TOP.v" "$n/tt_submission/"
  "$py" "$ROOT/scripts/signoff/inject_met1_violation.py" "$gds" "$n/tt_submission/$TT_TOP.gds" > "$d/selftest.log" 2>&1
  precheck "$n/tt_submission/$TT_TOP.gds" >> "$d/selftest.log" 2>&1 && prc=0 || prc=$?
  mcount=$(grep -oE 'COUNT: [0-9]+' "$TT_PRECHECK_DIR/reports/magic_drc.txt" 2>/dev/null | awk '{print $2}')
  nb=$(grep -c '<item>' "$TT_PRECHECK_DIR/reports/drc_beol.xml" 2>/dev/null)
  [ $prc -ne 0 ] && [ "${mcount:-0}" -gt 0 ] && [ "${nb:-0}" -gt 0 ] \
    && record G9 "Tự kiểm DRC: GDS chèn met1 0,05 µm phải FAIL" PASS "FAIL đúng như mong đợi: Magic DRC $mcount lỗi, KLayout BEOL $nb marker" \
    || record G9 "Tự kiểm DRC: GDS chèn met1 0,05 µm phải FAIL" FAIL "rc=$prc, Magic ${mcount:-?}, BEOL ${nb:-?}; $(rel "$d/selftest.log")"

  # 3. LVS: Magic trích SPICE từ chính GDS, Netgen so với netlist có nguồn pnl.v (CI trích từ DEF)
  local l=$d/lvs e=$TMP/lvs_ext dv nt
  rm -rf "$l" "$e"; mkdir -p "$l" "$e"
  (cd "$e" && PDK_ROOT=$PDK_ROOT GDS="$gds" TOP=$TT_TOP OUT="$l/$TT_TOP.gds.spice" \
     "$mg" -dnull -noconsole -rcfile "$rc" "$ROOT/scripts/signoff/magic_extract_gds.tcl" < /dev/null) > "$l/magic_extract.log" 2>&1
  LAYOUT="$l/$TT_TOP.gds.spice" NETLIST="$fin/pnl/$TT_TOP.pnl.v" TOP=$TT_TOP CELLDIR=$PDK_HD/spice \
    SETUP=$SKY130A/libs.tech/netgen/sky130A_setup.tcl REPORT="$l/lvs.netgen.rpt" \
    "$ng" -batch source "$ROOT/scripts/signoff/netgen_lvs.tcl" < /dev/null > "$l/netgen.log" 2>&1
  dv=$(grep -E '^Number of devices' "$l/lvs.netgen.rpt" 2>/dev/null | tail -1 | awk '{print $4}')
  nt=$(grep -E '^Number of nets' "$l/lvs.netgen.rpt" 2>/dev/null | tail -1 | awk '{print $4}')
  grep -q 'Final result: Circuits match uniquely' "$l/lvs.netgen.rpt" 2>/dev/null \
    && record G9 "LVS trên máy: SPICE trích từ GDS ≡ pnl.v (Magic + Netgen)" PASS "Circuits match uniquely; $dv device, $nt net mỗi bên" \
    || record G9 "LVS trên máy: SPICE trích từ GDS ≡ pnl.v (Magic + Netgen)" FAIL "$(rel "$l/lvs.netgen.rpt")"

  # 3b. tự kiểm LVS: đổi một ô and2_2 thành or2_2 (cùng chân A, B, X) trong bản sao pnl.v, Netgen phải báo không khớp
  local ln=$TMP/lvs_neg cell
  rm -rf "$ln"; mkdir -p "$ln"
  cell=$(grep -m1 -oE '^\s*sky130_fd_sc_hd__and2_2\s+\S+' "$fin/pnl/$TT_TOP.pnl.v" | awk '{print $2}')
  awk -v c="$cell" '$1=="sky130_fd_sc_hd__and2_2" && $2==c && !done {sub("sky130_fd_sc_hd__and2_2","sky130_fd_sc_hd__or2_2"); done=1} {print}' \
    "$fin/pnl/$TT_TOP.pnl.v" > "$ln/bad.pnl.v"
  LAYOUT="$l/$TT_TOP.gds.spice" NETLIST="$ln/bad.pnl.v" TOP=$TT_TOP CELLDIR=$PDK_HD/spice \
    SETUP=$SKY130A/libs.tech/netgen/sky130A_setup.tcl REPORT="$ln/lvs.netgen.rpt" \
    "$ng" -batch source "$ROOT/scripts/signoff/netgen_lvs.tcl" < /dev/null > "$d/lvs_selftest.log" 2>&1
  [ -n "$cell" ] && grep -q 'Final result: Netlists do not match' "$ln/lvs.netgen.rpt" 2>/dev/null \
    && record G9 "Tự kiểm LVS: pnl.v đổi một ô and2 thành or2 phải FAIL" PASS "FAIL đúng như mong đợi: Netlists do not match (ô $cell)" \
    || record G9 "Tự kiểm LVS: pnl.v đổi một ô and2 thành or2 phải FAIL" FAIL "$(rel "$d/lvs_selftest.log")"

  # 4. antenna bằng Magic trên GDS (CI dùng OpenROAD check_antennas trên DEF)
  local a=$d/antenna ea=$TMP/antenna_ext av ng_
  rm -rf "$a" "$ea"; mkdir -p "$a" "$ea"
  (cd "$ea" && PDK_ROOT=$PDK_ROOT GDS="$gds" TOP=$TT_TOP "$mg" -dnull -noconsole -rcfile "$rc" "$ROOT/scripts/signoff/magic_antenna_gds.tcl" < /dev/null) > "$a/magic_antenna.log" 2>&1
  av=$(awk '/^ANTENNA_VIOLATIONS/{print $2}' "$a/magic_antenna.log"); ng_=$(grep -E 'gates analyzed' "$a/magic_antenna.log" | tail -1 | awk '{print $1}')
  [ "${av:-x}" = 0 ] \
    && record G9 "Antenna trên máy (Magic antennacheck trên GDS)" PASS "0 vi phạm; hơn $ng_ cổng được phân tích (Magic in tiến độ theo bước 100)" \
    || record G9 "Antenna trên máy (Magic antennacheck trên GDS)" FAIL "${av:-không chạy được} vi phạm; $(rel "$a/magic_antenna.log")"
}

# ---------------------------------------------------------------- FPGA (tham khảo)
fpga() {
  begin_step fpga "Quartus Lite, Cyclone IV E (tham khảo)"; local d=$OUT/fpga
  need quartus_sh || { record FPGA "Quartus" SKIP "không có quartus_sh (QUARTUS_BIN)"; return; }
  (cd "$ROOT" && quartus_sh --flow compile apb_uart) > "$d/quartus_flow.log" 2>&1
  local q=$ROOT/build/quartus
  if [ -f "$q/apb_uart.fit.summary" ]; then
    cp "$q"/apb_uart.{fit,map,sta}.summary "$d/" 2>/dev/null; cp "$q/apb_uart.sta.rpt" "$d/" 2>/dev/null
    local le ff dev fmax
    le=$(grep -m1 'Total logic elements' "$d/apb_uart.fit.summary" | sed 's/.*: //'); ff=$(grep -m1 'Total registers' "$d/apb_uart.fit.summary" | sed 's/.*: //')
    dev=$(grep -m1 '^Device' "$d/apb_uart.fit.summary" | sed 's/.*: //')
    fmax=$(grep -A4 'Slow 1200mV 85C Model Fmax Summary' "$d/apb_uart.sta.rpt" | grep -oE '[0-9.]+ MHz' | head -1)
    record FPGA "Quartus compile apb_uart ($dev)" PASS "$le LE, $ff thanh ghi, Fmax slow 85C = $fmax"
  else
    record FPGA "Quartus compile apb_uart" FAIL "$(rel "$d/quartus_flow.log")"
  fi
}

# ---------------------------------------------------------------- main
STEPS=${*:-$ALL_STEPS}
NOCVG_ARG=$(need vsim && nocvg_arg)
sha256sum rtl/*.v > "$TMP/rtl_sha256_start.txt"
for s in $STEPS; do
  case " $ALL_STEPS " in *" $s "*) $s ;; *) echo "bước không hợp lệ: $s ($ALL_STEPS)"; exit 2 ;; esac
done
sha256sum rtl/*.v > "$OUT/rtl_sha256.txt"
cmp -s "$TMP/rtl_sha256_start.txt" "$OUT/rtl_sha256.txt" || { echo "CẢNH BÁO: rtl/ thay đổi trong lúc chạy, cần chạy lại"; NFAIL=$((NFAIL + 1)); }

# SUMMARY.md gộp kết quả mới nhất của từng bước
{
  echo "# Kết quả chạy lại G2–G9, test Tiny Tapeout và FPGA trên Linux (scripts/run_all.sh)"
  echo
  echo "Sinh tự động, không sửa tay. Ngày chạy từng bước nằm ở cột cuối. Mọi đường dẫn tính từ thư mục gốc repo."
  echo
  echo "- Questa: $(vsim -version 2>/dev/null | head -1 | sed 's/^ *//')"
  echo "- Yosys: $("$YOSYS" -V 2>/dev/null | head -1) · EQY: $("$EQY" --version 2>/dev/null | head -1) · Verilator: $("$VERILATOR" --version 2>/dev/null | head -1)"
  echo "- OpenSTA: $("$STA" -version 2>/dev/null | head -1) · PDK: \`$(rel "$SKY130A")\` ($(head -1 "$SKY130A/SOURCES" 2>/dev/null | xargs)$(grep -q 8afc8346a57fe1ab7934ba5a6056ea8b43078e71 "$SKY130A/SOURCES" 2>/dev/null && echo ", cùng revision với CI của GDS #3"))"
  echo "- SHA-256 của RTL: \`build/run_all/rtl_sha256.txt\`"
  echo
  echo "| Mốc | Kiểm tra | Kết quả | Chi tiết | Ngày chạy |"
  echo "|---|---|---|---|---|"
  for s in $ALL_STEPS; do
    [ -f "$OUT/$s/rows.md" ] || continue
    dt=$(cat "$OUT/$s/date.txt" 2>/dev/null)
    sed "s/ |\$/ | $dt |/" "$OUT/$s/rows.md"
  done
} > "$OUT/SUMMARY.md"
echo
echo "Tổng hợp: $(rel "$OUT/SUMMARY.md")  (số kiểm tra FAIL trong lượt này: $NFAIL)"
[ "$NFAIL" -eq 0 ]
