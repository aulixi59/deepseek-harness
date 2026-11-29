#Requires -Version 5.1
<#
.SYNOPSIS
    构建并启动 DeepSeek Harness Web 服务，供局域网内共享访问。

.DESCRIPTION
    检查仓库、Node.js 和 npm，从根 package.json 读取固定的 pnpm 版本，
    再通过 npm exec 运行该版本执行依赖安装和构建。pnpm 使用 npm 缓存，
    不会更改全局 pnpm 安装；registry 单次请求超时为 30 秒且不自动重试。
    install 和 build 的完整输出（含 stderr）同时写入 .dsh-serve\pnpm-install.log
    与 .dsh-serve\pnpm-build.log，失败时报错信息附上日志末尾 30 行。

    然后探测本机局域网 IPv4 地址，以该地址为绑定地址在后台启动 dsh web。
    服务日志写入 .dsh-serve\server.out.log；日志首行包含带登录 token 的
    访问 URL，脚本会把该 URL 打印出来。停止服务请运行 .\stop-web.ps1。

    dsh web 拒绝通配绑定地址（0.0.0.0 / ::），因此必须指定一个具体的本机
    IPv4 地址；省略 -Address 时脚本自动探测默认路由网卡上的地址。

.PARAMETER Address
    绑定的本机 IPv4 地址。省略时自动探测。

.PARAMETER Port
    监听端口，默认 3080。

.PARAMETER SkipInstall
    跳过 pnpm install。

.PARAMETER SkipBuild
    跳过 pnpm run build。

.EXAMPLE
    .\start-web.ps1

.EXAMPLE
    .\start-web.ps1 -Address 192.168.1.20 -Port 8080

.EXAMPLE
    .\start-web.ps1 -SkipInstall -SkipBuild
#>
[CmdletBinding()]
param(
    [string]$Address,
    [int]$Port = 3080,
    [switch]$SkipInstall,
    [switch]$SkipBuild
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = $PSScriptRoot
$StateDir = Join-Path $RepoRoot '.dsh-serve'
$PidFile = Join-Path $StateDir 'server.pid'
$InfoFile = Join-Path $StateDir 'server.json'
$OutLog = Join-Path $StateDir 'server.out.log'
$ErrLog = Join-Path $StateDir 'server.err.log'
$InstallLog = Join-Path $StateDir 'pnpm-install.log'
$BuildLog = Join-Path $StateDir 'pnpm-build.log'
$script:PnpmVersion = $null
$script:NpmCommand = $null

function Write-Step([string]$Message) { Write-Host "==> $Message" -ForegroundColor Cyan }
function Write-Ok([string]$Message) { Write-Host "    $Message" -ForegroundColor Green }
function Write-Note([string]$Message) { Write-Host "    $Message" -ForegroundColor Yellow }

function Assert-RepoRoot {
    $manifest = Join-Path $RepoRoot 'package.json'
    if (-not (Test-Path -LiteralPath $manifest)) {
        throw "未找到 $manifest。请把本脚本放在仓库根目录后重试。"
    }
    $package = Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json
    if ($package.name -ne '@deepseek-ai/dsh-root') {
        throw "仓库根目录不正确：package.json 的 name 是 '$($package.name)'，期望 '@deepseek-ai/dsh-root'。"
    }
    $packageManager = [regex]::Match([string]$package.packageManager, '^pnpm@(?<version>\d+\.\d+\.\d+)(?:\+.*)?$')
    if (-not $packageManager.Success) {
        throw 'package.json 必须声明精确版本的 pnpm packageManager。'
    }
    $script:PnpmVersion = $packageManager.Groups['version'].Value
}

function Get-NodeVersion {
    if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
        throw '未找到 Node.js。请安装 Node.js ^24.22.3 或 >=26.13.1 后重试。'
    }
    return (& node --version).Trim()
}

