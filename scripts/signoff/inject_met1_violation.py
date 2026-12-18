#!/usr/bin/env python3
# inject_met1_violation.py <vào.gds> <ra.gds>: tạo bản sao GDS có một lỗi DRC biết trước, để tự kiểm DRC (bước g9).
# Chèn một hình met1 (lớp 68/20) 0,05 × 0,05 µm cách góc dưới trái của top cell 5 µm. Luật met1 của sky130:
# rộng tối thiểu 0,14 µm, diện tích tối thiểu 0,083 µm², nên Magic DRC và KLayout BEOL phải báo lỗi.
# Chạy bằng python của môi trường signoff (có module klayout).
import sys

import klayout.db as db

src, dst = sys.argv[1], sys.argv[2]
ly = db.Layout()
ly.read(src)
top = ly.top_cell()
met1 = ly.layer(68, 20)
b = top.bbox()
x = b.left + int(5 / ly.dbu)
y = b.bottom + int(5 / ly.dbu)
size = int(0.05 / ly.dbu)
top.shapes(met1).insert(db.Box(x, y, x + size, y + size))
ly.write(dst)
print(f"met1 0.05x0.05 um tai ({x * ly.dbu:.2f}, {y * ly.dbu:.2f}) um trong {top.name}")
