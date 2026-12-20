#!/usr/bin/env bash
# =============================================================================
#  XPath Rescue — trình build ISO
#  Chạy với quyền root trong container builder (xem run-in-container.sh)
#  hoặc trực tiếp trên Ubuntu 26.04 đã cài đủ gói trong Containerfile.
#
#  Các stage chạy theo thứ tự, mỗi stage xong sẽ có "stamp" nên build lỗi giữa
#  chừng có thể chạy lại tiếp từ chỗ hỏng. Stage chạy lại => mọi stage sau nó
#  cũng chạy lại.
# =============================================================================
set -Eeuo pipefail

SRC_DIR=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)
PROJECT_DIR=$(dirname "$SRC_DIR")
# shellcheck source=lib/common.sh
. "$SRC_DIR/lib/common.sh"
# shellcheck source=lib/ventoy-kit.sh
. "$SRC_DIR/lib/ventoy-kit.sh"

usage() {
  cat <<EOF
Cách dùng: $0 [tuỳ chọn]

  --work DIR       Thư mục làm việc (mặc định /var/tmp/xpath-build) — cần ext4/xfs,
                   KHÔNG dùng ổ NTFS (/mnt/c, /mnt/d) vì mất quyền/symlink.
  --out DIR        Nơi xuất ISO (mặc định <project>/out)
  --from STAGE     Chạy lại từ STAGE (xem --list)
  --clean          Xoá chroot + image (giữ cache tải về) rồi build lại từ đầu
  --list           Liệt kê stage và trạng thái
  --shell          Mở shell trong chroot (debug)
  -h, --help       Trợ giúp
EOF
}

WORK_DIR=/var/tmp/xpath-build
OUT_DIR="$PROJECT_DIR/out"
FROM_STAGE=""
CLEAN=0
LIST=0
SHELL_ONLY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --work) WORK_DIR=$2; shift ;;
    --out) OUT_DIR=$2; shift ;;
    --from) FROM_STAGE=$2; shift ;;
    --clean) CLEAN=1 ;;
    --list) LIST=1 ;;
    --shell) SHELL_ONLY=1 ;;
    -h|--help) usage; exit 0 ;;
    *) die "Tham số lạ: $1 (xem --help)" ;;
  esac
  shift
done

# shellcheck source=config/build.conf
. "$SRC_DIR/config/build.conf"
# shellcheck disable=SC1091
[ -f "$SRC_DIR/config/local.conf" ] && . "$SRC_DIR/config/local.conf"

CHROOT=$WORK_DIR/chroot
IMAGE=$WORK_DIR/image
BRAND=$WORK_DIR/branding
CACHE=$WORK_DIR/cache
STAMPS=$WORK_DIR/stamps
LOGS=$WORK_DIR/logs
export XPATH_DL=$CACHE/dl

mapfile -t CHROOT_STAGES < <(cd "$SRC_DIR/chroot" && ls -1 [0-9][0-9]-*.sh | sed 's/\.sh$//')
# branding đặt ngay trước stage chroot đầu tiên dùng tới nó (60-gnome) để
# sửa logo/theme chỉ phải chạy lại phần sau, không cài lại toàn bộ gói.
STAGES=(bootstrap)
for s in "${CHROOT_STAGES[@]}"; do
  if [[ ! " ${STAGES[*]} " =~ " branding " ]] && [ "${s%%-*}" -ge 60 ]; then STAGES+=(branding); fi
  STAGES+=("$s")
done
[[ " ${STAGES[*]} " =~ " branding " ]] || STAGES+=(branding)
STAGES+=(squashfs iso)

# -----------------------------------------------------------------------------
#  Mount / unmount chroot an toàn
# -----------------------------------------------------------------------------
chroot_mounts() { awk -v p="$CHROOT/" 'index($2, p) == 1 { print $2 }' /proc/mounts | sort -r; }

kill_chroot_procs() {
  local pid root
  for pid in /proc/[0-9]*; do
    root=$(readlink "$pid/root" 2>/dev/null || true)
    if [ "$root" = "$CHROOT" ]; then
      kill -9 "${pid#/proc/}" 2>/dev/null || true
    fi
  done
}

