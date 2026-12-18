#!/bin/bash
# Test the embedded adapter in a disposable copy. No public channels are opened.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
rev=$(sed -n 's/^revision=//p' "$here/build.sh")
repo="${1:?Pass a local Outpace git checkout containing the pinned revision}"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git -C "$repo" archive "$rev" | tar -xf - -C "$tmp"
cd "$tmp"
git apply "$here/apple-logs.patch" "$here/warp.patch"
cp "$here/mpgc.rs" crates/ace-engine/src/
echo 'mod mpgc;' >> crates/ace-engine/src/lib.rs
export CARGO_PROFILE_TEST_DEBUG=0 CARGO_INCREMENTAL=0
cargo test --locked --offline -p ace-engine --lib -- mpgc::tests --nocapture 2>&1 | tee test.log
grep -q 'embedded_listener_is_not_advertised .* ok' test.log
if grep -q 'MPGC_PRIVATE_LOG_TEST' test.log; then
  echo 'Operational log escaped to stderr' >&2
  exit 1
fi
