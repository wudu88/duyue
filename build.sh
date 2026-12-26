#!/bin/bash
# 都阅构建脚本：在 macOS + Xcode 环境编译未签名 IPA。
# 产物 YueDu.ipa 需用自己的证书签名后安装。
set -e
cd "$(dirname "$0")"

CLANG="${CLANG:-$(xcrun -f clang)}"
SDKROOT="${SDKROOT:-$(xcrun --sdk iphoneos --show-sdk-path)}"
DEPLOYMENT_TARGET="${DEPLOYMENT_TARGET:-15.0}"
APP=build/Payload/YueDu.app

# SherpaOnnxC.xcframework（第三方听书引擎 sherpa-onnx）不随仓库分发，
# 首次构建时从官方 Release 下载到 vendor/（已被 .gitignore 忽略）。
# 也可手动下载解压后把 SherpaOnnxC.xcframework 放到 vendor/ 下。
SHERPA_VERSION="v2.0.4"
SHERPA_ZIP="sherpa-onnx-${SHERPA_VERSION}-ios-shared-onnxruntime-static.xcframework.zip"
SHERPA_URL="https://github.com/k2-fsa/sherpa-onnx/releases/download/xcframework/${SHERPA_ZIP}"
if [ ! -d vendor/SherpaOnnxC.xcframework ]; then
  mkdir -p vendor
  echo "下载 SherpaOnnxC.xcframework (${SHERPA_VERSION}) …"
  if ! curl -fL --retry 3 -o "vendor/${SHERPA_ZIP}" "${SHERPA_URL}"; then
    echo "下载失败。请手动下载 ${SHERPA_URL}" >&2
    echo "解压后把 SherpaOnnxC.xcframework 放到 vendor/ 目录再重试。" >&2
    exit 1
  fi
  unzip -q -o "vendor/${SHERPA_ZIP}" -d vendor
  rm -f "vendor/${SHERPA_ZIP}"
fi

rm -rf build
mkdir -p "$APP" build/obj
TGT="-target arm64-apple-ios${DEPLOYMENT_TARGET} -isysroot $SDKROOT"

"$CLANG" $TGT -fobjc-arc -O2 \
  -Fvendor/SherpaOnnxC.xcframework/ios-arm64 \
  -c src/main.m -o build/obj/main.o

"$CLANG" $TGT -fobjc-arc -O2 \
  -Fvendor/SherpaOnnxC.xcframework/ios-arm64 \
  -framework SherpaOnnxC -Wl,-rpath,@executable_path/Frameworks \
  -framework Foundation -framework UIKit -framework JavaScriptCore \
  -framework AVKit -framework AVFoundation -framework CoreMedia \
  -framework CoreGraphics -framework QuartzCore -framework PDFKit \
  -framework UniformTypeIdentifiers -framework MediaPlayer \
  -framework PhotosUI -framework WebKit -framework CoreML \
  -lc++ -lz -lbz2 \
  -o "$APP/YueDu" build/obj/main.o

cp Info.plist "$APP/Info.plist"
cp Resources/AppIcon*.png "$APP/"
cp -R Resources/zh-Hans.lproj "$APP/"
# 书源不内置：包内不带任何书源，靠用户导入。
# 第三方听书模型不内置：朗读引擎管理页运行时下载。
mkdir -p "$APP/Frameworks"
cp -R vendor/SherpaOnnxC.xcframework/ios-arm64/SherpaOnnxC.framework "$APP/Frameworks/"
rm -rf "$APP/Frameworks/SherpaOnnxC.framework/_CodeSignature"

rm -f YueDu.ipa
cd build && zip -q -r ../YueDu.ipa Payload && cd ..
ls -la YueDu.ipa