umount_chroot() {
  [ -d "$CHROOT" ] || return 0
  kill_chroot_procs
  local m
  for m in $(chroot_mounts); do
    umount "$m" 2>/dev/null || umount -l "$m" || true
  done
  if [ -n "$(chroot_mounts)" ]; then
    die "Không unmount được: $(chroot_mounts | tr '\n' ' ')"
  fi
  # Trả resolv.conf về symlink chuẩn của Ubuntu
  if [ -f "$CHROOT/etc/resolv.conf" ] && [ ! -L "$CHROOT/etc/resolv.conf" ]; then
    ln -sf ../run/systemd/resolve/stub-resolv.conf "$CHROOT/etc/resolv.conf"
  fi
}

mount_chroot() {
  if mountpoint -q "$CHROOT/proc"; then return 0; fi
  mkdir -p "$CACHE/apt" "$CACHE/dl" "$BRAND"
  mkdir -p "$CHROOT"/{dev,proc,sys,run,tmp,xpath-src,xpath-branding,var/cache/apt/archives,var/cache/xpath-dl}
  mount --bind /dev "$CHROOT/dev"
  mount --bind /dev/pts "$CHROOT/dev/pts"
  mount -t proc proc "$CHROOT/proc"
  mount -t sysfs sysfs "$CHROOT/sys"
  mount -t tmpfs -o mode=755 tmpfs "$CHROOT/run"
  mount -t tmpfs -o mode=1777 tmpfs "$CHROOT/tmp"
  mount --bind "$CACHE/apt" "$CHROOT/var/cache/apt/archives"
  mount --bind "$CACHE/dl" "$CHROOT/var/cache/xpath-dl"
  mount --bind "$SRC_DIR" "$CHROOT/xpath-src"
  mount -o remount,bind,ro "$CHROOT/xpath-src"
  mount --bind "$BRAND" "$CHROOT/xpath-branding"
  mount -o remount,bind,ro "$CHROOT/xpath-branding"
  rm -f "$CHROOT/etc/resolv.conf"
  cp -L /etc/resolv.conf "$CHROOT/etc/resolv.conf"
}

run_in_chroot() {
  chroot "$CHROOT" /usr/bin/env -i \
    HOME=/root TERM="${TERM:-xterm-256color}" LANG=C.UTF-8 LC_ALL=C.UTF-8 \
    PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    DEBIAN_FRONTEND=noninteractive XPATH_DL=/var/cache/xpath-dl \
    GITHUB_TOKEN="${GITHUB_TOKEN:-}" "$@"
}

cleanup_on_exit() {
  local rc=$?
  umount_chroot || true
  if [ $rc -ne 0 ]; then
    warn "Build dừng với mã lỗi $rc. Log: $LOGS/  — sửa lỗi rồi chạy lại (tự tiếp tục từ stage hỏng)."
  fi
  exit "$rc"
}

# -----------------------------------------------------------------------------
#  Stage: bootstrap — debootstrap Ubuntu tối giản
# -----------------------------------------------------------------------------
stage_bootstrap() {
  umount_chroot
  rm -rf --one-file-system "$CHROOT"
  mkdir -p "$CHROOT" "$CACHE/debootstrap"
  log "debootstrap $UBUNTU_SUITE từ $BUILD_MIRROR"
  retry debootstrap --arch="$ARCH" --variant=minbase \
    --components=main,restricted,universe,multiverse \
    --cache-dir="$CACHE/debootstrap" \
    --include=ca-certificates,gnupg,curl \
    "$UBUNTU_SUITE" "$CHROOT" "$BUILD_MIRROR"
}

