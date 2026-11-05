#!/usr/bin/env bash
# GNOME 50 (phiên Ubuntu), không snap, không recommends thừa.
. /xpath-src/chroot/lib.sh
step "Desktop GNOME"

apt_update
install_lists "$SRC/config/packages/10-desktop.list"

# Không cần trình cài đặt / báo lỗi / thu thập dữ liệu trên USB cứu hộ
for p in gnome-initial-setup apport apport-gtk whoopsie ubuntu-report ubuntu-insights \
         popularity-contest snapd cloud-init kdump-tools unattended-upgrades; do
  if dpkg -s "$p" >/dev/null 2>&1; then apt-get purge -y "$p" || true; fi
done
ok "GNOME $(dpkg-query -W -f='${Version}' gnome-shell)"
