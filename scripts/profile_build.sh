#!/usr/bin/env bash
# A profile build of the site for measuring frame cost on a phone or a Mac,
# with the frame readout compiled in. It is a measurement capsule, never
# packaged or deployed. It refuses to run under the node's memory floor.
set -euo pipefail
cd "$(dirname "$0")/.."
FLOOR_GB=40
AVAILABLE_GB=$(awk '/MemAvailable/ {printf "%d", $2/1024/1024}' /proc/meminfo)
if [ "$AVAILABLE_GB" -lt "$FLOOR_GB" ]; then
  echo "MemAvailable ${AVAILABLE_GB} GB is under the ${FLOOR_GB} GB floor; not building." >&2
  exit 2
fi
OUT=${1:-/home/leoc619/quantlay-releases/$(date +%F)-perf-profile-v1/build/web}
mkdir -p "$(dirname "$OUT")"
node scripts/flutter.mjs build web --profile --no-web-resources-cdn --no-wasm-dry-run \
  --dart-define=QUANTLAY_FRAME_READOUT=true \
  -o "$OUT"
echo "Built $OUT"
echo "Serve on the LAN (the backend relayed to the lab cell): HOST=0.0.0.0 node scripts/static_server.mjs '$OUT' 5290"
echo "Then open http://192.168.4.85:5290/#/games?perf=1 on the phone."
