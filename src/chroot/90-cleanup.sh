#!/usr/bin/env bash
# Tải shim/grub ký số cho bước làm ISO, trả sources APT về mirror chuẩn, dọn rác.
. /xpath-src/chroot/lib.sh
step "Chuẩn bị file boot ký số (Secure Boot)"
apt_update
rm -rf "$XPATH_DL/boot"; mkdir -p "$XPATH_DL/boot"
(cd "$XPATH_DL/boot" && retry apt-get download -q shim-signed grub-efi-amd64-signed)
ls -1 "$XPATH_DL/boot"

step "Dọn dẹp rootfs"
apt-get autoremove -y --purge
write_sources "$FINAL_MIRROR" "$SECURITY_MIRROR"
rm -f /etc/apt/apt.conf.d/99xpath-build /usr/sbin/policy-rc.d
rm -rf /var/lib/apt/lists/* /var/cache/apt/*.bin
rm -rf /var/cache/debconf/*-old /var/lib/dpkg/*-old
rm -rf /root/.cache /root/.wget-hsts /root/.bash_history "$UHOME"/.bash_history "$UHOME"/.zsh_history "$UHOME"/.wget-hsts
find "$UHOME" -maxdepth 1 -name '.sudo_as_admin_successful' -delete
rm -f /etc/ssh/ssh_host_*
: > /etc/machine-id
rm -f /var/lib/dbus/machine-id /var/lib/systemd/random-seed
find /var/log -type f \( -name '*.gz' -o -name '*.[0-9]' -o -name '*.old' \) -delete
find /var/log -type f -exec truncate -s 0 {} +
rm -rf /var/crash/* /var/backups/*.gz
ok "Rootfs sạch: $(du -sh --exclude=/proc --exclude=/sys --exclude=/dev --exclude=/run --exclude=/tmp --exclude=/xpath-src --exclude=/xpath-branding --exclude=/var/cache/apt/archives --exclude=/var/cache/xpath-dl / 2>/dev/null | cut -f1)"
