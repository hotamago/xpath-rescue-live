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
[CmdletBinding(PositionalBinding=$false)]
param(
    [string]$Distro = "Ubuntu",
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$BuildArgs
)
$ErrorActionPreference = "Stop"
$proj = ($PSScriptRoot -replace '\\', '/')
$wslProj = (wsl.exe -d $Distro -- wslpath -a "$proj").Trim()
if (-not $wslProj) { throw "Không chuyển được đường dẫn sang WSL ($proj)" }

$prevToken = $env:GITHUB_TOKEN
$prevWslEnv = $env:WSLENV
$code = 1
try {
    if ([string]::IsNullOrWhiteSpace($env:GITHUB_TOKEN) -and (Get-Command gh -ErrorAction SilentlyContinue)) {
        try {
            $tok = (& gh auth token 2>$null | Select-Object -First 1)
            if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($tok)) {
                $env:GITHUB_TOKEN = $tok.Trim()
            }
        } catch {}
    }
    if (-not [string]::IsNullOrWhiteSpace($env:GITHUB_TOKEN)) {
        $parts = @($env:WSLENV -split ':' | Where-Object { $_ })
        if (-not ($parts | Where-Object { $_ -match '^GITHUB_TOKEN(/|$)' })) {
            $parts += 'GITHUB_TOKEN/u'
        }
        $env:WSLENV = ($parts -join ':')
    }

    Write-Host "==> Build XPath Rescue trong WSL '$Distro' ($wslProj)" -ForegroundColor Magenta
    wsl.exe -d $Distro -u root -- bash "$wslProj/src/run-in-container.sh" @BuildArgs
    $code = $LASTEXITCODE
} finally {
    $env:GITHUB_TOKEN = $prevToken
    $env:WSLENV = $prevWslEnv
}
exit $code
