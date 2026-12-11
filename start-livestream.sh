#!/bin/bash
set -euo pipefail

# -----------------------------
# Required environment variables
# -----------------------------
: "${RTSP_USERNAME:?Missing env var RTSP_USERNAME}"
: "${RTSP_PASSWORD:?Missing env var RTSP_PASSWORD}"
: "${RTSP_HOST:?Missing env var RTSP_HOST}"
: "${STREAM_KEY:-}"
: "${STREAM_PARAMS:?Missing env var STREAM_PARAMS}"

# -----------------------------
# Optional settings
# -----------------------------
FFMPEG_BIN="${FFMPEG_BIN:-ffmpeg}"

RTSP_URL="rtsp://${RTSP_USERNAME}:${RTSP_PASSWORD}@${RTSP_HOST}/axis-media/media.amp"
RTMPS_URL="rtmps://a.rtmps.youtube.com:443/live2${STREAM_PARAMS}/${STREAM_KEY}"

echo "Starting ffmpeg stream..."
echo "RTSP Host : ${RTSP_HOST}"
echo "ffmpeg    : ${FFMPEG_BIN}"
echo "Output    : YouTube RTMPS"

exec "$FFMPEG_BIN" -hide_banner -re -rtsp_transport tcp \
  -i "${RTSP_URL}" \
  -f lavfi -i "anullsrc=channel_layout=stereo:sample_rate=44100" -shortest \
  -c:v libx264 -preset veryfast -tune zerolatency -pix_fmt yuv420p \
  -g 30 -keyint_min 30 -sc_threshold 0 \
  -b:v 4500k -minrate 4500k -maxrate 4500k -bufsize 9000k \
  -c:a aac -b:a 128k -ar 44100 \
  -flvflags no_duration_filesize -f flv \
  "${RTMPS_URL}"
