# Ghi USB, lưu thay đổi (persistence) và Ventoy

ISO là **hybrid**: ghi thẳng lên USB hoặc chép vào Ventoy đều boot được trên BIOS lẫn UEFI,
kể cả khi bật Secure Boot.

## Cách 1 — Ghi thẳng (đơn giản nhất)

- **Windows**: Rufus → chọn ISO → khi hỏi chọn **"Write in DD Image mode"**.
- **Linux / từ chính XPath Rescue**: GNOME Disks → *Restore Disk Image*, hoặc
  `sudo dd if=xpath-rescue-*.iso of=/dev/sdX bs=4M status=progress oflag=sync`.

**Lưu thay đổi**: boot mục *"lưu thay đổi (persistent)"*. Lần đầu, casper tự tạo phân vùng
nhãn `writable` trên phần trống còn lại của USB; từ đó các thay đổi (đăng nhập AI CLI,
cài thêm gói, file trong home…) được giữ lại. Muốn tự tạo trước: thêm phân vùng ext4 nhãn
`writable` vào phần trống của USB.

## Cách 2 — Ventoy (khuyên dùng: một USB chứa nhiều ISO)

### Tự động: `make-usb.ps1` (Windows)

```powershell
.\make-usb.ps1 -List                              # xem USB đang cắm (số Disk, model, dung lượng)
.\make-usb.ps1 -Disk 3 -ExpectModel SanDisk       # tạo USB cứu hộ (XOÁ USB, hỏi gõ "XOA 3")
.\make-usb.ps1 -Disk 3 -Update                    # build ISO mới xong: thay ISO XPath + cập nhật Ventoy, giữ mọi thứ khác
.\make-usb.ps1 -Disk 3 -Update -ResetPersistence  # như trên + tạo lại persistence sạch (khuyên dùng khi ISO đổi nhiều)
.\make-usb.ps1 -Mode Storage -Disk 4              # USB lưu trữ thuần: một phân vùng exFAT
```

Script tự xin quyền admin, chỉ nhận ổ **USB** (không bao giờ đụng ổ hệ thống), tải Ventoy mới
nhất (kiểm tra SHA256), chép ISO rồi **kiểm tra SHA256 sau khi chép**. Tuỳ chọn: `-DataGB 16`,
`-PersistenceGB 8`, `-IsoDir "C:\ISOs"`, `-WindowsIso`, `-UbuntuIso`.
Persistence được tạo bằng WSL (`mkfs.ext4` không journal, inode table khởi tạo sẵn — USB rẻ ghi
ngẫu nhiên rất chậm, journal làm app đứng hình). Nên tắt máy đàng hoàng; persistence hỏng thì
`-Update -ResetPersistence`.

**Tốc độ:** Ventoy luôn gắn persistence, kể cả khi chọn "Chạy từ RAM" → mọi thay đổi vẫn ghi
xuống USB. Vì vậy mục **"Chạy từ RAM — nhanh nhất, không lưu thay đổi"** thêm `nopersistent`:
toàn bộ hệ thống nằm trên RAM, không ghi gì xuống USB (rút USB ra được). Cần máy ≥ 8 GB RAM
(riêng ISO đã chiếm ~3,5 GB; VM 4 GB bị treo khi thử). Muốn giữ thay đổi thì
chọn mục Live mặc định (persistence); `~/.cache` luôn nằm trên RAM để đỡ ghi USB.

Bố cục USB cứu hộ:

```
[Ventoy, exFAT]   XPath\xpath-rescue-<ver>-amd64.iso
                  XPath\xpath-persistence.dat      lưu thay đổi (ext4, nhãn casper-rw)
                  Windows\Win11_<rel>_English_x64.iso
                  Linux\ubuntu-26.04.1-desktop-amd64.iso
                  Drivers\                         driver Intel RST/VMD… cho bộ cài Windows
                  ventoy\ventoy.json + theme XPath
[VTOYEFI 32 MB]   phần boot của Ventoy (Secure Boot)
[XPATH_DATA]      exFAT 16 GB — chép file qua lại giữa các máy
```

