#!/usr/bin/env bash
# Cấu hình GNOME: autologin, mặc định dconf (theme, dock, extension, phím tắt),
# dock yêu thích, thư mục ứng dụng, launcher riêng.
. /xpath-src/chroot/lib.sh
step "Cấu hình GNOME"

install_tree "$OVERLAY/rootfs" /
render /etc/dconf/db/local.d/00-xpath
render /etc/gdm3/custom.conf
chmod 0440 /etc/sudoers.d/* 2>/dev/null || true

# Tìm desktop-id thật (tên file .desktop thay đổi giữa các bản)
find_app() {
  local pat f
  for pat in "$@"; do
    f=$(find /usr/share/applications "$UHOME/.local/share/applications" -maxdepth 1 -iname "$pat" 2>/dev/null | sort | head -n1)
    [ -n "$f" ] && { basename "$f"; return 0; }
  done
  return 1
}
# gv_list <id...> — in danh sách GVariant ['a', 'b'] chỉ gồm app tồn tại
gv_list() {
  local out=() pat id
  for pat in "$@"; do
    IFS='|' read -ra alts <<<"$pat"
    id=$(find_app "${alts[@]}") && out+=("'$id'")
  done
  (IFS=,; echo "[${out[*]}]") | sed "s/','/', '/g"
}

favorites=$(gv_list 'zen.desktop|firefox.desktop|google-chrome.desktop' 'org.gnome.Nautilus.desktop' 'org.gnome.Ptyxis.desktop' \
  'dev.zed.Zed.desktop|zed.desktop' 'gparted.desktop|*GParted*.desktop' 'org.gnome.DiskUtility.desktop' \
  'net.nokyan.Resources.desktop' '*sniffnet*.desktop' 'rustdesk.desktop' '*localsend*.desktop' \
  'org.telegram.desktop.desktop' 'xpath-ventoy.desktop' 'org.gnome.Settings.desktop')

ext_enabled=()
while read -r e; do
  uuid=${e#\?}; uuid=${uuid%% *}
  [ -d "/usr/share/gnome-shell/extensions/$uuid" ] && ext_enabled+=("'$uuid'")
done < <(read_list "$SRC/config/gnome-extensions.list")
# Extension có sẵn trong gói / overlay
for uuid in user-theme@gnome-shell-extensions.gcampax.github.com tiling-assistant@ubuntu.com \
            ubuntu-appindicators@ubuntu.com web-search-provider@ubuntu.com \
            dash-iconsize-fix@hotamago xpath-ssh@hotamago; do
  [ -d "/usr/share/gnome-shell/extensions/$uuid" ] && ext_enabled+=("'$uuid'")
done
extensions="[$(IFS=,; echo "${ext_enabled[*]}" | sed "s/','/', '/g")]"
have_ext() { [ -d "/usr/share/gnome-shell/extensions/$1" ]; }

# Phiên "ubuntu" ép bật vài extension -> tắt bằng disabled-extensions.
# Ubuntu Dock chỉ tắt khi đã có dash2dock-lite thay thế.
ext_disabled=("'ding@rastersoft.com'" "'snapd-prompting@canonical.com'" "'snapd-search-provider@canonical.com'")
have_ext dash2dock-lite@icedman.github.com && ext_disabled+=("'ubuntu-dock@ubuntu.com'")
disabled="[$(IFS=,; echo "${ext_disabled[*]}" | sed "s/','/', '/g")]"

# Thanh trên: [logo] [1 +] [giờ] ...... [Vitals] ...... [clipboard][vi][⚙]
left="'Space Bar', 'activities', 'dateMenu'"
have_ext logomenu@aryan_k && left="'LogoMenu', $left"

cat > /etc/dconf/db/local.d/01-xpath-generated <<EOF
# Sinh tự động bởi 60-gnome.sh
[org/gnome/shell]
favorite-apps=$favorites
enabled-extensions=$extensions
disabled-extensions=$disabled

[org/gnome/shell/extensions/top-bar-organizer]
left-box-order=[$left]
center-box-order=['vitalsMenu']
right-box-order=['clipboardIndicator', 'screenRecording', 'screenSharing', 'dwellClick', 'a11y', 'keyboard', 'quickSettings']

[org/gnome/desktop/app-folders]
folder-children=['xpath-disk', 'xpath-net', 'xpath-sys', 'xpath-dev', 'Utilities']

[org/gnome/desktop/app-folders/folders/xpath-disk]
name='Ổ đĩa & Dữ liệu'
apps=$(gv_list 'gparted.desktop|*GParted*.desktop' 'org.gnome.DiskUtility.desktop' 'mintstick.desktop' \
  'mintstick-format.desktop' 'org.gnome.baobab.desktop' \
  '*gsmartcontrol*.desktop' '*ddrescueview*.desktop' '*timeshift*.desktop' 'xpath-ventoy.desktop' \
  '*clamtk*.desktop' '*boot-repair*.desktop' 'xpath-photorec.desktop')

[org/gnome/desktop/app-folders/folders/xpath-net]
name='Mạng & Từ xa'
apps=$(gv_list '*sniffnet*.desktop' 'org.wireshark.Wireshark.desktop|wireshark.desktop' 'rustdesk.desktop' \
  'org.remmina.Remmina.desktop' '*localsend*.desktop' 'org.telegram.desktop.desktop' 'xpath-termshark.desktop')

[org/gnome/desktop/app-folders/folders/xpath-sys]
name='Hệ thống & Phần cứng'
apps=$(gv_list 'net.nokyan.Resources.desktop' '*cpu-x*.desktop|*cpux*.desktop' '*hardinfo*.desktop' \
  'org.gnome.Logs.desktop' '*s-tui*.desktop' 'org.gnome.tweaks.desktop' \
  'com.mattjakeman.ExtensionManager.desktop' 'ca.desrt.dconf-editor.desktop' 'org.gnome.Settings.desktop')

[org/gnome/desktop/app-folders/folders/xpath-dev]
name='Lập trình & AI'
apps=$(gv_list 'dev.zed.Zed.desktop|zed.desktop' 'nvim.desktop' 'xpath-claude.desktop' 'xpath-codex.desktop' \
  'xpath-agy.desktop' 'xpath-omp.desktop' 'org.gnome.TextEditor.desktop')

[org/gnome/desktop/app-folders/folders/Utilities]
name='Tiện ích'
translate=false
apps=$(gv_list 'org.gnome.FileRoller.desktop' 'org.gnome.Calculator.desktop' 'org.gnome.Loupe.desktop' \
  'org.gnome.Papers.desktop' 'org.gnome.Evince.desktop' 'yelp.desktop' 'im-config.desktop' 'ibus-setup.desktop' \
  'ibus-setup-Bamboo.desktop')
EOF

log "favorite-apps = $favorites"
log "enabled-extensions = $extensions"
log "disabled-extensions = $disabled"
dconf update

# Ảnh đại diện + phiên mặc định cho người dùng live
install -D -m 644 "$BRAND/icon/xpath-avatar.png" "/var/lib/AccountsService/icons/$LIVE_USER"
install -d -m 700 /var/lib/AccountsService/users
cat > "/var/lib/AccountsService/users/$LIVE_USER" <<EOF
[User]
Session=ubuntu
Icon=/var/lib/AccountsService/icons/$LIVE_USER
SystemAccount=false
EOF

# Kiểm tra engine ibus-bamboo
if ! grep -rqs '<name>Bamboo</name>' /usr/share/ibus/component/; then
  warn "Không thấy engine ibus 'Bamboo' — kiểm tra gói ibus-bamboo"
fi
ok "GNOME đã cấu hình"
