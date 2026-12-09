# Chat appearance restoration

The reference is the live 20260924012146 build, matched byte-for-byte against the saved release's `version.json`, `release.json` and `main.dart.js`. [Identity receipt](chat-live-reference/identity.json).

Restored the rounded neutral conversation panel, 28px composer and open-header controls from that source. The older clay and leaning-toolbar treatment was superseded. Partial forecasts keep an editable draft and expose availability instead of hiding chat; they do not enable unsupported submissions.

The user's subsequent Ask-pill board supersedes only the collapsed pill's fill, edge, elevation and matchup wording. See [current local verification](featured-header-fit.md) for the recessed theme roles, test results and light/dark screenshots. Open-panel behavior and controls remain in place.

Initial restoration browser evidence is under `chat-restoration/`; current pill evidence is under `ask-pill/`. The standalone compact component is covered by widget tests; the root mobile Ask entry point was not certified by the initial browser pass. No production deployment was performed.
