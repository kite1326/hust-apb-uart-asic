set -euo pipefail
run=$1
sha256sum -c "$run/wrapper_netlist.sha256"
eqy --version > "$run/eqy_version.txt"
scratch=$(mktemp -d /tmp/uart-eqy.XXXXXX)
{
    printf '[gold]\n'
    printf 'read_verilog -sv %s\n' /work/rtl/*.v
    printf '\n'
    sed -n '/^\[gate\]/,$p' "$run/wrapper_final.eqy"
} > "$scratch/wrapper.eqy"
eqy -j 6 -d "$scratch/proof" "$scratch/wrapper.eqy" | tee "$run/eqy.log"
mkdir -p "$run/eqy"
cp "$scratch/proof/PASS" "$run/eqy/PASS"
