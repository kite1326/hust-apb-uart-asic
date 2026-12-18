#!/usr/bin/env bash
# install_signoff_tools.sh - cài công cụ cho bước g9 của run_all.sh (DRC, LVS, antenna, precheck Tiny Tapeout) vào
# ~/eda-tools, không cần root. Chạy lại được: phần nào đã có thì bỏ qua. Cần mạng; tổng cộng khoảng 4,6 GB trên đĩa (môi trường conda 2,1 GB, PDK precheck 2,2 GB, KLayout 0,4 GB).
#
#   bash scripts/install_signoff_tools.sh
#
# Cài gì, lấy từ đâu:
#   1. micromamba (micro.mamba.pm) và môi trường conda "signoff" từ conda-forge: Magic, Netgen (LVS), KLayout
#      (module Python cho precheck), gdstk, numpy, pyyaml, pytest; yowasp-yosys từ PyPI cho mục "Verilog syntax check".
#   2. KLayout 0.30.4 có Ruby: gói .deb chính thức của klayout.org cho Ubuntu 24.04, giải nén (không cài vào hệ thống),
#      cùng các thư viện Qt5, Ruby lấy bằng "apt download" từ kho Ubuntu. Bản conda-forge không có Ruby nên không chạy
#      được bộ luật .drc. 0.30.4 là bản precheck của Tiny Tapeout ghi trong tool-versions.json.
#   3. tt-support-tools của Tiny Tapeout ở commit 21568ef7 (bản chạy GDS #3, xem commit_id.json) và PDK sky130A bản
#      0536d02d mà tt-gds-action/precheck@ttsky26d dùng, tải bằng "ciel fetch" (không đổi PDK đang bật).
# Chỉ cho Ubuntu 24.04 x86_64 (gói .deb và apt download).
set -euo pipefail
T=${EDA_TOOLS:-$HOME/eda-tools}
CIEL=${CIEL:-$T/ciel-venv/bin/ciel}
PRECHECK_PDK=0536d02d875c8f67dd7cca3902ac457e62f20005
TT_TOOLS_REF=21568ef7
mkdir -p "$T"

echo "== 1. micromamba + môi trường signoff"
if [ ! -x "$T/micromamba/bin/micromamba" ]; then
  mkdir -p "$T/micromamba"
  curl -fsSL https://micro.mamba.pm/api/micromamba/linux-64/latest | tar -xj -C "$T/micromamba" bin/micromamba
fi
MM=$T/micromamba/bin/micromamba
if [ ! -x "$T/micromamba/envs/signoff/bin/netgen" ]; then
  "$MM" create -y -r "$T/micromamba" -n signoff -c conda-forge --override-channels \
    klayout=0.30.14 magic=8.3.678 netgen-lvs=1.5.336 gdstk numpy pyyaml pytest pip
fi
"$T/micromamba/envs/signoff/bin/python" -m pip install -q 'yowasp-yosys==0.63.0.0.post1107'

echo "== 2. KLayout 0.30.4 có Ruby"
K=$T/klayout-deb
if [ ! -x "$K/root/usr/bin/klayout" ]; then
  mkdir -p "$K/debs" "$K/root"
  [ -f "$K/klayout_0.30.4-1_amd64.deb" ] || curl -fSL -C - --retry 5 -o "$K/klayout_0.30.4-1_amd64.deb" \
    https://www.klayout.org/downloads/Ubuntu-24/klayout_0.30.4-1_amd64.deb
  (cd "$K/debs" && apt download libqt5core5t64 libqt5designer5 libqt5gui5t64 libqt5multimedia5 libqt5multimediawidgets5 \
     libqt5network5t64 libqt5opengl5t64 libqt5printsupport5t64 libqt5sql5t64 libqt5svg5 libqt5widgets5t64 libqt5xml5t64 \
     libqt5xmlpatterns5 libqt5dbus5t64 libgit2-1.7 libruby3.2 libdouble-conversion3 libhttp-parser2.9 libmd4c0 \
     libxcb-xinerama0 libxcb-xinput0)
  for f in "$K/klayout_0.30.4-1_amd64.deb" "$K"/debs/*.deb; do dpkg -x "$f" "$K/root"; done
fi
cat > "$K/klayout-run" <<'EOF'
#!/bin/sh
# Chạy KLayout 0.30.4 (gói .deb chính thức của klayout.org cho Ubuntu 24.04) đã giải nén vào thư mục này, không cần root.
R="$(dirname "$(readlink -f "$0")")/root"
export LD_LIBRARY_PATH="$R/usr/lib/x86_64-linux-gnu:$R/usr/lib/klayout:$R/usr/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export RUBYLIB="$R/usr/lib/ruby/3.2.0:$R/usr/lib/x86_64-linux-gnu/ruby/3.2.0:$R/usr/lib/ruby/vendor_ruby${RUBYLIB:+:$RUBYLIB}"
export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-offscreen}"
exec "$R/usr/bin/klayout" "$@"
EOF
chmod +x "$K/klayout-run"; mkdir -p "$K/bin"; ln -sfn ../klayout-run "$K/bin/klayout"
"$K/bin/klayout" -v

echo "== 3. tt-support-tools $TT_TOOLS_REF + PDK precheck $PRECHECK_PDK"
if [ ! -d "$T/tt/tt-support-tools/.git" ]; then
  mkdir -p "$T/tt"; git clone -q https://github.com/TinyTapeout/tt-support-tools.git "$T/tt/tt-support-tools"
fi
git -C "$T/tt/tt-support-tools" -c advice.detachedHead=false checkout -q "$TT_TOOLS_REF"
if [ ! -d "$HOME/.ciel/ciel/sky130/versions/$PRECHECK_PDK/sky130A" ]; then
  "$CIEL" fetch --pdk-family sky130 "$PRECHECK_PDK"
fi
mkdir -p "$T/tt/pdk_precheck"
ln -sfn "$HOME/.ciel/ciel/sky130/versions/$PRECHECK_PDK/sky130A" "$T/tt/pdk_precheck/sky130A"
echo "Xong. Chạy: bash scripts/run_all.sh g9"
