#requires -Version 5.1
<#
.SYNOPSIS
  Install pi-permission-guard and its host @gotgenes/pi-permission-system for the current Windows user.

.DESCRIPTION
  Options:
  -Direct         Install the guard with `pi install git:github.com/Hwacc/pi-permission-guard`
                  instead of importing the local clone into Magpie Library.
  -ForceConfig    Overwrite an existing permission-system config.json with the example (backup kept).
  -DryRun         Print commands without running them.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\install.ps1
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\install.ps1 -Direct
#>
param(
  [switch]$Direct,
  [switch]$ForceConfig,
  [switch]$DryRun
)
$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ConfigDir = Join-Path $env:USERPROFILE ".pi\agent\extensions\pi-permission-system"
$ConfigFile = Join-Path $ConfigDir "config.json"
$Example = Join-Path $ScriptDir "examples\pi-permission-system.example.json"
$LibraryPlugin = Join-Path $env:USERPROFILE ".config\magpie\library\plugins\pi-permission-guard"

function Invoke-Step {
  param([string]$Exe, [string[]]$Arguments)
  if ($DryRun) {
    Write-Host "[dry-run] $Exe $($Arguments -join ' ')" -ForegroundColor DarkGray
    return
  }
  & $Exe @Arguments
  if ($null -ne $LASTEXITCODE -and $LASTEXITCODE -ne 0) {
    throw "命令失败（exit $LASTEXITCODE）：$Exe $($Arguments -join ' ')"
  }
}

function Have-Command {
  param([string]$Name)
  return [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

if (-not (Have-Command "pi")) {
  throw "找不到 pi 命令：先安装 Pi 并把 pi 加入 PATH"
}

Write-Host "== 1/3 安装宿主 @gotgenes/pi-permission-system"
$piList = $null
if (-not $DryRun) {
  $piList = (& pi list 2>$null) -join "`n"
}
if ($piList -and $piList -match "pi-permission-system") {
  Write-Host "已安装，跳过"
} else {
  Invoke-Step "pi" @("install", "npm:@gotgenes/pi-permission-system")
}

Write-Host "== 2/3 安装 pi-permission-guard"
$hasMagpie = Have-Command "magpie"
if (-not $Direct -and $hasMagpie) {
  Invoke-Step "magpie" @("library", "plugin", "import", $ScriptDir, "agents=pi")
  Invoke-Step "pi" @("install", $LibraryPlugin)
} else {
  if (-not $hasMagpie) { Write-Host "未找到 magpie 命令，改用 Pi 直接安装 git 源" }
  Invoke-Step "pi" @("install", "git:github.com/Hwacc/pi-permission-guard")
}

Write-Host "== 3/3 写入/检查权限配置"
if (-not (Test-Path $ConfigFile)) {
  if (-not $DryRun) {
    New-Item -ItemType Directory -Force -Path $ConfigDir | Out-Null
    Copy-Item $Example $ConfigFile
  } else {
    Write-Host "[dry-run] copy $Example -> $ConfigFile" -ForegroundColor DarkGray
  }
  Write-Host "已写入示例配置：$ConfigFile（按需调整）"
} elseif ($ForceConfig) {
  $backup = "$ConfigFile.bak." + (Get-Date -Format "yyyyMMdd-HHmmss")
  if (-not $DryRun) {
    Copy-Item $ConfigFile $backup
    Copy-Item $Example $ConfigFile
  } else {
    Write-Host "[dry-run] backup $ConfigFile -> $backup; copy $Example -> $ConfigFile" -ForegroundColor DarkGray
  }
  Write-Host "已备份旧配置到 $backup 并写入示例配置"
} else {
  $text = Get-Content -Raw -Path $ConfigFile
  if ($text -match 'authorizerChain' -and $text -match 'allow-benign-floor') {
    Write-Host "已有配置包含 allow-benign-floor，跳过"
  } else {
    Write-Warning "配置 $ConfigFile 缺少 authorizerChain / allow-benign-floor，守卫不会生效；参考 $Example 手动合并，或加 -ForceConfig 覆盖（会先备份）。"
  }
}

Write-Host "完成。记得 /reload 或新开会话；若用于 qqbot，重启 gateway（任务计划/run-qqbot.ps1 或重启开机自启 VBS）。"
