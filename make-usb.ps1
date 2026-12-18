<#
.SYNOPSIS
  Chuẩn bị USB: USB cứu hộ (Ventoy + XPath Rescue + Windows/Ubuntu + vùng dữ liệu)
  hoặc USB lưu trữ thuần (một phân vùng exFAT).

.DESCRIPTION
  Rescue (mặc định), trên USB:
    [Ventoy exFAT]  XPath\xpath-rescue-*.iso + xpath-persistence.dat (lưu thay đổi)
                    Windows\Win11_*.iso      (bỏ qua TPM/Secure Boot/RAM + tài khoản MS)
                    Linux\ubuntu-*.iso       Drivers\   ventoy\ (theme XPath, ventoy.json)
    [VTOYEFI 32MB]  của Ventoy (Secure Boot)
    [XPATH_DATA]    exFAT -DataGB GB, chép file qua lại giữa các máy (Windows/Linux/macOS đọc được)

  Storage: xoá sạch USB, tạo một phân vùng exFAT (MBR, tương thích nhiều thiết bị nhất).

  Tự xin quyền admin (UAC). Xoá USB chỉ khi đĩa là USB, khớp -ExpectModel (nếu có) và bạn gõ
  xác nhận (hoặc -Yes). Không bao giờ đụng ổ hệ thống / ổ boot.

.EXAMPLE
  .\make-usb.ps1 -List                                   # liệt kê USB đang cắm
  .\make-usb.ps1 -Disk 3 -ExpectModel SanDisk            # USB cứu hộ (hỏi xác nhận)
  .\make-usb.ps1 -Disk 3 -Update                         # chỉ thay ISO XPath mới + cập nhật Ventoy, giữ dữ liệu
  .\make-usb.ps1 -Disk 3 -Update -ResetPersistence       # như trên + tạo lại file persistence (sạch)
  .\make-usb.ps1 -Mode Storage -Disk 4 -Label XPATH_STORE
#>
param(
    [ValidateSet("Rescue", "Storage")][string]$Mode = "Rescue",
    [int]$Disk = -1,
    [string]$ExpectModel,
    [switch]$List,
    [switch]$Update,
    [int]$DataGB = 16,
    [int]$PersistenceGB = 8,
    [string]$IsoDir = "",
    [string]$XPathIso,
    [string]$WindowsIso,
    [string]$UbuntuIso,
    [string]$Label,
    [string]$LogFile,
    [switch]$Yes,
    [switch]$ResetPersistence,  # xoá + tạo lại xpath-persistence.dat (nên dùng khi đổi ISO)
    [switch]$AllowNonUsb      # chỉ để thử trên ổ ảo VHD (test-usb-vhd.ps1)
)
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Root = $PSScriptRoot

function Info($m) { Write-Host "==> $m" -ForegroundColor Magenta }
function Ok($m) { Write-Host "  ✓ $m" -ForegroundColor Green }
function Warn($m) { Write-Host "  ! $m" -ForegroundColor Yellow }
function Die($m) { throw $m }
function Gb($b) { "{0:N1} GB" -f ($b / 1GB) }

function Show-UsbDisks {
    $d = Get-Disk | Where-Object BusType -eq "USB"
    if (-not $d) { Warn "Không thấy USB nào"; return }
    $d | Sort-Object Number | ForEach-Object {
        $vols = (Get-Partition -DiskNumber $_.Number -ErrorAction SilentlyContinue |
            Where-Object DriveLetter | ForEach-Object { "$($_.DriveLetter):" }) -join " "
        "  Disk {0}  {1,-28} {2,8}  {3}  {4}" -f $_.Number, $_.FriendlyName, (Gb $_.Size), $_.PartitionStyle, $vols
    }
}

if ($List) { Show-UsbDisks; return }

# --- Quyền admin -------------------------------------------------------------
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    $argv = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$PSCommandPath`"")
    foreach ($k in $PSBoundParameters.Keys) {
        $v = $PSBoundParameters[$k]
        if ($v -is [switch]) { if ($v) { $argv += "-$k" } }
        else { $argv += "-$k"; $argv += "`"$v`"" }
    }
    Info "Cần quyền admin — mở cửa sổ PowerShell mới (UAC)…"
    $p = Start-Process powershell.exe -Verb RunAs -ArgumentList $argv -Wait -PassThru
    exit $p.ExitCode
}

