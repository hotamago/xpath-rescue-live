# shellcheck shell=bash
# Hàm dùng chung cho build.sh (host/container) và các script trong chroot.

if [ -t 2 ]; then
  C_RESET=$'\e[0m'; C_BOLD=$'\e[1m'; C_DIM=$'\e[2m'
  C_PURPLE=$'\e[38;5;141m'; C_GREEN=$'\e[32m'; C_YELLOW=$'\e[33m'; C_RED=$'\e[31m'
else
  C_RESET=''; C_BOLD=''; C_DIM=''; C_PURPLE=''; C_GREEN=''; C_YELLOW=''; C_RED=''
fi

_ts() { date +%H:%M:%S; }
step() { printf '\n%s[%s] ==> %s%s\n' "$C_PURPLE$C_BOLD" "$(_ts)" "$*" "$C_RESET" >&2; }
log()  { printf '%s[%s]%s %s\n' "$C_DIM" "$(_ts)" "$C_RESET" "$*" >&2; }
ok()   { printf '%s  ✓ %s%s\n' "$C_GREEN" "$*" "$C_RESET" >&2; }
warn() { printf '%s  ! %s%s\n' "$C_YELLOW" "$*" "$C_RESET" >&2; }
die()  { printf '%s  ✗ %s%s\n' "$C_RED$C_BOLD" "$*" "$C_RESET" >&2; exit 1; }

# retry <lệnh...> — thử lại tối đa $RETRIES lần (mặc định 3), giãn cách tăng dần.
retry() {
  local n=1 max=${RETRIES:-3}
  until "$@"; do
    if [ "$n" -ge "$max" ]; then
      warn "Thất bại sau $max lần: $*"
      return 1
    fi
    warn "Lỗi, thử lại ($n/$max): $*"
    sleep $((n * 5))
    n=$((n + 1))
  done
}

is_true() { case "${1,,}" in true|yes|1|on) return 0 ;; *) return 1 ;; esac; }

# Tag release mới nhất của repo GitHub — dựa vào redirect của
# github.com/<repo>/releases/latest nên không tốn API quota.
gh_latest_tag() {
  local url
  url=$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$1/releases/latest") || return 1
  case "$url" in */tag/*) echo "${url##*/tag/}" ;; *) return 1 ;; esac
}

# fetch URL [tên-file-cache] — tải vào cache $XPATH_DL (bỏ qua nếu đã có),
# in ra đường dẫn file.
fetch() {
  local url=$1 name=${2:-} out
  [ -n "$name" ] || name=$(basename "${url%%\?*}")
  out="${XPATH_DL:?}/$name"
  if [ ! -s "$out" ]; then
    mkdir -p "$XPATH_DL"
    log "Tải $url"
    retry curl -fsSL --connect-timeout 20 -o "$out.part" "$url" || return 1
    mv "$out.part" "$out"
  fi
  echo "$out"
}

# Đọc file danh sách gói: bỏ chú thích/dòng trống. In ra "tên" hoặc "?tên".
read_list() {
  local f
  for f in "$@"; do
    [ -f "$f" ] || die "Không thấy danh sách: $f"
    sed -e 's/#.*//' -e 's/[[:space:]]\+$//' -e 's/^[[:space:]]\+//' "$f" | grep -v '^$' || true
  done
}