# -----------------------------------------------------------------------------
#  Stage: branding — sinh hình nền, logo, icon, GRUB theme, Plymouth từ assets/
# -----------------------------------------------------------------------------
stage_branding() {
  # Chỉ xoá NỘI DUNG: thư mục đang được bind-mount vào chroot (/xpath-branding),
  # xoá cả thư mục sẽ làm chroot trỏ vào inode cũ đã mất.
  mkdir -p "$BRAND" "$XPATH_DL"
  find "$BRAND" -mindepth 1 -delete
  local inter=/usr/share/fonts/opentype/inter
  [ -f "$inter/Inter-Regular.otf" ] || die "Thiếu font Inter (gói fonts-inter trong builder)"

  # Font biểu tượng Nerd Font (cho icon menu GRUB)
  local tag tarball symdir="$BRAND/.symbols"
  tag=$(gh_latest_tag ryanoasis/nerd-fonts)
  tarball=$(fetch "https://github.com/ryanoasis/nerd-fonts/releases/download/$tag/NerdFontsSymbolsOnly.tar.xz" \
                  "nerd-fonts-$tag-NerdFontsSymbolsOnly.tar.xz")
  mkdir -p "$symdir"
  tar -xJf "$tarball" -C "$symdir"
  local symfont
  symfont=$(find "$symdir" -name 'SymbolsNerdFont-Regular.ttf' | head -n1)
  [ -n "$symfont" ] || die "Không thấy SymbolsNerdFont-Regular.ttf"

  local wallpaper
  wallpaper=$(find "$PROJECT_DIR/assets/bg" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) | sort | head -n1)
  [ -n "$wallpaper" ] || die "Không thấy ảnh nền trong assets/bg/"

  # Font bitmap cho GRUB (Latin + tiếng Việt + mũi tên/ký hiệu)
  local fdir="$BRAND/grub/xpath" ranges="0x20-0x7E,0xA0-0x24F,0x300-0x36F,0x1E00-0x1EFF,0x2000-0x206F,0x2190-0x21FF,0x2300-0x23FF,0x25A0-0x25FF"
  local sz
  mkdir -p "$fdir"
  for sz in 14 16 18 20; do
    grub-mkfont -n "Inter" -s "$sz" -r "$ranges" -o "$fdir/inter-regular-$sz.pf2" "$inter/Inter-Regular.otf"
  done
  for sz in 20 22; do
    grub-mkfont -n "Inter SemiBold" -s "$sz" -r "$ranges" -o "$fdir/inter-semibold-$sz.pf2" "$inter/Inter-SemiBold.otf"
  done

  python3 "$SRC_DIR/branding/make-assets.py" \
    --logo "$PROJECT_DIR/assets/logo.png" \
    --wallpaper "$wallpaper" \
    --font-regular "$inter/Inter-Regular.otf" \
    --font-medium "$inter/Inter-Medium.otf" \
    --font-bold "$inter/Inter-SemiBold.otf" \
    --symbols "$symfont" \
    --grub-fonts "$fdir" \
    --name "$DISTRO_NAME" --tagline "$DISTRO_TAGLINE" \
    --version "$DISTRO_VERSION" --base "$UBUNTU_VERSION_LABEL" \
    --out "$BRAND"
  rm -rf "$symdir"
  ok "Branding: $(find "$BRAND" -type f | wc -l) tệp"
}

# -----------------------------------------------------------------------------
#  Stage chroot: chạy src/chroot/NN-*.sh bên trong rootfs
# -----------------------------------------------------------------------------
stage_chroot() {
  local name=$1
  mount_chroot
  run_in_chroot bash -Eeuo pipefail "/xpath-src/chroot/$name.sh"
}

# -----------------------------------------------------------------------------
#  Stage: squashfs
# -----------------------------------------------------------------------------
stage_squashfs() {
  umount_chroot
  rm -f "$CHROOT/usr/sbin/policy-rc.d"
  mkdir -p "$IMAGE/casper"
  chroot "$CHROOT" dpkg-query -W --showformat='${Package}\t${Version}\n' > "$IMAGE/casper/filesystem.manifest"
  rm -f "$IMAGE/casper/filesystem.squashfs"
  log "mksquashfs ($SQUASHFS_COMP level $SQUASHFS_LEVEL)…"
  local comp_opts=(-comp "$SQUASHFS_COMP")
  [ "$SQUASHFS_COMP" = zstd ] && comp_opts+=(-Xcompression-level "$SQUASHFS_LEVEL")
  mksquashfs "$CHROOT" "$IMAGE/casper/filesystem.squashfs" -noappend -b 1M "${comp_opts[@]}" \
    -no-progress -wildcards \
    -e 'proc/*' 'sys/*' 'dev/*' 'run/*' 'tmp/*' 'xpath-src' 'xpath-branding' \
       'var/cache/apt/archives/*.deb' 'var/cache/apt/archives/partial/*' 'var/cache/xpath-dl/*'
  du -sx --block-size=1 "$CHROOT" | cut -f1 > "$IMAGE/casper/filesystem.size"
  ok "squashfs: $(du -h "$IMAGE/casper/filesystem.squashfs" | cut -f1)"
}

