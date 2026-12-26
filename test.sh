#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build/test
cp dist/FrpDesk.app/Contents/MacOS/frpc .build/test/frpc
cp dist/FrpDesk.app/Contents/MacOS/PathRelay .build/test/PathRelay
swiftc Sources/{Config,Engine}.swift Tests/main.swift -o .build/test/Smoke
python3 Tests/run.py "${1:?请提供本机 frps 0.38.0 路径}"
