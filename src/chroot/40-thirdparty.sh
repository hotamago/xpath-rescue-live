#!/usr/bin/env bash
# Phần mềm ngoài repo Ubuntu: repo APT chính chủ, PPA, GitHub releases,
# Nerd Font, bộ icon WhiteSur, GNOME extensions.
. /xpath-src/chroot/lib.sh
install -d -m 755 /etc/apt/keyrings

# -----------------------------------------------------------------------------
step "Repo APT bên thứ ba"
pkgs=(gh ibus-bamboo)

# GitHub CLI (bản mới nhất thay vì bản cũ của Ubuntu)
retry curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg -o /etc/apt/keyrings/githubcli-archive-keyring.gpg
echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
  > /etc/apt/sources.list.d/github-cli.list

# Firefox .deb từ Mozilla (ưu tiên hơn bản "snap transitional" của Ubuntu)
if [ "$BROWSER" = firefox ]; then
  retry curl -fsSL https://packages.mozilla.org/apt/repo-signing-key.gpg -o /etc/apt/keyrings/packages.mozilla.org.asc
  echo "deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main" \
    > /etc/apt/sources.list.d/mozilla.list
  printf 'Package: *\nPin: origin packages.mozilla.org\nPin-Priority: 1000\n' > /etc/apt/preferences.d/mozilla.pref
  pkgs+=(firefox)
fi

if is_true "$INSTALL_TAILSCALE"; then
  retry curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/$UBUNTU_SUITE.noarmor.gpg" -o /usr/share/keyrings/tailscale-archive-keyring.gpg
  retry curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/$UBUNTU_SUITE.tailscale-keyring.list" -o /etc/apt/sources.list.d/tailscale.list
  pkgs+=(tailscale)
fi

if is_true "$INSTALL_CLOUDFLARED"; then
  retry curl -fsSL https://pkg.cloudflare.com/cloudflare-public-v2.gpg -o /usr/share/keyrings/cloudflare-public-v2.gpg
  echo "deb [signed-by=/usr/share/keyrings/cloudflare-public-v2.gpg] https://pkg.cloudflare.com/cloudflared any main" \
    > /etc/apt/sources.list.d/cloudflared.list
  pkgs+=(cloudflared)
fi

# PPA: ibus-bamboo (gõ tiếng Việt), Boot-Repair (sửa GRUB/boot 1 click)
retry add-apt-repository -y -n ppa:bamboo-engine/ibus-bamboo
if is_true "$INSTALL_BOOT_REPAIR"; then
  retry add-apt-repository -y -n ppa:yannubuntu/boot-repair
  pkgs+=(boot-repair)
fi

apt_update
apt_install "${pkgs[@]}"

if [ "$BROWSER" = chrome ]; then
  apt_install "$(fetch https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb "google-chrome-$(date +%Y%m%d).deb")"
fi