function Test-NodeVersionSupported([string]$RawVersion) {
    $match = [regex]::Match($RawVersion, '^v?(\d+)\.(\d+)\.(\d+)')
    if (-not $match.Success) { return $false }
    $major = [int]$match.Groups[1].Value
    $minor = [int]$match.Groups[2].Value
    $patch = [int]$match.Groups[3].Value
    if ($major -lt 24) { return $false }
    if ($major -eq 24) {
        if ($minor -ne 22) { return $minor -gt 22 }
        return $patch -ge 3
    }
    if ($major -eq 25) { return $false }
    if ($major -gt 26) { return $true }
    if ($minor -ne 13) { return $minor -gt 13 }
    return $patch -ge 1
}

function Get-PnpmRunnerArguments {
    return @(
        'exec'
        '--yes'
        '--fetch-timeout=30000'
        '--fetch-retries=0'
        "--package=pnpm@$script:PnpmVersion"
        '--'
        'pnpm'
    )
}

function Assert-NpmAvailable {
    $command = Get-Command npm -ErrorAction SilentlyContinue
    if ($null -eq $command) {
        throw '未找到 npm。请安装包含 npm 的 Node.js，或检查 npm 是否已加入 PATH。'
    }
    $script:NpmCommand = $command.Source
    if ([string]::IsNullOrWhiteSpace($script:NpmCommand)) { $script:NpmCommand = $command.Name }
    return $command
}

