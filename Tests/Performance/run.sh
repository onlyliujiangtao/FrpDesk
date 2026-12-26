#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
dir=".build/perf/${1:-current}"
mkdir -p "$dir"
sed '/^let app = NSApplication.shared/,$d' Sources/main.swift > "$dir/main.swift"
cat Tests/Performance/bench.swift >> "$dir/main.swift"
swiftc -whole-module-optimization $(find Sources -name '*.swift' ! -name main.swift) "$dir/main.swift" -o "$dir/Bench"
"$dir/Bench" -silent YES -askClose NO -background YES -connect NO -notify NO