# Zen Browser (nhân Firefox, giao diện đẹp) — tarball chính thức vào /opt/zen
if [ "$BROWSER" = zen ]; then
  step "Zen Browser"
  tmp=$(mktemp -d)
  tar -xJf "$(gh_release_file zen-browser/desktop 'zen.linux-x86_64.tar.xz')" -C "$tmp"
  rm -rf /opt/zen && mv "$tmp/zen" /opt/zen && rm -rf "$tmp"
  missing=$(LD_LIBRARY_PATH=/opt/zen ldd /opt/zen/zen-bin /opt/zen/libxul.so 2>/dev/null | awk '/not found/ {print $1}' | sort -u | tr '\n' ' ')
  [ -z "$missing" ] || warn "Zen thiếu thư viện: $missing"
  # USB live: tắt tự cập nhật (thư mục /opt chỉ root ghi được) + telemetry
  install -d /opt/zen/distribution
  cat > /opt/zen/distribution/policies.json <<'EOF'
{
  "policies": {
    "DisableAppUpdate": true,
    "DisableTelemetry": true,
    "DontCheckDefaultBrowser": true,
    "OverrideFirstRunPage": "",
    "OverridePostUpdatePage": "",
    "UserMessaging": {
      "WhatsNew": false,
      "ExtensionRecommendations": false,
      "FeatureRecommendations": false,
      "UrlbarInterventions": false,
      "SkipOnboarding": true,
      "MoreFromMozilla": false,
      "Locked": false
    }
  }
}
EOF
  # Mặc định cho mọi profile: bỏ màn hình chào / cài đặt lần đầu, mở là dùng ngay
  # (defaultPref — người dùng vẫn đổi được trong Settings). Phải nằm trong
  # browser/defaults/preferences: thư mục này nạp SAU omni.ja (vốn đặt zen.welcome-screen.seen
  # = false); để ở /opt/zen/defaults/pref thì bị omni.ja ghi đè.
  rm -f /opt/zen/defaults/pref/xpath.js
  install -d /opt/zen/browser/defaults/preferences
  cat > /opt/zen/browser/defaults/preferences/xpath.js <<'EOF'
// XPath Rescue: Zen mở là dùng, không hỏi gì
pref("zen.welcome-screen.seen", true);
pref("zen.updates.show-update-notification", false);
pref("browser.shell.checkDefaultBrowser", false);
pref("browser.shell.didSkipDefaultBrowserCheckOnFirstRun", true);
pref("browser.aboutwelcome.enabled", false);
pref("trailhead.firstrun.didSeeAboutWelcome", true);
pref("browser.startup.homepage_override.mstone", "ignore");
pref("startup.homepage_welcome_url", "");
pref("startup.homepage_welcome_url.additional", "");
pref("browser.disableResetPrompt", true);
pref("browser.uitour.enabled", false);
pref("datareporting.policy.dataSubmissionPolicyBypassNotification", true);
pref("toolkit.telemetry.reportingpolicy.firstRun", false);
pref("browser.newtabpage.activity-stream.showSponsored", false);
pref("browser.newtabpage.activity-stream.showSponsoredTopSites", false);
pref("browser.tabs.warnOnClose", false);
pref("intl.accept_languages", "vi-VN, vi, en-US, en");
EOF
  ln -sf /opt/zen/zen /usr/local/bin/zen
  for sz in 16 32 48 64 128; do
    f=/opt/zen/browser/chrome/icons/default/default$sz.png
    [ -f "$f" ] && install -D -m 644 "$f" "/usr/share/icons/hicolor/${sz}x${sz}/apps/zen-browser.png"
  done
  cat > /usr/share/applications/zen.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Zen Browser
GenericName=Trình duyệt web
Comment=Duyệt web nhanh, gọn, đẹp
Exec=/opt/zen/zen %u
Icon=zen-browser
Terminal=false
StartupNotify=true
StartupWMClass=zen
Categories=Network;WebBrowser;
MimeType=text/html;text/xml;application/xhtml+xml;application/pdf;x-scheme-handler/http;x-scheme-handler/https;
Actions=new-window;new-private-window;

[Desktop Action new-window]
Name=Cửa sổ mới
Exec=/opt/zen/zen --new-window %u

[Desktop Action new-private-window]
Name=Cửa sổ riêng tư
Exec=/opt/zen/zen --private-window %u
EOF
  update-alternatives --install /usr/bin/x-www-browser x-www-browser /opt/zen/zen 200
  update-alternatives --install /usr/bin/gnome-www-browser gnome-www-browser /opt/zen/zen 200
  cat > /etc/xdg/mimeapps.list <<'EOF'
[Default Applications]
text/html=zen.desktop
application/xhtml+xml=zen.desktop
x-scheme-handler/http=zen.desktop
x-scheme-handler/https=zen.desktop
EOF
  ok "Zen $(sed -n 's/^Version=//p' /opt/zen/application.ini | head -n1)"
fi

