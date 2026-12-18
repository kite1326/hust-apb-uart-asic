set -euo pipefail
run=$1
pdk=$2
top=$3
teacher=/work/sim/public-tests/sta
flow="$run/teacher_sta"
mkdir -p "$flow"
srcs="$(printf '%s ' /work/rtl/*.v)"
yosys -V > "$run/yosys_version.txt"
sta -version > "$run/sta_version.txt"
make --no-print-directory -C "$flow" -f "$teacher/Makefile" all PDK_ROOT="$pdk" TOP="$top" SRCS="$srcs" | tee "$run/sta_run.log"
for corner in tt ss ff; do
    test -s "$flow/out/$corner/summary.txt"
    test -s "$flow/out/$corner/setup.rpt"
    test -s "$flow/out/$corner/hold.rpt"
    if grep -Ei '^(error|fatal)[: ]|black.?box|not found' "$flow/out/sta_$corner.log"; then
        exit 1
    fi
done
sha256sum "$flow/out/$top.v" > "$run/wrapper_netlist.sha256"
