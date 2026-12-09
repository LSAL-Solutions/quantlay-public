# The web image CI builds: the pinned nginx base the release capsules use, plus this build's site.
# The nginx conf is the cell's ConfigMap and the published data is mirrored into the cell; neither ships here.
ARG BASE=registry.local:5000/quantlay/web-base@sha256:46a9de599a09271c480bb7816fb76cf7592234def54bd9fbd49f1084e447209c
FROM ${BASE}
COPY --chown=1000:1000 build/web/ /usr/share/nginx/html/
ARG RELEASE=unknown
ARG REVISION=unknown
LABEL org.opencontainers.image.title="Quantlay" org.opencontainers.image.version="${RELEASE}" \
      org.opencontainers.image.revision="${REVISION}" org.opencontainers.image.source="https://github.com/lcoleman0422/quantlay"
