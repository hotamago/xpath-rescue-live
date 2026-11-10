#!/usr/bin/env bash
# Tối ưu cho live USB: service, zram, sysctl, casper, an toàn dữ liệu,
# rồi dựng initramfs (kèm UUID để casper nhận đúng USB).
. /xpath-src/chroot/lib.sh
step "Tối ưu hệ thống live"

install -d -m 755 /etc/xpath
cat > /etc/xpath/xpath.conf <<EOF
DISTRO_NAME="$DISTRO_NAME"
DISTRO_ID="$DISTRO_ID"
DISTRO_VERSION="$DISTRO_VERSION"
LIVE_USER="$LIVE_USER"
SUDO_NOPASSWD="$SUDO_NOPASSWD"
EOF

# casper: tên user/host cố định (FLAVOUR khác rỗng để casper không tự đổi tên)
cat > /etc/casper.conf <<EOF
export USERNAME="$LIVE_USER"
export USERFULLNAME="$LIVE_USER_FULLNAME"
export HOST="$LIVE_HOSTNAME"
export BUILD_SYSTEM="Ubuntu"
export FLAVOUR="$DISTRO_NAME"
EOF

# Không tự swapon phân vùng swap trên ổ của máy đang cứu hộ (đã có zram)
swap_script=/usr/share/initramfs-tools/scripts/casper-bottom/13swap
if ! dpkg-divert --list "$swap_script" | grep -q xpath; then
  install -d /usr/share/xpath/diverted
  dpkg-divert --local --rename --divert /usr/share/xpath/diverted/casper-13swap --add "$swap_script"
fi
cat > "$swap_script" <<'EOF'
#!/bin/sh
# XPath Rescue: KHÔNG tự bật swap trên ổ đĩa của máy đang cứu (an toàn dữ liệu).
# Cần thì bật tay: sudo swapon /dev/sdXN
PREREQ=""
case $1 in prereqs) echo "$PREREQ"; exit 0 ;; esac
exit 0
EOF
chmod 755 "$swap_script"

# Polkit không hỏi mật khẩu cho nhóm sudo (GParted, Disks…) nếu SUDO_NOPASSWD=true
if is_true "$SUDO_NOPASSWD"; then
  install -D -m 644 /dev/stdin /etc/polkit-1/rules.d/49-xpath-nopasswd.rules <<'EOF'
// XPath Rescue: thành viên nhóm sudo không cần nhập mật khẩu cho tác vụ quản trị
polkit.addRule(function (action, subject) {
    if (subject.isInGroup("sudo") && subject.local && subject.active) {
        return polkit.Result.YES;
    }
});
EOF
else
  rm -f /etc/polkit-1/rules.d/49-xpath-nopasswd.rules
fi

# zram swap (RAM nén) — máy yếu RAM vẫn chạy mượt
cat > /etc/systemd/zram-generator.conf <<'EOF'
[zram0]
zram-size = min(ram / 2, 8192)
compression-algorithm = zstd
swap-priority = 100
EOF
cat > /etc/sysctl.d/90-xpath.conf <<'EOF'
# zram: ưu tiên swap nén trong RAM
vm.swappiness = 180
vm.watermark_boost_factor = 0
vm.watermark_scale_factor = 125
vm.page-cluster = 0
# Gom ghi đĩa lâu hơn (15 s/60 s thay vì 5 s/30 s): persistence trên USB đỡ ghi vụn
vm.dirty_writeback_centisecs = 1500
vm.dirty_expire_centisecs = 6000
# Bật Magic SysRq (cứu máy treo: Alt+SysRq+REISUB)
kernel.sysrq = 1
EOF
install -d /etc/systemd/journald.conf.d
printf '[Journal]\nStorage=volatile\nRuntimeMaxUse=64M\n' > /etc/systemd/journald.conf.d/90-xpath.conf

# Service: bật cái cần, tắt cái làm chậm boot / không hợp USB live
systemctl enable xpath-live-user.service
for u in NetworkManager-wait-online.service systemd-networkd-wait-online.service \
         apt-daily.timer apt-daily-upgrade.timer man-db.timer motd-news.timer fwupd-refresh.timer \
         e2scrub_all.timer fstrim.timer dpkg-db-backup.timer \
         ssh.service ssh.socket tailscaled.service clamav-freshclam.service clamav-daemon.service \
         smartmontools.service smartd.service iperf3.service rsync.service \
         unattended-upgrades.service mdmonitor.service mdcheck_start.timer mdcheck_continue.timer \
         mdmonitor-oneshot.timer zfs-zed.service; do
  systemctl disable "$u" >/dev/null 2>&1 || true
