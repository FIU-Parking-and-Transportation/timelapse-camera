#!/bin/bash
set -euo pipefail

# Required environment variables
: "${RTSP_USERNAME:?Missing env var RTSP_USERNAME}"
: "${RTSP_PASSWORD:?Missing env var RTSP_PASSWORD}"
: "${RTSP_HOST:?Missing env var RTSP_HOST}"
: "${SNAPSHOT_PATH:?Missing env var SNAPSHOT_PATH}"

# Optional settings
INTERVAL="${INTERVAL:-15}"
FFMPEG_BIN="${FFMPEG_BIN:-ffmpeg}"

RTSP_URL="rtsp://${RTSP_USERNAME}:${RTSP_PASSWORD}@${RTSP_HOST}/axis-media/media.amp"

mkdir -p "$SNAPSHOT_PATH"

echo "Starting snapshot loop..."
echo "RTSP: ${RTSP_HOST}"
echo "Output: ${SNAPSHOT_PATH}/%s.jpg"
echo "Interval: ${INTERVAL}s"
echo "ffmpeg: ${FFMPEG_BIN}"

while true; do
  # Take a single frame and save as epoch-timestamped JPEG
  "$FFMPEG_BIN" -rtsp_transport tcp \
    -i "$RTSP_URL" \
    -frames:v 1 \
    -q:v 2 \
    -strftime 1 \
    "${SNAPSHOT_PATH}/%s.jpg" ||
    echo "[$(date -Is)] ffmpeg failed (continuing...)"

  sleep "$INTERVAL"
done
