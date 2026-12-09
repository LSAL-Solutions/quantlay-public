#!/usr/bin/env bash
# A release build of the site, served on this box's LAN address, for judging
# a phone kill on the build that ships. The dev server is a DDC debug bundle
# with a heap regime of its own, so a release build that survives the same
# catalog ends the investigation, and one that does not is the product's own
# problem. It is a comparison capsule, never packaged or deployed. It refuses
# to run under the node's memory floor, and it is run on the owner's
# go-ahead: a build competes with everything else on this box's shared memory.
#
# Usage: scripts/release_lan.sh [out-dir]
#   QUANTLAY_BACKEND_UPSTREAM  the cell the build's /backend/ is relayed to, default
#                       the lab cell (scripts/backend_relay.mjs)
#   RELEASE_LAN_PORT    the port the build is served on, default 5290
#   RELEASE_LAN_HOST    the address printed for the phone, default this box's
#                       first 192.168 address (the one dev.mjs advertises)
set -euo pipefail
cd "$(dirname "$0")/.."
FLOOR_GB=40
AVAILABLE_GB=$(awk '/MemAvailable/ {printf "%d", $2/1024/1024}' /proc/meminfo)
if [ "$AVAILABLE_GB" -lt "$FLOOR_GB" ]; then
  echo "MemAvailable ${AVAILABLE_GB} GiB is under the ${FLOOR_GB} GiB floor; not building." >&2
  exit 2
fi
OUT=${1:-/home/leoc619/quantlay-releases/$(date +%F)-release-lan-v1/build/web}
PORT=${RELEASE_LAN_PORT:-5290}
LAN=$(hostname -I 2>/dev/null | tr ' ' '\n' | grep -m1 '^192\.168\.' || true)
LAN=${RELEASE_LAN_HOST:-${LAN:-192.168.4.85}}
# The build number stamps version.json, so a trail read back from the phone
# names the build it came from.
BUILD=$(date -u +%Y%m%d%H%M%S)
mkdir -p "$(dirname "$OUT")"
# flutter build copies web/explorer/ as it stands, and the forecast worker in
# it is stale until the renderers are rebuilt; a stale worker falls back to
# decoding on the main thread, which is not the comparison being made.
node scripts/build_explorer.mjs
node scripts/flutter.mjs build web --release --no-web-resources-cdn --no-wasm-dry-run \
  --dart-define=QUANTLAY_FRAME_READOUT=true \
  --build-number="$BUILD" -o "$OUT"
echo "Built $OUT (build $BUILD)"
echo "On the phone, open http://$LAN:$PORT/#/games"
# The readout reads the page query, which sits before the hash.
echo "For the frame readout open http://$LAN:$PORT/?perf=1#/games instead."
echo "Ctrl+C stops the server; the build stays in $OUT."
HOST=0.0.0.0 exec node scripts/static_server.mjs "$OUT" "$PORT"
