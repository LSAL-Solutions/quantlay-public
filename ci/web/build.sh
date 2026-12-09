#!/bin/bash
# The site build CI runs, from the checkout.
# Env-agnostic (the backend at /backend and /api on the page's own origin, sign-in on): lab and production run
# the same bytes.
set -euo pipefail
BUILD=${BUILD:-$(date -u +%Y%m%d%H%M%S)}
COMMIT=${COMMIT:-$(git rev-parse HEAD)}
npm ci --no-audit --no-fund
node scripts/flutter.mjs pub get
node scripts/build_explorer.mjs
node scripts/flutter.mjs build web --release --no-web-resources-cdn --no-wasm-dry-run \
  --dart-define=QUANTLAY_FRAME_READOUT=true \
  --dart-define=QUANTLAY_CHAT_URL=/api/chat --dart-define=QUANTLAY_SESSION_AUTH=true \
  --dart-define=QUANTLAY_DEMO_RETURN_ORIGINS="${DEMO_EMBED_ORIGINS:-}" \
  --build-number="$BUILD"
python3 ci/web/package.py "$BUILD" "$COMMIT"
