#!/bin/bash
# Prepare the device libraries from the same upstream recipes as tvOS.
set -euo pipefail
cd "$(dirname "$0")/../.."
d="$PWD/build/apple"
mkdir -p "$d/phone/mpv" "$d/tv"
if [[ ! -e "$d/ibuild/tvos/include/mpv/client.h" ]]; then
  IB="$d/ibuild" bash tools/apple/build-deps.sh tvos
fi
if [[ ! -e "$d/phone/libsbengine.dylib" ]]; then
  bash packaging/iphone/engine.sh
  cp build/libsbengine-ios.dylib "$d/phone/libsbengine.dylib"
fi
if [[ ! -e "$d/phone/mpv/libmpv.dylib" ]]; then
  curl -fsSL --retry 2 https://github.com/media-kit/libmpv-darwin-build/releases/download/v0.7.3/libmpv-libs_v0.7.3_ios-arm64-video-full.tar.gz -o "$d/phone/mpv.tgz"
  echo "bb6f8676172cd5d8e0dd80a8d5867ae5b082525d7ee2a7b0ba7b31b17fd3de01  $d/phone/mpv.tgz" | shasum -a 256 -c -
  tar -xzf "$d/phone/mpv.tgz" --strip-components=1 -C "$d/phone/mpv"
fi
# Refresh existing libraries when the Apple adapter or its embedded logging policy changes.
outpace_stale() {
  local lib="$1/libace_engine.a" src
  for src in tools/apple/outpace/{build.sh,mpgc.rs,apple-logs.patch,warp.patch} tools/apple/warp/{*.go,*.m,go.*,cc,build.sh,warp/*.go}; do
    if [[ ! -s "$lib" || "$src" -nt "$lib" ]]; then return 0; fi
  done
  return 1
}
if outpace_stale "$d/phone"; then
  MPGC_OUTPACE_DIR="$d/phone" MPGC_APPLE_PLATFORM=ios bash tools/apple/outpace/build.sh
fi
if outpace_stale "$d/tv"; then
  MPGC_OUTPACE_DIR="$d/tv" bash tools/apple/outpace/build.sh
fi
if [[ ! -e "$d/tv/MatchSources.plist" ]]; then
  printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><array/></plist>' > "$d/tv/MatchSources.plist"
fi
