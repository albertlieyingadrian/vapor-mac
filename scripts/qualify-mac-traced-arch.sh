#!/usr/bin/env bash
set -euo pipefail
root="${GITHUB_WORKSPACE:?}"
cd "$root/qualification/mac-package"
registry="$(python3 -c 'import json,sys; c=json.load(open(sys.argv[1])); assert c["toolchainIdentifier"]==sys.argv[2]; print(c["toolchainSearchPath"])' "$RUNNER_TEMP/metal-component.json" "$TOOLCHAINS")"
args=(-scheme Probe -configuration Debug -destination 'generic/platform=macOS' -derivedDataPath "$RUNNER_TEMP/probe-build" -jobs 2
      ARCHS=arm64 ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO SWIFT_ENABLE_EXPLICIT_MODULES=NO CLANG_ENABLE_EXPLICIT_MODULES=NO
      "TOOLCHAINS=$TOOLCHAINS \$(inherited)" "OTHER_SWIFT_FLAGS=\$(inherited) -j2")
EXTERNAL_TOOLCHAINS_DIR="$registry" xcodebuild "${args[@]}" -showBuildSettings > "$RUNNER_TEMP/probe-settings.txt"
rg ' (ARCHS|TARGET_BUILD_DIR|EXECUTABLE_PATH|SWIFT_ENABLE_EXPLICIT_MODULES|CLANG_ENABLE_EXPLICIT_MODULES) = ' "$RUNNER_TEMP/probe-settings.txt"
EXTERNAL_TOOLCHAINS_DIR="$registry" xcodebuild "${args[@]}" -verbose build 2>&1 | tee "$RUNNER_TEMP/probe-build.log"
products="$RUNNER_TEMP/probe-build/Build/Products/Debug"
find "$products" -type f \( -name Probe -o -name '*.metallib' \) -print
shader="$(find "$products" -type f -name default.metallib)"
bash "$root/scripts/check-codeql-apple-product.sh" "$products/Probe" MACOS "$shader"
python3 - "$RUNNER_TEMP/probe-build.log" <<'PY'
from pathlib import Path
import sys
text = Path(sys.argv[1]).read_text()
lines = [line for line in text.splitlines() if ('builtin-SwiftDriver' in line or '/swiftc ' in line) and ' -module-name Probe ' in line]
assert lines, 'Missing actual Probe Swift driver invocation'
assert any(' -target arm64-apple-macos' in line for line in lines)
flags = (' -explicit-module-build', ' -explicit-swift-module-map-file', ' -emit-pcm')
assert not any(arg in line for line in lines for arg in flags), 'Explicit module work found in the Swift driver'
print('Confirmed actual Swift driver target and implicit module scheduling')
PY
