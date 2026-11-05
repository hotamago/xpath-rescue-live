#!/usr/bin/env bash
# =============================================================================
#  Chạy build.sh trong container builder (podman ưu tiên, docker cũng được).
#  Rootfs được dựng trong một named volume (ext4) để giữ đúng quyền/symlink;
#  chỉ ISO cuối cùng được ghi ra <project>/out.
#
#  Dùng (root):  bash src/run-in-container.sh [tham số của build.sh]
#  Biến môi trường: ENGINE=podman|docker  XPATH_VOLUME=tên-volume
# =============================================================================
set -Eeuo pipefail
SRC_DIR=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)
PROJECT_DIR=$(dirname "$SRC_DIR")
. "$SRC_DIR/lib/common.sh"

[ "$(id -u)" -eq 0 ] || die "Cần root (podman rootful cần mount/chroot). Từ Windows dùng build.ps1."

ENGINE=${ENGINE:-$(command -v podman || command -v docker || true)}
[ -n "$ENGINE" ] || die "Cần podman hoặc docker"
IMAGE_NAME=localhost/xpath-iso-builder:26.04
VOLUME=${XPATH_VOLUME:-xpath-iso-work}

hash=$(sha256sum "$SRC_DIR/Containerfile" | cut -c1-16)
current=$("$ENGINE" image inspect "$IMAGE_NAME" --format '{{ index .Config.Labels "xpath.hash" }}' 2>/dev/null || true)
if [ "$current" != "$hash" ]; then
  step "Tạo image builder ($ENGINE)"
  "$ENGINE" build --network host --label "xpath.hash=$hash" -t "$IMAGE_NAME" -f "$SRC_DIR/Containerfile" "$SRC_DIR"
fi

"$ENGINE" volume inspect "$VOLUME" >/dev/null 2>&1 || "$ENGINE" volume create "$VOLUME" >/dev/null

tty_flag=()
[ -t 0 ] && [ -t 1 ] && tty_flag=(-it)

# Token GitHub (tuỳ chọn) để tránh rate-limit khi tải release
if [ -z "${GITHUB_TOKEN:-}" ] && command -v gh >/dev/null 2>&1; then
  GITHUB_TOKEN=$(gh auth token 2>/dev/null || true)
fi

# Volume phải cho phép device node / setuid (debootstrap tạo /dev, sudo cần suid)
vol_opts=""
case "$ENGINE" in *podman) vol_opts=":dev,suid,exec" ;; esac

step "Chạy build trong container (volume: $VOLUME)"
exec "$ENGINE" run --rm "${tty_flag[@]}" --privileged --network host \
  -e TERM="${TERM:-xterm-256color}" -e GITHUB_TOKEN="${GITHUB_TOKEN:-}" \
  -v "$PROJECT_DIR:/project" \
  -v "$VOLUME:/work$vol_opts" \
  "$IMAGE_NAME" bash /project/src/build.sh --work /work "$@"
