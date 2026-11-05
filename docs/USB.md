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

1. Cài Ventoy lên USB (Ventoy2Disk trên Windows, hoặc `xpath-ventoy` ngay trong XPath Rescue).
2. Chép `xpath-rescue-*.iso`, Windows 11 ISO, Ubuntu ISO… vào phân vùng Ventoy.
3. **Lưu thay đổi với Ventoy**: tạo file persistence rồi khai báo trong `ventoy/ventoy.json`:

   ```bash
   # trên Linux (hoặc trong XPath Rescue); 8192 MB, nhãn casper-rw
   sudo /opt/ventoy/CreatePersistentImg.sh -s 8192 -l casper-rw -o xpath-persistence.dat
   ```

   ```json
   {
     "persistence": [
       { "image": "/xpath-rescue-2026.11-amd64.iso", "backend": "/xpath-persistence.dat" }
     ]
   }
   ```

   (Windows: dùng `CreatePersistentImg` trong thư mục Ventoy, hoặc tải file .dat dựng sẵn.)

4. **Secure Boot với Ventoy**: lần đầu boot, Ventoy yêu cầu *Enroll key* (MOK) một lần.

## Mẹo

- Boot mục **"chạy từ RAM"** (cần ≥ 8 GB RAM): nạp toàn bộ hệ thống vào RAM, rút USB ra được,
  chạy nhanh hơn hẳn trên USB chậm.
- Máy lỗi màn hình đen: *Tuỳ chọn nâng cao → Đồ hoạ an toàn (nomodeset)*.
- Máy Windows bật BitLocker: chuẩn bị **recovery key** (aka.ms/myrecoverykey) trước khi cứu.
- Cắm USB vào Windows sẽ hiện icon + nhãn XPath Rescue (autorun.inf).
