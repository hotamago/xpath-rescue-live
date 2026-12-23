# XPath Rescue

USB cứu hộ đa năng, dựa trên **Ubuntu 26.04 LTS** (GNOME 50, kernel 7.0),
giao diện GNOME lai macOS, nhận diện XPath từ boot loader tới desktop, cài sẵn bộ công cụ
ổ đĩa / mạng / USB / Windows và các AI agent (Claude Code, Codex, Antigravity, oh-my-pi).

> **In English.** A multi-purpose rescue USB built from scratch on Ubuntu 26.04 LTS (debootstrap +
> casper, no snap). It boots on legacy BIOS, UEFI and UEFI with Secure Boot (Canonical-signed shim,
> GRUB and kernel), can run from RAM or with persistence, and ships disk, network, USB and Windows
> repair tools, a macOS-like GNOME 50 desktop, and AI coding CLIs (Claude Code, Codex) preconfigured
> with "do not write to disks without confirmation" rules. The ISO is produced by a staged,
> resumable build in a podman container (driven from Windows via WSL2 or from Linux), tested in
> VirtualBox for BIOS, UEFI and Secure Boot, and written to a Ventoy USB by `make-usb.ps1`. SSH is
> off by default and toggled from GNOME Quick Settings with
> [SSH Quick Toggle](https://github.com/hotamago/ssh-quick-toggle),
> [Stowage](https://github.com/hotamago/stowage), [Fathom](https://github.com/hotamago/fathom) and
> [Menu Leak Fix](https://github.com/hotamago/menu-leak-fix). The rest of this README is in
> Vietnamese.

![Menu GRUB](docs/images/grub-uefi.png)

| Desktop GNOME | Nút SSH (Quick Settings) |
|---|---|
| ![Desktop](docs/images/desktop.png) | ![SSH](docs/images/ssh-menu.png) |

<sub>Ảnh chụp thật từ VirtualBox (UEFI). BIOS, UEFI và UEFI + Secure Boot đều đã boot thử được.</sub>

## Điểm chính

| | |
|---|---|
| **Nền tảng** | Ubuntu 26.04 LTS build từ đầu (debootstrap + casper), **không snap**, `apt` đầy đủ; `distrobox` để dùng `pacman`/AUR, `dnf`… trong container |
| **Khởi động** | BIOS + UEFI, **Secure Boot** (shim/GRUB/kernel ký số của Canonical), chạy từ RAM (`toram`), **persistent** (tự tạo phân vùng lưu trên USB), Memtest86+, vào Windows, vào UEFI |
| **Giao diện** | GNOME 50 kiểu macOS: Yaru tím + icon WhiteSur-dark, font Inter / JetBrainsMono Nerd, dock **Harbor Dock**, Blur my Shell, [Fathom](https://github.com/hotamago/fathom) giữa thanh trên, Space Bar + Top Bar Organizer (giờ bên trái), [Stowage](https://github.com/hotamago/stowage) (lịch sử clipboard, Super+C, chỉ nằm trên RAM), [Menu Leak Fix](https://github.com/hotamago/menu-leak-fix) (chặn GNOME rò bộ nhớ), Caffeine, Quick Settings Scroll (Quick Settings cuộn được khi dài quá màn hình), Magic Lamp, Tiling Assistant, menu logo XPath, gõ tiếng Việt **ibus-bamboo** (Super+Space) |
| **Nhận diện** | Theme GRUB riêng, Plymouth logo XPath, hình nền, icon, avatar, logo `fastfetch`, icon `.ico` khi cắm vào Windows |
| **Terminal** | Ptyxis + zsh + oh-my-zsh (autosuggestions, syntax-highlighting, fzf-tab) + Starship + JetBrainsMono Nerd Font |
| **AI & dev** | Claude Code, Codex CLI, Antigravity CLI (`agy`), oh-my-pi (`omp`), Zed, nvm/Node LTS, Python + **uv**, podman, gh, build-essential |
| **Trao đổi** | Zen Browser, LocalSend (GUI + CLI), Telegram, RustDesk, Remmina, Tailscale, cloudflared, rclone |
| **Đa phương tiện** | Celluloid (mpv, mặc định cho video), Kooha (quay màn hình có tiếng); trợ lý giọng nói [Islet](https://github.com/hotamago/islet) cài sẵn nhưng **tắt**, bật bằng `islet-setup` |
| **Hỗ trợ từ xa (SSH)** | SSH **tắt sẵn**; bật/tắt bằng nút **SSH** trong Quick Settings (extension [SSH Quick Toggle](https://github.com/hotamago/ssh-quick-toggle) `ssh-quick-toggle@hotamago.github.io`) hoặc `xpath-ssh on/off`. Khi bật, menu hiện lệnh `ssh <user>@<IP>` cho từng card mạng (LAN/Wi-Fi/Tailscale) + `xpath-rescue.local`, fingerprint host key, ai đang kết nối — bấm để copy. Tắt sẽ đóng luôn các phiên đang mở; không cho root đăng nhập |
| **Hiệu năng** | zram, tắt dịch vụ thừa (đánh chỉ mục file, apt timer, wait-online…), tự giảm hiệu ứng khi chạy trong máy ảo |
| **An toàn dữ liệu** | Không tự bật swap / tự ráp RAID trên ổ của máy đang cứu; AI agent có sẵn quy tắc an toàn (`~/.claude/CLAUDE.md`…) |

Danh sách công cụ đầy đủ: [docs/TOOLS.md](docs/TOOLS.md) — ghi USB, persistence, Ventoy: [docs/USB.md](docs/USB.md).

## Tạo USB

```powershell
.\make-usb.ps1 -List                          # USB đang cắm
.\make-usb.ps1 -Disk 3 -ExpectModel SanDisk    # Ventoy: XPath + Windows 11 + Ubuntu + persistence + vùng dữ liệu exFAT
.\make-usb.ps1 -Disk 3 -Update                # chỉ thay ISO XPath mới, giữ dữ liệu
```

## Build

Yêu cầu: Windows 11 + WSL2 Ubuntu (có `podman`) hoặc một máy Linux có podman/docker; ~25 GB trống
trong ổ WSL; mạng ổn định (lần đầu tải ~3 GB, các lần sau dùng cache).

```powershell
# 1. Mật khẩu người dùng live (không commit)
copy src\config\local.conf.example src\config\local.conf   # rồi sửa LIVE_USER_PASSWORD

# 2. Build (Windows)
.\build.ps1                     # ISO ra out\xpath-rescue-<YYYY.MM>-amd64.iso
.\build.ps1 --list              # xem stage nào đã xong
.\build.ps1 --from 60-gnome     # chỉ chạy lại từ một stage (sau khi sửa cấu hình GNOME)
.\build.ps1 --clean             # build lại từ đầu (giữ cache tải về)

# 3. Chạy thử trong VirtualBox
.\test-vm.ps1                   # UEFI
.\test-vm.ps1 -Firmware bios    # Legacy BIOS
.\test-vm.ps1 -SecureBoot       # UEFI + Secure Boot
```

Trên Linux: `sudo bash src/run-in-container.sh [--clean|--from STAGE|--list]`.

VM thử nghiệm có chuyển tiếp SSH `127.0.0.1:2222 -> 22`. Trong VM: `sudo systemctl start ssh`,
rồi từ Windows `ssh -p 2222 xpath@127.0.0.1`. Trên VirtualBox/VMware (driver `vmwgfx`) hệ thống
tự bật `MUTTER_DEBUG_FORCE_KMS_MODE=simple`, nếu không GNOME sẽ "đứng hình" do lỗi atomic KMS.

Build lỗi giữa chừng thì sửa rồi chạy lại lệnh cũ — các stage đã xong được bỏ qua.
Log từng stage nằm trong volume (`/work/logs/<stage>.log`, xem bằng `.\build.ps1 --shell` hoặc
`podman volume inspect xpath-iso-work`).

### Các stage

| Stage | Việc |
|---|---|
| `bootstrap` | debootstrap Ubuntu 26.04 tối giản |
| `00-apt` | mirror, locale `en_US`/`vi_VN`, múi giờ, chặn snap |
| `10-base` | casper (live boot), kernel + firmware, mạng, tiện ích nền |
| `20-desktop` | GNOME 50 phiên Ubuntu, ứng dụng nền tảng |
| `30-tools` | công cụ cứu hộ từ repo Ubuntu (`src/config/packages/*.list`) |
| `40-thirdparty` | Zen, gh, Tailscale, cloudflared, ibus-bamboo, Boot-Repair, RustDesk, Sniffnet, LocalSend, Islet (tắt sẵn), Stowage, Fathom, Telegram, Ventoy, Nerd Font, WhiteSur, GNOME extensions |
| `50-user` | user live (`$LIVE_USER`): oh-my-zsh, nvm/Node, uv, Zed, Claude Code, Codex, agy, omp |
| `55-claude-sync` | (tuỳ chọn qua `local.conf`) cài cấu hình Claude Code từ repo `claude-sync` |
| `56-private` | (tuỳ chọn) chép cấu hình riêng không commit từ `src/config/private/` vào home người dùng live |
| `branding` | sinh logo/icon/theme GRUB/Plymouth từ `assets/` |
| `60-gnome` | mặc định dconf, Harbor Dock, SSH Quick Toggle, Menu Leak Fix, thư mục ứng dụng, autologin |
| `70-branding` | hình nền, Plymouth, os-release, icon |
| `80-finalize` | zram, sysctl, dịch vụ, casper, initramfs |
| `90-cleanup` | file boot ký số, trả mirror chuẩn, dọn rác |
| `squashfs` / `iso` | nén rootfs (zstd), GRUB BIOS+UEFI, xorriso ISO hybrid |

## Tuỳ biến

- `src/config/build.conf` — tên, phiên bản, mirror, user, trình duyệt, theme, tuỳ chọn cài.
  `src/config/local.conf` ghi đè (mật khẩu hoặc `LIVE_USER_PASSWORD_HASH`, mirror riêng…).
- `src/config/private/` — cấu hình riêng không commit (`home/`, `setup.sh`), xem `local.conf.example`.
- `src/config/packages/*.list` — thêm/bớt gói apt (`?tên` = tuỳ chọn, thiếu thì bỏ qua).
- `src/config/gnome-extensions.list` — extension lấy từ extensions.gnome.org.
- `src/overlay/rootfs/` — file chép thẳng vào hệ thống; `src/overlay/home/` — dotfiles người dùng.
- `src/overlay/rootfs/etc/dconf/db/local.d/00-xpath` — toàn bộ mặc định giao diện GNOME.
- `assets/logo.png`, `assets/bg/*` — đổi logo/hình nền rồi `.\build.ps1 --from branding`.

## Cấu trúc thư mục

```
assets/              logo + hình nền gốc
docs/                tài liệu, ảnh minh hoạ
build.ps1            build từ Windows (WSL + podman)
test-vm.ps1          chạy thử bằng VirtualBox
make-usb.ps1         tạo USB Ventoy cứu hộ / USB lưu trữ
src/
  build.sh           điều phối các stage (chạy trong container)
  run-in-container.sh  tạo image builder + chạy build.sh
  Containerfile      image builder (debootstrap, xorriso, grub, PIL…)
  config/            build.conf, local.conf, danh sách gói, extension
  chroot/            script chạy bên trong rootfs theo thứ tự NN-*.sh
  overlay/rootfs/    file hệ thống (dconf, systemd, script rescue/xpath-*)
  overlay/home/      dotfiles (zsh, starship, fastfetch, git, podman)
  branding/          make-assets.py: sinh logo, icon, theme GRUB/Plymouth
  iso/               grub.cfg, loopback.cfg
out/                 ISO, sha256, manifest gói, bảng phiên bản (không commit)
```

## Trong hệ thống live

- Người dùng mặc định (`LIVE_USER` trong `build.conf`, mặc định `xpath`) tự đăng nhập; mật khẩu như `local.conf`; `sudo` không hỏi mật khẩu
  (đổi bằng `SUDO_NOPASSWD="false"`).
- `rescue` — bảng tra nhanh công cụ; `xpath-info` — boot mode, Secure Boot, phiên bản.
- Mở `claude`, `codex`, `agy`, `omp` trong terminal: các agent đã có sẵn ngữ cảnh "đây là USB cứu
  hộ + quy tắc không ghi đĩa khi chưa xác nhận" (`/usr/share/xpath/AI-CONTEXT.md`).
- Không persistent thì mọi thay đổi (kể cả đăng nhập AI CLI) mất khi tắt máy — xem
  [docs/USB.md](docs/USB.md) để bật lưu thay đổi.
