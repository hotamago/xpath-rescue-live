#!/usr/bin/env bash
# Hệ thống lõi, casper (live boot), kernel + firmware.
. /xpath-src/chroot/lib.sh
step "Hệ thống lõi + kernel"

apt_update
install_lists "$SRC/config/packages/00-base.list"

# Kernel cài SAU casper/initramfs-tools để initrd có sẵn hook live-boot
apt_install "$KERNEL_PACKAGE"
kver=$(dpkg-query -W -f='${Depends}' "$KERNEL_PACKAGE" | grep -oE 'linux-image-[0-9][^ ,]*' | head -n1 | sed 's/linux-image-//')
if [ -n "$kver" ] && pkg_available "linux-modules-extra-$kver"; then
  apt_install "linux-modules-extra-$kver"
fi

# Live ISO dùng initramfs-tools (casper), không dùng dracut
if dpkg -s dracut >/dev/null 2>&1; then
  apt-get purge -y dracut dracut-core || true
fi
dpkg -s initramfs-tools >/dev/null || die "initramfs-tools chưa được cài"
ok "Kernel: ${kver:-?}"
