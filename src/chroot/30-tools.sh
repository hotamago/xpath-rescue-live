#!/usr/bin/env bash
# Bộ công cụ cứu hộ từ repo Ubuntu: ổ đĩa, mạng, hệ thống, CLI, dev, container.
. /xpath-src/chroot/lib.sh
step "Công cụ cứu hộ (repo Ubuntu)"

apt_update
lists=("$SRC"/config/packages/{20-disk,30-network,40-system,50-cli-dev}.list)
is_true "$INSTALL_PODMAN" && lists+=("$SRC/config/packages/60-podman.list")
install_lists "${lists[@]}"

# Tên lệnh quen thuộc (Debian đổi tên do trùng)
link_cmd() { [ -x "/usr/bin/$2" ] && [ ! -e "/usr/local/bin/$1" ] && ln -s "/usr/bin/$2" "/usr/local/bin/$1" || true; }
link_cmd bat batcat
link_cmd fd fdfind
link_cmd dust du-dust

# Cứu hộ an toàn: không tự lắp ráp RAID của máy đang cứu (dùng: sudo mdadm --assemble --scan)
if [ -f /etc/mdadm/mdadm.conf ] && ! grep -q '^AUTO' /etc/mdadm/mdadm.conf; then
  printf '\n# XPath Rescue: không tự assemble RAID của máy đang cứu hộ\nAUTO -all\n' >> /etc/mdadm/mdadm.conf
fi
ok "Đã cài bộ công cụ"
