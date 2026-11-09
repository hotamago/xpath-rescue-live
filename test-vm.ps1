<#
.SYNOPSIS
  Chạy thử ISO XPath Rescue trong VirtualBox.

.EXAMPLE
  .\test-vm.ps1                       # ISO mới nhất trong out\, UEFI, mở cửa sổ VM
  .\test-vm.ps1 -Firmware bios        # thử boot Legacy BIOS
  .\test-vm.ps1 -SecureBoot           # thử UEFI + Secure Boot (khoá Microsoft)
  .\test-vm.ps1 -Headless -Screenshot shot.png -WaitSeconds 90
  .\test-vm.ps1 -Stop                 # tắt VM
#>
param(
    [string]$Iso,
    [ValidateSet("efi", "bios")][string]$Firmware = "efi",
    [switch]$SecureBoot,
    [int]$MemoryMB = 4096,
    [int]$Cpus = 4,
    [string]$VmName = "XPath-Rescue-Test",
    [switch]$Headless,
    [string]$Screenshot,
    [int]$WaitSeconds = 0,
    [switch]$Stop
)
$ErrorActionPreference = "Stop"
$vbox = Join-Path $env:ProgramFiles "Oracle\VirtualBox\VBoxManage.exe"
if (-not (Test-Path $vbox)) { throw "Không thấy VBoxManage: $vbox" }
function VB { & $vbox @args; if ($LASTEXITCODE -ne 0) { throw "VBoxManage $($args -join ' ') lỗi ($LASTEXITCODE)" } }

$exists = (& $vbox list vms) -match "`"$VmName`""
$running = (& $vbox list runningvms) -match "`"$VmName`""

if ($Stop) {
    if ($running) { VB controlvm $VmName poweroff | Out-Null; Write-Host "Đã tắt $VmName" }
    return
}
$bootParams = @('Iso', 'Firmware', 'SecureBoot', 'MemoryMB', 'Cpus', 'Headless') |
    Where-Object { $PSBoundParameters.ContainsKey($_) }
if ($Screenshot -and $running -and -not $bootParams) {
    # VM đang chạy: chỉ chụp màn hình (sau khi chờ nếu có)
    if ($WaitSeconds -gt 0) { Start-Sleep -Seconds $WaitSeconds }
    $shot = if ([IO.Path]::IsPathRooted($Screenshot)) { $Screenshot } else { Join-Path (Get-Location) $Screenshot }
    VB controlvm $VmName screenshotpng $shot
    Write-Host "Ảnh chụp: $shot"
    return
}

if (-not $Iso) {
    $latest = Get-ChildItem (Join-Path $PSScriptRoot "out\*.iso") -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $latest) { throw "Chưa có ISO trong out\ — chạy .\build.ps1 trước" }
    $Iso = $latest.FullName
}
$Iso = (Resolve-Path $Iso).Path
Write-Host "ISO: $Iso" -ForegroundColor Magenta

if ($running) { VB controlvm $VmName poweroff | Out-Null; Start-Sleep 2 }
if ($exists) { VB unregistervm $VmName --delete | Out-Null }

VB createvm --name $VmName --ostype Ubuntu_64 --register | Out-Null
VB modifyvm $VmName --memory $MemoryMB --cpus $Cpus --firmware $Firmware `
    --graphicscontroller vmsvga --vram 128 --nic1 nat --mouse usbtablet `
    --usb-xhci on --rtc-use-utc on --audio-enabled off `
    --natpf1 "ssh,tcp,127.0.0.1,2222,,22" | Out-Null
VB storagectl $VmName --name SATA --add sata --portcount 2 | Out-Null
VB storageattach $VmName --storagectl SATA --port 0 --device 0 --type dvddrive --medium $Iso | Out-Null

if ($SecureBoot) {
    if ($Firmware -ne "efi") { throw "Secure Boot cần -Firmware efi" }
    VB modifynvram $VmName inituefivarstore | Out-Null
    VB modifynvram $VmName enrollmssignatures | Out-Null
    VB modifynvram $VmName enrollorclpk | Out-Null
    VB modifynvram $VmName secureboot --enable | Out-Null
    Write-Host "Secure Boot: BẬT" -ForegroundColor Yellow
}

$type = if ($Headless) { "headless" } else { "gui" }
VB startvm $VmName --type $type | Out-Null
Write-Host "Đã khởi động $VmName ($Firmware, $type)" -ForegroundColor Green

if ($WaitSeconds -gt 0) { Start-Sleep -Seconds $WaitSeconds }
if ($Screenshot) {
    $shot = if ([IO.Path]::IsPathRooted($Screenshot)) { $Screenshot } else { Join-Path (Get-Location) $Screenshot }
    VB controlvm $VmName screenshotpng $shot
    Write-Host "Ảnh chụp: $shot"
}
