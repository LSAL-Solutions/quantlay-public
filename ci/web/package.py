#!/usr/bin/env python3
"""Package a CI web build for its image:
no published data in the image (the cells read it from the data service), the loader and the renderer scripts stamped with
this build's source so every build fetches its own code, and release.json naming the build.

The assets and CanvasKit are stamped too (owner 2026-09-23: stamp by file name, never extend the 4-hour window;
2026-10-02: "make change"). The engine reads both through stamped folders that are links to the real ones:
a/<assets digest>/assets -> assets (the digest of every asset file, so unchanged assets keep their URLs) and
ck/<engine revision> -> canvaskit (changes only with a Flutter upgrade), named to the loader as its assetBase and
canvasKitBaseUrl. A query stamp would not work for assets (the framework encodes the key, so `?` becomes `%3F`);
the plain assets/ paths stay for the URLs fetched by name (the forecast worker's assets/assets/markets/).

The source is the git commit (CI builds from git, never from a working tree): release
flutter-<build>-<commit[:12]>.

  python3 ci/web/package.py <build number> <commit sha>
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import sys
from datetime import datetime, timezone
from pathlib import Path

site = Path("build/web")


def assets_digest(assets: Path) -> str:
    """Every asset file's path and bytes, as one digest: a change to any of them is a new folder."""
    h = hashlib.sha256()
    for f in sorted(p for p in assets.rglob("*") if p.is_file() and not p.is_symlink()):
        h.update(f.relative_to(assets).as_posix().encode() + b"\0" + hashlib.sha256(f.read_bytes()).digest())
    return h.hexdigest()[:12]


def link(at: Path, to: str) -> None:
    """A relative link at `at` pointing at `to` (nginx follows links inside the site)."""
    at.parent.mkdir(parents=True, exist_ok=True)
    os.symlink(to, at)
    assert at.resolve().is_dir(), f"{at} does not reach {to}"


def main(build: str, commit: str) -> None:
    for data in ("current_week", "current_forecasts", "run_completion_v1", "live", "live_replay"):
        assert not (site / data).exists(), f"published data in the build: {data}"
    stamp = commit[:12]
    bootstrap = site / "flutter_bootstrap.js"
    text = bootstrap.read_text()
    assert text.count('"mainJsPath":"main.dart.js"') == 1, "flutter_bootstrap.js changed shape"
    text = text.replace('"mainJsPath":"main.dart.js"', f'"mainJsPath":"main.dart.js?v={stamp}"')
    revision = re.search(r'"engineRevision":"([a-f0-9]{40})"', text)
    assert revision, "flutter_bootstrap.js names no engine revision"
    asset_base = f"a/{assets_digest(site / 'assets')}/"
    canvaskit_base = f"ck/{revision.group(1)[:12]}/"
    link(site / asset_base / "assets", "../../assets")
    link(site / canvaskit_base.rstrip("/"), "../canvaskit")
    assert text.count("_flutter.loader.load({") == 1, "flutter_bootstrap.js changed shape"
    text = text.replace("_flutter.loader.load({", "_flutter.loader.load({\n  config: {assetBase: "
                        f'"{asset_base}", canvasKitBaseUrl: "{canvaskit_base}"' "},", 1)
    bootstrap.write_text(text)
    assert (site / asset_base / "assets/FontManifest.json").is_file()
    assert (site / canvaskit_base / "canvaskit.wasm").is_file()
    index = site / "index.html"
    html, stamped = re.subn(r'data-src="(explorer/[a-z_]+\.js)"', lambda m: f'data-src="{m.group(1)}?v={stamp}"', index.read_text())
    assert stamped == 3, f"renderer scripts stamped: {stamped}"
    assert not re.search(r'<script[^>]* src="explorer/', html)
    index.write_text(html)
    release = f"flutter-{build}-{stamp}"
    (site / "release.json").write_text(json.dumps({
        "buildNumber": build, "sourceDigest": commit, "release": release,
        "assetBase": asset_base, "canvasKitBaseUrl": canvaskit_base,
        "createdAt": datetime.now(timezone.utc).isoformat(),
    }, indent=2) + "\n")
    print(release)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
