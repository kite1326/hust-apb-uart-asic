[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$project = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$relativeRun = 'build/sta'
$run = Join-Path $project $relativeRun
$dockerRun = "/work/$relativeRun"
$pdk = "$relativeRun/pdk"
$eqyTemplate = Join-Path $run 'wrapper_final.eqy'
$staImage = 'cuoi-ki-tks-g6:2.7.0'
$formalImage = 'cuoi-ki-tks-g6-formal:0.52'
$top = 'tt_um_hust_apb_uart'

Get-Command docker -ErrorAction Stop | Out-Null
foreach ($image in $staImage, $formalImage) {
    docker image inspect $image *> $null
    if ($LASTEXITCODE -ne 0) { throw "Cần mở Docker Desktop và có image $image." }
}
if (!(Test-Path -LiteralPath $eqyTemplate -PathType Leaf)) {
    throw "Thiếu cấu hình EQY đã kiểm chứng ở $eqyTemplate."
}
$libDir = Join-Path $project "$pdk/sky130A/libs.ref/sky130_fd_sc_hd/lib"
foreach ($lib in 'tt_025C_1v80', 'ss_100C_1v60', 'ff_n40C_1v95') {
    if (!(Test-Path -LiteralPath (Join-Path $libDir "sky130_fd_sc_hd__$lib.lib") -PathType Leaf)) {
        throw "Thiếu thư viện Sky130 $lib ở $libDir."
    }
}

$rtl = @(Get-ChildItem -LiteralPath (Join-Path $project 'rtl') -Filter '*.v' -File | Sort-Object Name)
if ($rtl.Count -eq 0) { throw 'Thư mục rtl không có file Verilog.' }
$gateNetlist = "$dockerRun/teacher_sta/out/$top.v"
$eqy = [IO.File]::ReadAllText($eqyTemplate)
$gateSection = $eqy.IndexOf('[gate]', [StringComparison]::Ordinal)
if (!$eqy.StartsWith('[gold]') -or $gateSection -lt 0 -or !$eqy.Contains("read_verilog $gateNetlist")) {
    throw 'Cấu hình EQY gốc đã thay đổi. Cần kiểm tra các phần gold và gate.'
}

$lock = [IO.FileStream]::new((Join-Path $run '.run.lock'), [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None, 4096, [IO.FileOptions]::DeleteOnClose)
$eqyPass = Join-Path $run 'eqy/PASS'
try {
    if (Test-Path -LiteralPath $eqyPass -PathType Leaf) { Remove-Item -LiteralPath $eqyPass }
    Set-Content -LiteralPath (Join-Path $run 'eqy.log') -Value 'EQY has not started for this run.'
    $hashes = @(Get-FileHash -LiteralPath $rtl.FullName -Algorithm SHA256)
    $hashes | Export-Csv -LiteralPath (Join-Path $run 'rtl_sha256.csv') -NoTypeInformation
    Write-Host "Kết quả G6 sẽ nằm ở $run"

    $mount = "type=bind,source=$project,target=/work"
    $synthAndSta = @'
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
'@
    [IO.File]::WriteAllText((Join-Path $run 'run_sta.sh'), $synthAndSta.Replace("`r`n", "`n") + "`n", [Text.UTF8Encoding]::new($false))
    & docker run --rm --pull=never --network none --mount $mount -w /work $staImage `
        bash "$dockerRun/run_sta.sh" $dockerRun "/work/$pdk" $top
    if ($LASTEXITCODE -ne 0) { throw "Tổng hợp hoặc STA lỗi. Xem $run\sta_run.log." }

    $prove = @'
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
'@
    [IO.File]::WriteAllText((Join-Path $run 'run_eqy.sh'), $prove.Replace("`r`n", "`n") + "`n", [Text.UTF8Encoding]::new($false))
    & docker run --rm --pull=never --network none --mount $mount -w /work $formalImage `
        bash "$dockerRun/run_eqy.sh" $dockerRun
    if ($LASTEXITCODE -ne 0) { throw "EQY không báo PASS. Xem $run\eqy.log." }

    $current = @(Get-ChildItem -LiteralPath (Join-Path $project 'rtl') -Filter '*.v' -File)
    if (Compare-Object $hashes @(Get-FileHash -LiteralPath $current.FullName -Algorithm SHA256) -Property Path, Hash) {
        throw 'RTL thay đổi trong lúc chạy. Cần chạy lại với cùng một bản RTL.'
    }

    Write-Host 'EQY PASS. Slack trước P&R (ns)'
    foreach ($corner in 'tt', 'ss', 'ff') {
        Get-Content -LiteralPath (Join-Path $run "teacher_sta/out/$corner/summary.txt")
    }
} catch {
    if (Test-Path -LiteralPath $eqyPass -PathType Leaf) { Remove-Item -LiteralPath $eqyPass }
    throw
} finally {
    $lock.Dispose()
}
