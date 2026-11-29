#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
swift test --package-path Packages/MetroCommerce
swift test --package-path Packages/MetroDomain
swift test --package-path Packages/MetroData
./scripts/check-app-state.sh
xcodegen generate
xcodebuild -project TehranMetro.xcodeproj -scheme TehranMetro \
  -destination 'generic/platform=iOS Simulator' -configuration Debug \
  CODE_SIGNING_ALLOWED=NO build
