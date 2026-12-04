#!/usr/bin/env bash
# 一键编译脚本：构建 web 前端并嵌入 Go 二进制，产物为单个可执行文件（与 Dockerfile 生产构建一致）。
# 产物默认输出到 build/ 目录，不污染仓库根目录。
#
# 用法:
#   ./build.sh                      # 完整构建（前端 + 后端），产物 build/new-api
#   SKIP_WEB=1 ./build.sh           # 跳过前端构建（复用已有 web/dist）
#   OUTPUT=build/custom-name ./build.sh   # 指定输出路径
#
# 环境变量:
#   OUTPUT    输出路径，默认 build/new-api
#   SKIP_WEB  置 1 跳过前端构建，默认 0
#   SKIP_PGO  置 1 不使用 moejs 的 PGO profile，默认 0
#   GOTOOLCHAIN 未显式设置时自动置为 auto，以便按 go.mod 要求下载工具链
set -euo pipefail

cd "$(dirname "$0")"

OUTPUT="${OUTPUT:-build/new-api}"
SKIP_WEB="${SKIP_WEB:-0}"
SKIP_PGO="${SKIP_PGO:-0}"
VERSION="$(cat VERSION)"

# 1. 构建前端（产物 web/dist 会被 main.go 的 go:embed 嵌入）
if [ "$SKIP_WEB" != "1" ]; then
  if ! command -v bun >/dev/null 2>&1; then
    echo "错误: 未找到 bun，请先安装: https://bun.sh" >&2
    exit 1
  fi
  echo "==> [1/2] 构建 web 前端 (版本: $VERSION)"
  (cd web && bun install --frozen-lockfile)
  (cd web && DISABLE_ESLINT_PLUGIN='true' VITE_REACT_APP_VERSION="$VERSION" bun run build)
else
  echo "==> [1/2] 跳过前端构建 (SKIP_WEB=1)"
fi

if [ ! -f web/dist/index.html ]; then
  echo "错误: web/dist 不存在，请先不带 SKIP_WEB 运行本脚本" >&2
  exit 1
fi

# 2. 构建 Go 二进制
if ! command -v go >/dev/null 2>&1; then
  echo "错误: 未找到 go，请先安装 Go 工具链" >&2
  exit 1
fi

# go.mod 要求的版本可能高于本机 go，允许自动获取所需工具链（显式导出 GOTOOLCHAIN 可覆盖）
if [ -z "${GOTOOLCHAIN:-}" ]; then
  export GOTOOLCHAIN=auto
fi

LD_FLAGS="-s -w -X 'github.com/QuantumNous/new-api/common.Version=$VERSION'"

PGO_PATH=""
if [ "$SKIP_PGO" != "1" ]; then
  # 与 Dockerfile 一致，优先用 moejs 自带的 default.pgo 做优化编译；取不到则静默降级
  if moejs_dir="$(go list -m -f '{{.Dir}}' github.com/MoeForge/moejs 2>/dev/null)" && [ -n "$moejs_dir" ] && [ -f "$moejs_dir/default.pgo" ]; then
    PGO_PATH="$moejs_dir/default.pgo"
  fi
fi

echo "==> [2/2] 构建 Go 二进制: $OUTPUT"
mkdir -p "$(dirname "$OUTPUT")"
if [ -n "$PGO_PATH" ]; then
  go build -pgo="$PGO_PATH" -ldflags "$LD_FLAGS" -o "$OUTPUT"
else
  echo "    (未使用 PGO profile)"
  go build -ldflags "$LD_FLAGS" -o "$OUTPUT"
fi

echo "==> 完成: $(pwd)/$OUTPUT"
