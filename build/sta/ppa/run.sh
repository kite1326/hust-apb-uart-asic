#!/usr/bin/env bash
# Đo slack setup của đường flop -> flop sau route (GDS #3) ở max_ss và nom_ss,
# để so với WS toàn chip (đường găng đi từ cổng vào rst_n, input delay 8 ns).
# Chạy: bash build/sta/ppa/run.sh   (từ thư mục gốc dự án)
set -euo pipefail
cd "$(dirname "$0")/../../.."
source scripts/env.sh
F="$PWD/G7 Result/GDS_3/runs/wokwi/final"
OUT=build/sta/ppa
echo "corner,ws_all_ns,ws_r2r_ns,f_est_all_mhz,f_est_r2r_mhz" > $OUT/summary.csv
for c in max:ss_100C_1v60 nom:ss_100C_1v60; do
  rc=${c%%:*}; pvt=${c#*:}; log=$OUT/r2r_${rc}_ss.log
  LIBF=$LIBDIR/sky130_fd_sc_hd__$pvt.lib NL="$F/nl/$TT_TOP.nl.v" \
  SPEF="$F/spef/$rc/$TT_TOP.$rc.spef" SDCF="$F/sdc/$TT_TOP.sdc" \
    "$STA" -no_init -no_splash -exit $OUT/r2r.tcl > "$log" 2>&1
  all=$(awk '/^WS_ALL/{print $2}' "$log")
  r2r=$(awk '/slack \(/{print $1; exit}' "$log")
  awk -v c="${rc}_$pvt" -v a="$all" -v r="$r2r" 'BEGIN{printf "%s,%.4f,%.4f,%.2f,%.2f\n", c, a, r, 1000/(40-a), 1000/(40-r)}' >> $OUT/summary.csv
done
"$STA" -version > $OUT/sta_version.txt 2>&1 || true
cat $OUT/summary.csv