# -----------------------------------------------------------------------------
#  Stage: iso — GRUB (BIOS + UEFI Secure Boot), theme, xorriso hybrid ISO
# -----------------------------------------------------------------------------
stage_iso() {
  local kver bootfiles="$WORK_DIR/bootfiles"
  kver=$(find "$CHROOT/boot" -maxdepth 1 -name 'vmlinuz-*' -printf '%f\n' | sed 's/^vmlinuz-//' | sort -V | tail -n1)
  [ -n "$kver" ] || die "Không thấy kernel trong chroot/boot"
  log "Kernel: $kver"

  rm -rf "$IMAGE/boot" "$IMAGE/EFI" "$IMAGE/.disk"
  mkdir -p "$IMAGE"/{casper,boot/grub/themes,boot/grub/i386-pc,EFI/boot,.disk}
  install -m644 "$CHROOT/boot/vmlinuz-$kver" "$IMAGE/casper/vmlinuz"
  install -m644 "$CHROOT/boot/initrd.img-$kver" "$IMAGE/casper/initrd"

  # .disk: casper dùng casper-uuid để nhận đúng USB; marker để GRUB tìm root
  echo "$DISTRO_NAME $DISTRO_VERSION \"$UBUNTU_VERSION_LABEL\" - Release $ARCH ($(date +%Y%m%d))" > "$IMAGE/.disk/info"
  echo "full_cd/single" > "$IMAGE/.disk/cd_type"
  [ -s "$CHROOT/etc/xpath/casper-uuid" ] || die "Thiếu casper UUID (stage 80-finalize chưa chạy?)"
  cp "$CHROOT/etc/xpath/casper-uuid" "$IMAGE/.disk/casper-uuid-generic"
  echo "$DISTRO_ID" > "$IMAGE/.disk/$DISTRO_ID"

  # Icon + nhãn khi cắm vào Windows
  cp "$BRAND/icon/xpath.ico" "$IMAGE/xpath.ico"
  printf '[autorun]\r\nicon=xpath.ico\r\nlabel=%s\r\n' "$DISTRO_NAME" > "$IMAGE/autorun.inf"

  # Theme GRUB + memtest
  cp -r "$BRAND/grub/xpath" "$IMAGE/boot/grub/themes/"
  local f
  # memtest86+ >= 7: một file mt86+x64 boot được cả BIOS (linux16) lẫn UEFI (linux)
  if [ -f "$CHROOT/boot/mt86+x64" ]; then
    cp "$CHROOT/boot/mt86+x64" "$IMAGE/boot/memtest86+x64.bin"
    cp "$CHROOT/boot/mt86+x64" "$IMAGE/boot/memtest86+x64.efi"
  else
    for f in memtest86+x64.bin memtest86+x64.efi; do
      if [ -f "$CHROOT/boot/$f" ]; then cp "$CHROOT/boot/$f" "$IMAGE/boot/"; fi
    done
  fi
  [ -f "$IMAGE/boot/memtest86+x64.bin" ] || warn "Không thấy memtest86+ trong chroot/boot — menu RAM test sẽ ẩn"
  sed -e "s|@DISTRO_NAME@|$DISTRO_NAME|g" \
      -e "s|@DISTRO_ID@|$DISTRO_ID|g" \
      -e "s|@GRUB_TIMEOUT@|$GRUB_TIMEOUT|g" \
      -e "s|@CMDLINE@|$KERNEL_CMDLINE|g" \
      "$SRC_DIR/iso/grub.cfg" > "$IMAGE/boot/grub/grub.cfg"
  cp "$SRC_DIR/iso/loopback.cfg" "$IMAGE/boot/grub/loopback.cfg"

  # --- UEFI: shim + grub ký số của Canonical (Secure Boot OK)
  rm -rf "$bootfiles"; mkdir -p "$bootfiles"
  local deb
  for deb in "$XPATH_DL"/boot/shim-signed_*.deb "$XPATH_DL"/boot/grub-efi-amd64-signed_*.deb; do
    [ -f "$deb" ] || die "Thiếu $deb (stage 90-cleanup tải về)"
    dpkg-deb -x "$deb" "$bootfiles"
  done
  local shim mm grubefi
  first_file() { local f; for f; do [ -f "$f" ] && { echo "$f"; return 0; }; done; return 1; }
  shim=$(first_file "$bootfiles"/usr/lib/shim/shimx64.efi.signed.latest "$bootfiles"/usr/lib/shim/shimx64.efi.signed) \
    || die "Không thấy shim ký số: $(find "$bootfiles" -name '*.efi*' | tr '\n' ' ')"
  grubefi=$(first_file "$bootfiles"/usr/lib/grub/x86_64-efi-signed/gcdx64.efi.signed) \
    || die "Không thấy GRUB ký số: $(find "$bootfiles" -name '*.efi*' | tr '\n' ' ')"
  mm=$(first_file "$bootfiles"/usr/lib/shim/mmx64.efi.signed "$bootfiles"/usr/lib/shim/mmx64.efi) || mm=""
  log "shim: ${shim##*/}, grub: ${grubefi##*/}, mok: ${mm##*/}"
  cp "$shim" "$IMAGE/EFI/boot/bootx64.efi"
  cp "$grubefi" "$IMAGE/EFI/boot/grubx64.efi"
  [ -n "$mm" ] && cp "$mm" "$IMAGE/EFI/boot/mmx64.efi"
  cat > "$IMAGE/EFI/boot/grub.cfg" <<EOF
search --no-floppy --set=root --file /.disk/$DISTRO_ID
set prefix=(\$root)/boot/grub
configfile \$prefix/grub.cfg
EOF
  local efiimg="$WORK_DIR/efiboot.img"
  rm -f "$efiimg"
  mkfs.vfat -C -n XPATH_EFI "$efiimg" 10240 >/dev/null
  mmd -i "$efiimg" ::/EFI ::/EFI/boot
  mcopy -i "$efiimg" "$IMAGE"/EFI/boot/* ::/EFI/boot/

  # --- BIOS (legacy): GRUB eltorito + module để theme hoạt động
  cp /usr/lib/grub/i386-pc/*.mod /usr/lib/grub/i386-pc/*.lst "$IMAGE/boot/grub/i386-pc/"
  cat > "$WORK_DIR/bios-early.cfg" <<EOF
search --no-floppy --set=root --file /.disk/$DISTRO_ID
set prefix=(\$root)/boot/grub
EOF
  grub-mkimage -O i386-pc-eltorito -c "$WORK_DIR/bios-early.cfg" -p /boot/grub \
    -o "$IMAGE/boot/grub/i386-pc/eltorito.img" \
    biosdisk iso9660 part_msdos part_gpt search search_fs_file normal configfile

  # md5sum.txt (kiểm tra toàn vẹn thủ công: cd /cdrom && md5sum -c md5sum.txt)
  (cd "$IMAGE" && find . -type f ! -name md5sum.txt ! -name boot.catalog ! -name eltorito.img -print0 \
    | sort -z | xargs -0 md5sum > md5sum.txt)

  # --- Đóng gói ISO hybrid (USB + DVD, BIOS + UEFI) giống cách Ubuntu làm
  mkdir -p "$OUT_DIR"
  local iso="$OUT_DIR/$DISTRO_ID-$DISTRO_VERSION-$ARCH.iso"
  rm -f "$iso"
  xorriso -as mkisofs \
    -V "$ISO_LABEL" -o "$iso" \
    -J -joliet-long -r -iso-level 3 \
    --grub2-mbr /usr/lib/grub/i386-pc/boot_hybrid.img \
    --protective-msdos-label -partition_cyl_align off -partition_offset 16 --mbr-force-bootable \
    -append_partition 2 28732ac11ff8d211ba4b00a0c93ec93b "$efiimg" \
    -appended_part_as_gpt -iso_mbr_part_type a2a0d0ebe5b9334487c068b6b72699c7 \
    -c /boot.catalog \
    -b /boot/grub/i386-pc/eltorito.img -no-emul-boot -boot-load-size 4 -boot-info-table --grub2-boot-info \
    -eltorito-alt-boot -e '--interval:appended_partition_2:::' -no-emul-boot \
    "$IMAGE" 2>&1 | grep -vE '^xorriso : UPDATE|^Drive current' || true
  [ -s "$iso" ] || die "xorriso không tạo được ISO"
  (cd "$OUT_DIR" && sha256sum "$(basename "$iso")" > "$(basename "$iso").sha256")
  cp "$IMAGE/casper/filesystem.manifest" "$OUT_DIR/$DISTRO_ID-$DISTRO_VERSION-$ARCH.manifest"
  [ -f "$CHROOT/usr/share/xpath/versions.txt" ] && cp "$CHROOT/usr/share/xpath/versions.txt" "$OUT_DIR/$DISTRO_ID-$DISTRO_VERSION-versions.txt"
  make_ventoy_kit "$(basename "$iso")"
  ok "ISO: $iso ($(du -h "$iso" | cut -f1))"
}

# -----------------------------------------------------------------------------
#  Điều phối
# -----------------------------------------------------------------------------
preflight() {
  [ "$(id -u)" -eq 0 ] || die "Cần chạy bằng root"
  local t missing=()
  for t in debootstrap mksquashfs xorriso grub-mkimage grub-mkfont mkfs.vfat mcopy python3 curl dpkg-deb; do
    command -v "$t" >/dev/null || missing+=("$t")
  done
  [ ${#missing[@]} -eq 0 ] || die "Thiếu công cụ: ${missing[*]} (dùng run-in-container.sh hoặc cài theo src/Containerfile)"
  if grep -rlI $'\r' "$SRC_DIR" --include='*.sh' --include='*.conf' --include='*.list' --include='*.cfg' 2>/dev/null | grep -q .; then
    die "Có file CRLF (Windows line ending) trong src/: $(grep -rlI $'\r' "$SRC_DIR" --include='*.sh' --include='*.conf' --include='*.list' | head -3 | tr '\n' ' ')"
  fi
  case "$WORK_DIR" in /mnt/[a-z]/*) die "--work không được nằm trên ổ Windows ($WORK_DIR)";; esac
  [ -n "${LIVE_USER_PASSWORD:-}${LIVE_USER_PASSWORD_HASH:-}" ] \
    || die "Chưa đặt LIVE_USER_PASSWORD (hoặc LIVE_USER_PASSWORD_HASH) — tạo src/config/local.conf (xem local.conf.example)"
  mkdir -p "$WORK_DIR" "$STAMPS" "$LOGS" "$CACHE" "$XPATH_DL"
}

stage_index() {
  local i
  for i in "${!STAGES[@]}"; do [ "${STAGES[$i]}" = "$1" ] && { echo "$i"; return 0; }; done
  return 1
}

main() {
  preflight
  if [ "$LIST" -eq 1 ]; then
    local s
    for s in "${STAGES[@]}"; do
      if [ -f "$STAMPS/$s.done" ]; then printf '  ✓ %s\n' "$s"; else printf '  · %s\n' "$s"; fi
    done
    exit 0
  fi
  trap cleanup_on_exit EXIT

  if [ "$SHELL_ONLY" -eq 1 ]; then
    mount_chroot
    run_in_chroot bash -l
    exit 0
  fi

  if [ "$CLEAN" -eq 1 ]; then
    step "Dọn chroot + image (giữ cache)"
    umount_chroot
    rm -rf --one-file-system "$CHROOT" "$IMAGE" "$BRAND" "$STAMPS"
    mkdir -p "$STAMPS"
  fi

  if [ -n "$FROM_STAGE" ]; then
    local idx i
    idx=$(stage_index "$FROM_STAGE") || die "Không có stage '$FROM_STAGE' (xem --list)"
    for ((i = idx; i < ${#STAGES[@]}; i++)); do rm -f "$STAMPS/${STAGES[$i]}.done"; done
  fi

  local s dirty=0 t0
  SECONDS=0
  for s in "${STAGES[@]}"; do
    if [ "$dirty" -eq 0 ] && [ -f "$STAMPS/$s.done" ]; then
      log "Bỏ qua stage đã xong: $s"
      continue
    fi
    dirty=1
    rm -f "$STAMPS/$s.done"
    step "Stage: $s"
    t0=$SECONDS
    case "$s" in
      bootstrap) stage_bootstrap ;;
      branding) stage_branding ;;
      squashfs) stage_squashfs ;;
      iso) stage_iso ;;
      *) stage_chroot "$s" ;;
    esac 2>&1 | tee "$LOGS/$s.log"
    [ "${PIPESTATUS[0]}" -eq 0 ] || die "Stage '$s' lỗi — xem $LOGS/$s.log"
    touch "$STAMPS/$s.done"
    ok "Xong $s ($((SECONDS - t0))s)"
  done
  umount_chroot
  step "Hoàn tất sau $((SECONDS / 60)) phút $((SECONDS % 60)) giây"
}

main "$@"; exit $?
