# Công cụ trong XPath Rescue

Tiêu chí chọn: ổn định trước, hiệu năng tốt, giao diện đẹp; ưu tiên dự án Rust mã nguồn mở
**nhiều sao** (ít sao thì dùng bản C/Go lâu năm thay thế). Gõ `rescue` trong terminal để xem
bảng tra nhanh. (R) = viết bằng Rust.

## Ổ đĩa & phân vùng

| Công cụ | Dùng để |
|---|---|
| GParted, GNOME Disks | phân vùng, format, tạo/ghi ảnh đĩa (GUI) |
| **mintstick** (USB Image Writer / USB Stick Formatter) | ghi ISO ra USB, format USB — đơn giản như Rufus |
| fdisk, gdisk, parted | phân vùng dòng lệnh (MBR/GPT) |
| ntfs-3g + ntfs3, exfatprogs, dosfstools, btrfs-progs, xfsprogs, f2fs-tools, jfsutils, hfsprogs, nilfs-tools, zfsutils | hệ thống tệp |
| lvm2, mdadm, cryptsetup, **dislocker** | LVM, RAID (không tự ráp), LUKS, **BitLocker** |
| smartmontools, GSmartControl, nvme-cli, hdparm, sdparm | sức khoẻ HDD/SSD/NVMe |
| **f3** | phát hiện USB/thẻ nhớ giả dung lượng |
| gdu, **dust** (R), duf, ncdu, Baobab | phân tích dung lượng |

## Cứu dữ liệu, sao lưu, clone

| Công cụ | Dùng để |
|---|---|
| testdisk / photorec | sửa bảng phân vùng, khôi phục file đã xoá |
| ddrescue + ddrescueview | tạo ảnh ổ sắp hỏng (làm trước tiên) |
| foremost, scalpel, sleuthkit, extundelete, ext4magic, safecopy | khôi phục / điều tra nâng cao |
| partclone, fsarchiver, Clonezilla | clone & sao lưu phân vùng |
| timeshift | khôi phục snapshot Linux |
| restic, borg, **rclone** (bản mới nhất) | sao lưu, đẩy dữ liệu lên Google Drive/OneDrive/S3 |
| nwipe | xoá sạch ổ an toàn |

## Windows

| Công cụ | Dùng để |
|---|---|
| chntpw | reset / mở khoá tài khoản local, sửa registry |
| hivexsh, hivexregedit | đọc/sửa registry offline |
| wimlib (wimtools), cabextract, msitools | ảnh WIM/ESD, giải nén cab/msi |
| dislocker | mở ổ BitLocker bằng recovery key |
| ClamAV + ClamTk | quét virus ổ Windows offline (`sudo freshclam` trước) |
| **Ventoy** (`xpath-ventoy`) | tạo USB cài Windows / đa boot ngay từ USB cứu hộ |

## Khởi động & firmware

Boot-Repair (GUI sửa GRUB 1 click), efibootmgr, grub-install (BIOS + UEFI), os-prober, mokutil,
sbsigntool, efitools, fwupd (cập nhật firmware), flashrom, Memtest86+ (menu GRUB).

## Mạng

| Công cụ | Dùng để |
|---|---|
| NetworkManager (nmcli/nmtui), iw, wavemon, ethtool | kết nối, Wi-Fi, card mạng |
| ppp, usb-modeswitch, ModemManager | quay PPPoE thẳng vào modem quang, USB 3G/4G (Dcom) |
| picocom | console cổng serial (cáp USB-serial) của router/switch |
| **gping** (R), **trippy** (R), mtr, traceroute, dig, whois | ping/traceroute trực quan, DNS |
| nmap, arp-scan, ncat, socat, netcat | quét thiết bị, cổng |
| tcpdump, tshark, termshark, Wireshark, **Sniffnet** (R) | bắt & phân tích gói |
| **bandwhich** (R), nethogs, iftop, bmon, iperf3, nload | băng thông, tốc độ |
| curl, **xh** (R), aria2, lftp, ssh, sshfs, mosh, smbclient, cifs, nfs | truyền tải |
| **RustDesk** (R), Remmina (RDP/VNC), GNOME Remote Desktop | điều khiển / được hỗ trợ từ xa |
| WireGuard, OpenVPN, Tailscale, cloudflared | VPN, tunnel (dịch vụ tắt sẵn) |
| **LocalSend** (GUI + `localsend-cli`), Telegram | gửi file / log sang máy khác |

## Phần cứng & hệ thống

lshw, hwinfo, inxi, dmidecode, lm-sensors, CPU-X, HardInfo2, stress-ng, memtester, s-tui,
btop, **bottom/btm** (R), nvtop, iotop-c, **Resources** (R, GUI), fastfetch, journalctl/GNOME Logs,
chkrootkit, rkhunter, lynis.

## Terminal & CLI hiện đại

Ptyxis, zsh + oh-my-zsh, **Starship** (R), **zellij** (R), tmux, **yazi** (R), mc,
**ripgrep** (R), **fd** (R), **bat** (R), **eza** (R), **zoxide** (R), fzf, **delta** (R),
**procs** (R), **sd** (R), **tealdeer** (R), **hyperfine** (R), neovim, micro, jq, yq.

## AI & lập trình

| Công cụ | Ghi chú |
|---|---|
| Claude Code (`claude`) | bản native, tắt auto-update trên USB live (`claude update` để cập nhật) |
| Codex CLI (`codex`) | cài qua npm của nvm |
| Antigravity CLI (`agy`) | installer chính thức của Google |
| oh-my-pi (`omp`) | agent đa mô hình |
| Zed | editor GPU (máy không GPU vẫn chạy nhờ Vulkan phần mềm) |
| nvm + Node.js LTS, Python 3.14 + **uv** (R), pipx | môi trường chạy |
| podman, buildah, podman-compose, **distrobox** | container; `distrobox create -i archlinux` để có pacman/AUR |
| git, gh, build-essential, shellcheck, sqlite3 | dev |
