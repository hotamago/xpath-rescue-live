#!/usr/bin/env bash
# APT, locale, timezone, hostname, chặn snap, preseed debconf.
. /xpath-src/chroot/lib.sh
step "APT & nền hệ thống"

# Không cho service tự khởi động trong chroot
printf '#!/bin/sh\nexit 101\n' > /usr/sbin/policy-rc.d
chmod 755 /usr/sbin/policy-rc.d

write_sources "$BUILD_MIRROR" "$BUILD_MIRROR"

# Cấu hình chỉ dùng khi build (xoá ở 90-cleanup)
cat > /etc/apt/apt.conf.d/99xpath-build <<'EOF'
APT::Install-Recommends "false";
APT::Install-Suggests "false";
Acquire::Retries "5";
Acquire::http::Timeout "30";
Binary::apt::APT::Keep-Downloaded-Packages "true";
APT::Keep-Downloaded-Packages "true";
Dpkg::Use-Pty "0";
EOF

# Không snap: chặn snapd vĩnh viễn (Firefox lấy bản .deb của Mozilla)
cat > /etc/apt/preferences.d/no-snap.pref <<'EOF'
# XPath Rescue không dùng snap
Package: snapd
Pin: release a=*
Pin-Priority: -10
EOF

apt_update
apt_install apt-utils debconf-utils locales tzdata

# Locale + timezone + hostname
locale-gen "$LIVE_LOCALE" $EXTRA_LOCALES
update-locale LANG="$LIVE_LOCALE"
ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime
echo "$TIMEZONE" > /etc/timezone
echo "$LIVE_HOSTNAME" > /etc/hostname
cat > /etc/hosts <<EOF
127.0.0.1   localhost
127.0.1.1   $LIVE_HOSTNAME
::1         localhost ip6-localhost ip6-loopback
ff02::1     ip6-allnodes
ff02::2     ip6-allrouters
EOF

# Trả lời trước các câu hỏi debconf
debconf-set-selections <<EOF
keyboard-configuration keyboard-configuration/layoutcode string $KEYBOARD_LAYOUT
keyboard-configuration keyboard-configuration/xkb-keymap select $KEYBOARD_LAYOUT
console-setup console-setup/charmap47 select UTF-8
wireshark-common wireshark-common/install-setuid boolean true
iperf3 iperf3/start_daemon boolean false
macchanger macchanger/automatically_run boolean false
EOF

retry apt-get "${APT_FLAGS[@]}" dist-upgrade
ok "APT sẵn sàng ($BUILD_MIRROR)"