if ($LogFile) { Start-Transcript -Path $LogFile -Force | Out-Null }
$exitCode = 0
try {

# --- Chọn & kiểm tra đĩa -------------------------------------------------------
if ($Disk -lt 0) {
    Show-UsbDisks
    $Disk = [int](Read-Host "Số Disk của USB")
}
$d = Get-Disk -Number $Disk
if ($d.BusType -ne "USB" -and -not ($AllowNonUsb -and $d.BusType -eq "File Backed Virtual")) { Die "Disk $Disk ($($d.FriendlyName)) không phải USB — dừng." }
if ($d.IsBoot -or $d.IsSystem) { Die "Disk $Disk là ổ hệ thống/boot — dừng." }
if ($ExpectModel -and $d.FriendlyName -notlike "*$ExpectModel*") {
    Die "Disk $Disk là '$($d.FriendlyName)', không khớp -ExpectModel '$ExpectModel' — dừng."
}
if ($d.Size -lt 7GB -or $d.Size -gt 2TB) { Die "Dung lượng $(Gb $d.Size) bất thường cho USB — dừng." }
Info "USB: Disk $Disk  $($d.FriendlyName)  $(Gb $d.Size)  ($($d.PartitionStyle))"
Get-Partition -DiskNumber $Disk -ErrorAction SilentlyContinue | ForEach-Object {
    $v = $_ | Get-Volume -ErrorAction SilentlyContinue
    "     p{0}  {1,9}  {2}  {3}" -f $_.PartitionNumber, (Gb $_.Size), $(if ($_.DriveLetter) { "$($_.DriveLetter):" } else { "  " }), $v.FileSystemLabel
}

function Confirm-Wipe {
    if ($Yes) { Warn "-Yes: bỏ qua xác nhận"; return }
    Write-Host ""
    Write-Host "  TOÀN BỘ DỮ LIỆU trên Disk $Disk ($($d.FriendlyName)) sẽ bị XOÁ." -ForegroundColor Red
    $a = Read-Host "  Gõ XOA $Disk để tiếp tục"
    if ($a -ne "XOA $Disk") { Die "Đã huỷ." }
}

function Get-DiskVolumeLetter([int]$num, [int]$part) {
    $p = Get-Partition -DiskNumber $num -PartitionNumber $part
    if (-not $p.DriveLetter -or $p.DriveLetter -eq [char]0) {
        $p | Add-PartitionAccessPath -AssignDriveLetter
        Start-Sleep 2
        $p = Get-Partition -DiskNumber $num -PartitionNumber $part
    }
    "$($p.DriveLetter):"
}

# --- USB lưu trữ thuần --------------------------------------------------------
if ($Mode -eq "Storage") {
    if (-not $Label) { $Label = "XPATH_STORE" }
    Confirm-Wipe
    Info "Xoá & tạo phân vùng exFAT '$Label'"
    if ($d.PartitionStyle -ne "RAW") { Clear-Disk -Number $Disk -RemoveData -RemoveOEM -Confirm:$false }
    # Clear-Disk có khi giữ nguyên kiểu GPT (ổ trống) thay vì về RAW
    $style = (Get-Disk -Number $Disk).PartitionStyle
    if ($style -eq "RAW") { Initialize-Disk -Number $Disk -PartitionStyle MBR }
    elseif ($style -ne "MBR") { Set-Disk -Number $Disk -PartitionStyle MBR }
    $p = New-Partition -DiskNumber $Disk -UseMaximumSize -AssignDriveLetter
    $v = $p | Format-Volume -FileSystem exFAT -NewFileSystemLabel $Label -Confirm:$false
    Ok "Xong: $($p.DriveLetter):  $Label  $(Gb $v.Size)"
    return
}

# --- USB cứu hộ: chuẩn bị file -----------------------------------------------
function Find-Iso([string]$given, [string]$dir, [string]$pattern, [string]$exclude = "") {
    if ($given) { return (Resolve-Path $given).Path }
    if (-not $dir) { return }
    $f = Get-ChildItem (Join-Path $dir $pattern) -ErrorAction SilentlyContinue |
        Where-Object { -not $exclude -or $_.Name -notmatch $exclude } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($f) { $f.FullName }
}
$xpath = Find-Iso $XPathIso (Join-Path $Root "out") "xpath-rescue-*.iso"
if (-not $xpath) { Die "Chưa có ISO XPath trong out\ — chạy .\build.ps1 trước" }
$kit = Join-Path $Root "out\ventoy-kit"
if (-not (Test-Path "$kit\ventoy\theme\xpath\theme.txt")) { Die "Thiếu out\ventoy-kit (build lại stage iso)" }
$win = Find-Iso $WindowsIso $IsoDir "Win11*.iso"
# Bộ cài của ISO Ubuntu 26.04 bản gốc (kernel 7.0.0-14) chết ở bước chép hệ thống do lỗi overlayfs
# (LP #2150640, sửa từ kernel 7.0.0-28): chỉ nhận 26.04.1 trở lên.
$ubuBroken = '^ubuntu-26\.04-desktop-'
$ubu = Find-Iso $UbuntuIso $IsoDir "ubuntu-*.iso" $ubuBroken
if ($ubu -and (Split-Path $ubu -Leaf) -match $ubuBroken) {
    Warn "Bỏ qua $(Split-Path $ubu -Leaf): bộ cài Ubuntu 26.04 bản gốc lỗi (LP #2150640), dùng 26.04.1 trở lên"
    $ubu = $null
}
Info "XPath:   $xpath"
if ($win) { Info "Windows: $win" } else { Warn "Không có ISO Windows" }
if ($ubu) { Info "Ubuntu:  $ubu" } else { Warn "Không có ISO Ubuntu" }

# Ventoy cho Windows (bản mới nhất, kiểm tra SHA256)
function Get-Ventoy {
    $rel = Invoke-RestMethod "https://api.github.com/repos/ventoy/Ventoy/releases/latest" -UseBasicParsing
    $ver = $rel.tag_name.TrimStart("v")
    $dir = Join-Path $Root "out\tools\ventoy-$ver"
    $exe = Join-Path $dir "Ventoy2Disk.exe"
    if (Test-Path $exe) { return $exe }
    $zipName = "ventoy-$ver-windows.zip"
    $tmp = Join-Path $env:TEMP $zipName
    $url = ($rel.assets | Where-Object name -eq $zipName).browser_download_url
    $sumUrl = ($rel.assets | Where-Object name -eq "sha256.txt").browser_download_url
    Info "Tải Ventoy $ver"
    Invoke-WebRequest $url -OutFile $tmp -UseBasicParsing
    $sumFile = "$tmp.sha256.txt"
    Invoke-WebRequest $sumUrl -OutFile $sumFile -UseBasicParsing
    $want = (Get-Content $sumFile |
        Where-Object { $_ -match [regex]::Escape($zipName) }) -replace "\s.*", ""
    $got = (Get-FileHash $tmp -Algorithm SHA256).Hash
    if (-not $want -or $got -ne $want.Trim().ToUpper()) { Die "SHA256 Ventoy không khớp ($got vs $want)" }
    Ok "SHA256 Ventoy khớp"
    $x = Join-Path $env:TEMP "ventoy-$ver-x"
    Remove-Item $x -Recurse -Force -ErrorAction SilentlyContinue
    Expand-Archive $tmp -DestinationPath $x
    New-Item -ItemType Directory -Force (Split-Path $dir) | Out-Null
    Move-Item (Join-Path $x "ventoy-$ver") $dir
    Remove-Item $tmp, $sumFile, $x -Recurse -Force -ErrorAction SilentlyContinue
    $exe
}

function Invoke-Ventoy([string[]]$cliArgs) {
    $exe = Get-Ventoy
    $vdir = Split-Path $exe
    Remove-Item (Join-Path $vdir "cli_*.txt") -ErrorAction SilentlyContinue
    Info "Ventoy2Disk $($cliArgs -join ' ')"
    $p = Start-Process $exe -ArgumentList (@("VTOYCLI") + $cliArgs) -WorkingDirectory $vdir -PassThru -Wait
    $done = Join-Path $vdir "cli_done.txt"
    for ($i = 0; $i -lt 600 -and -not (Test-Path $done); $i++) { Start-Sleep 1 }
    $log = Join-Path $vdir "cli_log.txt"
    if (-not (Test-Path $done) -or (Get-Content $done -Raw).Trim() -ne "0") {
        if (Test-Path $log) { Get-Content $log -Tail 30 | ForEach-Object { "    $_" } }
        Die "Ventoy2Disk lỗi (exit $($p.ExitCode)) — xem $log"
    }
    Ok "Ventoy2Disk xong"
    Start-Sleep 3
    Update-HostStorageCache
}

function Copy-Verified([string]$src, [string]$dstDir) {
    New-Item -ItemType Directory -Force $dstDir | Out-Null
    $name = Split-Path $src -Leaf
    $dst = Join-Path $dstDir $name
    $sumFile = "$src.sha256"
    $want = if (Test-Path $sumFile) { ((Get-Content $sumFile -Raw) -split "\s")[0].ToUpper() }
            else { (Get-FileHash $src -Algorithm SHA256).Hash }
    if ((Test-Path $dst) -and (Get-Item $dst).Length -eq (Get-Item $src).Length -and
        (Get-FileHash $dst -Algorithm SHA256).Hash -eq $want) { Ok "$name đã có, khớp SHA256"; return }
    Info "Chép $name ($(Gb (Get-Item $src).Length))"
    $t0 = Get-Date
    Copy-Item $src $dst -Force
    $sec = [math]::Max(1, ((Get-Date) - $t0).TotalSeconds)
    $got = (Get-FileHash $dst -Algorithm SHA256).Hash
    if ($got -ne $want) { Die "SHA256 $name sau khi chép KHÔNG khớp — USB lỗi?" }
    Ok ("$name  ({0:N0} MB/s, SHA256 khớp)" -f ((Get-Item $src).Length / 1MB / $sec))
}

function New-Persistence([string]$dst, [int]$gb) {
    if (Test-Path $dst) { Ok "Giữ file persistence cũ: $dst"; return }
    Info "Tạo persistence ${gb} GB (ext4, nhãn casper-rw) bằng WSL"
    # Tối ưu cho USB ghi chậm: không journal (jbd2 chờ commit làm app đứng hình), khởi tạo sẵn
    # inode table (không để ext4lazyinit ghi nền lên USB ở lần boot đầu), không chừa block cho root.
    # Đổi lại: nên tắt máy đàng hoàng; hỏng thì tạo lại bằng -ResetPersistence.
    $mkfs = "mkfs.ext4 -q -F -L casper-rw -m 0 -O ^has_journal -E lazy_itable_init=0,lazy_journal_init=0"
    $out = wsl.exe -d Ubuntu -u root -- sh -c "rm -f /tmp/xpath-persistence.dat && truncate -s ${gb}G /tmp/xpath-persistence.dat && $mkfs /tmp/xpath-persistence.dat && echo OK"
    if (($out -join "") -notmatch "OK") { Die "Không tạo được persistence qua WSL: $out" }
    $src = "\\wsl.localhost\Ubuntu\tmp\xpath-persistence.dat"
    $t0 = Get-Date
    Copy-Item $src $dst -Force
    wsl.exe -d Ubuntu -u root -- rm -f /tmp/xpath-persistence.dat
    Ok ("persistence xong ({0:N0} s)" -f ((Get-Date) - $t0).TotalSeconds)
}

# JSON viết tay: giữ nguyên tiếng Việt (UTF-8, không BOM, không \uXXXX)
function ConvertTo-PlainJson($o, [int]$ind = 0) {
    $sp = "  " * $ind; $sp2 = "  " * ($ind + 1)
    if ($null -eq $o) { return "null" }
    if ($o -is [string]) {
        $s = $o.Replace('\', '\\').Replace('"', '\"').Replace("`n", '\n').Replace("`r", '\r').Replace("`t", '\t')
        return "`"$s`""
    }
    if ($o -is [bool]) { return $o.ToString().ToLower() }
    if ($o -is [int] -or $o -is [long] -or $o -is [double]) { return "$o" }
    if ($o -is [System.Collections.IEnumerable]) {
        $items = @($o | ForEach-Object { $sp2 + (ConvertTo-PlainJson $_ ($ind + 1)) })
        if (-not $items) { return "[]" }
        return "[`n" + ($items -join ",`n") + "`n$sp]"
    }
    $props = @($o.PSObject.Properties | ForEach-Object { "$sp2`"$($_.Name)`": " + (ConvertTo-PlainJson $_.Value ($ind + 1)) })
    return "{`n" + ($props -join ",`n") + "`n$sp}"
}

function Write-VentoyJson([string]$vroot, [string]$xpathName) {
    $ver = if ($xpathName -match "xpath-rescue-([\d.]+)-") { $Matches[1] } else { "" }
    $tpl = Get-Content (Join-Path $Root "src\iso\ventoy.json") -Raw -Encoding UTF8
    $j = ($tpl -replace "@ISO_NAME@", $xpathName -replace "@VERSION@", $ver) | ConvertFrom-Json
    $alias = [System.Collections.ArrayList]@($j.menu_alias)
    $tips = [System.Collections.ArrayList]@($j.menu_tip.tips)
    foreach ($f in Get-ChildItem "$vroot\Windows\*.iso" -ErrorAction SilentlyContinue) {
        $n = if ($f.Name -match "^Win(\d+)_(\w+?)_") { "Cài Windows $($Matches[1]) $($Matches[2])" } else { "Cài Windows — $($f.BaseName)" }
        [void]$alias.Add([pscustomobject]@{ image = "/Windows/$($f.Name)"; alias = $n })
        [void]$tips.Add([pscustomobject]@{ image = "/Windows/$($f.Name)"; tip = "Bỏ qua TPM/Secure Boot/RAM. Rút mạng để tạo tài khoản offline." })
    }
    foreach ($f in Get-ChildItem "$vroot\Linux\*.iso" -ErrorAction SilentlyContinue) {
        $n = if ($f.Name -match "^ubuntu-([\d.]+)-desktop") { "Cài / dùng thử Ubuntu $($Matches[1])" } else { $f.BaseName }
        [void]$alias.Add([pscustomobject]@{ image = "/Linux/$($f.Name)"; alias = $n })
        [void]$tips.Add([pscustomobject]@{ image = "/Linux/$($f.Name)"; tip = "Bộ cài Ubuntu gốc của Canonical" })
    }
    $j.menu_alias = $alias.ToArray()
    $j.menu_tip.tips = $tips.ToArray()
    New-Item -ItemType Directory -Force "$vroot\ventoy" | Out-Null
    [IO.File]::WriteAllText("$vroot\ventoy\ventoy.json", (ConvertTo-PlainJson $j) + "`n", (New-Object Text.UTF8Encoding $false))
    Ok "ventoy\ventoy.json"
}

# --- Ghi USB ---------------------------------------------------------------
$need = (Get-Item $xpath).Length + $(if ($win) { (Get-Item $win).Length } else { 0 }) +
    $(if ($ubu) { (Get-Item $ubu).Length } else { 0 }) + [int64]$PersistenceGB * 1GB + 512MB
if ($Update) {
    $vt = Get-Partition -DiskNumber $Disk -PartitionNumber 2 -ErrorAction SilentlyContinue | Get-Volume -ErrorAction SilentlyContinue
    if ($vt.FileSystemLabel -ne "VTOYEFI") { Die "Disk $Disk chưa cài Ventoy — bỏ -Update để cài mới." }
    $va = @("/U", "/PhyDrive:$Disk")
    if ($AllowNonUsb) { $va += "/NOUSBCheck" }
    Invoke-Ventoy $va
} else {
    $ventoyBytes = $d.Size - [int64]$DataGB * 1GB - 64MB
    if ($need -gt $ventoyBytes) { Die "Không đủ chỗ: cần $(Gb $need), phần Ventoy chỉ $(Gb $ventoyBytes) — giảm -DataGB/-PersistenceGB." }
    Info "Dự kiến: Ventoy $(Gb $ventoyBytes) (dùng $(Gb $need)) + XPATH_DATA $DataGB GB"
    Confirm-Wipe
    $va = @("/I", "/PhyDrive:$Disk", "/GPT", "/R:$($DataGB * 1024)")
    if ($AllowNonUsb) { $va += "/NOUSBCheck" }
    Invoke-Ventoy $va
    Info "Tạo phân vùng dữ liệu XPATH_DATA (exFAT)"
    $p = New-Partition -DiskNumber $Disk -UseMaximumSize -AssignDriveLetter
    $dv = $p | Format-Volume -FileSystem exFAT -NewFileSystemLabel "XPATH_DATA" -Confirm:$false
    Ok "XPATH_DATA: $($p.DriveLetter):  $(Gb $dv.Size)"
}

$V = Get-DiskVolumeLetter $Disk 1
Info "Phân vùng Ventoy: $V"
robocopy $kit "$V\" /E /NFL /NDL /NJH /NJS /NP /XF HUONG-DAN.txt | Out-Null
if ($LASTEXITCODE -ge 8) { Die "robocopy kit lỗi ($LASTEXITCODE)" }
Copy-Item (Join-Path $kit "HUONG-DAN.txt") "$V\ventoy\HUONG-DAN.txt" -Force
attrib +h "$V\autorun.inf" 2>$null; attrib +h "$V\xpath.ico" 2>$null
Ok "Theme + cấu hình Ventoy"

# ISO XPath: bản mới thay bản cũ
$xname = Split-Path $xpath -Leaf
Get-ChildItem "$V\XPath\xpath-rescue-*.iso" -ErrorAction SilentlyContinue | Where-Object Name -ne $xname |
    ForEach-Object { Remove-Item $_.FullName -Force; Ok "Xoá bản cũ $($_.Name)" }
Copy-Verified $xpath "$V\XPath"
if ($win) { Copy-Verified $win "$V\Windows" }
if ($ubu) {
    # ISO Ubuntu: bản mới thay bản cũ (để lại thì menu Ventoy hiện cả hai)
    $uname = Split-Path $ubu -Leaf
    Get-ChildItem "$V\Linux\ubuntu-*-desktop-*.iso" -ErrorAction SilentlyContinue | Where-Object Name -ne $uname |
        ForEach-Object { Remove-Item $_.FullName -Force; Ok "Xoá bản cũ $($_.Name)" }
    Copy-Verified $ubu "$V\Linux"
} else {
    Get-ChildItem "$V\Linux\*.iso" -ErrorAction SilentlyContinue | Where-Object Name -match $ubuBroken |
        ForEach-Object { Warn "USB còn $($_.Name): bộ cài này lỗi (LP #2150640), thay bằng -UbuntuIso <ISO 26.04.1+>" }
}
$pdat = "$V\XPath\xpath-persistence.dat"
if ($ResetPersistence -and (Test-Path $pdat)) { Remove-Item $pdat -Force; Ok "Xoá persistence cũ" }
elseif ($Update -and (Test-Path $pdat)) {
    Warn "Giữ persistence cũ: thay đổi hệ thống (/etc, gói apt) từ ISO trước sẽ đè lên ISO mới."
    Warn "Gặp lỗi lạ sau khi cập nhật thì chạy lại với -ResetPersistence (mất dữ liệu đã lưu)."
}
if ($PersistenceGB -gt 0) { New-Persistence $pdat $PersistenceGB }
Write-VentoyJson $V $xname

$vol = Get-Volume -DriveLetter $V.TrimEnd(":")
Info "Xong. Ventoy $V còn trống $(Gb $vol.SizeRemaining) / $(Gb $vol.Size)"
Get-ChildItem $V -Recurse -File | Where-Object { $_.FullName -notmatch "\\ventoy\\theme\\" } |
    ForEach-Object { "     {0,9}  {1}" -f (Gb $_.Length), $_.FullName.Substring(3) }

} catch {
    Write-Host "LỖI: $_" -ForegroundColor Red
    $exitCode = 1
} finally {
    if ($LogFile) { Stop-Transcript | Out-Null }
}
if (-not $Yes) { Read-Host "Enter để đóng" | Out-Null }
exit $exitCode
