#!/usr/bin/env bash
# Tuỳ chọn: cấu hình riêng của người build, không commit (src/config/private/ nằm trong .gitignore).
# Mặc định không có thư mục đó -> bỏ qua.
#
#   private/home/     chép vào home người dùng live, giữ quyền từng file (ví dụ 600 cho file có khoá API).
#                     Unit trong home/.config/systemd/user có WantedBy=default.target được bật sẵn.
#   private/setup.sh  chạy cuối cùng bằng root trong chroot, có sẵn hàm của lib.sh (as_user, UHOME…).
#
# Mọi thứ ở đây nằm trong ISO: ai có ISO hoặc USB cũng đọc được.
. /xpath-src/chroot/lib.sh

P=/xpath-src/config/private
if [ ! -d "$P" ]; then
  log "Bỏ qua cấu hình riêng (không có src/config/private)"
  exit 0
fi

step "Cấu hình riêng (src/config/private)"
id "$LIVE_USER" >/dev/null 2>&1 || die "Chưa có người dùng $LIVE_USER (stage 50-user chưa chạy?)"

if [ -d "$P/home" ]; then
  home_mode=$(stat -c %a "$UHOME")
  cp -a --no-preserve=ownership "$P/home/." "$UHOME/"
  chmod "$home_mode" "$UHOME"
  (cd "$P/home" && find . -mindepth 1 -printf '%P\0') | while IFS= read -r -d '' f; do
    chown -h "$LIVE_USER:$LIVE_USER" "$UHOME/$f"
  done
  ok "home: $(cd "$P/home" && find . -type f | wc -l) tệp"

  for unit in "$P"/home/.config/systemd/user/*.service; do
    [ -f "$unit" ] || continue
    grep -qx 'WantedBy=default.target' "$unit" || continue
    name=$(basename "$unit")
    as_user "mkdir -p ~/.config/systemd/user/default.target.wants && ln -sfn ../$name ~/.config/systemd/user/default.target.wants/$name"
    ok "bật sẵn $name"
  done
fi

if [ -f "$P/setup.sh" ]; then
  ( . "$P/setup.sh" ) || die "private/setup.sh lỗi"
  ok "setup.sh"
fi
