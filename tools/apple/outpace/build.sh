#!/bin/bash
# Optional Outpace static library for physical Apple TV. Run from a macOS build host.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
revision=e26e8539cca7c48c8c809734f88173d23e0fe9b4
dest="${MPGC_OUTPACE_DIR:?Set MPGC_OUTPACE_DIR to an absolute output directory}"
[[ "$dest" == /* && "$dest" != *" "* ]] || exit 1
mkdir -p "$dest"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work"
git init -q
git fetch --depth 1 https://github.com/outpace-stream/outpace-engine "$revision"
git checkout -q --detach FETCH_HEAD
test "$(git rev-parse HEAD)" = "$revision"
git apply "$here/apple-logs.patch" "$here/warp.patch"
cp "$here/mpgc.rs" crates/ace-engine/src/
echo 'mod mpgc;' >> crates/ace-engine/src/lib.rs
# Rust 1.93 ships this API behind a gate. tvOS also needs std built from rust-src.
for file in crates/{ace-engine,ace-swarm}/src/lib.rs; do
  sed -i '' '1i\
#![feature(atomic_try_update)]
' "$file"
done
export CARGO_INCREMENTAL=0 CARGO_TARGET_DIR="$dest/target" TVOS_DEPLOYMENT_TARGET=17.0
case "${MPGC_APPLE_PLATFORM:-tvos}" in
  tvos) sdk=appletvos; target=aarch64-apple-tvos ;;
  ios) sdk=iphoneos; target=aarch64-apple-ios; export IPHONEOS_DEPLOYMENT_TARGET=17.0 ;;
  *) echo "Unsupported Apple platform" >&2; exit 1 ;;
esac
export SDKROOT="$(xcrun --sdk "$sdk" --show-sdk-path)"
RUSTC_BOOTSTRAP=1 cargo +"${RUST_TOOLCHAIN:-1.93.0}" rustc -j4 --release --locked \
  --target "$target" -Zbuild-std=std,panic_unwind -p ace-engine --lib --crate-type staticlib
cp "$CARGO_TARGET_DIR/$target/release/libace_engine.a" "$dest/"
cp LICENSE "$dest/Outpace-LICENSE"
bash "$here/../warp/build.sh" "${MPGC_APPLE_PLATFORM:-tvos}" "$dest"
