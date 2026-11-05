#!/usr/bin/env bash
# Nhận diện XPath: hình nền, logo, icon, Plymouth boot splash, os-release.
. /xpath-src/chroot/lib.sh
step "Branding"

# Hình nền + đăng ký với GNOME Settings > Appearance
install -D -m 644 "$BRAND/wallpaper/xpath-peak.jpg" /usr/share/backgrounds/xpath/xpath-peak.jpg
install -D -m 644 /dev/stdin /usr/share/gnome-background-properties/xpath-wallpapers.xml <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE wallpapers SYSTEM "gnome-wp-list.dtd">
<wallpapers>
  <wallpaper deleted="false">
    <name>XPath Peak</name>
    <filename>/usr/share/backgrounds/xpath/xpath-peak.jpg</filename>
    <filename-dark>/usr/share/backgrounds/xpath/xpath-peak.jpg</filename-dark>
    <options>zoom</options>
    <shade_type>solid</shade_type>
    <pcolor>#241040</pcolor>
    <scolor>#0b0616</scolor>
  </wallpaper>
</wallpapers>
EOF

# Logo / icon
install -d -m 755 "$SHARE/branding"
cp "$BRAND"/logo/*.png "$SHARE/branding/"
cp "$BRAND/icon/xpath-app-512.png" "$SHARE/branding/xpath-app.png"
cp "$BRAND/fastfetch/logo.txt" "$SHARE/branding/fastfetch-logo.txt"
chmod 644 "$SHARE"/branding/*
for sz in 16 24 32 48 64 128 256 512; do
  install -D -m 644 "$BRAND/icon/xpath-app-$sz.png" "/usr/share/icons/hicolor/${sz}x${sz}/apps/xpath-logo.png"
done
gtk-update-icon-cache -qf /usr/share/icons/hicolor || true

# Plymouth: dựa trên theme two-step "spinner" của Ubuntu, thay watermark = logo XPath
pdir=/usr/share/plymouth/themes/xpath
rm -rf "$pdir"
cp -r /usr/share/plymouth/themes/spinner "$pdir"
rm -f "$pdir/spinner.plymouth"
cp "$BRAND/plymouth/watermark.png" "$pdir/watermark.png"
cat > "$pdir/xpath.plymouth" <<EOF
[Plymouth Theme]
Name=$DISTRO_NAME
Description=$DISTRO_NAME boot splash
ModuleName=two-step

[two-step]
Font=Ubuntu Sans 12
TitleFont=Ubuntu Sans Light 28
ImageDir=$pdir
DialogHorizontalAlignment=.5
DialogVerticalAlignment=.382
TitleHorizontalAlignment=.5
TitleVerticalAlignment=.382
HorizontalAlignment=.5
VerticalAlignment=.72
WatermarkHorizontalAlignment=.5
WatermarkVerticalAlignment=.45
Transition=none
TransitionDuration=0.0
BackgroundStartColor=0x24103f
BackgroundEndColor=0x0a0514
ProgressBarBackgroundColor=0x4b2f73
ProgressBarForegroundColor=0xc4a7ff
MessageBelowAnimation=true

[boot-up]
UseEndAnimation=false
UseFirmwareBackground=false

[shutdown]
UseEndAnimation=false
UseFirmwareBackground=false

[reboot]
UseEndAnimation=false
UseFirmwareBackground=false

[updates]
SuppressMessages=true
ProgressBarShowPercentComplete=true
UseProgressBar=true
Title=Đang cập nhật…
SubTitle=Đừng tắt máy

[system-upgrade]
SuppressMessages=true
ProgressBarShowPercentComplete=true
UseProgressBar=true
Title=Đang nâng cấp hệ thống…
SubTitle=Đừng tắt máy

[firmware-upgrade]
SuppressMessages=true
ProgressBarShowPercentComplete=true
UseProgressBar=true
Title=Đang cập nhật firmware…
SubTitle=Đừng tắt máy
EOF
update-alternatives --install /usr/share/plymouth/themes/default.plymouth default.plymouth "$pdir/xpath.plymouth" 300
update-alternatives --set default.plymouth "$pdir/xpath.plymouth"
install -d /etc/plymouth
printf '[Daemon]\nTheme=xpath\nShowDelay=0\n' > /etc/plymouth/plymouthd.conf

# os-release: giữ ID=ubuntu (tương thích phần mềm), đổi tên hiển thị + logo
osr=/usr/lib/os-release
sed -i -e "s|^PRETTY_NAME=.*|PRETTY_NAME=\"$DISTRO_NAME $DISTRO_VERSION ($UBUNTU_VERSION_LABEL)\"|" "$osr"
grep -q '^LOGO=' "$osr" && sed -i 's|^LOGO=.*|LOGO=xpath-logo|' "$osr" || echo 'LOGO=xpath-logo' >> "$osr"
grep -q '^VARIANT=' "$osr" || echo "VARIANT=\"$DISTRO_NAME\"" >> "$osr"
grep -q '^VARIANT_ID=' "$osr" || echo "VARIANT_ID=$DISTRO_ID" >> "$osr"

# Màn hình console
printf '%s %s \\n \\l\n\n' "$DISTRO_NAME" "$DISTRO_VERSION" > /etc/issue
printf '%s %s\n' "$DISTRO_NAME" "$DISTRO_VERSION" > /etc/issue.net
rm -f /etc/update-motd.d/10-help-text /etc/update-motd.d/50-motd-news /etc/update-motd.d/91-contract-ua-esm-status 2>/dev/null || true
ok "Branding xong"
