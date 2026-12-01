#!/bin/zsh
# 本文件已被 Smooth Touch 修改。
# Build SmoothTouch.app with the Command Line Tools (no Xcode project needed).
#   ./build.sh              build for this Mac's architecture  -> build/SmoothTouch.app
#   ./build.sh --universal  build for Intel + Apple silicon
#   ./build.sh --install    build and copy to /Applications, then open it
# 可选环境变量：
#   APP_VERSION  覆盖包内 CFBundleShortVersionString，例如 1.2.0
#   APP_BUILD    覆盖包内 CFBundleVersion，例如 CI 运行序号
set -e
cd "${0:A:h}"
UNIVERSAL=0; INSTALL=0
for a in "$@"; do
  case $a in --universal) UNIVERSAL=1 ;; --install) INSTALL=1 ;; esac
done
ARCHS=($(uname -m)); [ $UNIVERSAL = 1 ] && ARCHS=(x86_64 arm64)

OUT=build; APP=$OUT/SmoothTouch.app
rm -rf $OUT; mkdir -p $OUT/obj "$APP/Contents/MacOS"
BINS=()
for arch in $ARCHS; do
  clang -O2 -Wall -arch $arch -mmacosx-version-min=13.0 -c Sources/engine.c -o $OUT/obj/engine-$arch.o
  swiftc -O -parse-as-library -target $arch-apple-macos13.0 \
    -import-objc-header Sources/engine.h Sources/App/*.swift Sources/Views/*.swift $OUT/obj/engine-$arch.o \
    -framework SwiftUI -framework AppKit -framework ApplicationServices -framework ServiceManagement \
    -o $OUT/obj/SmoothTouch-$arch
  BINS+=($OUT/obj/SmoothTouch-$arch)
done
lipo -create $BINS -output "$APP/Contents/MacOS/SmoothTouch"
PLIST="$APP/Contents/Info.plist"
cp Resources/Info.plist "$PLIST"
# 版本号必须在签名前写入，签名后再改 Info.plist 会使签名失效
if [ -n "$APP_VERSION" ]; then plutil -replace CFBundleShortVersionString -string "$APP_VERSION" "$PLIST"; fi
if [ -n "$APP_BUILD" ]; then plutil -replace CFBundleVersion -string "$APP_BUILD" "$PLIST"; fi
mkdir -p "$APP/Contents/Resources"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
codesign -s - -f --deep "$APP"
echo "built: $APP ($ARCHS)"

if [ $INSTALL = 1 ]; then
  pkill -x SmoothTouch 2>/dev/null || true
  rm -rf /Applications/SmoothTouch.app
  cp -R "$APP" /Applications/
  open /Applications/SmoothTouch.app
  echo "installed to /Applications"
fi
