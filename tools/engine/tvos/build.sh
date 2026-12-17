#!/bin/bash
# Build the engine pinned by the upstream project in a private, empty folder.
set -euo pipefail
export MPGC_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
export PATH="/opt/homebrew/bin:$PATH"
mkdir -p "$MPGC_ROOT/build"
work=$(mktemp -d "$MPGC_ROOT/build/tvos-engine.XXXXXX")
cd "$work"
cp "$MPGC_ROOT"/tools/engine/tvos/{*.sh,*.patch} .
bash fetch.sh
bash ssl.sh
bash make.sh
bash link.sh
cp libsbengine.dylib "$MPGC_ROOT/build/"
