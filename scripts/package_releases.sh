#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
RELEASE_DIR="${PROJECT_DIR}/releases"
mkdir -p "${RELEASE_DIR}"

echo "=== 1/2 正在构建 macOS 安装镜像 BeadStudio-macOS.dmg ==="
if [ ! -d "${PROJECT_DIR}/豆豆工坊.app" ]; then
    zsh "${PROJECT_DIR}/scripts/build_macos_app.sh"
fi
DMG_STAGE="$(mktemp -d)"
cp -R "${PROJECT_DIR}/豆豆工坊.app" "${DMG_STAGE}/"
ln -s /Applications "${DMG_STAGE}/Applications"
hdiutil create -volname "豆豆工坊 BeadStudio" -srcfolder "${DMG_STAGE}" -ov -format UDZO "${RELEASE_DIR}/BeadStudio-macOS.dmg"
rm -rf "${DMG_STAGE}"

echo "=== 2/2 正在构建 iOS/iPadOS 侧载包 BeadStudio-iOS-unsigned.ipa ==="
DERIVED="/tmp/BeadStudioReleaseIOS"
rm -rf "${DERIVED}"
DEV_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
DEVELOPER_DIR="${DEV_DIR}" xcodebuild \
    -project "${PROJECT_DIR}/BeadStudio.xcodeproj" \
    -scheme BeadStudio \
    -sdk iphoneos \
    -configuration Release \
    -derivedDataPath "${DERIVED}" \
    ARCHS=arm64 \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" \
    clean build

IPA_STAGE="$(mktemp -d)"
mkdir -p "${IPA_STAGE}/Payload"
cp -R "${DERIVED}/Build/Products/Release-iphoneos/BeadStudio.app" "${IPA_STAGE}/Payload/"
(cd "${IPA_STAGE}" && zip -qr "${RELEASE_DIR}/BeadStudio-iOS-unsigned.ipa" Payload)
rm -rf "${IPA_STAGE}" "${DERIVED}"

echo "=== 全部打包完成 ==="
ls -lh "${RELEASE_DIR}/"
