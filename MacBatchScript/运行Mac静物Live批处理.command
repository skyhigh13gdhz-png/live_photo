#!/bin/zsh
set -uo pipefail
cd "${0:A:h}"
if ! xcrun --find swift >/dev/null 2>&1; then
  echo "需要安装 Xcode Command Line Tools 后才能运行 Swift 脚本。"
  read -k 1 "?按任意键退出…"
  exit 1
fi
binary="${TMPDIR:-/tmp}/mac-live-batch-$(id -u)"
cache="${TMPDIR:-/tmp}/mac-live-batch-module-cache"
mkdir -p "$cache"
if ! CLANG_MODULE_CACHE_PATH="$cache" SWIFT_MODULE_CACHE_PATH="$cache" \
  swiftc -O -parse-as-library main.swift Sources/MotionConfiguration.swift \
  Sources/StillCaptureTimeline.swift -o "$binary"; then
  echo "脚本编译失败，请确认已安装 Xcode Command Line Tools。"
  read -k 1 "?按任意键退出…"
  exit 1
fi
"$binary" "$@"
result_code=$?
echo
if [[ $# -eq 0 ]]; then
  read -k 1 "?处理结束，按任意键关闭窗口…"
fi
exit $result_code