`ventoy.json` (sinh từ `src/iso/ventoy.json`): theme XPath, tên menu tiếng Việt, tự chọn XPath
sau 15 giây, persistence cho XPath, và với Windows 11: **bỏ qua kiểm tra TPM/Secure Boot/RAM/CPU**
(`VTOY_WIN11_BYPASS_CHECK`) và **cho tạo tài khoản offline** (`VTOY_WIN11_BYPASS_NRO` — không
cắm mạng / không nối Wi-Fi lúc cài thì mới hiện lựa chọn tài khoản local).

Windows 11 mới nhất tải bằng [Fido](https://github.com/pbatard/Fido) (link chính chủ Microsoft):

```powershell
.\Fido.ps1 -Win 11 -Rel Latest -Ed Pro -Lang English -Arch x64 -GetUrl
```

### Cập nhật ISO từ Linux

`make-usb.ps1` chỉ chạy trên Windows. Trên Linux, sau `sudo bash src/run-in-container.sh`, thay ISO trên USB Ventoy
đã cắm (giữ persistence và mọi thứ khác; tên ISO không đổi trong tháng nên `ventoy.json` giữ nguyên):

```sh
D=/run/media/$USER/Ventoy/XPath
cp out/xpath-rescue-*-amd64.iso "$D/new.iso.part" && sync
sudo sh -c 'echo 3 > /proc/sys/vm/drop_caches'     # để sha256sum đọc lại từ USB, không từ cache
sha256sum "$D/new.iso.part"; cat out/xpath-rescue-*-amd64.iso.sha256
mv "$D/new.iso.part" "$D/xpath-rescue-<ver>-amd64.iso" && sync   # chỉ khi hai mã khớp
```

### Chép tay

1. Cài Ventoy lên USB (Ventoy2Disk trên Windows, hoặc `xpath-ventoy` ngay trong XPath Rescue).
2. Chép toàn bộ `out\ventoy-kit\` vào gốc phân vùng Ventoy, ISO XPath vào `XPath\`.
3. Persistence: `sudo /opt/ventoy/CreatePersistentImg.sh -s 8192 -l casper-rw -o xpath-persistence.dat`
   rồi đặt vào `XPath\` (đường dẫn đã khai báo sẵn trong `ventoy/ventoy.json`).

### Lưu ý

- **Secure Boot**: lần đầu boot USB Ventoy trên một máy, Ventoy yêu cầu *Enroll key* (MOK) một
  lần — chọn *Enroll key from disk → VTOYEFI → ENROLL_THIS_KEY_IN_MOKMANAGER.cer*.
- Khi chọn XPath Rescue, Ventoy hỏi dùng file persistence hay không (10 giây sau tự chọn
  *có persistence*). Không cần chọn mục "Lưu thay đổi" trong GRUB của XPath — Ventoy đã gắn sẵn
  file `casper-rw`, mục mặc định cũng lưu. Cắm USB mà không bấm gì: Ventoy → XPath → persistence
  → GNOME, tự động hết.
- **ISO Ubuntu**: dùng 26.04.1 trở lên. Bộ cài của ISO 26.04 bản gốc (kernel 7.0.0-14) hay chết ở
  bước chép hệ thống, log báo `rsync error: error in rsync protocol data stream (code 12)` do lỗi
  overlayfs ([LP #2150640](https://bugs.launchpad.net/ubuntu/+source/linux/+bug/2150640), sửa từ
  kernel 7.0.0-28). `make-usb.ps1` tự bỏ qua bản này; khi chép ISO Ubuntu mới, bản cũ trong `Linux\`
  bị xoá để menu Ventoy không còn mục lỗi.
- Đã thử trên VirtualBox (ổ ảo VHD tạo bằng chính `make-usb.ps1`): menu Ventoy theme XPath,
  persistence giữ được file qua lần khởi động lại, bộ cài Windows 11 26H2 lên tới màn hình chọn ngôn ngữ.

## Mẹo

- Boot mục **"chạy từ RAM"** (cần ≥ 8 GB RAM): nạp toàn bộ hệ thống vào RAM, rút USB ra được,
  chạy nhanh hơn hẳn trên USB chậm.
- Máy lỗi màn hình đen: *Tuỳ chọn nâng cao → Đồ hoạ an toàn (nomodeset)*.
- Máy Windows bật BitLocker: chuẩn bị **recovery key** (aka.ms/myrecoverykey) trước khi cứu.
- Cắm USB vào Windows sẽ hiện icon + nhãn XPath Rescue (autorun.inf).
