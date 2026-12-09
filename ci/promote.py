#!/usr/bin/env python3
"""Propose an image digest through a quantlay-infra pull request.

CI never pushes main or applies to the cluster: it changes a single image pin on a branch based on
current main and opens a pull request. Flux applies the change only after that PR is merged.
The commit names the source commit and
its tree; production takes the digest lab ran when main's tree is the tree lab built (--from-lab).

Credentials: the CI GitHub App (env QUANTLAY_CI_APP_ID and QUANTLAY_CI_APP_KEY, projected into the
runner pods from OpenBao) mints an installation token for quantlay-infra.

  python3 ci/promote.py --app quantlay --image registry.local:5000/quantlay/web --env lab --digest sha256:… --tree <git tree>
  python3 ci/promote.py --app quantlay --image registry.local:5000/quantlay/web --env prod --from-lab --tree <git tree>
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
import urllib.parse
from pathlib import Path

INFRA = "LSAL-Solutions/quantlay-infra"
API = "https://api.github.com"
RETIRED_APPS = frozenset({"quantmodel", "quantlay-live", "quantlay-sealer"})


def _jwt(app_id: str, key: str) -> str:
    import jwt  # PyJWT with cryptography, baked into the runner image

    now = int(time.time())
    return jwt.encode({"iat": now - 60, "exp": now + 540, "iss": app_id}, key, algorithm="RS256")


def _get(url: str, token: str, method: str = "GET", payload: dict | None = None):
    body = None if payload is None else json.dumps(payload).encode()
    request = urllib.request.Request(url, method=method, data=body, headers={"Authorization": f"Bearer {token}", "Accept": "application/vnd.github+json", "Content-Type": "application/json"})
    with urllib.request.urlopen(request, timeout=30) as response:  # noqa: S310 (GitHub's API)
        return json.loads(response.read() or b"{}")



def infra_token() -> str:
    app_id, key = os.environ.get("QUANTLAY_CI_APP_ID"), os.environ.get("QUANTLAY_CI_APP_KEY")
    if not app_id or not key:
        sys.exit("QUANTLAY_CI_APP_ID / QUANTLAY_CI_APP_KEY are not set on this runner")
    jwt_token = _jwt(app_id, key)
    installation = _get(f"{API}/repos/{INFRA}/installation", jwt_token)["id"]
    return _get(f"{API}/app/installations/{installation}/access_tokens", jwt_token, method="POST")["token"]


def git(*args: str, cwd: Path) -> str:
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout.strip()


def overlay(root: Path, app: str, env: str) -> Path:
    path = root / "apps" / app / "overlays" / env / "kustomization.yaml"
    if not path.exists():
        sys.exit(f"{path.relative_to(root)} does not exist in {INFRA}")
    return path


def read_digest(text: str, image: str) -> tuple[str | None, str | None]:
    """The digest an overlay pins for the image, and the tree it was built from (the comment after it)."""
    found = re.search(rf"-\s+name:\s*{re.escape(image)}\s*\n\s+digest:\s*(sha256:[a-f0-9]{{64}})(?:\s*#\s*tree\s+([a-f0-9]{{40}}))?", text)
    return (found.group(1), found.group(2)) if found else (None, None)


def write_digest(text: str, image: str, digest: str, tree: str) -> str:
    entry = f"- name: {image}\n    digest: {digest}  # tree {tree}"
    pattern = rf"-\s+name:\s*{re.escape(image)}\s*\n\s+digest:\s*sha256:[a-f0-9]{{64}}[^\n]*"
    if re.search(pattern, text):
        return re.sub(pattern, entry, text, count=1)
    if re.search(r"^images:\s*$", text, re.M):
        return re.sub(r"^images:\s*$", "images:\n  " + entry, text, count=1, flags=re.M)
    return text.rstrip("\n") + "\nimages:\n  " + entry + "\n"


def propose(root: Path, path: Path, *, app: str, environment: str, image: str,
            digest: str, tree: str, source: str, token: str) -> dict:
    """Push only a new proposal branch; never rewrite main or an existing branch."""
    base = git("rev-parse", "HEAD", cwd=root)
    leaf = re.sub(r"[^a-zA-Z0-9_-]", "-", image.rsplit("/", 1)[-1])
    branch = f"promote/{app}-{environment}/{leaf}-{digest[7:19]}-{base[:12]}"
    query = urllib.parse.urlencode({"state": "open", "base": "main", "head": f"{INFRA.split('/')[0]}:{branch}"})
    existing = _get(f"{API}/repos/{INFRA}/pulls?{query}", token)
    if existing:
        return {"branch": branch, "pull_request": existing[0]["html_url"], "existing": True}
    git("switch", "-c", branch, cwd=root)
    path.write_text(write_digest(path.read_text(), image, digest, tree))
    git("add", str(path.relative_to(root)), cwd=root)
    title = f"{app} → {environment}: {leaf}@{digest[7:19]} from {source[:12]}"
    git("commit", "-q", "-m", title, cwd=root)
    git("push", "-q", "origin", f"HEAD:refs/heads/{branch}", cwd=root)
    pr = _get(f"{API}/repos/{INFRA}/pulls", token, method="POST", payload={
        "title": title, "head": branch, "base": "main",
        "body": f"Update only `{path.relative_to(root)}` for `{image}`.\n\n"
                f"Image: `{digest}`\nSource: `{source}`\nSource tree: `{tree}`\n"
                f"Based on infra `{base}`.\n\nThis proposal has not deployed anything. "
                "Review and merge the PR to let Flux apply it. No direct main push or automatic merge.",
    })
    return {"branch": branch, "pull_request": pr["html_url"], "infra": git("rev-parse", "HEAD", cwd=root)}


def result(*, candidate_ready: bool, **values) -> None:
    print(json.dumps({"candidate_ready": candidate_ready, **values}))
    with Path(os.environ.get("GITHUB_OUTPUT", os.devnull)).open("a") as output:
        output.write(f"candidate_ready={str(candidate_ready).lower()}\n")
        output.write(f"promoted={str(values.get('promoted', False)).lower()}\n")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--app", required=True)
    parser.add_argument("--image", required=True)
    parser.add_argument("--env", choices=("lab", "prod", "shared"), required=True)   # shared: one instance for both (the data lake's pollers)
    parser.add_argument("--digest")
    parser.add_argument("--tree", required=True, help="the git tree the image was built from")
    parser.add_argument("--from-lab", action="store_true", help="production takes the digest lab runs for this same tree")
    parser.add_argument("--source", default=os.environ.get("GITHUB_SHA", ""))
    args = parser.parse_args()

    # Reject retired owners before reading an App key or opening a network
    # connection. Historical source is retained without a deployment path.
    if not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", args.app):
        parser.error("--app must be a lowercase application name")
    if args.app in RETIRED_APPS:
        parser.error(f"{args.app} is retired; automatic promotion is disabled")

    token = infra_token()
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp) / "infra"
        subprocess.run(["git", "clone", "-q", "--depth", "1", "--branch", "main", f"https://x-access-token:{token}@github.com/{INFRA}.git", str(root)], check=True)
        git("config", "user.name", "quantlay-ci[bot]", cwd=root)
        git("config", "user.email", "quantlay-ci@users.noreply.github.com", cwd=root)
        digest = args.digest
        if args.from_lab:
            digest, lab_tree = read_digest(overlay(root, args.app, "lab").read_text(), args.image)
            if digest is None or lab_tree != args.tree:
                # main's tree is not the tree lab ran: say so and let the workflow build it instead
                result(candidate_ready=False, promoted=False, reason="lab did not run this tree", lab_tree=lab_tree)
                return
        if not digest or not re.fullmatch(r"sha256:[a-f0-9]{64}", digest):
            sys.exit(f"not a digest: {digest!r}")
        path = overlay(root, args.app, args.env)
        before = path.read_text()
        after = write_digest(before, args.image, digest, args.tree)
        if after == before:
            result(candidate_ready=True, promoted=True, unchanged=True, digest=digest)
            return
        proposal = propose(root, path, app=args.app, environment=args.env, image=args.image,
                           digest=digest, tree=args.tree, source=args.source, token=token)
        result(candidate_ready=True, promoted=False, env=args.env, digest=digest, **proposal)


if __name__ == "__main__":
    main()
