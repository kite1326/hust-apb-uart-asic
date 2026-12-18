| G9 | Công cụ sign-off trên máy | INFO | Magic 8.3.678, KLayout 0.30.4 (có Ruby), Netgen 1.5.336, tt-support-tools 21568ef, PDK precheck 0536d02d; GDS sha256 1b20f64e5d860e9d |
| G9 | Precheck Tiny Tapeout trên máy (Magic DRC + KLayout DRC) | PASS | 17/17 mục đạt; Magic DRC COUNT 0; 8 report KLayout, tổng 0 marker |
| G9 | Tự kiểm DRC: GDS chèn met1 0,05 µm phải FAIL | PASS | FAIL đúng như mong đợi: Magic DRC 5 lỗi, KLayout BEOL 3 marker |
| G9 | LVS trên máy: SPICE trích từ GDS ≡ pnl.v (Magic + Netgen) | PASS | Circuits match uniquely; 1105 device, 1127 net mỗi bên |
| G9 | Tự kiểm LVS: pnl.v đổi một ô and2 thành or2 phải FAIL | PASS | FAIL đúng như mong đợi: Netlists do not match (ô _0658_) |
| G9 | Antenna trên máy (Magic antennacheck trên GDS) | PASS | 0 vi phạm; hơn 3500 cổng được phân tích (Magic in tiến độ theo bước 100) |
