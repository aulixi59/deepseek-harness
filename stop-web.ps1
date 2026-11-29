#Requires -Version 5.1
<#
.SYNOPSIS
    停止由 start-web.ps1 启动的 DeepSeek Harness Web 服务。

.DESCRIPTION
    读取 .dsh-serve\server.pid 记录的进程并结束整棵进程树
    （cmd.exe → pnpm → node），再用记录端口上的监听进程兜底，
    最后清理 PID 与状态记录。日志文件保留，便于排查。

.PARAMETER Port
    额外按端口查找监听进程。省略时使用 .dsh-serve\server.json 记录的端口，
    没有记录时默认使用 3080；手工启动过 dsh web 时可用它指定端口。

.EXAMPLE
    .\stop-web.ps1

.EXAMPLE
    .\stop-web.ps1 -Port 3080
#>
[CmdletBinding()]
param(
    [int]$Port = 3080
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$StateDir = Join-Path $PSScriptRoot '.dsh-serve'
$PidFile = Join-Path $StateDir 'server.pid'
$InfoFile = Join-Path $StateDir 'server.json'

function Write-Step([string]$Message) { Write-Host "==> $Message" -ForegroundColor Cyan }
function Write-Ok([string]$Message) { Write-Host "    $Message" -ForegroundColor Green }
function Write-Note([string]$Message) { Write-Host "    $Message" -ForegroundColor Yellow }

function Get-RecordedProcessId {
    if (-not (Test-Path -LiteralPath $PidFile)) { return $null }
    $text = Get-Content -LiteralPath $PidFile -Raw
    if ($null -eq $text) { return $null }
    $text = $text.Trim()
    if ($text -notmatch '^\d+$') { return $null }
    return [int]$text
}

function Get-RecordedPort {
    if (-not (Test-Path -LiteralPath $InfoFile)) { return $null }
    try {
        $info = Get-Content -LiteralPath $InfoFile -Raw | ConvertFrom-Json
        if ($null -eq $info.port) { return $null }
        return [int]$info.port
    } catch {
        return $null
    }
}

function Get-ListeningProcessIds([int]$ListenPort) {
    try {
        return @(Get-NetTCPConnection -LocalPort $ListenPort -State Listen -ErrorAction Stop |
            Select-Object -ExpandProperty OwningProcess -Unique)
    } catch {
        return @()
    }
}

try {
    Write-Step '停止 DeepSeek Harness Web 服务'

    $targets = New-Object System.Collections.Generic.List[int]

    $recorded = Get-RecordedProcessId
    if ($null -ne $recorded) {
        if ($null -ne (Get-Process -Id $recorded -ErrorAction SilentlyContinue)) {
            $targets.Add($recorded)
            Write-Ok "PID 记录：$recorded"
        } else {
            Write-Note "PID 记录 $recorded 对应的进程已不存在。"
        }
    } else {
        Write-Note '未找到 server.pid 记录。'
    }

    $listenPort = $Port
    if (-not $PSBoundParameters.ContainsKey('Port')) {
        $recordedPort = Get-RecordedPort
        if ($null -ne $recordedPort) { $listenPort = $recordedPort }
    }
    if ($listenPort -gt 0) {
        Write-Ok "监听端口：$listenPort"
        foreach ($owner in @(Get-ListeningProcessIds -ListenPort $listenPort)) {
            $ownerId = [int]$owner
            if (-not $targets.Contains($ownerId)) { $targets.Add($ownerId) }
        }
    } else {
        Write-Note '没有可用的端口记录。'
    }

    if ($targets.Count -eq 0) {
        Write-Host ''
        Write-Host '未发现正在运行的 DeepSeek Harness Web 服务。' -ForegroundColor Yellow
        Remove-Item -LiteralPath $PidFile -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $InfoFile -Force -ErrorAction SilentlyContinue
        exit 0
    }

    $stopVerified = $false
    try {
        foreach ($target in $targets) {
            # 先结束的进程树可能已经连同它一起结束，避免对已消失的 PID 再执行 taskkill。
            if ($null -eq (Get-Process -Id $target -ErrorAction SilentlyContinue)) {
                Write-Note "PID $target 已结束，跳过。"
                continue
            }
            Write-Step "结束进程树 PID $target"
            # taskkill 对已消失的进程会在 stderr 上报错；$ErrorActionPreference='Stop'
            # 会把该 stderr 当成终止性错误，故本次调用临时降级为 Continue。
            $callerPreference = $ErrorActionPreference
            $ErrorActionPreference = 'Continue'
            try {
                & taskkill.exe /PID $target /T /F 2>&1 | ForEach-Object { Write-Host "    $_" }
            } finally {
                $ErrorActionPreference = $callerPreference
            }
        }

        Start-Sleep -Milliseconds 500

        if ($listenPort -gt 0) {
            $remaining = @(Get-ListeningProcessIds -ListenPort $listenPort)
            if ($remaining.Count -gt 0) {
                Write-Note "端口 $listenPort 仍被 PID $($remaining -join '、') 占用。"
            } else {
                Write-Ok "端口 $listenPort 已释放。"
                $stopVerified = $true
            }
        }
    } finally {
        if ($stopVerified) {
            Remove-Item -LiteralPath $PidFile -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $InfoFile -Force -ErrorAction SilentlyContinue
        }
    }

    if (-not $stopVerified) {
        Write-Host ''
        Write-Host '服务仍可能在运行；请使用启动服务的账户或管理员权限重试。' -ForegroundColor Red
        exit 1
    }

    Write-Host ''
    Write-Host '服务已停止。' -ForegroundColor Green
    exit 0
} catch {
    Write-Host ''
    Write-Host "错误：$($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
