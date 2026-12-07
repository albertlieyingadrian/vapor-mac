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
probe() {
  local label="$1" build="$root/$1-build" products binary
  shift
  local -a args=(--scratch-path "$build" "$@")
  echo "Building $label"
  vapor_swift_build "${args[@]}" --product Probe --jobs 2 -Xswiftc -j2 --disable-sandbox ||
    { echo "Build failed for $label"; return 1; }
  if ! vapor_swift_build "${args[@]}" --show-bin-path > "$root/$label-path.txt"; then
    echo "Getting the product path failed for $label"
    cat "$root/$label-path.txt"
    return 1
  fi
  products="$(cat "$root/$label-path.txt")"
  binary="$products/Probe"
  printf 'Reported product path: <%s>\n' "$products"
  find "$build" -type f -name Probe -print
  test -f "$binary" || { echo "No executable at $binary"; return 1; }
  /usr/bin/file "$binary"
  xcrun lipo -archs "$binary"
  xcrun vtool -show-build "$binary"
  xcrun lipo "$binary" -verify_arch arm64 || return 1
  xcrun vtool -arch arm64 -show-build "$binary" | grep -Eq 'platform +MACOS$'
}
probe host-default || echo 'The host default did not produce a verified arm64 Mac slice.'
successful=0
for method in arch triple build-setting; do
  case "$method" in
    arch) requested=(--arch arm64) ;;
    triple) requested=(--triple arm64-apple-macosx14.0) ;;
    build-setting) requested=(-Xxcbuild ARCHS=arm64 -Xxcbuild ONLY_ACTIVE_ARCH=NO) ;;
  esac
  if probe "$method" "${requested[@]}" -Xxcbuild SWIFT_ENABLE_EXPLICIT_MODULES=NO -Xxcbuild CLANG_ENABLE_EXPLICIT_MODULES=NO; then
    echo "Confirmed arm64 Mac slice with $method"
    successful=1
  fi
done
test "$successful" = 1
