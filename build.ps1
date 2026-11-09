<#
.SYNOPSIS
  Build XPath Rescue ISO từ Windows (WSL Ubuntu + podman rootful).

.EXAMPLE
  .\build.ps1                    # build; lần trước dừng giữa chừng thì tự chạy tiếp
  .\build.ps1 --clean            # build lại từ đầu (giữ cache tải về)
  .\build.ps1 --from 60-gnome    # chạy lại từ một stage (xem --list)
  .\build.ps1 --list             # trạng thái các stage
  .\build.ps1 --shell            # mở shell trong chroot để gỡ lỗi

.NOTES
  ISO xuất ra thư mục out\. Rootfs dựng trong podman volume "xpath-iso-work"
  (nằm trong ổ ảo của WSL, cần ~25GB trống).
#>
param(
    [string]$Distro = "Ubuntu",
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$BuildArgs
)
$ErrorActionPreference = "Stop"
$proj = ($PSScriptRoot -replace '\\', '/')
$wslProj = (wsl.exe -d $Distro -- wslpath -a "$proj").Trim()
if (-not $wslProj) { throw "Không chuyển được đường dẫn sang WSL ($proj)" }

Write-Host "==> Build XPath Rescue trong WSL '$Distro' ($wslProj)" -ForegroundColor Magenta
wsl.exe -d $Distro -u root -- bash "$wslProj/src/run-in-container.sh" @BuildArgs
exit $LASTEXITCODE
