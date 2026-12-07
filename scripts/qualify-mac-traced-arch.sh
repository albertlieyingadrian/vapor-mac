#!/usr/bin/env bash
set -euo pipefail
source "$GITHUB_WORKSPACE/scripts/apple-toolchain.sh"
root="$RUNNER_TEMP/traced-mac-package"
mkdir -p "$root/Sources/Probe"
cd "$root"
cat > Package.swift <<'SWIFT'
// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "Probe",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Probe", targets: ["Probe"])],
    targets: [.executableTarget(name: "Probe")]
)
SWIFT
cat > Sources/Probe/main.swift <<'SWIFT'
import Foundation
print(ProcessInfo.processInfo.operatingSystemVersionString)
SWIFT
uname -m
xcrun swift --version
target=(--arch arm64 -Xxcbuild SWIFT_ENABLE_EXPLICIT_MODULES=NO -Xxcbuild CLANG_ENABLE_EXPLICIT_MODULES=NO)
vapor_swift_build "${target[@]}" --product Probe --jobs 2 -Xswiftc -j2 --disable-sandbox
if ! products="$(vapor_swift_build "${target[@]}" --show-bin-path)"; then
  echo "SwiftBuild could not locate its arm64 product directory: <$products>" >&2
  exit 1
fi
echo "SwiftBuild product directory: <$products>"
cat > probe.metal <<'METAL'
#include <metal_stdlib>
kernel void probe(device uint *r [[buffer(0)]], uint index [[thread_position_in_grid]]) { r[index] = index; }
METAL
sdk_path="$(xcrun --sdk macosx --show-sdk-path)"
"$VAPOR_CODEQL_METAL_BIN/metal" -target air64-apple-macos14.0 -isysroot "$sdk_path" -c probe.metal -o probe.air
"$VAPOR_CODEQL_METAL_BIN/metallib" probe.air -o probe.metallib
bash "$GITHUB_WORKSPACE/scripts/check-codeql-apple-product.sh" "$products/Probe" MACOS "$root/probe.metallib"