function Invoke-Pnpm([string[]]$Arguments, [string]$LogPath = '') {
    $runnerArguments = @(Get-PnpmRunnerArguments) + $Arguments
    $step = "pnpm $($Arguments -join ' ')"
    $capture = -not [string]::IsNullOrWhiteSpace($LogPath)
    if ($capture) { Remove-Item -LiteralPath $LogPath -Force -ErrorAction SilentlyContinue }
    # 合并 stderr 后，$ErrorActionPreference='Stop' 会把子进程写到 stderr 的每一行当成
    # 终止错误并中断构建；成败只由 $LASTEXITCODE 判定。ErrorRecord 先转成纯文本，
    # 否则日志里会混入 CategoryInfo 之类的格式装饰。
    $previousPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        if ($capture) {
            & $script:NpmCommand @runnerArguments 2>&1 |
                ForEach-Object { if ($_ -is [System.Management.Automation.ErrorRecord]) { $_.ToString() } else { $_ } } |
                Tee-Object -FilePath $LogPath
        } else {
            & $script:NpmCommand @runnerArguments
        }
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousPreference
    }
    if ($exitCode -eq 0) { return }
    $detail = if ($capture) { @(Get-Content -LiteralPath $LogPath -Tail 30 -ErrorAction SilentlyContinue) } else { @() }
    $location = if ($capture) { $LogPath } else { '（未记录日志）' }
    throw "$step 失败（退出码 $exitCode）。完整输出：$location`n$($detail -join "`n")"
}

function Assert-PnpmRunnerReady {
    Write-Step "准备仓库固定版本 pnpm@$script:PnpmVersion"
    Invoke-Pnpm -Arguments @('--version')
    Write-Ok "pnpm $script:PnpmVersion 已就绪"
}

function Get-DefaultLanAddress {
    try {
        $route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop |
            Where-Object { $_.NextHop -ne '0.0.0.0' } |
            Sort-Object -Property RouteMetric, ifIndex |
            Select-Object -First 1
        if ($null -ne $route) {
            $candidate = Get-NetIPAddress -AddressFamily IPv4 -InterfaceIndex $route.ifIndex -ErrorAction Stop |
                Where-Object {
                    $_.IPAddress -notlike '127.*' -and
                    $_.IPAddress -notlike '169.254.*' -and
                    $_.AddressState -eq 'Preferred'
                } |
                Select-Object -First 1
            if ($null -ne $candidate) { return $candidate.IPAddress }
        }
    } catch {
        # 缺少 NetTCPIP 模块时改用下面的回退方案
    }

    # 回退：让 UDP 套接字按路由表挑选本机出站地址（不发送任何数据包）
    try {
        $socket = New-Object System.Net.Sockets.UdpClient
        try {
            $socket.Connect('8.8.8.8', 65530)
            return $socket.Client.LocalEndPoint.Address.ToString()
        } finally {
            $socket.Close()
        }
    } catch {
        return $null
    }
}

function Assert-ConcreteAddress([string]$Value) {
    if ($Value -match '^(0\.0\.0\.0|::|\*)$') {
        throw "不允许通配绑定地址 '$Value'：dsh web 会拒绝它（绑定全部网卡等于把远程代码执行暴露给网络）。请指定一个具体的本机 IPv4 地址。"
    }
}

function Test-LocalAddress([string]$Value) {
    try {
        $found = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop |
            Where-Object { $_.IPAddress -eq $Value }
        return ($null -ne $found)
    } catch {
        # 无法验证时不阻塞启动
        return $true
    }
}

function Assert-NotAlreadyRunning {
    if (-not (Test-Path -LiteralPath $PidFile)) { return }
    $text = (Get-Content -LiteralPath $PidFile -Raw).Trim()
    if ($text -notmatch '^\d+$') {
        Remove-Item -LiteralPath $PidFile -Force
        return
    }
    if ($null -ne (Get-Process -Id ([int]$text) -ErrorAction SilentlyContinue)) {
        throw "服务已在运行（PID $text）。请先运行 .\stop-web.ps1。"
    }
    Write-Note "已清理失效的 PID 记录（$text）。"
    Remove-Item -LiteralPath $PidFile -Force
}

function Read-SharedText([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return '' }
    try {
        $stream = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try {
            $reader = [System.IO.StreamReader]::new($stream)
            try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
        } finally {
            $stream.Dispose()
        }
    } catch {
        return ''
    }
}

function Wait-ForLoginUrl($Process, [int]$TimeoutSeconds) {
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        if ($Process.HasExited) { return $null }
        $match = [regex]::Match((Read-SharedText $OutLog), 'dsh web:\s*(\S+)')
        if ($match.Success) { return $match.Groups[1].Value }
        Start-Sleep -Milliseconds 400
    }
    return $null
}

try {
    Set-Location -LiteralPath $RepoRoot
    New-Item -ItemType Directory -Force -Path $StateDir | Out-Null

    Write-Step '检查依赖环境'
    Assert-RepoRoot
    Write-Ok "仓库根目录：$RepoRoot"

    $nodeVersion = Get-NodeVersion
    if (-not (Test-NodeVersionSupported $nodeVersion)) {
        throw "Node.js 版本 $nodeVersion 不满足要求（需要 ^24.22.3 或 >=26.13.1）。"
    }
    Write-Ok "Node.js $nodeVersion"

    $npm = Assert-NpmAvailable
    Write-Ok "npm $(& $npm.Source --version)（$($npm.Source)）"
    Assert-PnpmRunnerReady

    if ($Port -lt 1 -or $Port -gt 65535) {
        throw "端口 $Port 超出范围（1-65535）。"
    }

    if ($SkipInstall) {
        Write-Note '已跳过 pnpm install'
    } else {
        Write-Step 'pnpm install'
        Invoke-Pnpm -Arguments @('install') -LogPath $InstallLog
        Write-Ok '依赖已就绪'
    }

    if ($SkipBuild) {
        Write-Note '已跳过 pnpm run build'
    } else {
        Write-Step 'pnpm run build'
        Invoke-Pnpm -Arguments @('run', 'build') -LogPath $BuildLog
        Write-Ok '构建完成'
    }

    Write-Step '确定监听地址'
    $bindAddress = $Address
    if ([string]::IsNullOrWhiteSpace($bindAddress)) {
        $bindAddress = Get-DefaultLanAddress
        if ([string]::IsNullOrWhiteSpace($bindAddress)) {
            throw '无法自动探测本机局域网地址。请用 -Address 显式指定一个本机 IPv4 地址。'
        }
        Write-Ok "自动探测到 $bindAddress"
    } else {
        Write-Ok "使用指定地址 $bindAddress"
    }
    Assert-ConcreteAddress $bindAddress
    if (-not (Test-LocalAddress $bindAddress)) {
        Write-Note "$bindAddress 不在本机网卡地址列表中，绑定可能失败。"
    }

    Write-Step '启动 Web 服务'
    Assert-NotAlreadyRunning
    New-Item -ItemType Directory -Force -Path $StateDir | Out-Null
    Remove-Item -LiteralPath $OutLog -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $ErrLog -Force -ErrorAction SilentlyContinue

    $serverArguments = @('/c', 'npm') + (Get-PnpmRunnerArguments) + @(
        'run', 'start:web', '--', '--no-open', '--host', $bindAddress, '--port', "$Port"
    )
    $serverProcess = Start-Process -FilePath 'cmd.exe' `
        -ArgumentList $serverArguments `
        -WorkingDirectory $RepoRoot `
        -RedirectStandardOutput $OutLog `
        -RedirectStandardError $ErrLog `
        -WindowStyle Hidden `
        -PassThru
    Set-Content -LiteralPath $PidFile -Value $serverProcess.Id -Encoding ASCII

    Write-Ok "已启动（PID $($serverProcess.Id)），等待服务就绪…"
    $loginUrl = Wait-ForLoginUrl -Process $serverProcess -TimeoutSeconds 180

    if ($null -eq $loginUrl) {
        if ($serverProcess.HasExited) {
            Write-Host ''
            Write-Host "服务启动失败（退出码 $($serverProcess.ExitCode)）。" -ForegroundColor Red
            $captured = Read-SharedText $OutLog
            if (-not [string]::IsNullOrWhiteSpace($captured)) { Write-Host $captured -ForegroundColor DarkGray }
            $capturedError = Read-SharedText $ErrLog
            if (-not [string]::IsNullOrWhiteSpace($capturedError)) { Write-Host $capturedError -ForegroundColor DarkGray }
            Remove-Item -LiteralPath $PidFile -Force -ErrorAction SilentlyContinue
            exit 1
        }
        Write-Note '服务仍在启动中，但未在超时前打印访问 URL，请查看日志。'
    }

    ([ordered]@{
            pid = $serverProcess.Id
            address = $bindAddress
            port = $Port
            startedAt = (Get-Date).ToString('s')
            repoRoot = $RepoRoot
            stdoutLog = $OutLog
            stderrLog = $ErrLog
        } | ConvertTo-Json) | Set-Content -LiteralPath $InfoFile -Encoding UTF8

    Write-Host ''
    Write-Host 'DeepSeek Harness Web 服务已启动' -ForegroundColor Green
    Write-Host "  监听地址  ： http://${bindAddress}:$Port/"
    Write-Host ''
    if ($null -ne $loginUrl) {
        Write-Host '带登录 token 的访问 URL（首次访问用；浏览器随后会用 cookie 记住会话）：' -ForegroundColor Cyan
        Write-Host "  $loginUrl" -ForegroundColor Cyan
    } else {
        Write-Host "请从日志中复制带 token 的 URL：$OutLog" -ForegroundColor Cyan
    }
    Write-Host ''
    Write-Host '局域网共享：同一网络内的其他设备打开上面的完整 URL（缺少 ?token= 无法登录）。'
    Write-Host ''
    Write-Host '提示：'
    Write-Host '  - 停止服务： .\stop-web.ps1'
    Write-Host "  - 运行日志： $OutLog"
    Write-Host "  - 其他设备无法访问时，请在 Windows 防火墙中放行 TCP $Port 入站。"
    Write-Host '  - 服务以明文 HTTP 暴露在局域网上，请只在可信网络中使用。'

    exit 0
} catch {
    Write-Host ''
    Write-Host "错误：$($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
