# quantlay.world's backend: every worker and service (`quantlay-worker <name>`, backend/src/quantlay/cli.py) and the
# database's migrations (`quantlay-worker migrate`: backend/db with psql). CI builds it (.github/workflows/backend.yml:
# buildkitd, the repository root as context) and proposes its digest for quantlay-infra apps/quantlay-backend; it is
# never built by hand. Dependencies are backend/requirements.txt, locked with hashes for linux arm64 (the Sparks).
FROM docker.io/library/python:3.12-slim-bookworm@sha256:34386ef0cb081344d7ec1c103ba398e6e9f64e9ab3a1509accc92a4e24a07258 AS build
ENV PIP_DISABLE_PIP_VERSION_CHECK=1 PIP_NO_CACHE_DIR=1
COPY backend/requirements.txt /src/requirements.txt
RUN pip install --require-hashes --prefix /install -r /src/requirements.txt
COPY backend/pyproject.toml backend/README.md /src/backend/
COPY backend/src/ /src/backend/src/
RUN pip install --no-deps --prefix /install /src/backend && python -m compileall -q /install

# The producer pipeline's code location (`--opt target=pipeline`): the same package with the pipeline's extra
# (backend/requirements-pipeline.txt: dagster, boto3, pyarrow). The platform's Dagster starts it as a gRPC code location
# and launches each run in a pod of this image, so it sets no ENTRYPOINT: the launcher gives the command. It is the last
# stage before the backend's, so a build without a target is still the backend image.
FROM docker.io/library/python:3.12-slim-bookworm@sha256:34386ef0cb081344d7ec1c103ba398e6e9f64e9ab3a1509accc92a4e24a07258 AS build-pipeline
ENV PIP_DISABLE_PIP_VERSION_CHECK=1 PIP_NO_CACHE_DIR=1
COPY backend/requirements-pipeline.txt /src/requirements-pipeline.txt
RUN pip install --require-hashes --prefix /install -r /src/requirements-pipeline.txt
COPY backend/pyproject.toml backend/README.md /src/backend/
COPY backend/src/ /src/backend/src/
RUN pip install --no-deps --prefix /install /src/backend && python -m compileall -q /install

FROM docker.io/library/python:3.12-slim-bookworm@sha256:34386ef0cb081344d7ec1c103ba398e6e9f64e9ab3a1509accc92a4e24a07258 AS pipeline
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
COPY --from=build-pipeline /install /usr/local
RUN python -c "import quantlay.pipeline.definitions as d; assert d.defs.resolve_asset_graph()"
USER 1000:1000
CMD ["dagster", "api", "grpc", "--module-name", "quantlay.pipeline.definitions", "--host", "0.0.0.0", "--port", "4000"]
ARG REVISION=unknown
LABEL org.opencontainers.image.title="quantlay-pipeline" org.opencontainers.image.revision="${REVISION}" \
      org.opencontainers.image.source="https://github.com/LSAL-Solutions/quantlay"

FROM docker.io/library/python:3.12-slim-bookworm@sha256:34386ef0cb081344d7ec1c103ba398e6e9f64e9ab3a1509accc92a4e24a07258 AS backend
# psql runs the migrations (db/migrate.sh: \getenv, \if, \gexec need psql 15 and up; bookworm's is 15). Debian over
# https: the build's only way out is 443 (quantlay-infra platform/arc/tensorlens-buildkit.yaml).
RUN sed -i 's|http://deb.debian.org|https://deb.debian.org|g' /etc/apt/sources.list.d/debian.sources \
 && apt-get update && apt-get install -y --no-install-recommends postgresql-client && rm -rf /var/lib/apt/lists/*
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 QUANTLAY_SQL=/app/db
COPY --from=build /install /usr/local
COPY backend/db/ /app/db/
# what the installed package needs beside its code (the venues table) is in it: every worker imports and starts
RUN python -c "import quantlay.cli; from quantlay.sources.nflverse import VenueBook; VenueBook()"
USER 1000:1000
ENTRYPOINT ["quantlay-worker"]
ARG REVISION=unknown
LABEL org.opencontainers.image.title="quantlay-backend" org.opencontainers.image.revision="${REVISION}" \
      org.opencontainers.image.source="https://github.com/LSAL-Solutions/quantlay"
