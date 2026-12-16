# timelapse-camera

Containerised version of the two camera scripts in this repo. Both images are
built from `Dockerfile` (one target each) on Alpine with `ffmpeg`, `bash`,
`tini`, and run as the non-root user `1000:1000`.

| Image | Script | Purpose |
| --- | --- | --- |
| `ghcr.io/<owner>/<repo>:start-livestream-*` | `start-livestream.sh` | RTSP → YouTube RTMPS livestream |
| `ghcr.io/<owner>/<repo>:start-timelapse-*` | `start-timelapse.sh` | RTSP → JPEG snapshot every `INTERVAL` seconds |

GHCR image paths must be lowercase, so the workflow publishes to
`ghcr.io/fiu-parking-and-transportation/timelapse-camera` even though the owner
name contains capitals.

## Build

`--target` selects which script goes into the image:

```bash
docker build --target livestream -t start-livestream .
docker build --target timelapse  -t start-timelapse .
```

## Run

Livestream:

```bash
docker run --rm --init \
  -e RTSP_USERNAME=camera -e RTSP_PASSWORD=secret \
  -e RTSP_HOST=192.168.1.50 \
  -e STREAM_KEY=xxxx-xxxx-xxxx-xxxx-xxxx \
  start-livestream
```

Timelapse (snapshots land in `./snapshots` on the host):

```bash
mkdir -p snapshots && sudo chown 1000:1000 snapshots

docker run --rm --init -d --name timelapse \
  -e RTSP_USERNAME=camera -e RTSP_PASSWORD=secret \
  -e RTSP_HOST=192.168.1.50 \
  -e INTERVAL=15 \
  -v "$PWD/snapshots:/snapshots" \
  start-timelapse
```

### Environment variables

| Variable | livestream | timelapse | Default |
| --- | --- | --- | --- |
| `RTSP_USERNAME` | required | required | – |
| `RTSP_PASSWORD` | required | required | – |
| `RTSP_HOST` | required | required | – |
| `STREAM_KEY` | required | – | – |
| `RETRY_DELAY` | optional | – | `5` |
| `RTSP_TIMEOUT_US` | optional | – | `15000000` |
| `SNAPSHOT_PATH` | – | optional | `/snapshots` |
| `INTERVAL` | – | optional | `15` |
| `FFMPEG_BIN` | optional | optional | `ffmpeg` |
| `HEALTHCHECK_MAX_AGE_MIN` | – | optional | `5` |

The image sets `SNAPSHOT_PATH=/snapshots`; the script still honours any value
you pass in via `-e`.

## Healthchecks

- **livestream**: healthy while an `ffmpeg` process is running.
- **timelapse**: healthy when a `.jpg` in `SNAPSHOT_PATH` is newer than
  `HEALTHCHECK_MAX_AGE_MIN` minutes. Increase it if `INTERVAL` is large
  (e.g. `-e HEALTHCHECK_MAX_AGE_MIN=30` for a 10-minute interval).

## CI: publish to GHCR

`.github/workflows/docker.yml` builds both targets in a two-entry matrix on
pushes to `main` that touch the Dockerfile/scripts, weekly (to pick up base
image updates), and on manual dispatch. Each build pushes `latest` plus a
`sha-<short>` tag:

```
ghcr.io/<lowercased owner>/<repo>:start-livestream-{latest,<sha>}
ghcr.io/<lowercased owner>/<repo>:start-timelapse-{latest,<sha>}
```

## Notes

- The livestream script reconnects automatically if ffmpeg exits (for example
  when YouTube closes the RTMPS connection), waiting `RETRY_DELAY` seconds
  between attempts.
- `tini` is PID 1 so `docker stop` forwards `SIGTERM` to the script (the
  timelapse script's snapshot loop otherwise ignores it).
- Running as uid `1000` keeps the container non-root; bind-mounted snapshot
  directories on the host must be writable by that uid.
