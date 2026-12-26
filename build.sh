#!/bin/bash
set -eu
cd "$(dirname "$0")"
dir="dist/FrpDesk.app/Contents"
mkdir -p "$dir/MacOS" "$dir/Resources" .build
for arch in x86_64 arm64; do
  swiftc -whole-module-optimization -target "$arch-apple-macosx13.0" Sources/*.swift -o ".build/FrpDesk-$arch"
done
for arch in amd64 arm64; do
  CGO_ENABLED=0 GOOS=darwin GOARCH="$arch" go build -trimpath -ldflags="-s -w" -o ".build/relay-$arch" PathRelay/main.go
done
lipo -create .build/relay-{amd64,arm64} -output "$dir/MacOS/PathRelay"
codesign --force --sign - "$dir/MacOS/PathRelay"
lipo -create .build/FrpDesk-{x86_64,arm64} -output "$dir/MacOS/FrpDesk"
lipo -create Vendor/frpc-{amd64,arm64} -output "$dir/MacOS/frpc"
cp LICENSE "$dir/Resources/FrpDesk-LICENSE"
cp Vendor/LICENSE "$dir/Resources/frp-LICENSE"
cp Info.plist "$dir"
if test -f Icon.icns; then cp Icon.icns "$dir/Resources"; fi
codesign --force --sign - "$dir/MacOS/frpc"
codesign --force --sign - dist/FrpDesk.app
codesign --verify --deep --strict dist/FrpDesk.app
"$dir/MacOS/frpc" -v
