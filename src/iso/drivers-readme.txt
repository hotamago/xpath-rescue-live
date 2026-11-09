Driver cho bộ cài Windows
=========================

Bộ cài Windows 11 "không thấy ổ cứng" (thường gặp ở laptop Intel đời 11 trở lên đang bật
Intel VMD / RST trong BIOS):

  Cách 1 — nạp driver:
    1. Tải "Intel Rapid Storage Technology Driver" đúng đời CPU từ trang của hãng laptop
       (Dell/HP/Lenovo/ASUS…) hoặc intel.com, lấy bản F6 / "VMD" (thư mục có file iaStorVD.inf).
       Với SetupRST.exe của Intel:  SetupRST.exe -extractdrivers <thư mục>
    2. Chép thư mục driver vào đây (Drivers\).
    3. Trong bộ cài Windows: "Load driver" -> Browse -> Drivers\... -> chọn iaStorVD.

  Cách 2 — tắt VMD trong BIOS (chuyển SATA mode sang AHCI).
    Chỉ làm khi cài MỚI. Máy đang chạy Windows mà đổi chế độ sẽ không boot được
    (trừ khi đã chuẩn bị trước bằng Safe Mode).

Driver mạng Wi-Fi không có sẵn trong bộ cài: không cần cho lúc cài vì Ventoy đã bật
"bỏ qua tài khoản Microsoft" (cài offline, tạo tài khoản local) — cài driver sau trong Windows.

Lấy driver từ chính máy Windows cũ trước khi cài lại (chạy PowerShell quyền admin):
    Export-WindowsDriver -Online -Destination D:\Drivers-backup
