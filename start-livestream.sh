#!/bin/bash
set -euo pipefail

# -----------------------------
# Required environment variables
# -----------------------------
: "${RTSP_USERNAME:?Missing env var RTSP_USERNAME}"
: "${RTSP_PASSWORD:?Missing env var RTSP_PASSWORD}"
: "${RTSP_HOST:?Missing env var RTSP_HOST}"
: "${STREAM_KEY:?Missing env var STREAM_KEY}"

# -----------------------------
# Optional settings
# -----------------------------
FFMPEG_BIN="${FFMPEG_BIN:-ffmpeg}"
RETRY_DELAY="${RETRY_DELAY:-5}"
# Fail and reconnect if the RTSP socket stops delivering data (microseconds).
RTSP_TIMEOUT_US="${RTSP_TIMEOUT_US:-15000000}"

# YouTube's RTMP ingest expects the app name "live2" followed directly by
# the stream key: rtmps://.../live2/<stream-key>. Do not insert a '?' or any
# other parameter before the key; it changes the RTMP app name the server sees.
RTSP_URL="rtsp://${RTSP_USERNAME}:${RTSP_PASSWORD}@${RTSP_HOST}/axis-media/media.amp"
RTMPS_URL="rtmps://a.rtmps.youtube.com:443/live2/${STREAM_KEY}"

echo "Starting ffmpeg stream..."
echo "RTSP Host : ${RTSP_HOST}"
echo "ffmpeg    : ${FFMPEG_BIN}"
echo "Output    : YouTube RTMPS"

child_pid=""
sleep_pid=""
stopping=0

cleanup() {
  stopping=1
  if [ -n "$child_pid" ]; then
    kill -TERM "$child_pid" 2>/dev/null || true
  fi
  if [ -n "$sleep_pid" ]; then
    kill "$sleep_pid" 2>/dev/null || true
  fi
}
trap cleanup TERM INT

# YouTube (or the network) can close the RTMPS connection at any time. Keep
# the container alive and reconnect instead of exiting the livestream on the
# first TLS/network failure.
while [ "$stopping" -eq 0 ]; do
  "$FFMPEG_BIN" -hide_banner -re -rtsp_transport tcp -timeout "${RTSP_TIMEOUT_US}" \
    -i "${RTSP_URL}" \
    -f lavfi -i "anullsrc=channel_layout=stereo:sample_rate=44100" -shortest \
    -c:v libx264 -preset veryfast -tune zerolatency -pix_fmt yuv420p \
    -g 30 -keyint_min 30 -sc_threshold 0 \
    -b:v 4500k -minrate 4500k -maxrate 4500k -bufsize 9000k \
    -c:a aac -b:a 128k -ar 44100 \
    -flvflags no_duration_filesize -f flv \
    "${RTMPS_URL}" &
  child_pid=$!

  status=0
  if wait "$child_pid"; then
    status=0
  else
    status=$?
  fi
  child_pid=""

  if [ "$stopping" -ne 0 ]; then
    break
  fi

  echo "[$(date -Is)] ffmpeg exited with status ${status}; retrying in ${RETRY_DELAY}s..." >&2
  sleep "$RETRY_DELAY" &
  sleep_pid=$!
  wait "$sleep_pid" || true
  sleep_pid=""
done
