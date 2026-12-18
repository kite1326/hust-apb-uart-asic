# magic_antenna_gds.tcl: kiểm tra antenna trên GDS của GDS #3 bằng Magic (quy trình như libs.tech/magic/check_antenna.py của PDK).
# Biến môi trường: GDS, TOP. Chạy trong thư mục làm việc riêng (Magic ghi *.ext tại chỗ).
# Khác CI: LibreLane kiểm antenna bằng OpenROAD check_antennas trên DEF; Magic dùng luật antenna trong sky130A.tech.
gds readonly true
gds rescale false
gds read $::env(GDS)
load $::env(TOP) -dereference
select top cell
extract do local
extract no all
extract all
# Đánh dấu (feedback) có từ trước antennacheck là cảnh báo trích xuất; phần tăng thêm sau antennacheck mới là vi phạm antenna.
set n0 [feedback count]
puts "FEEDBACK_BEFORE_ANTENNA $n0"
antennacheck
set n1 [feedback count]
puts "FEEDBACK_AFTER_ANTENNA $n1"
puts "ANTENNA_VIOLATIONS [expr {$n1 - $n0}]"
for {set i 1} {$i <= $n1} {incr i} { feedback find $i; puts "FEEDBACK $i: [feedback why]" }
quit -noprompt
