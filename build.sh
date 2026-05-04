#!/bin/bash
# 编译 Release 版本并打包成 SMPlan.app bundle（ad-hoc 签名，供个人使用）。
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"

# 1. 编译 Release
swift build -c release

# 2. 确认二进制存在
BINARY=".build/release/SMPlan"
[ -f "$BINARY" ] || { echo "Build failed: $BINARY not found"; exit 1; }

# 3. 构建 .app bundle 骨架
APP_DIR="build/SMPlan.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"

# 4. 拷贝二进制、Info.plist、可选图标
cp "$BINARY" "$APP_DIR/Contents/MacOS/SMPlan"
cp Info.plist "$APP_DIR/Contents/Info.plist"
[ -f AppIcon.icns ] && cp AppIcon.icns "$APP_DIR/Contents/Resources/" || true

# 5. ad-hoc 代码签名（个人使用）
codesign --force --deep --sign - "$APP_DIR"

echo "✓ Built: $APP_DIR"
