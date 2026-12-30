#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_BUNDLE="${PROJECT_DIR}/豆豆工坊.app"

echo "1/3 正在生成高清立体拼豆图标..."
ICON_SRC="${PROJECT_DIR}/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
swift "${PROJECT_DIR}/scripts/generate_icon.swift" "${ICON_SRC}"

echo "2/3 正在编译原生 Release 二进制..."
swift build --disable-sandbox -c release --package-path "${PROJECT_DIR}"
BIN_PATH="$(swift build --disable-sandbox -c release --package-path "${PROJECT_DIR}" --show-bin-path)/BeadStudio"

echo "3/3 正在封装 macOS 原生应用包 豆豆工坊.app..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources"

cp "${BIN_PATH}" "${APP_BUNDLE}/Contents/MacOS/BeadStudio"
chmod +x "${APP_BUNDLE}/Contents/MacOS/BeadStudio"
cp "${PROJECT_DIR}/Resources/Info.plist" "${APP_BUNDLE}/Contents/Info.plist"
cp "${ICON_SRC}" "${APP_BUNDLE}/Contents/Resources/AppIcon.png"
codesign --force --deep --sign - "${APP_BUNDLE}" 2>/dev/null || true

echo "构建成功！应用位于: ${APP_BUNDLE}"
