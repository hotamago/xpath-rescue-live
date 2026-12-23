# shellcheck shell=bash
# Thư viện cho các script chạy BÊN TRONG chroot (được build.sh gọi).
set -Eeuo pipefail

# shellcheck source=../lib/common.sh
. /xpath-src/lib/common.sh
# shellcheck source=../config/build.conf
. /xpath-src/config/build.conf
# shellcheck disable=SC1091
[ -f /xpath-src/config/local.conf ] && . /xpath-src/config/local.conf

export DEBIAN_FRONTEND=noninteractive
export XPATH_DL=${XPATH_DL:-/var/cache/xpath-dl}
SRC=/xpath-src
BRAND=/xpath-branding
OVERLAY=$SRC/overlay
UHOME=/home/$LIVE_USER
SHARE=/usr/share/xpath

APT_FLAGS=(-y -q -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold
           -o Dpkg::Use-Pty=0 --no-install-recommends)

apt_update()  { retry apt-get update -q -o Dpkg::Use-Pty=0; }
apt_install() { retry apt-get install "${APT_FLAGS[@]}" "$@"; }

pkg_available() {
  local c
  c=$(apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/ {print $2; exit}')
  [ -n "$c" ] && [ "$c" != "(none)" ]
}

# install_lists <file.list>... — gói thường là bắt buộc, gói '?tên' là tuỳ chọn.
install_lists() {
  local p pkgs=()
  while read -r p; do
    if [[ $p == \?* ]]; then
      p=${p#\?}
      if pkg_available "$p"; then pkgs+=("$p"); else warn "Bỏ qua (repo không có): $p"; fi
    else
      pkg_available "$p" || die "Gói bắt buộc không có trong repo: $p"
      pkgs+=("$p")
    fi
  done < <(read_list "$@")
  log "Cài ${#pkgs[@]} gói: $(for f in "$@"; do basename "$f"; done | tr '\n' ' ')"
  apt_install "${pkgs[@]}"
}

# write_sources <mirror> <security-mirror> — sources deb822 cho Ubuntu
write_sources() {
  rm -f /etc/apt/sources.list
  cat > /etc/apt/sources.list.d/ubuntu.sources <<EOF
Types: deb
URIs: $1
Suites: $UBUNTU_SUITE $UBUNTU_SUITE-updates $UBUNTU_SUITE-backports
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg

Types: deb
URIs: $2
Suites: $UBUNTU_SUITE-security
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
EOF
}

# install_tree <src> <dest> — copy cây thư mục overlay với quyền chuẩn
# (bỏ quyền/chủ sở hữu từ NTFS). File có shebang => 755.
install_tree() {
  local src=$1 dest=$2 f
  [ -d "$src" ] || return 0
  mkdir -p "$dest"
  cp -r --no-preserve=mode,ownership "$src/." "$dest/"
  while IFS= read -r -d '' f; do
    if [ "$(head -c2 "$src/$f")" = '#!' ]; then chmod 755 "$dest/$f"; fi
  done < <(cd "$src" && find . -type f -print0)
}

# render <file> — thay @BIẾN@ bằng giá trị biến môi trường/cấu hình tương ứng
render() {
  local f=$1 var
  for var in DISTRO_NAME DISTRO_ID DISTRO_VERSION DISTRO_TAGLINE UBUNTU_VERSION_LABEL \
             LIVE_USER LIVE_USER_FULLNAME LIVE_HOSTNAME ACCENT_COLOR GTK_THEME ICON_THEME UI_FONT TITLE_FONT MONO_FONT \
             TIMEZONE KEYBOARD_LAYOUT; do
    sed -i "s|@$var@|${!var}|g" "$f"
  done
}

# gh_release_file <owner/repo> <tên asset, có thể chứa {tag} {ver}> — tải về cache
gh_release_file() {
  local repo=$1 pattern=$2 tag ver name
  tag=$(retry gh_latest_tag "$repo") || die "Không lấy được release mới nhất của $repo"
  ver=${tag#v}
  name=${pattern//\{tag\}/$tag}
  name=${name//\{ver\}/$ver}
  fetch "https://github.com/$repo/releases/download/$tag/$name" "${repo//\//_}-$tag-$name"
}

# gh_deb_checked <owner/repo> <tên gói> — tải .deb amd64, đối chiếu SHA256SUMS cùng bản phát hành, in đường dẫn.
# Gán vào biến rồi mới dùng: lỗi trong "$(...)" đặt thẳng ở tham số không dừng build.
gh_deb_checked() {
  local repo=$1 pkg=$2 deb sums want
  deb=$(gh_release_file "$repo" "${pkg}_{ver}_amd64.deb") || return 1
  sums=$(gh_release_file "$repo" 'SHA256SUMS') || return 1
  want=$(awk -v p="${pkg}_" 'index($2, p) == 1 && $2 ~ /_amd64\.deb$/ {print $1; exit}' "$sums")
  [ -n "$want" ] && [ "$(sha256sum "$deb" | cut -d' ' -f1)" = "$want" ] \
    || die "$pkg: SHA256 của .deb không khớp SHA256SUMS"
  echo "$deb"
}

# as_user '<lệnh bash>' — chạy với tư cách người dùng live (HOME, PATH chuẩn)
as_user() {
  runuser -u "$LIVE_USER" -- env -i \
    HOME="$UHOME" USER="$LIVE_USER" LOGNAME="$LIVE_USER" SHELL=/usr/bin/zsh \
    PATH="$UHOME/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
    LANG=C.UTF-8 TERM=xterm-256color XPATH_DL="$XPATH_DL" \
    bash -Eeuo pipefail -c "cd ~ && $1"
}

have_app() {
  [ -f "/usr/share/applications/$1" ] || [ -f "$UHOME/.local/share/applications/$1" ]
}
