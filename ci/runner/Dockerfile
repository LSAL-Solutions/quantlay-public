# The runner the "quantlay" ARC scale set starts: GitHub's runner plus what a web build needs, so a job
# never downloads a toolchain. Built by the shared buildkitd into registry.local:5000/ci/quantlay-runner.
ARG RUNNER=ghcr.io/actions/actions-runner:latest
FROM ${RUNNER}
USER root
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils zip python3 python3-jwt python3-cryptography python3-yaml \
 && curl -fsSL https://deb.nodesource.com/setup_22.x | bash - \
 && apt-get install -y --no-install-recommends nodejs \
 && rm -rf /var/lib/apt/lists/*
# BuildKit's client: images are built by buildkitd.arc-runners, never on the runner
ARG BUILDKIT=v0.25.1
RUN curl -fsSL "https://github.com/moby/buildkit/releases/download/${BUILDKIT}/buildkit-${BUILDKIT}.linux-arm64.tar.gz" \
    | tar -xz -C /usr/local bin/buildctl
USER runner
# Flutter pinned to the version the site builds with (3.47.4, 2026-09-10), web artifacts precached
ARG FLUTTER=3.47.4
RUN git clone --depth 1 --branch "${FLUTTER}" https://github.com/flutter/flutter.git /home/runner/flutter \
 && /home/runner/flutter/bin/flutter config --no-analytics --no-cli-animations \
 && /home/runner/flutter/bin/flutter precache --web
ENV PATH=/home/runner/flutter/bin:/home/runner/flutter/bin/cache/dart-sdk/bin:${PATH}