done
systemctl mask packagekit.service packagekit-offline-update.service >/dev/null 2>&1 || true
# casper-md5check đọc lại toàn bộ ISO mỗi lần boot (chậm trên USB) -> tắt; muốn kiểm tra
# thủ công: cd /cdrom && md5sum -c md5sum.txt
systemctl mask casper-md5check.service >/dev/null 2>&1 || true

# update-notifier (báo cập nhật / bản Ubuntu mới / livepatch / crash): vô nghĩa trên USB live,
# chỉ tốn RAM và bật thông báo -> tắt autostart + các path unit của user
rm -f /etc/xdg/autostart/update-notifier.desktop
for u in update-notifier-crash.path update-notifier-release.path update-notifier-livepatch.path; do
  systemctl --global mask "$u" >/dev/null 2>&1 || true
done
# ~/.cache trên RAM: cache của Zen, thumbnail, fontconfig… không ghi xuống USB (persistence trên
# USB rẻ ghi ngẫu nhiên rất chậm -> app đứng hình chờ đĩa). Mất khi tắt máy cũng không sao.
cachedir="/home/$LIVE_USER/.cache"
cacheunit=$(systemd-escape -p --suffix=mount "$cachedir")
cat > "/etc/systemd/system/$cacheunit" <<EOF
[Unit]
Description=Cache người dùng trên RAM (giảm ghi USB)
DefaultDependencies=no
Conflicts=umount.target
Before=local-fs.target umount.target

[Mount]
What=tmpfs
Where=$cachedir
Type=tmpfs
Options=rw,nosuid,nodev,noatime,mode=0700,uid=$(id -u "$LIVE_USER"),gid=$(id -g "$LIVE_USER"),size=25%

[Install]
WantedBy=local-fs.target
EOF
systemctl enable "$cacheunit"
# Chỉ mục file (localsearch/tracker) rất nặng CPU trên phiên live → tắt
for u in localsearch-3.service tracker-miner-fs-3.service; do
  systemctl --global mask "$u" >/dev/null 2>&1 || true
done
# ssh: tự sinh host key khi được bật (host key bị xoá lúc dọn dẹp)
install -d /etc/systemd/system/ssh.service.d
# (đặt lại danh sách ExecStartPre: unit gốc chạy "sshd -t" trước, sẽ lỗi khi chưa có key)
printf '[Service]\nExecStartPre=\nExecStartPre=/usr/bin/ssh-keygen -A\nExecStartPre=/usr/sbin/sshd -t\n' \
  > /etc/systemd/system/ssh.service.d/xpath-hostkeys.conf

# -----------------------------------------------------------------------------
step "initramfs (casper + Plymouth XPath)"
kver=$(find /boot -maxdepth 1 -name 'vmlinuz-*' -printf '%f\n' | sed 's/^vmlinuz-//' | sort -V | tail -n1)
[ -n "$kver" ] || die "Không thấy kernel"
CASPER_GENERATE_UUID=1 update-initramfs -c -k "$kver" 2>/dev/null || CASPER_GENERATE_UUID=1 update-initramfs -u -k "$kver"
tmp=$(mktemp -d)
unmkinitramfs "/boot/initrd.img-$kver" "$tmp"
uuidf=$(find "$tmp" -path '*/conf/uuid.conf' | head -n1)
[ -n "$uuidf" ] || die "initrd không có conf/uuid.conf (CASPER_GENERATE_UUID không hiệu lực?)"
cp "$uuidf" /etc/xpath/casper-uuid
grep -rqs 'xpath' "$tmp"/*/usr/share/plymouth/themes/default.plymouth "$tmp"/usr/share/plymouth/themes/default.plymouth 2>/dev/null \
  || warn "initrd có thể chưa chứa theme Plymouth xpath"
rm -rf "$tmp"
ok "initrd $kver, casper uuid $(cat /etc/xpath/casper-uuid)"
