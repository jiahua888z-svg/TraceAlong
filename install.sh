#!/bin/bash
# Use the checked-out source. No package downloads, sudo, network, or credential prompts.
set -euo pipefail
cd "$(dirname "$0")"
. scripts/version.sh
preset=choose
check=0
launch=1
upgrade=0
help() {
  printf '%s\n' 'Usage: ./install.sh [--check] [--agent codex|claude|cursor|workbuddy|mcp] [--no-open] [--upgrade]'
}
while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --agent) [[ $# -gt 1 ]] || { help; exit 2; };preset=$2;shift ;;
    --check) check=1 ;;
    --no-open) launch=0 ;;
    --upgrade) upgrade=1 ;;
    --help|-h) help;exit 0 ;;
    *) help;exit 2 ;;
  esac
  shift
done
case "$preset" in choose|codex|claude|cursor|workbuddy|mcp) ;; *) help;exit 2 ;; esac
if [[ "$(uname -s)" != "Darwin" || "$(sw_vers -productVersion |cut -d. -f1)" -lt 13 ]]; then
    echo '需要 macOS 13 或更新版本。' >&2;exit 1
fi
if ! xcode-select -p >/dev/null 2>&1 || ! xcrun --find swiftc >/dev/null 2>&1 || ! xcrun --sdk macosx --show-sdk-path >/dev/null 2>&1; then
    echo '请先安装 Apple Command Line Tools，然后重新运行。' >&2;exit 1
fi
if [[ "$EUID" == 0 || -z "$HOME" || "$HOME" == / || -L "$HOME/Applications" ]]; then
    echo '请在本人账户下安装，不使用 sudo，不接受链接目录。' >&2;exit 1
fi
target="$HOME/Applications/TraceAlong.app"
echo "TraceAlong $VERSION · $(uname -m) · $preset"
echo '仅本机编译。目标 ~/Applications/TraceAlong.app。不会自动读取或修改 agent 配置。'
existing=0
if [[ -e "$target" || -L "$target" ]];then
    if [[ -L "$target" || "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$target/Contents/Info.plist" 2>/dev/null || true)" != org.tracealong.space ]];then
        echo '目标位置已有其他应用，已停止。仍可使用 ./build.sh 单独构建。' >&2;exit 1
    fi
    existing=1
    echo '已安装。重开应用进入「agent」即可补充配置。如需升级，请先退出并备份，再明确指定 --upgrade。'
fi
if [[ "$check" == 1 ]];then echo 'CHECK OK · 仅检查，未安装。';exit 0;fi
if [[ "$existing" == 0 || "$upgrade" == 1 ]];then
    if [[ "$existing" == 1 ]] && pgrep -x TraceAlong >/dev/null;then
        echo '请先保存工作并退出 TraceAlong。' >&2;exit 1
    fi
    unset SIGN_IDENTITY
    ./build.sh
    mkdir -p "$HOME/Applications"
    BASE="$HOME/Applications"
    staging=$(mktemp -d "$BASE/.TraceAlong-build.XXXXXXXX")
    /usr/bin/ditto --norsrc --noextattr "dist/$VERSION-$(uname -m)/TraceAlong.app" "$staging/TraceAlong.app"
    codesign --verify --deep --strict "$staging/TraceAlong.app"
    if [[ "$existing" == 1 ]];then
        mv "$target" "$staging/previous.app"
        echo "已保留旧程序在 ~/Applications/$(basename "$staging")/previous.app"
    fi
    if [[ -e "$target" ]] || ! mv "$staging/TraceAlong.app" "$target";then
        if [[ ! -e "$target" && -e "$staging/previous.app" ]];then mv "$staging/previous.app" "$target";fi
        exit 1
    fi
    if [[ "$existing" == 0 ]];then rmdir "$staging";fi
fi
codesign --verify --deep --strict "$target"
echo '应用已就绪。连接尚需本人在窗口确认。无需把任何密钥发给 agent。'
if [[ "$launch" == 1 ]];then
    /usr/bin/open "$target" --args --setup "$preset"
fi
