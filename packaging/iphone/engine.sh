#!/bin/bash
set -euo pipefail
export MPGC_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
export PATH="/opt/homebrew/bin:$PATH"
mkdir -p "$MPGC_ROOT/build"
work=$(mktemp -d "$MPGC_ROOT/build/iphone-engine.XXXXXX")
cd "$work"
export GIT_CEILING_DIRECTORIES="$(pwd -P)"
cp "$MPGC_ROOT"/tools/engine/tvos/{*.sh,*.patch} .
sed -i '' -e 's/appletvos/iphoneos/g' -e 's/arm64-apple-tvos/arm64-apple-ios/g' -e 's/NAME=tvOS/NAME=iOS/g' configure.sh ssl.sh link.sh
bash fetch.sh
bash ssl.sh
bash make.sh
bash link.sh
cp libsbengine.dylib "$MPGC_ROOT/build/libsbengine-ios.dylib"
