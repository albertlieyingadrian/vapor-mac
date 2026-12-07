#!/usr/bin/env bash
set -euo pipefail
mode="$1"
root="$RUNNER_TEMP/metal-device-probe"
mkdir -p "$root/Sources"
cd "$root"
if [[ "$mode" == prepare ]]; then
  cat > Sources/Probe.swift <<'SWIFT'
import UIKit
@main final class Probe: UIResponder, UIApplicationDelegate {}
SWIFT
  cat > Sources/Probe.metal <<'METAL'
#include <metal_stdlib>
using namespace metal;
kernel void identity(device uint *result [[buffer(0)]], uint index [[thread_position_in_grid]]) { result[index] = index; }
METAL
  cat > project.yml <<'YAML'
name: Probe
options:
  bundleIdPrefix: town.vapor
  deploymentTarget: {iOS: '17.0'}
targets:
  Probe:
    type: application
    platform: iOS
    sources: [Sources]
    settings:
      PRODUCT_BUNDLE_IDENTIFIER: town.vapor.metal-fixture
      GENERATE_INFOPLIST_FILE: YES
      SWIFT_VERSION: '6.0'
YAML
  xcodegen generate --spec project.yml
  xcrun --sdk iphoneos --find metal
  xcrun --sdk iphoneos --find metallib
  xcrun --sdk iphoneos metal -c Sources/Probe.metal -o "$root/probe.air"
  xcrun --sdk iphoneos metallib "$root/probe.air" -o "$root/direct.metallib"
  test -s "$root/direct.metallib"
fi
build() {
  local variant="$1" destination="$2" marker="$3"
  local -a args=(xcodebuild -project Probe.xcodeproj -scheme Probe -configuration Debug -destination 'generic/platform=iOS' -jobs 2 -derivedDataPath "$root/$destination" CODE_SIGNING_ALLOWED=NO ARCHS=arm64 "OTHER_SWIFT_FLAGS=\$(inherited) -j2 $marker")
  case "$variant" in
    explicit) env -u TOOLCHAINS "${args[@]}" "TOOLCHAINS=${TOOLCHAINS} com.apple.dt.toolchain.XcodeDefault" build > "$root/$destination.log" 2>&1 ;;
    env-only) "${args[@]}" build > "$root/$destination.log" 2>&1 ;;
  esac || { rg 'CompileMetal|error:|fatal error|BUILD FAILED' "$root/$destination.log" | tail -14; return 1; }
  local app="$root/$destination/Build/Products/Debug-iphoneos/Probe.app"
  test "$(xcrun lipo -archs "$app/Probe")" = arm64 && test -s "$app/default.metallib"
}
if [[ "$mode" == prepare ]]; then
  build explicit warm '-D VAPOR_PREPARE_SHADERS'
  cp "$root/warm/Build/Products/Debug-iphoneos/Probe.app/default.metallib" "$root/ordinary.metallib"
else
  if build explicit traced ''; then echo 'TRACED_DEVICE_METAL=explicit'; exit 0; fi
  if build env-only native-env ''; then echo 'TRACED_DEVICE_METAL=env-only'; exit 0; fi
  build explicit warm ''
  cmp "$root/ordinary.metallib" "$root/warm/Build/Products/Debug-iphoneos/Probe.app/default.metallib"
  rg 'SwiftCompile.*Probe.swift' "$root/warm.log" >/dev/null
  echo 'TRACED_DEVICE_METAL=prebuilt-with-verified-swift-recompile'
fi
