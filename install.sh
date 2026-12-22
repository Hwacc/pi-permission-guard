#!/usr/bin/env bash
# Install pi-permission-guard (+ its host @gotgenes/pi-permission-system) for the current user.
# Usage: ./install.sh [--direct] [--force-config] [--dry-run]
#   --direct        install the guard via `pi install git:...` instead of the Magpie Library copy
#   --force-config   overwrite an existing permission-system config with the example (backup kept)
#   --dry-run       print commands without running them
set -euo pipefail

DIRECT=0
FORCE_CONFIG=0
DRY_RUN=0
for arg in "$@"; do
  case "$arg" in
    --direct) DIRECT=1 ;;
    --force-config) FORCE_CONFIG=1 ;;
    --dry-run) DRY_RUN=1 ;;
    -h|--help)
      sed -n '2,6p' "$0"
      exit 0
      ;;
    *)
      echo "未知参数：$arg（支持 --direct --force-config --dry-run）" >&2
      exit 2
      ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="$HOME/.pi/agent/extensions/pi-permission-system"
CONFIG_FILE="$CONFIG_DIR/config.json"
EXAMPLE="$SCRIPT_DIR/examples/pi-permission-system.example.json"
LIBRARY_PLUGIN="$HOME/.config/magpie/library/plugins/pi-permission-guard"

run() {
  if [ "$DRY_RUN" = 1 ]; then
    printf '[dry-run]'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}

have() {
  command -v "$1" >/dev/null 2>&1
}

MAGPIE=""
if [ -x "/Applications/magpie.app/Contents/MacOS/magpie" ]; then
  MAGPIE="/Applications/magpie.app/Contents/MacOS/magpie"
elif have magpie; then
  MAGPIE="$(command -v magpie)"
fi

if ! have pi; then
  echo "找不到 pi 命令：先安装 Pi 并把 pi 加到 PATH" >&2
  exit 1
fi

echo "== 1/3 安装宿主 @gotgenes/pi-permission-system"
if [ "$DRY_RUN" = 0 ] && pi list 2>/dev/null | grep -q "pi-permission-system"; then
  echo "已安装，跳过"
else
  run pi install npm:@gotgenes/pi-permission-system
fi

echo "== 2/3 安装 pi-permission-guard"
if [ "$DIRECT" = 0 ] && [ -n "$MAGPIE" ]; then
  run "$MAGPIE" library plugin import "$SCRIPT_DIR" agents=pi
  run pi install "$LIBRARY_PLUGIN"
elif [ -n "$MAGPIE" ]; then
  run pi install git:github.com/Hwacc/pi-permission-guard
else
  echo "未找到 Magpie，改用 Pi 直接安装 git 源"
  run pi install git:github.com/Hwacc/pi-permission-guard
fi

echo "== 3/3 写入/检查权限配置"
if [ ! -f "$CONFIG_FILE" ]; then
  run mkdir -p "$CONFIG_DIR"
  run cp "$EXAMPLE" "$CONFIG_FILE"
  echo "已写入示例配置：$CONFIG_FILE（按需调整）"
elif [ "$FORCE_CONFIG" = 1 ]; then
  BACKUP="$CONFIG_FILE.bak.$(date +%Y%m%d-%H%M%S)"
  run cp "$CONFIG_FILE" "$BACKUP"
  run cp "$EXAMPLE" "$CONFIG_FILE"
  echo "已备份旧配置到 $BACKUP 并写入示例配置"
else
  if grep -q 'authorizerChain' "$CONFIG_FILE" && grep -q 'allow-benign-floor' "$CONFIG_FILE"; then
    echo "已有配置包含 allow-benign-floor，跳过"
  else
    echo "警告：$CONFIG_FILE 缺少 authorizerChain / allow-benign-floor，守卫不会生效；参考 $EXAMPLE 手动合并，或加 --force-config 覆盖（会先备份）。" >&2
  fi
fi

echo "完成。记得 /reload 或新开会话；若用于 qqbot，重启 gateway（macOS: launchctl kickstart -k gui/\$(id -u)/eu.pi-qqbot）。"
