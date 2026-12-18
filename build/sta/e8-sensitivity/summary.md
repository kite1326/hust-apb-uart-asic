# E8 — Độ nhạy của ràng buộc timing sau route

**Đã hoàn thành hai thí nghiệm độc lập trên `tt_um_hust_apb_uart` của GDS #3.** A tăng setup clock uncertainty. B tăng tải ở mọi cổng ra. Kết quả đáp ứng yêu cầu Bước 8 của HD-STA về bảng độ nhạy cho ít nhất hai ràng buộc, kèm lệnh và báo cáo. [HD-STA, Bước 8](../../../taiLieu/HD-STA.html#s8)

## Cấu hình và baseline

- GDS #3 thuộc workflow `46039405039`, commit `f2e74e09bb46206bf9bad79ada6c67a958d494e8`. Đọc trực tiếp netlist và SPEF sau route trong `G7 Result/GDS_3/runs/wokwi/final/`. [Hồ sơ G7](../../../G7%20Result/summary.md) · [Lệnh STA gốc](../../../G7%20Result/GDS_3/runs/wokwi/55-openroad-stapostpnr/COMMANDS)
- OpenSTA **2.7.0** từ Docker image `ghcr.io/librelane/librelane:3.0.14`, digest `sha256:f91b21d75f79871f9ccf37451020b5d2f7b3236881a997ff709c561e8280a30f`. Chạy lệnh `sta` trực tiếp và chuyển Tcl qua stdin. Mount workspace chỉ đọc. Không cần chạy lại bước physical design hoặc sinh lại SPEF. 
- Setup ở `max_ss_100C_1v60` với SPEF max và Liberty SS. Hold ở `min_ff_n40C_1v95` với SPEF min và Liberty FF. Liberty Sky130A HD cùng revision Open PDKs `8afc8346a57fe1ab7934ba5a6056ea8b43078e71` được ghi trong log CI. Hai file Liberty local khớp SHA-256 với bản trong PDK dùng cho GLS core. [Log CI SS](../../../G7%20Result/GDS_3/runs/wokwi/55-openroad-stapostpnr/max_ss_100C_1v60/sta.log#L3) · [Log CI FF](../../../G7%20Result/GDS_3/runs/wokwi/55-openroad-stapostpnr/min_ff_n40C_1v95/sta.log#L3)
- Giữ `clk` 40 ns, propagated clock, I/O delay 8 ns, clock transition 0,15 ns, derate sớm/muộn 0,95/1,05 và các giới hạn SDC khác. Cả sáu lượt ghi `E8_CLOCK_PROPAGATED=1`, 44 driver chưa annotate và 0 driver annotate một phần, cùng số lượng với log CI. Ba cảnh báo black box cho filler/tap cell cũng trùng log CI. [SDC cuối](../../../G7%20Result/GDS_3/runs/wokwi/final/sdc/tt_um_hust_apb_uart.sdc) · [Đối chứng](baseline.log#L7)
- CI dùng tải 0,033442 pF và SDC xuất ghi 0,0334 pF. Hai worst slack từ SDC xuất khớp chính xác số trong `metrics.json`. Với các đường ra, dùng lượt đối chứng 0,0334 pF để tính delta cùng độ chính xác với B. Ví dụ, setup CS → MISO trong báo cáo CI là 22,028711 ns và trong lượt đối chứng là 22,028854 ns. [Metrics](../../../G7%20Result/GDS_3/runs/wokwi/final/metrics.json#L219) · [Đối chứng](baseline.log#L174)

## Worst slack toàn thiết kế

| Cấu hình | Setup ở max_ss (ns) | Δ setup (ns) | Hold ở min_ff (ns) | Δ hold (ns) |
|---|---:|---:|---:|---:|
| Baseline GDS #3 và lượt đối chứng | +19.297569 | — | +0.117792 | — |
| A · Setup uncertainty 0,25 → 1,00 ns | +18.547569 | −0.750000 | +0.117792 | 0.000000 |
| B · Tải 0,0334 → 0,1000 pF trên 24 cổng ra | +19.297569 | 0.000000 | +0.117792 | 0.000000 |

Setup và hold đều có TNS = 0 ns ở hai corner đã chọn. Đường găng setup giữ `rst_n → _1393_/D` (bộ đếm BAUD `cnt[6]`) qua mạng reset và logic `soft_rst`. Đường găng hold giữ `_1235_/Q → _0976_/X → _1235_/D` (phản hồi thanh ghi `div_int[5]`). [Setup CI](../../../G7%20Result/GDS_3/runs/wokwi/55-openroad-stapostpnr/max_ss_100C_1v60/max.rpt#L7) · [Hold CI](../../../G7%20Result/GDS_3/runs/wokwi/55-openroad-stapostpnr/min_ff_n40C_1v95/min.rpt#L7) · [Đối chứng](baseline.log#L20) · [A](A.log#L20) · [B](B.log#L20)

Trong A, arrival time của setup vẫn là 21,195652 ns. Required time giảm từ 40,493221 xuống 39,743221 ns do biên uncertainty tăng 0,75 ns. Hold uncertainty vẫn là 0,25 ns và đường hold giữ nguyên. Trong B, tải bổ sung tác động lên output buffer và các đường ra. Hai đường quyết định worst slack toàn thiết kế vẫn giữ nguyên. [A, setup](A.log#L86) · [A, hold](A.log#L713) · [B, hold](B.log#L727)

## Đường ra ở biến thể B

Bảng ghi slack của đường xấu nhất tới từng cổng ra có đường timing, theo dạng **đối chứng → B (delta)**. Cổng buộc hằng được áp dụng cùng tải mới trong SDC và không sinh đường setup/hold trong `report_checks`. [B, setup outputs](B.log#L174) · [B, hold outputs](B.log#L831)

| Tín hiệu | Setup max_ss (ns) | Hold min_ff (ns) |
|---|---:|---:|
| TX `uo_out[0]` | 29.012875 → 28.643686 (-0.369189) | 8.464429 → 8.537866 (+0.073437) |
| RTS_n `uo_out[1]` | 27.984858 → 27.769115 (-0.215743) | 8.599055 → 8.747867 (+0.148812) |
| MISO `uo_out[2]` | 22.028854 → 21.682526 (-0.346328) | 8.622505 → 8.714855 (+0.092350) |
| TX done `uo_out[3]` | 28.769722 → 28.399530 (-0.370192) | 8.505980 → 8.579630 (+0.073650) |
| RX done `uo_out[4]` | 29.218735 → 28.920273 (-0.298462) | 8.530379 → 8.604037 (+0.073658) |
| Parity error `uo_out[5]` | 29.281246 → 29.008820 (-0.272426) | 8.513187 → 8.586760 (+0.073573) |
| IRQ `uo_out[6]` | 29.367823 → 29.118174 (-0.249649) | 8.478601 → 8.558372 (+0.079771) |

- **MISO, nhánh CS trực tiếp** `ui_in[2] → uo_out[2]`. Setup arrival tăng 9,721146 → 10,067473 ns, gồm 8 ns input delay. Slack giảm 0,346328 ns. Đây vẫn là đường setup có slack thấp nhất trong các đường ra. [Đối chứng](baseline.log#L470) · [B](B.log#L470)
- **MISO, nhánh dữ liệu** `_1295_/Q → uo_out[2]`. Setup slack giảm 28,780176 → 28,550642 ns (−0,229534 ns). Nhánh này quyết định hold MISO, với slack tăng 8,622505 → 8,714855 ns (+0,092350 ns). [B, setup](B.log#L511) · [B, hold](B.log#L1173)
- **RTS_n, hold**. Điểm phát của đường xấu nhất tới `uo_out[1]` chuyển từ `_1401_` (`rx_done`) sang `_1400_` (`rts_reset_hold`). Đường này vẫn có slack +8,747867 ns. Đường hold xấu nhất trong tất cả output vẫn là TX `_1277_ → uo_out[0]`. [Đối chứng](baseline.log#L1028) · [B, hold outputs](B.log#L831)
- **Slew**. Ở `max_ss`, B tăng số điểm vượt giới hạn transition **0,75 ns** của SDC từ 105 lên 119. Cả 14 điểm mới là bảy cổng từ `uo_out[0]` đến `uo_out[6]` và bảy chân X của buffer tương ứng `_1422_` đến `_1428_`. Biên vượt mới lớn nhất ở TX `uo_out[0]` là khoảng 0,0395 ns. MISO đo 0,771074 ns, vượt 0,021074 ns. Ở `min_ff` vẫn có 0 vi phạm slew. Fanout và capacitance giữ 16 và 0 ở cả hai corner. Đây là kết quả kiểm tra transition với tải giả định của B. Cả hai phép thử vẫn đạt setup/hold và baseline GDS #3 giữ nguyên. [Giới hạn SDC](B-output-load.sdc#L105) · [Đối chứng](baseline.log#L557) · [B, max_ss](B.log#L557) · [B, min_ff](B.log#L1219)

## Lệnh thực thi

Đã kiểm tra phiên bản và image digest bằng hai lệnh dưới đây.

```powershell
docker run --rm --pull=never --network none --entrypoint sta ghcr.io/librelane/librelane:3.0.14 -version
docker image inspect ghcr.io/librelane/librelane:3.0.14 --format '{{.Id}} {{json .RepoDigests}}'
```

Trong PowerShell ở thư mục dự án, gán khối Tcl bên dưới vào biến `$tcl` bằng here-string dạng `@'` … `'@`. Log của từng cấu hình ghi hai lệnh Docker đã chạy với `E8_CASE` và `E8_CORNER` cụ thể. Mẫu tương đương để tái lập một lượt là

```powershell
$root = (Get-Location).Path
$case = 'B'                     # baseline, A, B
$corner = 'max_ss_100C_1v60'     # max_ss_100C_1v60, min_ff_n40C_1v95
$tcl | docker run --rm --pull=never --network none -i `
  --mount "type=bind,source=$root,target=/work,readonly" --workdir /work `
  --env "E8_CASE=$case" --env "E8_CORNER=$corner" --entrypoint sta `
  ghcr.io/librelane/librelane:3.0.14 -no_init -no_splash -exit /dev/stdin
```

```tcl
if {[catch {
    set top tt_um_hust_apb_uart
    set final [file join /work {G7 Result} GDS_3 runs wokwi final]
    set libdir /work/build/sta/pdk/sky130A/libs.ref/sky130_fd_sc_hd/lib
    set out /work/build/sta/e8-sensitivity
    set case $::env(E8_CASE)
    set corner $::env(E8_CORNER)
    switch -- $corner {
        max_ss_100C_1v60 { set mode max; set pvt ss_100C_1v60 }
        min_ff_n40C_1v95 { set mode min; set pvt ff_n40C_1v95 }
        default { error "Unknown corner $corner" }
    }
    switch -- $case {
        baseline { set sdc [file join $final sdc $top.sdc] }
        A { set sdc [file join $out A-setup-uncertainty.sdc] }
        B { set sdc [file join $out B-output-load.sdc] }
        default { error "Unknown experiment $case" }
    }
    set lib [file join $libdir sky130_fd_sc_hd__$pvt.lib]
    set nl [file join $final nl $top.nl.v]
    set spef [file join $final spef $mode $top.$mode.spef]

    puts "E8_CASE=$case CORNER=$corner MODE=$mode"
    puts "LIBERTY=$lib"
    puts "NETLIST=$nl"
    puts "SDC=$sdc"
    puts "SPEF=$spef"
    set_cmd_units -time ns -capacitance pF -current mA -voltage V -resistance kOhm -distance um
    define_corners $corner
    read_liberty -corner $corner $lib
    read_verilog $nl
    link_design $top
    read_sdc $sdc
    read_spef -corner $corner $spef
    set clock [get_clocks clk]
    set propagated [get_property $clock is_propagated]
    puts "E8_CLOCK_PERIOD=[get_property $clock period] E8_CLOCK_PROPAGATED=$propagated"
    if {!$propagated} {error "Expected a propagated clk"}
    report_units
    report_parasitic_annotation

    set options [list -sort_by_slack -path_delay $mode -fields {slew cap input net fanout} -format full_clock_expanded -corner $corner -digits 6]
    puts "E8_WS_NS=[worst_slack -corner $corner -$mode] E8_TNS_NS=[total_negative_slack -corner $corner -$mode]"
    puts {=== GLOBAL CRITICAL PATH ===}
    report_checks {*}$options -group_path_count 1 -endpoint_path_count 1
    puts {=== WORST PATH PER TIMED OUTPUT ===}
    report_checks {*}$options -to [all_outputs] -group_path_count 64 -endpoint_path_count 1 -unique_paths_to_endpoint
    set miso [get_ports {uo_out[2]}]
    puts {=== MISO VIA CS ===}
    report_checks {*}$options -from [get_ports {ui_in[2]}] -to $miso -group_path_count 1
    puts {=== MISO VIA DATA REGISTER ===}
    report_checks {*}$options -from [get_cells _1295_] -to $miso -group_path_count 1
    puts {=== DESIGN RULE CHECKS ===}
    puts "E8_MAX_SLEW=[sta::max_slew_violation_count] E8_MAX_FANOUT=[sta::max_fanout_violation_count] E8_MAX_CAP=[sta::max_capacitance_violation_count]"
    report_check_types -max_slew -max_fanout -max_capacitance -violators -corner $corner -digits 6
    puts "E8_DONE $case $corner"
} message details]} {
    puts stderr [dict get $details -errorinfo]
    exit 1
}
```

## SHA-256 và đầu ra

Tất cả SHA-256 của các file đầu vào trong bảng khớp trước và sau thí nghiệm. Netlist và SPEF cuối khớp bản mà CI đọc trực tiếp từ bước fill/RCX. GDS được kiểm tra SHA-256 để định danh ứng viên. STA đọc netlist, SPEF, Liberty và SDC.

| File trong workspace | SHA-256 |
|---|---|
| `G7 Result/GDS_3/runs/wokwi/final/nl/tt_um_hust_apb_uart.nl.v` | `52568A59BCE63CB680049FBA503AE532DDCE494C2E044D4CDE9D163324277A4E` |
| `G7 Result/GDS_3/runs/wokwi/final/sdc/tt_um_hust_apb_uart.sdc` | `26A7AE2781CBBE0B3A64FDBD67176DD64588365478FFDD289F4F2EC102954A42` |
| `G7 Result/GDS_3/runs/wokwi/final/spef/max/tt_um_hust_apb_uart.max.spef` | `DB766E9DDFF93D623E3E54925F4A83E9B59842C399B82A6A67A678AAA25269F7` |
| `G7 Result/GDS_3/runs/wokwi/final/spef/min/tt_um_hust_apb_uart.min.spef` | `067D382533F6A6C8DCFF6B546B259532066E2DA24CE9CCD5CD34AA119F8CE92F` |
| `G7 Result/GDS_3/runs/wokwi/final/gds/tt_um_hust_apb_uart.gds` | `1B20F64E5D860E9DFE4ED878BA99791CD6FE3EE4598E50F701302CBEC256BA9D` |
| `G7 Result/GDS_3/runs/wokwi/final/metrics.json` | `6BFBFE0D9FADA265BD544FB4C73226DBD08FE0F7092EB57D634FDC0A43F2E637` |
| `build/sta/pdk/sky130A/libs.ref/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__ss_100C_1v60.lib` | `9B24F0DB3967AC67B4CAE1F74BB480FD47922D18D0ED577E3C121739B412C361` |
| `build/sta/pdk/sky130A/libs.ref/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__ff_n40C_1v95.lib` | `FB61D91C55A7F85B1989E8149D040B13BA5E7F5478F5BF0C3C16C5DA30720139` |
| `build/sta/e8-sensitivity/A-setup-uncertainty.sdc` | `43E345BA97DA4C5A97C7433C3F781C3F03E0EA792E859194EF749A7171CC8EEC` |
| `build/sta/e8-sensitivity/B-output-load.sdc` | `10DAA859CC889F174EC2C7ABA58F13164A029F460D47E18C8F5C37D641D90910` |

| File mới | Mục đích |
|---|---|
| [A-setup-uncertainty.sdc](A-setup-uncertainty.sdc) | Tăng setup uncertainty, giữ giá trị hold đã có. |
| [B-output-load.sdc](B-output-load.sdc) | Thay đúng 24 giá trị output load thành 0,1000 pF. |
| [baseline.log](baseline.log) | Đối chứng trên SDC cuối và báo cáo đường ra ở cả hai corner. |
| [A.log](A.log) | STA, đường găng, đường ra và kiểm tra giới hạn điện của A ở cả hai corner. |
| [B.log](B.log) | STA của B ở cả hai corner, gồm báo cáo output và danh sách điểm vượt slew. |
| `summary.md` | Bảng so sánh, diễn giải, lệnh chạy và hash để đưa vào hồ sơ E8. |
