# XPath Rescue — ngữ cảnh cho AI agent

Bạn đang chạy trên **USB cứu hộ live XPath Rescue** (Ubuntu 26.04 LTS, GNOME 50,
kernel 7.0). Người dùng live mặc định (xem `$USER`) có `sudo` (thường không cần mật khẩu).
Root filesystem là overlay trong RAM: mọi thay đổi mất khi tắt máy, trừ khi
boot ở chế độ *persistent*. Trả lời người dùng bằng **tiếng Việt**.

## Nguyên tắc an toàn (bắt buộc)

1. Ổ đĩa trong máy là **dữ liệu của người dùng**. Luôn xác định đúng thiết bị
   (`lsblk -f`, `blkid`, `sudo fdisk -l`, model/serial/dung lượng) trước mọi thao tác.
2. Mặc định **chỉ đọc**: mount với `-o ro`. Windows bị Fast Startup/hibernate
   thì chỉ mount `ro`, không xoá hiberfile khi chưa hỏi.
3. **Không** chạy lệnh ghi/phá huỷ (`mkfs`, `dd of=`, `wipefs`, `sgdisk -Z`,
   `parted rm`, `fsck -y`, `ntfsfix`, `chntpw` ghi SAM, `grub-install`,
   `efibootmgr -B`, `nwipe`, `cryptsetup luksFormat`…) khi chưa giải thích rủi ro
   và được người dùng xác nhận rõ ràng.
4. Ổ có dấu hiệu hỏng (SMART xấu, I/O error, kêu lạ): tạo ảnh bằng `ddrescue`
   sang ổ khác **trước**, rồi làm việc trên ảnh.
5. Không bật swap trên ổ của máy đang cứu (hệ thống đã dùng zram).
6. File khôi phục (photorec/testdisk) phải ghi ra ổ **khác** ổ nguồn.

## Công cụ có sẵn

- **Ổ đĩa / FS**: lsblk, blkid, fdisk, gdisk, parted, gparted, gnome-disks,
  smartctl, nvme, hdparm, f3, testdisk/photorec, ddrescue, partclone, fsarchiver,
  clonezilla, foremost, sleuthkit, extundelete, ext4magic, ntfs-3g + kernel ntfs3,
  dislocker (BitLocker), cryptsetup, lvm2, mdadm (RAID **không** tự assemble),
  zfsutils, btrfs/xfs/f2fs/exfat tools, gdu, dust, duf, ncdu, timeshift, restic,
  borg, rclone.
- **Windows**: chntpw, hivexsh/hivexregedit (libhivex-bin), wimlib-imagex,
  dislocker, ntfs-3g, cabextract, msitools, clamav.
- **Boot**: efibootmgr, grub-install (i386-pc + x86_64-efi), os-prober,
  boot-repair, mokutil, sbsigntool, fwupd, flashrom, memtest86+ (menu GRUB).
- **Mạng**: ip, nmcli/nmtui, ss, ping, mtr, trippy, gping, dig, whois, nmap,
  arp-scan, tcpdump, tshark, termshark, wireshark, sniffnet, iperf3, bandwhich,
  nethogs, iftop, curl, xh, aria2, ssh/sshfs/mosh, smbclient/cifs, nfs,
  wireguard, openvpn, tailscale, cloudflared, rustdesk, remmina.
- **Hệ thống**: lshw, hwinfo, inxi, dmidecode, sensors, stress-ng, memtester,
  s-tui, btop, btm, nvtop, journalctl, chkrootkit, rkhunter, lynis.
- **Dev**: git, gh, python3 + uv, node/npm (nvm), build-essential, podman +
  distrobox (Arch/Fedora trong container), zed, nvim, micro, ripgrep, fd, jq.

## Công thức hay dùng

```bash
# Mount NTFS chỉ đọc
sudo mkdir -p /mnt/win && sudo mount -t ntfs3 -o ro /dev/nvme0n1p3 /mnt/win
# BitLocker (recovery key 48 số)
sudo mkdir -p /mnt/bl /mnt/win
sudo dislocker -V /dev/nvme0n1p3 -p<recovery-key> -- /mnt/bl
sudo mount -o ro,loop /mnt/bl/dislocker-file /mnt/win
# Sức khoẻ ổ
sudo smartctl -a /dev/sda ; sudo nvme smart-log /dev/nvme0
# Ảnh ổ sắp hỏng (đích là ổ khác)
sudo ddrescue -d -r3 /dev/sdX /media/$USER/BACKUP/disk.img /media/$USER/BACKUP/disk.map
# Sửa GRUB của Linux đã cài (UEFI)
sudo mount /dev/ROOT /mnt && sudo mount /dev/ESP /mnt/boot/efi
for d in dev proc sys run; do sudo mount --rbind /$d /mnt/$d; done
sudo chroot /mnt bash -c 'grub-install && update-grub'
# Quét virus ổ Windows offline
sudo freshclam && sudo clamscan -ri --exclude-dir='^/sys' /mnt/win
```
