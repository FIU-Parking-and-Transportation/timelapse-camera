# syntax=docker/dockerfile:1

ARG ALPINE_VERSION=3.21

# ---------------------------------------------------------------------------
# Shared base: ffmpeg, bash and a non-root user.
# Every container image in this repo is built from this stage.
# ---------------------------------------------------------------------------
FROM alpine:${ALPINE_VERSION} AS base

# hadolint ignore=DL3018  # fetch latest patched packages on every build
RUN apk add --no-cache \
      bash \
      ca-certificates \
      ffmpeg \
      tini \
    && addgroup -g 1000 -S app \
    && adduser -u 1000 -S -G app -h /app -s /sbin/nologin app

WORKDIR /app

# ---------------------------------------------------------------------------
# Target: livestream  ->  start-livestream.sh
#
# Pushes the RTSP camera feed to YouTube over RTMPS.
# Required env: RTSP_USERNAME, RTSP_PASSWORD, RTSP_HOST, STREAM_PARAMS
# Optional env: STREAM_KEY, FFMPEG_BIN
# ---------------------------------------------------------------------------
FROM base AS livestream

COPY --chmod=755 start-livestream.sh /usr/local/bin/start-livestream.sh

# ffmpeg must keep running for the stream to be up.
HEALTHCHECK --interval=30s --timeout=10s --start-period=30s --retries=3 \
  CMD ["/bin/sh", "-c", "pgrep -x ffmpeg > /dev/null"]

ENTRYPOINT ["/sbin/tini", "--", "/usr/local/bin/start-livestream.sh"]

# ---------------------------------------------------------------------------
# Target: timelapse  ->  start-timelapse.sh
#
# Grabs one JPEG every INTERVAL seconds into SNAPSHOT_PATH.
# Required env: RTSP_USERNAME, RTSP_PASSWORD, RTSP_HOST
# Optional env: SNAPSHOT_PATH, INTERVAL, FFMPEG_BIN
# ---------------------------------------------------------------------------
FROM base AS timelapse

# Writable location for snapshots; mount a volume here to persist them.
ENV SNAPSHOT_PATH=/snapshots \
    INTERVAL=15 \
    HEALTHCHECK_MAX_AGE_MIN=5

RUN mkdir -p /snapshots \
    && chown app:app /snapshots

COPY --chmod=755 start-timelapse.sh /usr/local/bin/start-timelapse.sh

# Healthy as long as a snapshot was written recently. Raise
# HEALTHCHECK_MAX_AGE_MIN if you use a large INTERVAL.
HEALTHCHECK --interval=60s --timeout=10s --start-period=60s --retries=3 \
  CMD ["/bin/sh", "-c", "find \"$SNAPSHOT_PATH\" -type f -name '*.jpg' -mmin \"-${HEALTHCHECK_MAX_AGE_MIN:-5}\" | grep -q ."]

ENTRYPOINT ["/sbin/tini", "--", "/usr/local/bin/start-timelapse.sh"]
