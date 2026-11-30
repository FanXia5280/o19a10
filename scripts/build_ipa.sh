#!/bin/bash
# Run on macOS with Xcode 26+ and XcodeGen. Does not require signing credentials.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
APP_VERSION="${APP_VERSION:-1.0.1}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
UPDATE_MANIFEST_URL="${UPDATE_MANIFEST_URL:-https://github.com/FanXia5280/o19a10/releases/latest/download/update.json}"
export APP_VERSION BUILD_NUMBER UPDATE_MANIFEST_URL
python3 - <<'PY'
import os, sys
sys.path.insert(0, 'scripts')
from release_tools import validate_version, validate_https
validate_version(os.environ['APP_VERSION'])
build = os.environ['BUILD_NUMBER']
if not build.isascii() or not build.isdecimal() or not 0 < int(build) <= 2000000000:
    raise SystemExit('BUILD_NUMBER must be a positive integer <= 2000000000.')
if os.environ['UPDATE_MANIFEST_URL']:
    validate_https(os.environ['UPDATE_MANIFEST_URL'])
PY
command -v xcodegen >/dev/null || { echo 'Install XcodeGen first: brew install xcodegen' >&2; exit 1; }
xcodebuild -version
xcodegen --version
xcodegen generate --spec project.yml
mkdir -p build
xcodebuild archive \
  -project HeZhang.xcodeproj \
  -scheme HeZhang \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ROOT/build/HeZhang.xcarchive" \
  -derivedDataPath "$ROOT/build/DerivedData" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  "MARKETING_VERSION=$APP_VERSION" "CURRENT_PROJECT_VERSION=$BUILD_NUMBER" \
  "UPDATE_MANIFEST_URL=$UPDATE_MANIFEST_URL" \
  | tee "$ROOT/build/archive.log"
python3 scripts/release_tools.py package \
  --app build/HeZhang.xcarchive/Products/Applications/HeZhang.app \
  --output build/HeZhang.ipa
printf '\nUnsigned IPA ready: %s/build/HeZhang.ipa\nSign it with LCsign before installation.\n' "$ROOT"
