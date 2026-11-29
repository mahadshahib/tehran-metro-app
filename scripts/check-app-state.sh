#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
state_test_dir=$(mktemp -d /tmp/metro-app-state.XXXXXX)
trap 'rm -rf "$state_test_dir"' EXIT
swift build --package-path Packages/MetroData --scratch-path "$state_test_dir/domain" --disable-sandbox >/dev/null
state_bin_dir=$(swift build --package-path Packages/MetroData --scratch-path "$state_test_dir/domain" --show-bin-path --disable-sandbox)
if [ -d "$state_bin_dir/Modules" ]; then
  state_module_dir="$state_bin_dir/Modules"
  state_objects=("$state_bin_dir"/MetroDomain.build/*.o "$state_bin_dir"/MetroData.build/*.o)
else
  state_module_dir="$state_bin_dir"
  state_objects=("$state_bin_dir/MetroDomain.o" "$state_bin_dir/MetroData.o")
fi
xcrun swiftc -disable-sandbox -target "$(uname -m)-apple-macosx14.0" \
  -I "$state_module_dir" "${state_objects[@]}" \
  App/Sources/Features/Pro/ProCopy.swift \
  App/Sources/Features/Trips/TripStore.swift \
  App/Sources/Features/Places/PlacesStore.swift \
  App/Sources/Features/Networks/TransitLibrary.swift \
  App/Sources/Persistence/UserData.swift \
  App/Sources/Persistence/UserDataStore.swift \
  scripts/verify-app-state.swift -o "$state_test_dir/check-app-state"
"$state_test_dir/check-app-state"