# Celluloid (giao diện GTK4 của mpv) mở mọi loại video/* nó khai báo
cel=io.github.celluloid_player.Celluloid.desktop
if [ -f "/usr/share/applications/$cel" ]; then
  mkdir -p /etc/xdg
  m=/etc/xdg/mimeapps.list
  videos=$(sed -n 's/^MimeType=//p' "/usr/share/applications/$cel" | tr ';' '\n' | grep '^video/' | sed "s|\$|=$cel|")
  { grep -q '^\[Default Applications\]' "$m" 2>/dev/null || echo '[Default Applications]'
    grep -v '^video/' "$m" 2>/dev/null || true; } > "$m.new"
  awk -v add="$videos" '{ print } /^\[Default Applications\]$/ && !done { print add; done = 1 }' "$m.new" > "$m"
  rm -f "$m.new"
  ok "Celluloid mặc định cho $(grep -c '^video/' "$m") loại video"
fi

# rclone bản mới nhất (bản Ubuntu quá cũ) — sao lưu lên Google Drive/S3/OneDrive…
rclone_ver=$(curl -fsSL https://downloads.rclone.org/version.txt | awk '{print $2}')
apt_install "$(fetch https://downloads.rclone.org/rclone-current-linux-amd64.deb "rclone-$rclone_ver-linux-amd64.deb")"

# -----------------------------------------------------------------------------
step "Ứng dụng từ GitHub releases"
# .deb (apt tự kéo phụ thuộc)
apt_install "$(gh_release_file rustdesk/rustdesk 'rustdesk-{ver}-x86_64.deb')"        # remote desktop (Rust)
apt_install "$(gh_release_file GyulyVGC/sniffnet 'Sniffnet_LinuxDEB_amd64.deb')"      # giám sát mạng GUI (Rust)
apt_install "$(gh_release_file sxyazi/yazi 'yazi-x86_64-unknown-linux-gnu.deb')"     # file manager TUI (Rust)
apt_install "$(gh_release_file ClementTsang/bottom 'bottom_{ver}-1_amd64.deb')"      # btm (Rust)
apt_install "$(gh_release_file fastfetch-cli/fastfetch 'fastfetch-linux-amd64.deb')"
apt_install "$(gh_release_file localsend/localsend 'LocalSend-{ver}-linux-x86-64.deb')"  # gửi file qua LAN (AirDrop mở)

# Islet: trợ lý giọng nói kiểu "dynamic island" (daemon + extension). Cài sẵn nhưng TẮT: extension không
# nằm trong enabled-extensions, service không bật. Muốn dùng: chạy `islet-setup` (tải model, bật cả hai).
islet_deb=$(gh_deb_checked hotamago/islet islet)
apt_install "$islet_deb"
systemctl --global disable islet.service >/dev/null 2>&1 || true
ok "Islet $(dpkg-query -W -f '${Version}' islet) (tắt sẵn)"

# Stowage (lịch sử clipboard) và Fathom (theo dõi hệ thống trên thanh trên): dịch vụ Rust + extension, bật ở 60-gnome.
# Dịch vụ tự chạy qua D-Bus khi extension gọi, không cần enable.
stowage_deb=$(gh_deb_checked hotamago/stowage stowage)
fathom_deb=$(gh_deb_checked hotamago/fathom fathom)
apt_install "$stowage_deb" "$fathom_deb"
ok "Stowage $(dpkg-query -W -f '${Version}' stowage), Fathom $(dpkg-query -W -f '${Version}' fathom)"

tmp=$(mktemp -d)
# LocalSend CLI — gửi/nhận file từ terminal (tiện khi GUI lỗi)
tar -xzf "$(gh_release_file localsend/localsend 'LocalSend-CLI-{ver}-linux-x86-64.tar.gz')" -C "$tmp"
lscli=$(find "$tmp" -type f -iname 'localsend*' -perm -u+x | head -n1)
if [ -n "$lscli" ]; then install -m755 "$lscli" /usr/local/bin/localsend-cli; else warn "Không thấy binary LocalSend CLI"; fi
rm -rf "${tmp:?}"/*

# Telegram Desktop — tarball chính thức (repo Ubuntu không có)
tg_url=$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://telegram.org/dl/desktop/linux)
tar -xJf "$(fetch "$tg_url" "telegram-$(basename "$tg_url")")" -C "$tmp"
tgbin=$(find "$tmp" -type f -name Telegram | head -n1)
[ -n "$tgbin" ] || die "Không thấy binary Telegram trong tarball"
rm -rf /opt/telegram && mv "$(dirname "$tgbin")" /opt/telegram
ln -sf /opt/telegram/Telegram /usr/local/bin/telegram-desktop
# Báo cho Telegram biết đã có "trình cập nhật ngoài" -> tắt tự cập nhật trong /opt
install -d /etc/tdesktop && echo /opt/telegram/Telegram > /etc/tdesktop/externalupdater
cat > /usr/share/applications/org.telegram.desktop.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Telegram
Comment=Nhắn tin, gửi file nhanh giữa các máy
Exec=/opt/telegram/Telegram -- %u
Icon=org.telegram.desktop
Terminal=false
StartupWMClass=TelegramDesktop
Categories=Chat;Network;InstantMessaging;
MimeType=x-scheme-handler/tg;x-scheme-handler/tonsite;
Keywords=tg;chat;im;messaging;
EOF
rm -rf "${tmp:?}"/*
# zellij — terminal multiplexer (Rust)
tar -xzf "$(gh_release_file zellij-org/zellij 'zellij-x86_64-unknown-linux-musl.tar.gz')" -C "$tmp"
install -m755 "$tmp/zellij" /usr/local/bin/zellij
# bandwhich — băng thông theo tiến trình (Rust); cấp capability để chạy không cần sudo
tar -xzf "$(gh_release_file imsnif/bandwhich 'bandwhich-{tag}-x86_64-unknown-linux-musl.tar.gz')" -C "$tmp"
install -m755 "$(find "$tmp" -name bandwhich -type f | head -n1)" /usr/local/bin/bandwhich
setcap cap_sys_ptrace,cap_dac_read_search,cap_net_raw,cap_net_admin+ep /usr/local/bin/bandwhich || warn "setcap bandwhich lỗi"

# Ventoy — tạo USB đa boot (Windows/Linux ISO) ngay từ USB cứu hộ
rm -rf /opt/ventoy
tar -xzf "$(gh_release_file ventoy/Ventoy 'ventoy-{ver}-linux.tar.gz')" -C "$tmp"
mv "$tmp"/ventoy-*/ /opt/ventoy
rm -rf "$tmp"

# -----------------------------------------------------------------------------
step "Phông chữ Nerd Font + bộ icon WhiteSur"
tag=$(retry gh_latest_tag ryanoasis/nerd-fonts)
fontdir=/usr/share/fonts/truetype/nerd-fonts
rm -rf "$fontdir"; mkdir -p "$fontdir"
tar -xJf "$(fetch "https://github.com/ryanoasis/nerd-fonts/releases/download/$tag/JetBrainsMono.tar.xz" "nerd-fonts-$tag-JetBrainsMono.tar.xz")" \
  -C "$fontdir" --wildcards 'JetBrainsMonoNerdFont-Regular.ttf' 'JetBrainsMonoNerdFont-Bold.ttf' \
  'JetBrainsMonoNerdFont-Italic.ttf' 'JetBrainsMonoNerdFont-BoldItalic.ttf' \
  'JetBrainsMonoNerdFontMono-Regular.ttf' 'JetBrainsMonoNerdFontMono-Bold.ttf'
tar -xJf "$(fetch "https://github.com/ryanoasis/nerd-fonts/releases/download/$tag/FiraCode.tar.xz" "nerd-fonts-$tag-FiraCode.tar.xz")" \
  -C "$fontdir" --wildcards 'FiraCodeNerdFont-Regular.ttf' 'FiraCodeNerdFont-Bold.ttf' \
  'FiraCodeNerdFontMono-Regular.ttf' 'FiraCodeNerdFontMono-Bold.ttf'
tar -xJf "$(fetch "https://github.com/ryanoasis/nerd-fonts/releases/download/$tag/NerdFontsSymbolsOnly.tar.xz" "nerd-fonts-$tag-NerdFontsSymbolsOnly.tar.xz")" \
  -C "$fontdir" --wildcards 'SymbolsNerdFont-Regular.ttf' 'SymbolsNerdFontMono-Regular.ttf'
chmod 644 "$fontdir"/*.ttf
fc-cache -f >/dev/null

# WhiteSur icons (dock kiểu macOS, phần còn lại vẫn GNOME/Yaru)
wtag=$(retry gh_latest_tag vinceliuice/WhiteSur-icon-theme)
tmp=$(mktemp -d)
tar -xzf "$(fetch "https://github.com/vinceliuice/WhiteSur-icon-theme/archive/refs/tags/$wtag.tar.gz" "WhiteSur-icon-theme-$wtag.tar.gz")" -C "$tmp"
(cd "$tmp"/WhiteSur-icon-theme-* && ./install.sh -d /usr/share/icons -t $WHITESUR_COLOR >/dev/null)
rm -rf "$tmp"
[ -d "/usr/share/icons/$ICON_THEME" ] || die "Không thấy icon theme $ICON_THEME sau khi cài WhiteSur ($(ls /usr/share/icons | tr '\n' ' '))"
for d in /usr/share/icons/WhiteSur*; do gtk-update-icon-cache -qf "$d" || true; done

# -----------------------------------------------------------------------------
step "GNOME Shell extensions (extensions.gnome.org)"
shell_major=$(dpkg-query -W -f='${Version}' gnome-shell | grep -oE '^[0-9]+')
while read -r entry; do
  optional=0
  [[ $entry == \?* ]] && { optional=1; entry=${entry#\?}; }
  uuid=${entry%% *}
  info=$(retry curl -fsSL "https://extensions.gnome.org/extension-info/?uuid=$uuid&shell_version=$shell_major") || info=""
  url=$(jq -r '.download_url // empty' <<<"$info" 2>/dev/null || true)
  ver=$(jq -r '.version // empty' <<<"$info" 2>/dev/null || true)
  if [ -z "$url" ]; then
    [ "$optional" -eq 1 ] && { warn "Bỏ qua extension $uuid (không có bản cho GNOME $shell_major)"; continue; }
    die "Extension $uuid không có bản cho GNOME $shell_major"
  fi
  zip=$(fetch "https://extensions.gnome.org$url" "gext-$uuid-v$ver.zip")
  dest=/usr/share/gnome-shell/extensions/$uuid
  rm -rf "$dest"; mkdir -p "$dest"
  unzip -qo "$zip" -d "$dest"
  if [ -d "$dest/schemas" ]; then
    cp "$dest"/schemas/*.gschema.xml /usr/share/glib-2.0/schemas/ 2>/dev/null || true
    glib-compile-schemas "$dest/schemas"
  fi
  chmod -R u=rwX,go=rX "$dest"
  # Vá lỗi tương thích GNOME 50: StWidget không còn vfunc_event để gọi super
  # ("Virtual function not implemented ... event") -> trả về PROPAGATE.
  if [ "$uuid" = logomenu@aryan_k ]; then
    sed -i 's/return super\.vfunc_event(event);/return Clutter.EVENT_PROPAGATE;/' "$dest/extension.js"
  fi
  ok "$uuid v$ver"
done < <(read_list "$SRC/config/gnome-extensions.list")
glib-compile-schemas /usr/share/glib-2.0/schemas
