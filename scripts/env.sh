# env.sh - đường dẫn công cụ và tập file cho scripts/run_all.sh (Linux).
# Dùng: source scripts/env.sh   (run_all.sh tự source). Mọi biến đều đặt lại được từ môi trường trước khi chạy,
# ví dụ: QUESTA_BIN=/opt/questa/bin bash scripts/run_all.sh g3

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}

# ---- Công cụ
QUESTA_BIN=${QUESTA_BIN:-$HOME/altera_lite/25.1std/questa_fse/bin}     # vlib, vlog, vsim, vcover
OSS_CAD_BIN=${OSS_CAD_BIN:-$HOME/eda-tools/oss-cad-suite/bin}          # yosys, eqy, verilator, iverilog
QUARTUS_BIN=${QUARTUS_BIN:-$HOME/altera_lite/25.1std/quartus/bin}      # quartus_sh (chỉ cho bước fpga)
export PATH="$QUESTA_BIN:$OSS_CAD_BIN:$QUARTUS_BIN:$PATH"
STA=${STA:-$HOME/eda-tools/OpenSTA/build/sta}                          # OpenSTA
[ -x "$STA" ] || STA=$(command -v sta || echo sta)
YOSYS=${YOSYS:-yosys}
VERILATOR=${VERILATOR:-verilator}
EQY=${EQY:-eqy}

# Questa Altera Starter: file license miễn phí. Shell không tương tác không đọc ~/.bashrc nên đặt ở đây.
QUESTA_LIC=${QUESTA_LIC:-$HOME/.altera.quartus/questa_lic.dat}
if [ -f "$QUESTA_LIC" ] && [[ "${SALT_LICENSE_SERVER:-}" != *"$QUESTA_LIC"* ]]; then
  export SALT_LICENSE_SERVER="${SALT_LICENSE_SERVER:+$SALT_LICENSE_SERVER;}$QUESTA_LIC"
fi
# NOCVG (dùng trong sim/public-tests/Makefile): auto = thêm -nocvg khi là bản Starter (không có license
# svverification cho covergroup). Đặt NOCVG=0 nếu dùng Questa đầy đủ để thu thêm độ phủ chức năng.
export NOCVG=${NOCVG:-auto}

# ---- Gói đề (khung testbench của thầy, có test D của nhóm). Không đưa lên GitHub (.gitignore).
PUBLIC_TESTS=${PUBLIC_TESTS:-$ROOT/sim/public-tests}

# ---- PDK sky130A (cài bằng ciel/volare)
PDK_ROOT=${PDK_ROOT:-$HOME/.ciel}
SKY130A=${SKY130A:-$PDK_ROOT/sky130A}
PDK_HD=$SKY130A/libs.ref/sky130_fd_sc_hd
LIBDIR=${LIBDIR:-$PDK_HD/lib}
LIB_tt=$LIBDIR/sky130_fd_sc_hd__tt_025C_1v80.lib
LIB_ss=$LIBDIR/sky130_fd_sc_hd__ss_100C_1v60.lib
LIB_ff=$LIBDIR/sky130_fd_sc_hd__ff_n40C_1v95.lib
CELL_PRIMS=$PDK_HD/verilog/primitives.v
CELL_MODELS=$PDK_HD/verilog/sky130_fd_sc_hd.v
DONT_USE_DIR=$SKY130A/libs.tech/openlane/sky130_fd_sc_hd

# ---- Tập file RTL
RTL_CORE="$ROOT/rtl/apb_uart.v $ROOT/rtl/apb_slave.v $ROOT/rtl/apb_regs.v $ROOT/rtl/baud_gen.v \
$ROOT/rtl/uart_tx.v $ROOT/rtl/tx_controller.v $ROOT/rtl/tx_datapath.v \
$ROOT/rtl/uart_rx.v $ROOT/rtl/rx_controller.v $ROOT/rtl/rx_datapath.v"
RTL_ALL="$RTL_CORE $ROOT/rtl/spi2apb.v $ROOT/rtl/tt_um_hust_apb_uart.v"
TT_TOP=tt_um_hust_apb_uart

# ---- Artifact sau route đã lưu trong repo
GDS3_DIR=${GDS3_DIR:-"$ROOT/G7 Result/GDS_3"}                                  # wrapper, GDS #3 (GitHub Actions)
CORE_PNR=${CORE_PNR:-$ROOT/build/sim/gls-core/runs/core_min0/final}            # lõi apb_uart, LibreLane cục bộ

# ---- Công cụ sign-off cho bước g9 (cài bằng: bash scripts/install_signoff_tools.sh, không cần root)
SIGNOFF_BIN=${SIGNOFF_BIN:-$HOME/eda-tools/micromamba/envs/signoff/bin}       # magic, netgen, python có module klayout
KLAYOUT_RUBY_BIN=${KLAYOUT_RUBY_BIN:-$HOME/eda-tools/klayout-deb/bin}         # klayout 0.30.4 có Ruby (chạy bộ luật .drc)
TT_PRECHECK_DIR=${TT_PRECHECK_DIR:-$HOME/eda-tools/tt/tt-support-tools/precheck}  # precheck của Tiny Tapeout
PRECHECK_PDK_ROOT=${PRECHECK_PDK_ROOT:-$HOME/eda-tools/tt/pdk_precheck}       # sky130A bản 0536d02d như CI precheck

SEEDS=${SEEDS:-"1 7 2026"}
