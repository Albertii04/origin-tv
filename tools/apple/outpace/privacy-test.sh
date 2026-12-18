#!/bin/bash
# Run only loopback fixtures, never public trackers or peers.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
rev=$(sed -n 's/^revision=//p' "$here/build.sh")
repo="${1:?Pass a local Outpace git checkout containing the pinned revision}"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git -C "$repo" archive "$rev" | tar -xf - -C "$tmp"
cat "$here/privacy-test.rs" >> "$tmp/crates/ace-swarm/src/resolver.rs"
cd "$tmp"
export MPGC_DNS_TEST="${2:-stock}"
case "$MPGC_DNS_TEST" in
  stock) ;;
  numeric) git apply "$here/privacy-dns.patch" ;;
  *) echo "Use stock or numeric" >&2; exit 2 ;;
esac
run() { cargo test --offline --locked -p ace-swarm --lib -- "$@"; }
run proxy::tests socks5::tests pool_reciprocal_seed without_seeding_the_pool_announces_nothing
for case in relay_then_outage fallback_starts_direct tracker_lookup_and_udp_refusal; do
  result=$(run --exact "resolver::mpgc_privacy::$case")
  echo "$result"
  grep -q '1 passed; 0 failed' <<<"$result"
done
