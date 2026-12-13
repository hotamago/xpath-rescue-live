#!/usr/bin/env bash
# Cấu hình GNOME: autologin, mặc định dconf (theme, dock, extension, phím tắt),
# dock yêu thích, thư mục ứng dụng, launcher riêng.
. /xpath-src/chroot/lib.sh
step "Cấu hình GNOME"

install_tree "$OVERLAY/rootfs" /
render /etc/dconf/db/local.d/00-xpath
render /etc/gdm3/custom.conf
chmod 0440 /etc/sudoers.d/* 2>/dev/null || true

# Gỡ dash2dock-lite và xpath-ssh cũ (nếu build lại từ 60-gnome trên chroot sẵn có)
rm -rf /usr/share/gnome-shell/extensions/dash2dock-lite@icedman.github.com \
       /usr/share/glib-2.0/schemas/org.gnome.shell.extensions.dash2dock-lite.gschema.xml \
       /usr/share/gnome-shell/extensions/xpath-ssh@hotamago

# Cài Harbor Dock (build từ nguồn TypeScript bằng Node.js của stage 50-user)
step "Harbor Dock"
hrepo="${HARBOR_DOCK_REPO:-https://github.com/hotamago/harbor-dock.git}"
hbuild=/tmp/harbor-dock-build
hcache=/tmp/harbor-dock-npm-cache
clone_harbor() {
  rm -rf "$hbuild"
  as_user "git clone --depth 1 --quiet $(printf '%q' "$hrepo") $hbuild"
}
build_harbor() {
  as_user "set +u; . ~/.nvm/nvm.sh; set -u; cd $hbuild && npm ci --no-audit --no-fund --cache $hcache && npm run build"
}
retry clone_harbor || die "Không clone được Harbor Dock ($hrepo)"
retry build_harbor || die "Build Harbor Dock lỗi"
huuid=$(jq -r '.uuid // empty' "$hbuild/dist/metadata.json")
[ -n "$huuid" ] || die "Không đọc được uuid của Harbor Dock"
hcommit=$(as_user "git -C $hbuild rev-parse --short HEAD")
hdest="/usr/share/gnome-shell/extensions/$huuid"
rm -rf "$hdest"
mkdir -p "$hdest"
cp -r --no-preserve=mode,ownership "$hbuild/dist/." "$hdest/"
chown -R root:root "$hdest"
chmod -R u=rwX,go=rX "$hdest"
if [ -d "$hdest/schemas" ]; then
  cp "$hdest"/schemas/*.gschema.xml /usr/share/glib-2.0/schemas/
  glib-compile-schemas "$hdest/schemas"
fi
glib-compile-schemas /usr/share/glib-2.0/schemas
rm -rf "$hbuild" "$hcache"
for req in extension.js prefs.js metadata.json stylesheet.css schemas/gschemas.compiled; do
  [ -f "$hdest/$req" ] || die "Harbor Dock thiếu tệp: $req"
done
ok "$huuid ($hcommit)"

# Cài SSH Quick Toggle từ GitHub
step "SSH Quick Toggle"
srepo="${SSH_QUICK_TOGGLE_REPO:-https://github.com/hotamago/ssh-quick-toggle.git}"
sbuild=/tmp/ssh-quick-toggle-build
clone_ssh_ext() {
  rm -rf "$sbuild"
  as_user "git clone --depth 1 --quiet $(printf '%q' "$srepo") $sbuild"
}
retry clone_ssh_ext || die "Không clone được SSH Quick Toggle ($srepo)"
suuid=$(jq -r '.uuid // empty' "$sbuild/src/metadata.json")
[ -n "$suuid" ] || die "Không đọc được uuid của SSH Quick Toggle"
scommit=$(as_user "git -C $sbuild rev-parse --short HEAD")
sdest="/usr/share/gnome-shell/extensions/$suuid"
rm -rf "$sdest"
mkdir -p "$sdest"
cp -r --no-preserve=mode,ownership "$sbuild/src/." "$sdest/"
if [ -d "$sbuild/po" ]; then
  if command -v msgfmt >/dev/null 2>&1; then
    for po in "$sbuild/po"/*.po; do
      [ -f "$po" ] || continue
      lang=$(basename "$po" .po)
      mkdir -p "$sdest/locale/$lang/LC_MESSAGES"
      msgfmt -o "$sdest/locale/$lang/LC_MESSAGES/ssh-quick-toggle.mo" "$po"
    done
  else
    slocale=/tmp/ssh-qt-locale
    rm -rf "$slocale"
    as_user "set +u; . ~/.nvm/nvm.sh; set -u; node $sbuild/scripts/compile-mo.mjs $sbuild/po $slocale" \
      || die "Biên dịch bản dịch SSH Quick Toggle lỗi"
    [ -d "$slocale" ] && { mkdir -p "$sdest/locale"; cp -r --no-preserve=mode,ownership "$slocale/." "$sdest/locale/"; }
    rm -rf "$slocale"
  fi
fi
if [ -d "$sdest/schemas" ]; then
  cp "$sdest"/schemas/*.gschema.xml /usr/share/glib-2.0/schemas/
  glib-compile-schemas "$sdest/schemas"
fi
glib-compile-schemas /usr/share/glib-2.0/schemas
chown -R root:root "$sdest"
chmod -R u=rwX,go=rX "$sdest"
rm -rf "$sbuild"
for req in extension.js prefs.js metadata.json stylesheet.css \
           lib/parsers.js lib/system.js lib/systemd.js schemas/gschemas.compiled; do
  [ -f "$sdest/$req" ] || die "SSH Quick Toggle thiếu tệp: $req"
done
ok "$suuid ($scommit)"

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
# Extension có sẵn trong gói / overlay / build từ nguồn
for uuid in user-theme@gnome-shell-extensions.gcampax.github.com tiling-assistant@ubuntu.com \
            ubuntu-appindicators@ubuntu.com web-search-provider@ubuntu.com \
            harbor-dock@hotamago.github.io dash-iconsize-fix@hotamago ssh-quick-toggle@hotamago.github.io; do
  [ -d "/usr/share/gnome-shell/extensions/$uuid" ] && ext_enabled+=("'$uuid'")
done
extensions="[$(IFS=,; echo "${ext_enabled[*]}" | sed "s/','/', '/g")]"
have_ext() { [ -d "/usr/share/gnome-shell/extensions/$1" ]; }

# Phiên "ubuntu" ép bật vài extension -> tắt bằng disabled-extensions.
# Ubuntu Dock chỉ tắt khi đã có Harbor Dock thay thế.
ext_disabled=("'ding@rastersoft.com'" "'snapd-prompting@canonical.com'" "'snapd-search-provider@canonical.com'")
have_ext harbor-dock@hotamago.github.io && ext_disabled+=("'ubuntu-dock@ubuntu.com'")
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
