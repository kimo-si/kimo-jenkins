#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="${KIMO_DIST_DIR:-$PWD/dist}/Kimo Jenkins.app"
case "${1:-build}" in
  test) exec swift test ;;
  build|run|demo) ;;
  *) echo "Usage: ./app.sh [build|run|demo|test]"; exit 2 ;;
esac
# Keep the same signing identity across rebuilds so Keychain can recognize the app.
identity="${KIMO_SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
  identities="$(security find-identity -v -p codesigning)"
  names="$(awk -F '"' '/"Apple Development:/ {print $2}' <<< "$identities" | LC_ALL=C sort -u)"
  if [[ "$names" == *$'\n'* ]]; then
    echo '检测到多个开发者账号，请通过 KIMO_SIGN_IDENTITY 指定签名证书。' >&2
    exit 1
  fi
  identity="$(awk '/"Apple Development:/ {print $2}' <<< "$identities" | LC_ALL=C sort | head -1)"
  if [[ -z "$identity" ]]; then
    echo '未找到 Apple Development 证书。请设置 KIMO_SIGN_IDENTITY，或指定 - 使用临时签名。' >&2
    exit 1
  fi
fi
swift build -c release
bin="$(swift build -c release --show-bin-path)/KimoJenkins"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/Kimo.iconset
ditto "$(dirname "$bin")/KimoJenkins_KimoJenkins.bundle" "$app/Contents/Resources/KimoJenkins_KimoJenkins.bundle"
ditto "$(dirname "$bin")/swift-nio_NIOPosix.bundle" "$app/Contents/Resources/swift-nio_NIOPosix.bundle"
cp Resources/Credits.rtf "$app/Contents/Resources/"
swift Resources/Icon.swift .build/Kimo.iconset Sources/KimoJenkins/JenkinsLogo.png
iconutil -c icns .build/Kimo.iconset -o "$app/Contents/Resources/Kimo.icns"
cp Resources/Info.plist "$app/Contents/Info.plist"
install -m 755 "$bin" "$app/Contents/MacOS/KimoJenkins"
codesign --force --sign "$identity" --timestamp=none "$app"
codesign --verify --strict "$app"
echo "$app"
case "${1:-build}" in
  demo) open -n "$app" --args --demo ;;
  run) open "$app" ;;
esac
