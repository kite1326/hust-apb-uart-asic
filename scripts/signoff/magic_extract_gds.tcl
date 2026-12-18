# magic_extract_gds.tcl: trích xuất mạch (SPICE) từ file GDS của GDS #3 để chạy LVS bằng Netgen.
# Gọi: magic -dnull -noconsole -rcfile <PDK>/libs.tech/magic/sky130A.magicrc magic_extract_gds.tcl
# Biến môi trường: GDS (file .gds), TOP (tên cell top), OUT (file .spice ghi ra). Chạy trong thư mục làm việc riêng vì Magic ghi *.ext tại chỗ.
# Khác CI: LibreLane trích từ DEF (MAGIC_EXT_USE_GDS = False); ở đây trích từ chính GDS sẽ nộp.
gds readonly true
gds rescale false
gds read $::env(GDS)
load $::env(TOP)
select top cell
extract do local
extract no capacitance
extract no coupling
extract no resistance
extract all
ext2spice lvs
ext2spice -o $::env(OUT)
quit -noprompt
