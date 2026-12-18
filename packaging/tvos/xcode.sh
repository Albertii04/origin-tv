#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
export IB="$PWD/build/apple/ibuild" MPGC_OUTPACE_DIR="$PWD/build/apple/tv"
export KEYS="${KEYS:-/dev/null}" APPID=tv.mpgc.app JOBS=6 TVOS_SLICE=device
unset XCODE_PRODUCT_BUILD_VERSION CACHE_ROOT CCHROOT SDKROOT ARCHS CURRENT_ARCH PLATFORM_NAME TARGET_BUILD_DIR BUILT_PRODUCTS_DIR
exec /bin/bash packaging/tvos/pack.sh
