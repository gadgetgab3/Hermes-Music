# syntax=docker/dockerfile:1

# Hermes Music — plain Docker image, no umbrelOS.
#
# The app code is fetched at build time and pinned to a commit in the app store repo, so the
# image is reproducible and this repo holds no duplicated JavaScript. Bump HERMES_COMMIT when
# you want a newer app version (see README > Releasing).

FROM node:22-bookworm-slim AS source

ARG HERMES_REPO=Alobinae/hermes-umbrel-store
ARG HERMES_COMMIT=8f4520da2760d2dac3ec129440cf144a6a459eb5

RUN apt-get update \
 && apt-get install -y --no-install-recommends git ca-certificates \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /src
RUN git init -q . \
 && git remote add origin "https://github.com/${HERMES_REPO}.git" \
 && git fetch -q --depth 1 origin "${HERMES_COMMIT}" \
 && git checkout -q FETCH_HEAD -- anjalo-hermes/requests-app \
 && test -f anjalo-hermes/requests-app/server.js


FROM node:22-bookworm-slim

ARG HERMES_VERSION=3.17.3

LABEL org.opencontainers.image.title="Hermes Music" \
      org.opencontainers.image.description="Song request page that downloads into your music library" \
      org.opencontainers.image.version="${HERMES_VERSION}" \
      org.opencontainers.image.source="https://github.com/Urmomnumber1/hermes-umbrel-store" \
      org.opencontainers.image.licenses="GPL-3.0-or-later"

# setpriv (start.sh drops from root to uid 1000) and ca-certificates for the tool downloads.
RUN apt-get update \
 && apt-get install -y --no-install-recommends util-linux ca-certificates \
 && rm -rf /var/lib/apt/lists/*

COPY --from=source /src/anjalo-hermes/requests-app /app

ENV HM_VERSION="${HERMES_VERSION}" \
    HOME=/data/home \
    PATH=/data/tools/bin:/data/tools/npm/bin:$PATH

WORKDIR /app

# /data holds config, queue state and the downloaded tools; /music is the library.
VOLUME ["/data", "/music"]

EXPOSE 3000

HEALTHCHECK --interval=30s --timeout=5s --start-period=90s --retries=3 \
  CMD node -e "fetch('http://127.0.0.1:3000/').then(r=>process.exit(r.ok?0:1),()=>process.exit(1))"

# Starts as root (chowns /music, installs ffmpeg/yt-dlp/Claude Code into /data/tools),
# then re-execs the app as uid 1000.
ENTRYPOINT ["sh", "/app/start.sh"]
