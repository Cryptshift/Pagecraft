#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
flags=(-swift-version 5 -parse-as-library -warnings-as-errors)
case "${1:-demo}" in
  test)
    xcrun swiftc "${flags[@]}" -D TESTING Sources/*.swift Tests/*.swift -o .build/checks
    .build/checks "$PWD/.build"
    exit ;;
  demo) variant=demo ;;
  device)
    variant=device
    prefix="${PREFIX:-/opt/homebrew}"
    xcrun clang -Wall -Wextra -Werror -I"$prefix/include" -c Sources/Bridge.c -o .build/Bridge.o
    flags+=(-D DEVICE -import-objc-header Sources/Bridge.h .build/Bridge.o -L"$prefix/lib" -limobiledevice-1.0 -lplist-2.0) ;;
  *) echo 'Usage: bash build.sh [demo|test|device]' >&2; exit 2 ;;
esac
app=".build/$variant/Pagecraft.app"
mkdir -p "$app/Contents/MacOS"
xcrun swiftc "${flags[@]}" Sources/*.swift -o "$app/Contents/MacOS/Pagecraft"
cat > "$app/Contents/Info.plist" <<PLIST
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.pagecraft.$variant</string>
<key>CFBundleExecutable</key><string>Pagecraft</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
</dict></plist>
PLIST
codesign --force -s - "$app"
codesign --verify --strict "$app"
echo "Built $app"
