# shellcheck shell=bash
# Sinh out/ventoy-kit/: nội dung chép vào GỐC phân vùng Ventoy để menu Ventoy dùng theme
# XPath (+ icon theo loại ISO, tên tiếng Việt, persistence, bỏ kiểm tra TPM/tài khoản MS
# khi cài Windows 11). make-usb.ps1 dùng kit này; chép tay cũng được (xem HUONG-DAN.txt).
# Dùng biến của build.sh: BRAND, OUT_DIR, SRC_DIR, DISTRO_VERSION.

make_ventoy_kit() {
  local iso_name=$1 kit="$OUT_DIR/ventoy-kit" t c
  rm -rf "$kit"
  mkdir -p "$kit/ventoy/theme" "$kit/XPath" "$kit/Windows" "$kit/Linux" "$kit/Drivers"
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
  # ventoy.json mẫu: ISO XPath nằm trong thư mục XPath/ (make-usb.ps1 sinh lại bản đầy đủ)
  sed -e "s|@ISO_NAME@|$iso_name|g" -e "s|@VERSION@|$DISTRO_VERSION|g" \
    "$SRC_DIR/iso/ventoy.json" > "$kit/ventoy/ventoy.json"

  # Icon + nhãn khi cắm USB vào Windows
  cp "$BRAND/icon/xpath.ico" "$kit/xpath.ico"
  printf '[autorun]\r\nicon=xpath.ico\r\nlabel=XPath Rescue\r\n' > "$kit/autorun.inf"
  cp "$SRC_DIR/iso/drivers-readme.txt" "$kit/Drivers/DOC-TRUOC.txt"

  cat > "$kit/HUONG-DAN.txt" <<EOF
Ventoy kit — XPath Rescue
=========================
Tự động (Windows):  .\\make-usb.ps1   (cài Ventoy + chép ISO + persistence + vùng dữ liệu)

Chép tay:
1. Cài Ventoy lên USB (Ventoy2Disk, hoặc lệnh xpath-ventoy trong XPath Rescue).
2. Chép toàn bộ nội dung kit này vào GỐC phân vùng Ventoy.
3. Chép $iso_name vào XPath/, Windows ISO vào Windows/, Ubuntu… vào Linux/.
4. (Tuỳ chọn) Lưu thay đổi cho XPath Rescue: tạo XPath/xpath-persistence.dat
     sudo /opt/ventoy/CreatePersistentImg.sh -s 8192 -l casper-rw -o xpath-persistence.dat
   Khi boot, Ventoy hỏi chọn file persistence hay chạy không lưu.
Đổi tên ISO thì sửa lại các mục "image" trong ventoy/ventoy.json.
EOF
  ok "Ventoy kit: $kit"
}
