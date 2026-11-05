# shellcheck shell=bash
# Sinh out/ventoy-kit/: chép thư mục "ventoy" trong đó vào gốc USB Ventoy để
# menu Ventoy dùng theme XPath (+ icon theo loại ISO, persistence cho XPath Rescue).
# Dùng biến của build.sh: BRAND, OUT_DIR, SRC_DIR.

make_ventoy_kit() {
  local iso_name=$1 kit="$OUT_DIR/ventoy-kit" t c
  rm -rf "$kit"
  mkdir -p "$kit/ventoy/theme"
  cp -r "$BRAND/grub/xpath" "$kit/ventoy/theme/"
  t="$kit/ventoy/theme/xpath"

  # Class mặc định của Ventoy dùng icon đĩa
  for c in vtoyiso vtoywim vtoyefi vtoyimg vtoyvhd vtoyvtoy; do
    cp "$t/icons/iso.png" "$t/icons/$c.png"
  done
  # Phím tắt của Ventoy thay cho phím của GRUB
  sed -i \
    -e 's|text = "↑ ↓  chọn.*"|text = "↑ ↓  chọn     Enter  khởi động     F2  duyệt file     F4  ổ cứng     F5  công cụ"|' \
    -e 's|text = "Tự khởi động sau %d giây"|text = "Tự chọn sau %d giây"|' \
    "$t/theme.txt"
  sed "s|@ISO_NAME@|$iso_name|" "$SRC_DIR/iso/ventoy.json" > "$kit/ventoy/ventoy.json"

  cat > "$kit/HUONG-DAN.txt" <<EOF
Ventoy kit — theme XPath cho USB Ventoy
=======================================
1. Cài Ventoy lên USB (Ventoy2Disk, hoặc lệnh xpath-ventoy trong XPath Rescue).
2. Chép thư mục "ventoy" ở đây vào GỐC phân vùng Ventoy (cùng chỗ với các file ISO).
3. Chép $iso_name và các ISO khác (Windows, Ubuntu…) vào USB.
4. (Tuỳ chọn) Lưu thay đổi cho XPath Rescue: tạo file xpath-persistence.dat ở gốc USB
     sudo /opt/ventoy/CreatePersistentImg.sh -s 8192 -l casper-rw -o xpath-persistence.dat
   Khi boot, Ventoy hỏi chọn file persistence hay chạy không lưu.
Đổi tên ISO thì sửa lại "image" trong ventoy/ventoy.json.
EOF
  ok "Ventoy kit: $kit"
}
