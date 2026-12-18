#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
case "$1" in
  ios) export SDK=iphoneos TRIPLE=arm64-apple-ios17.0 ;;
  tvos) export SDK=appletvos TRIPLE=arm64-apple-tvos17.0 ;;
  *) exit 2 ;;
esac
export CC="$PWD/cc" CGO_ENABLED=1 GOOS=ios GOARCH=arm64
export CGO_CFLAGS="-target $TRIPLE" CGO_LDFLAGS="-target $TRIPLE"
go build -mod=readonly -buildmode=c-archive -o "$2/warp.a" .
xcrun libtool -static -o "$2/combined.a" "$2/libace_engine.a" "$2/warp.a"
mv "$2/combined.a" "$2/libace_engine.a"
