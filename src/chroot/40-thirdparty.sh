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
if is_true "$INSTALL_FIREFOX"; then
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

if is_true "$INSTALL_CHROME"; then
  apt_install "$(fetch https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb "google-chrome-$(date +%Y%m%d).deb")"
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

tmp=$(mktemp -d)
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
  'JetBrainsMonoNerdFont-Italic.ttf' 'JetBrainsMonoNerdFont-BoldItalic.ttf'
tar -xJf "$(fetch "https://github.com/ryanoasis/nerd-fonts/releases/download/$tag/NerdFontsSymbolsOnly.tar.xz" "nerd-fonts-$tag-NerdFontsSymbolsOnly.tar.xz")" \
  -C "$fontdir" --wildcards 'SymbolsNerdFont-Regular.ttf' 'SymbolsNerdFontMono-Regular.ttf'
chmod 644 "$fontdir"/*.ttf
fc-cache -f >/dev/null

# WhiteSur icons (dock kiểu macOS, phần còn lại vẫn GNOME/Yaru)
wtag=$(retry gh_latest_tag vinceliuice/WhiteSur-icon-theme)
tmp=$(mktemp -d)
tar -xzf "$(fetch "https://github.com/vinceliuice/WhiteSur-icon-theme/archive/refs/tags/$wtag.tar.gz" "WhiteSur-icon-theme-$wtag.tar.gz")" -C "$tmp"
(cd "$tmp"/WhiteSur-icon-theme-* && ./install.sh -d /usr/share/icons -t "$WHITESUR_COLOR" >/dev/null)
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
  ok "$uuid v$ver"
done < <(read_list "$SRC/config/gnome-extensions.list")
glib-compile-schemas /usr/share/glib-2.0/schemas
